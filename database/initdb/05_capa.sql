-- =====================================================================
--  YardımAğı - Blockchain çapaları
--
--  NE İŞE YARAR
--  ------------
--  Her blok yazıldıktan sonra hash'i akıllı kontrata gönderiliyor. Bu
--  tablo, hangi bloğun hangi blockchain işlemiyle (tx_hash) çapalandığını
--  tutuyor.
--
--  NEDEN GEREKLİ
--  Hash'in zincire yazıldığını sonradan kanıtlamak için işlem numarası
--  gerekiyor. Onu saklamazsanız "zincire yazdık" demenin bir karşılığı
--  olmaz; tx_hash ile herkes gidip o işleme bakabilir.
--
--  NEDEN AYRI TABLO
--  Çapa, blok yazıldıktan SONRA atılıyor (hash'i göndermek için önce
--  hash'in var olması gerekiyor). blocks tablosunda UPDATE yasak; çapayı
--  oraya sonradan yazabilmek için o yasağı delmek gerekirdi. Ayrı tablo
--  yalnızca INSERT alıyor, mevcut koruma bozulmuyor.
--
--  DOSYA SIRASI
--  01_schema -> 02_demo -> 03_blok_icerigi -> 04_qr_kurallari -> 05_capa
--  docker-compose.yml'a bu dosya için de satır eklemeyi unutmayın.
-- =====================================================================

-- ---------------------------------------------------------------------
--  chain_anchors
--
--    block_index  : hangi blok (blocks tablosuna bağlı)
--    tx_hash      : blockchain işlem numarası, 0x + 64 onaltılık karakter
--    contract     : kontratın adresi. Kontrat yeniden kurulursa eski
--                   çapaların hangi kontrata ait olduğu bilinsin.
--    chain_id     : hangi ağ. 31337 = yerel Hardhat, 11155111 = Sepolia.
--                   Demoyu yerelde yapıp sunum için bir işlemi Sepolia'ya
--                   gönderirseniz ikisi aynı tabloda ayırt edilebilir.
--    anchored_at  : kaydın yazıldığı an (veritabanı saati)
--
--  BİRİNCİL ANAHTAR (block_index, chain_id)
--  Aynı blok farklı ağlara çapalanabilir (yerel + Sepolia), ama aynı ağa
--  iki kez çapalanamaz.
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS chain_anchors (
    block_index BIGINT      NOT NULL REFERENCES blocks(block_index) ON DELETE RESTRICT,
    chain_id    BIGINT      NOT NULL,
    tx_hash     TEXT        NOT NULL,
    contract    TEXT        NOT NULL,
    anchored_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT pk_chain_anchors PRIMARY KEY (block_index, chain_id),
    CONSTRAINT ck_chain_anchors_tx CHECK (tx_hash ~ '^0x[0-9a-fA-F]{64}$'),
    CONSTRAINT ck_chain_anchors_contract CHECK (contract ~ '^0x[0-9a-fA-F]{40}$')
);

COMMENT ON TABLE chain_anchors IS
    'Blok hash''lerinin blockchain''e yazıldığı işlemler. Yalnızca INSERT alır.';

-- ---------------------------------------------------------------------
--  Append-only koruması
--
--  blocks tablosunda kullanılan trg_fn_append_only() fonksiyonu yeniden
--  kullanılıyor. Atılmış bir çapa kaydı değiştirilemez ve silinemez:
--  "bu blok şu işlemle zincire yazıldı" iddiası sonradan düzeltilemez
--  olmalı, yoksa kayıt bir şey kanıtlamaz.
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_chain_anchors_append_only
    BEFORE DELETE OR UPDATE ON chain_anchors
    FOR EACH ROW EXECUTE FUNCTION trg_fn_append_only();

CREATE OR REPLACE TRIGGER trg_chain_anchors_no_truncate
    BEFORE TRUNCATE ON chain_anchors
    FOR EACH STATEMENT EXECUTE FUNCTION trg_fn_append_only();

-- ---------------------------------------------------------------------
--  sp_add_chain_anchor
--
--    API, işlemi gönderip onayını aldıktan SONRA bu yordamla kaydediyor.
--
--    KONTROLLER
--      - blok var mı                        -> YA404
--      - bu ağa zaten çapalanmış mı         -> YA409
--
--    İkincisi sessizce geçmiyor: çift çapalama gaz harcar ve kontrat
--    zaten ikinci yazmayı reddeder. Hatanın burada görünmesi, sorunu
--    blockchain tarafında aramaktan iyidir.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_add_chain_anchor(
    IN p_block_index BIGINT,
    IN p_chain_id    BIGINT,
    IN p_tx_hash     TEXT,
    IN p_contract    TEXT
) LANGUAGE plpgsql AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM blocks WHERE block_index = p_block_index) THEN
        RAISE EXCEPTION 'Blok bulunamadı (index=%)', p_block_index
            USING ERRCODE = 'YA404';
    END IF;

    IF EXISTS (SELECT 1 FROM chain_anchors
                WHERE block_index = p_block_index AND chain_id = p_chain_id) THEN
        RAISE EXCEPTION 'Blok % bu ağda (chain_id=%) zaten çapalanmış',
                        p_block_index, p_chain_id
            USING ERRCODE = 'YA409';
    END IF;

    INSERT INTO chain_anchors (block_index, chain_id, tx_hash, contract)
    VALUES (p_block_index, p_chain_id, p_tx_hash, p_contract);
