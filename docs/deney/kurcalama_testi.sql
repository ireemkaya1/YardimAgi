-- =====================================================================
--  kurcalama_testi.sql - SUNUM GÖSTERİMİ
--
--  Üç aşama. Her aşamadan sonra PANELİ AÇIP "Zinciri doğrula"ya basın;
--  anlatılacak olan ekranda görünen şey.
--
--  AŞAMA 0 : temiz durum        -> her şey yeşil
--  AŞAMA 1 : kaydı değiştir      -> zincir yakalar, blok kırmızı
--  AŞAMA 2 : zinciri yeniden hesapla -> veritabanı tutarlı GÖRÜNÜR,
--                                       ama kontrat yakalar
--
--  Aşama 2 asıl mesaj: hash zinciri tek başına yetmiyor, çünkü SHA-256
--  herkese açık bir işlem ve anahtar gerektirmiyor. Veritabanına tam
--  yetkiyle giren biri zinciri baştan hesaplayabilir. Çapa bunu
--  engelliyor: özet veritabanının DIŞINDA, değiştirilemez bir yerde.
--
--  GERİ ALMA: yok. blocks salt-eklemeli olduğu için eski değerler
--  geri yazılamaz. Gösterimden sonra:
--      docker compose down -v && docker compose up -d
--  ve teslimat akışını yeniden çalıştırın. Sunumdan ÖNCE bunu bir kez
--  prova edin ki süreyi bilin.
-- =====================================================================


-- ---------------------------------------------------------------------
--  AŞAMA 0 - Temiz durum. Önce bunu gösterin.
-- ---------------------------------------------------------------------
\echo ''
\echo '=== ASAMA 0: TEMIZ DURUM ==='
SELECT block_index,
       delivery_hash_ok AS veri_ozeti,
       link_ok          AS zincir_bagi,
       block_hash_ok    AS blok_ozeti,
       is_valid         AS gecerli
  FROM v_chain_audit ORDER BY block_index;

SELECT fn_chain_is_valid() AS zincir_gecerli;


-- ---------------------------------------------------------------------
--  AŞAMA 1 - Kaydı değiştir, zinciri elleme
--
--  Senaryo: "100 battaniye gönderildi" kaydını 10'a düşürmek.
--  request_items doğrudan UPDATE'e kapalı; tetikleyici geçici
--  kapatılıyor. Bu kapatma işlemin kendisi bir saldırgan yetkisi
--  gerektirir - gösterimde bunu söyleyin.
-- ---------------------------------------------------------------------
\echo ''
\echo '=== ASAMA 1: KAYIT DEGISTIRILIYOR ==='

ALTER TABLE request_items DISABLE TRIGGER trg_request_items_lock;

UPDATE request_items
   SET quantity = quantity + 90
 WHERE request_id = (SELECT request_id FROM deliveries
                      WHERE status = 'DELIVERED' ORDER BY id LIMIT 1);

ALTER TABLE request_items ENABLE TRIGGER trg_request_items_lock;

SELECT block_index,
       delivery_hash_ok AS veri_ozeti,
       link_ok          AS zincir_bagi,
       block_hash_ok    AS blok_ozeti,
       is_valid         AS gecerli
  FROM v_chain_audit ORDER BY block_index;

SELECT fn_chain_is_valid() AS zincir_gecerli;
\echo '>>> Beklenen: veri_ozeti = f, zincir_gecerli = f'
\echo '>>> Panelde: blok kirmizi, "Teslimat ozeti" noktasi kirmizi'


-- ---------------------------------------------------------------------
--  AŞAMA 2 - Saldırgan zinciri baştan hesaplıyor
--
--  Bloklar sırayla yeniden üretiliyor: her bloğun veri özeti yeniden
--  alınıyor, önceki bloğun YENİ özeti bağ olarak yazılıyor, sonra
--  bloğun kendi özeti hesaplanıyor. Zaman damgaları olduğu gibi
--  kalıyor.
--
--  Sonuç: veritabanı kendi içinde kusursuz tutarlı görünüyor.
-- ---------------------------------------------------------------------
\echo ''
\echo '=== ASAMA 2: ZINCIR BASTAN HESAPLANIYOR ==='

ALTER TABLE blocks DISABLE TRIGGER trg_blocks_append_only;

DO $$
DECLARE
    r        RECORD;
    v_onceki CHAR(64) := repeat('0', 64);
    v_veri   CHAR(64);
    v_simdi  CHAR(64);
BEGIN
    FOR r IN SELECT block_index, delivery_id, delivery_hash, block_timestamp
               FROM blocks ORDER BY block_index
    LOOP
        -- Başlangıç bloğunun teslimatı yok; veri özeti olduğu gibi kalır.
        v_veri := CASE WHEN r.delivery_id IS NULL
                       THEN r.delivery_hash
                       ELSE fn_delivery_hash(r.delivery_id) END;

        v_simdi := fn_block_hash(r.block_index, v_veri, v_onceki, r.block_timestamp);

        UPDATE blocks
           SET delivery_hash = v_veri,
               previous_hash = v_onceki,
               current_hash  = v_simdi
         WHERE block_index = r.block_index;

        v_onceki := v_simdi;
    END LOOP;
END $$;

ALTER TABLE blocks ENABLE TRIGGER trg_blocks_append_only;

SELECT block_index,
       delivery_hash_ok AS veri_ozeti,
       link_ok          AS zincir_bagi,
       block_hash_ok    AS blok_ozeti,
       is_valid         AS gecerli
  FROM v_chain_audit ORDER BY block_index;

SELECT fn_chain_is_valid() AS zincir_gecerli;
\echo '>>> Beklenen: HEPSI t, zincir_gecerli = t'
\echo '>>> Veritabani artik temiz GORUNUYOR.'
\echo '>>> Simdi paneli acin: ZINCIR BUTUNLUGU = Gecerli,'
\echo '>>> ama CAPA TUTARLILIGI = UYUSMUYOR.'
\echo '>>> Kontrat veritabaninin disinda; oradaki ozet degismedi.'
