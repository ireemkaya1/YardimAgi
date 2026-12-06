-- =====================================================================
--  YardımAğı - QR akışı kural güncellemesi
--
--  İKİ DEĞİŞİKLİK
--  --------------
--  1. Paket hazırlama (sp_mark_prepared) artık yalnızca merkez
--     görevlisinin ve yöneticinin işi. Önceden görevi üstlenen gönüllü
--     de çağırabiliyordu.
--
--  2. QR okuturken "hangi teslimatı okuttuğunu sanıyorsun" kontrolü
--     eklendi (sp_scan_pickup).
--
--  DOSYA SIRASI
--  ------------
--  01_schema -> 02_demo -> 03_blok_icerigi -> 04_qr_kurallari
--  Blok imzalama dosyasını da eklerseniz adını 05_imza.sql yapın,
--  yoksa bu dosyayla aynı sıraya düşer.
-- =====================================================================

-- ---------------------------------------------------------------------
--  sp_mark_prepared - paketi yalnızca merkez hazırlar
--
--  NEDEN DEĞİŞTİ
--  Paket merkezde, merkezin görevlisi tarafından hazırlanıyor. Gönüllü
--  o sırada henüz merkeze gelmemiş olabilir ve kutuyu o doldurmuyor.
--  "Paket hazır" demek fiziksel bir iş bitti demek; bunu yapmayan
--  kişinin söylemesi kaydı yanlış hale getirir.
--
--  Mobil tarafta bu düğme zaten gönüllü ekranına konmayacak. Ama kural
--  arayüzde değil burada durmalı: arayüz düğmeyi göstermese de uç nokta
--  doğrudan çağrılabilir.
--
--  SONUÇ: gönüllü bu yordamı çağırırsa YA403 alır.
--
--  Akışın geri kalanı değişmiyor: QR'ı gönüllü okutmaya devam ediyor
--  (sp_scan_pickup her rolü kabul eder), yani picked_up_by yine gönüllü
--  oluyor ve "çıkaran ≠ onaylayan" kuralı bozulmuyor.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_mark_prepared(
    IN p_delivery_id BIGINT,
    IN p_actor_id BIGINT,
    INOUT p_pickup_token TEXT DEFAULT NULL::TEXT
) LANGUAGE plpgsql AS $$
DECLARE
    u users;
    d deliveries;
BEGIN
    -- VOLUNTEER listeden çıkarıldı.
    u := fn_require_user(p_actor_id, ARRAY['ATTENDANT','ADMIN']::user_role[]);
    PERFORM fn_set_actor(p_actor_id);

    SELECT * INTO d FROM deliveries WHERE id = p_delivery_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Teslimat bulunamadı (id=%)', p_delivery_id
            USING ERRCODE = 'YA404';
    END IF;

    -- Artık yalnızca merkez yetkisi aranıyor; "görev bana ait" gerekçesi
    -- kaldırıldı, çünkü o gerekçe gönüllü içindi.
    IF NOT fn_can_operate_center(u, d.center_id) THEN
        RAISE EXCEPTION 'Bu paketi hazırlamaya yetkiniz yok: bu merkezin görevlisi değilsiniz'
            USING ERRCODE = 'YA403';
    END IF;

    IF d.status <> 'ASSIGNED' THEN
        RAISE EXCEPTION 'Teslimat % durumunda; yalnızca ASSIGNED hazırlanabilir', d.status
            USING ERRCODE = 'YA422';
    END IF;

    UPDATE deliveries SET status = 'PREPARING', prepared_by = p_actor_id
     WHERE id = p_delivery_id;
    p_pickup_token := fn_issue_qr_token(p_delivery_id, 'PICKUP', p_actor_id);
END;
$$;

COMMENT ON PROCEDURE sp_mark_prepared(BIGINT, BIGINT, TEXT) IS
    'Paketi hazır işaretler ve PICKUP QR üretir. Yalnızca o merkezin '
    'görevlisi veya yönetici çağırabilir.';

