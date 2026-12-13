-- =====================================================================
--  07_capa_kontrat.sql
--
--  SORUN
--  -----
--  Çapa kayıtları yalnızca (block_index, chain_id) ile benzersizdi.
--  Hardhat yeniden başlatıldığında zincirdeki veriler siliniyor ve
--  kontrat yeni bir adrese kuruluyor. Veritabanındaki eski çapa kaydı
--  ise duruyor. Sonuç:
--
--    - Panel "bu blok çapalı" sanıyor, oysa yeni kontratta kayıt yok
--    - "Eksikleri çapala" düğmesi çıkmıyor
--    - Aynı chain_id ile yeniden çapalamak YA409 veriyor
--
--  Sunum sırasında Hardhat düşerse bu durumdan çıkış yoktu.
--
--  ÇÖZÜM
--  -----
--  Çapanın kimliği (blok, ağ, KONTRAT) üçlüsü. Aynı ağda yeni bir
--  kontrata yeniden çapalamak artık mümkün; eski kayıt da duruyor,
--  silinmiyor. Hangi kontratın geçerli olduğuna uygulama karar veriyor.
--
--  VERİ KAYBI YOK
--  --------------
--  Yalnızca birincil anahtar genişletiliyor. Mevcut satırlar olduğu
--  gibi kalıyor; (blok, ağ) ikilisi zaten benzersiz olduğu için üçlü
--  anahtar da çakışmaz.
--
--  Bu dosya çalışan veritabanına sonradan uygulanabilir:
--    docker compose exec -T db psql -U postgres -d yardimagi \
--      -f /docker-entrypoint-initdb.d/07_capa_kontrat.sql
-- =====================================================================

BEGIN;

-- ---------------------------------------------------------------------
--  1) Birincil anahtara kontrat adresi ekleniyor
-- ---------------------------------------------------------------------
ALTER TABLE chain_anchors DROP CONSTRAINT IF EXISTS pk_chain_anchors;

ALTER TABLE chain_anchors
    ADD CONSTRAINT pk_chain_anchors
    PRIMARY KEY (block_index, chain_id, contract);


-- ---------------------------------------------------------------------
--  2) sp_add_chain_anchor - çifte kayıt kontrolü kontratı da kapsıyor
--
--     Aynı bloğu aynı ağda AYNI kontrata ikinci kez çapalamak hâlâ
--     YA409. Farklı kontrat ise yeni kayıt açılıyor: eski kontrat
--     artık yaşamıyor olabilir ve o kaydın geçerliliği uygulamanın
--     değerlendirmesine kalıyor.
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
                WHERE block_index = p_block_index
                  AND chain_id    = p_chain_id
                  AND contract    = p_contract) THEN
        RAISE EXCEPTION 'Blok % bu kontrata (chain_id=%, contract=%) zaten çapalanmış',
                        p_block_index, p_chain_id, p_contract
            USING ERRCODE = 'YA409';
    END IF;

    INSERT INTO chain_anchors (block_index, chain_id, tx_hash, contract)
    VALUES (p_block_index, p_chain_id, p_tx_hash, p_contract);
END;
$$;

COMMENT ON PROCEDURE sp_add_chain_anchor(BIGINT, BIGINT, TEXT, TEXT) IS
    'Bloğun çapasını kaydeder. Aynı ağ+kontrat ikilisine ikinci çapa YA409 verir.';


-- ---------------------------------------------------------------------
--  3) fn_unanchored_blocks - kontrata göre de süzüyor
--
--     Eski imza (yalnızca chain_id) korunuyor: onu çağıran kod
--     bozulmasın diye. Yeni iki parametreli sürüm asıl kullanılacak
--     olan; "bu ağda VE bu kontratta çapası olmayan bloklar".
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_unanchored_blocks(
    p_chain_id BIGINT,
    p_contract TEXT
)
RETURNS TABLE (block_index BIGINT, delivery_id BIGINT, current_hash CHAR(64))
LANGUAGE sql STABLE AS $$
    SELECT b.block_index, b.delivery_id, b.current_hash
      FROM blocks b
     WHERE NOT EXISTS (SELECT 1 FROM chain_anchors a
                        WHERE a.block_index = b.block_index
                          AND a.chain_id    = p_chain_id
                          AND a.contract    = p_contract)
     ORDER BY b.block_index;
$$;

COMMENT ON FUNCTION fn_unanchored_blocks(BIGINT, TEXT) IS
    'Bu ağ ve kontrat ikilisine çapalanmamış bloklar.';

COMMIT;
