-- =====================================================================
--  11_talep_acan_yuke.sql
--
--  TALEBİ AÇAN KİŞİ BLOK YÜKÜNE EKLENİYOR
--  --------------------------------------
--  10 numaralı göç "talebi açan kişi teslimi onaylayamaz" kuralını
--  getirdi. Ama o kuralın koruduğu aktör, blok yükünde yoktu: kayıtta
--  hazırlayan, çıkaran, taşıyan ve onaylayan vardı, talebi açan yoktu.
--
--  Bir kuralı koyup, kuralın ilgilendiği bilgiyi denetim kaydına
--  yazmamak tutarsız. "Bu talebi kim açtı" sorusunun cevabı sonradan
--  değiştirilebilir olarak kalıyordu.
--
--  Bu göç request_created_by alanını yüke ekliyor. Artık bir teslimatın
--  bütün insan dokunuşları tek bir hash'in içinde.
--
--  !!! MEVCUT BLOKLARI GEÇERSİZ KILAR !!!
--  --------------------------------------
--  Yük değişince özet değişir. Daha önce yazılmış blokların
--  delivery_hash değeri artık yeniden hesaplanana uymaz ve panel onları
--  BOZUK gösterir. blocks tablosu salt-eklemeli olduğu için eski
--  satırlar düzeltilemez.
--
--  Bu göçten sonra veritabanı SIFIRLANMALI:
--
--      docker compose down -v && docker compose up -d
--
--  Ayrıca HARDHAT DE YENİDEN BAŞLATILMALI. Başlangıç bloğunun özeti
--  deterministik olduğu için sorun çıkarmaz, ama blok #1 ve sonrası
--  sıfırlamadan sonra yeni özet alır; kontratta o indekslere eski
--  özetler yazılıdır ve kontrat ikinci yazmayı reddeder. Sonuç yanlış
--  bir "ÇAPA UYUŞMUYOR" alarmı olur.
--
--      Hardhat'i kapat -> npx hardhat node -> npm run deploy
--
--  Kontrat adresi deterministik olduğu için .env değişmez.
--
--  ANAHTAR SIRASI
--  --------------
--  JSON anahtarları ALFABETİK sırada. Yeni alan prepared_by ile
--  request_id arasına giriyor ("request_c..." < "request_i..."). Sıra
--  bozulursa özet değişir ve aynı veri iki farklı hash üretir.
-- =====================================================================

BEGIN;

CREATE OR REPLACE FUNCTION fn_delivery_payload(p_delivery_id BIGINT)
RETURNS TEXT LANGUAGE plpgsql STABLE AS $$
DECLARE
    d       deliveries;
    v_items TEXT;
    v_acan  BIGINT;
BEGIN
    SELECT * INTO d FROM deliveries WHERE id = p_delivery_id;
    IF NOT FOUND OR d.status <> 'DELIVERED' THEN
        RETURN NULL;   -- yalnızca teslim edilmiş kayıtlar hashlenir
    END IF;

    SELECT string_agg(format('{"category_id":%s,"quantity":%s}', i.category_id, i.quantity),
                      ',' ORDER BY i.category_id)
      INTO v_items
      FROM request_items i WHERE i.request_id = d.request_id;

    -- Talebi açan kişi. Talep silinmiş olamaz (yabancı anahtar), ama
    -- created_by NULL olabilirse COALESCE devreye girer.
    SELECT r.created_by INTO v_acan FROM requests r WHERE r.id = d.request_id;

    -- Anahtar sırası ALFABETİK ve sabit. Sıra değişirse hash değişir ve
    -- daha önce yazılmış bloklar geçersiz görünür.
    --
    -- COALESCE(...,'null') : alan boşsa format() boş metin üretir ve
    -- JSON bozulur. Bozuk JSON sessizce yanlış hash demektir; o yüzden
    -- geçerli JSON null'u yazılıyor.
    --
    -- Afetzedenin adı ve telefonu burada YOK (KVKK). QR token da yok:
    -- token bir anahtardır, kullanıldıktan sonra değersizdir ve kalıcı
    -- denetim kaydına anahtar yazılmaz.
    --
    -- İsimler de yok, yalnızca kimlik numarası: isim değişebilir,
    -- numara değişmez. Özetin sabit kalması buna bağlı.
    RETURN format(
        '{"center_id":%s,"delivered_at":"%s","delivery_id":%s,"items":[%s],'
        '"picked_up_at":"%s","picked_up_by":%s,"prepared_by":%s,'
        '"request_created_by":%s,"request_id":%s,"verified_by":%s,"volunteer_id":%s}',
        d.center_id, fn_ts_canonical(d.delivered_at), d.id, COALESCE(v_items, ''),
        fn_ts_canonical(d.picked_up_at),
        COALESCE(d.picked_up_by::TEXT, 'null'),
        COALESCE(d.prepared_by::TEXT, 'null'),
        COALESCE(v_acan::TEXT, 'null'),
        d.request_id,
        COALESCE(d.delivered_verified_by::TEXT, 'null'),
        COALESCE(d.volunteer_id::TEXT, 'null'));
END;
$$;

COMMENT ON FUNCTION fn_delivery_payload(BIGINT) IS
    'Bloğun hashlenen içeriği. Talebi açan dahil tüm aktörler burada; kişisel veri yok.';

COMMIT;