-- ---------------------------------------------------------------------
--  sp_scan_pickup - beklenen teslimat kontrolü
--
--  NEDEN GEREKLİ
--  Gönüllü ekranda 14 numaralı görevi açmışken yanlışlıkla 19 numaralı
--  paketin QR'ını okutabilir. Kontrol olmadan sistem 19'u "çıktı" diye
--  kaydeder, gönüllü ise 14'ü aldığını sanır. Yanlış paket yanlış adrese
--  gider ve bunu kimse fark etmez.
--
--  NASIL ÇALIŞIYOR
--  Çağıran, beklediği teslimat numarasını p_delivery_id ile GÖNDERİR.
--  Yordam token'ı çözdükten sonra ikisini karşılaştırır, tutmazsa
--  YA409 fırlatır. Tutuyorsa (veya NULL gönderilmişse) eskisi gibi
--  devam eder ve p_delivery_id gerçek değerle döner.
--
--  NEDEN YENİ PARAMETRE EKLEMEDİM
--  Yeni parametre eklemek yordamın imzasını değiştirir; PostgreSQL bunu
--  değiştirme değil AŞIRI YÜKLEME sayar. İki sürüm bir arada kalır ve
--  iki argümanla yapılan eski çağrılar belirsiz hale gelip hata verir.
--  INOUT parametresini "gelen: beklenen, dönen: gerçek" biçiminde
--  kullanmak bu sorunu tamamen önlüyor.
--
--  TOKEN YANMIYOR
--  fn_consume_qr_token token'ı kullanılmış işaretliyor, ama kontrol
--  başarısız olunca RAISE işlemi geri alıyor. Yani yanlış ekranda
--  okutan kullanıcı doğru ekrana geçip aynı QR'ı tekrar okutabilir.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_scan_pickup(
    IN p_token TEXT,
    IN p_actor_id BIGINT,
    INOUT p_delivery_id BIGINT DEFAULT NULL::BIGINT,
    INOUT p_dropoff_token TEXT DEFAULT NULL::TEXT
) LANGUAGE plpgsql AS $$
DECLARE
    u          users;
    d          deliveries;
    v_beklenen BIGINT := p_delivery_id;   -- çağıranın beklediği teslimat
BEGIN
    u := fn_require_user(p_actor_id);
    PERFORM fn_set_actor(p_actor_id);

    p_delivery_id := fn_consume_qr_token(p_token, 'PICKUP', p_actor_id);

    IF v_beklenen IS NOT NULL AND v_beklenen <> p_delivery_id THEN
        RAISE EXCEPTION 'Bu QR başka bir teslimata ait (beklenen=%, okunan=%)',
                        v_beklenen, p_delivery_id
            USING ERRCODE = 'YA409';
    END IF;

    SELECT * INTO d FROM deliveries WHERE id = p_delivery_id FOR UPDATE;
    IF NOT (d.volunteer_id = p_actor_id OR fn_can_operate_center(u, d.center_id)) THEN
        RAISE EXCEPTION 'Bu paketi teslim almaya yetkiniz yok: görev size ait değil ve bu merkezin görevlisi değilsiniz'
            USING ERRCODE = 'YA403';
    END IF;

    IF d.status <> 'PREPARING' THEN
        RAISE EXCEPTION 'Teslimat % durumunda; çıkış yalnızca PREPARING iken yapılabilir', d.status
            USING ERRCODE = 'YA422';
    END IF;

    UPDATE deliveries SET status = 'IN_TRANSIT', picked_up_by = p_actor_id
     WHERE id = p_delivery_id;
    p_dropoff_token := fn_issue_qr_token(p_delivery_id, 'DROPOFF', p_actor_id);
END;
$$;

COMMENT ON PROCEDURE sp_scan_pickup(TEXT, BIGINT, BIGINT, TEXT) IS
    'PICKUP QR okutur. p_delivery_id dolu gönderilirse token o teslimata '
    'ait değilse YA409 verir; boş gönderilirse kontrol yapılmaz.';