END;
$$;

COMMENT ON PROCEDURE sp_add_chain_anchor(BIGINT, BIGINT, TEXT, TEXT) IS
    'Bloğun blockchain çapasını kaydeder. Aynı ağa ikinci çapa YA409 verir.';

-- ---------------------------------------------------------------------
--  fn_unanchored_blocks(p_chain_id)
--
--    Belirtilen ağa henüz çapalanmamış blokları döndürür.
--
--    İki durumda dolu çıkar:
--      - Başlangıç bloğu (index 0), şema kurulurken yazıldığı için
--      - Çapalama sırasında zincire ulaşılamadıysa
--
--    /admin/chain/anchor-missing uç noktası bunu kullanıp eksikleri
--    sonradan tamamlıyor.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_unanchored_blocks(p_chain_id BIGINT)
RETURNS TABLE (block_index BIGINT, delivery_id BIGINT, current_hash CHAR(64))
LANGUAGE sql STABLE AS $$
    SELECT b.block_index, b.delivery_id, b.current_hash
      FROM blocks b
     WHERE NOT EXISTS (SELECT 1 FROM chain_anchors a
                        WHERE a.block_index = b.block_index
                          AND a.chain_id = p_chain_id)
     ORDER BY b.block_index;
$$;

COMMENT ON FUNCTION fn_unanchored_blocks(BIGINT) IS
    'Bu ağa çapalanmamış bloklar. Boş dönmesi beklenir.';

-- ---------------------------------------------------------------------
--  v_chain_anchors
--
--    Panelin tek sorguda ihtiyaç duyduğu her şey: bloğun hash'i ve varsa
--    çapası.
--
--    LEFT JOIN bilerek: çapalanmamış blok da listede görünmeli.
--    Çapasız blok gizlenecek bir şey değil, uyarı işareti.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_chain_anchors AS
SELECT b.block_index,
       b.delivery_id,
       b.current_hash,
       b.block_timestamp,
       a.chain_id,
       a.tx_hash,
       a.contract,
       a.anchored_at,
       (a.tx_hash IS NOT NULL) AS is_anchored
  FROM blocks b
  LEFT JOIN chain_anchors a ON a.block_index = b.block_index
 ORDER BY b.block_index, a.chain_id;

COMMENT ON VIEW v_chain_anchors IS
    'Blok hash''i + blockchain çapası. Çapasız bloklar da görünür.';
