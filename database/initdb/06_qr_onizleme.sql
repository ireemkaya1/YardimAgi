-- =====================================================================
--  YardımAğı - QR önizleme ve onayda teslimat kontrolü
--
--  İKİ DEĞİŞİKLİK
--  --------------
--  1. fn_inspect_qr_token : QR'ın neyi gösterdiğini TÜKETMEDEN okur.
--  2. sp_confirm_delivery : beklenen teslimat kontrolü eklendi
--                           (sp_scan_pickup'ta zaten vardı).
--
--  DOSYA SIRASI
--  01_schema -> 02_demo -> 03_blok_icerigi -> 04_qr_kurallari
--            -> 05_capa -> 06_qr_onizleme
--  docker-compose.yml'a bu dosya için de satır eklemeyi unutmayın.
-- =====================================================================

-- ---------------------------------------------------------------------
--  fn_inspect_qr_token(ham_token) -> satır
--
--  NEDEN GEREKLİ
--  -------------
--  Teslim yerindeki görevli, gönüllünün ekranındaki QR'ı okutuyor.
--  Elinde yalnızca anlamsız bir metin var. Onaylamadan önce "bu hangi
--  teslimat, hangi adrese, hangi malzeme" diye soracağı bir yol yoktu;
--  okuttuğu anda iş bitiyordu ve geri dönüşü olmuyordu.
--
--  Bu fonksiyon token'ı TÜKETMEDEN okuyor. Arayüz önce bunu çağırıp
--  "Teslimatı onayla: #14, Yıldırım mah., 2 su" ekranını gösteriyor,
--  kullanıcı onaylayınca sp_confirm_delivery çağrılıyor.
--
--  KİŞİSEL VERİ YOK
--  ----------------
--  Afetzedenin adı ve telefonu bilerek DÖNDÜRÜLMÜYOR. Görevlinin karar
--  vermek için adres, kalemler ve teslimat numarası yeterli. Token
--  fotoğraflanıp yetkili birine okutulsa bile elde edilecek bilgi
--  sınırlı kalıyor.
--
--  HATA VERMİYOR
--  -------------
--  Süresi dolmuş veya kullanılmış token için istisna fırlatmak yerine
--  durumu alan olarak döndürüyor (is_usable, problem). Arayüzün
--  "bu QR'ın süresi dolmuş, yenisini isteyin" diyebilmesi için hatanın
--  değil, verinin gelmesi gerekiyor.
--
--  YETKİ BURADA DEĞİL
--  ------------------
--  Kimin çağırabileceğine API karar veriyor (görevli/admin ya da o
--  teslimatın gönüllüsü). Fonksiyon yalnızca okuyor; yetkisiz çağrı
--  uç noktada durduruluyor.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_inspect_qr_token(p_raw_token TEXT)
RETURNS TABLE (
    delivery_id     BIGINT,
    purpose         TEXT,
    is_usable       BOOLEAN,
    problem         TEXT,
    expires_at      TIMESTAMPTZ,
    delivery_status TEXT,
    request_id      BIGINT,
    center_id       BIGINT,
    center_name     TEXT,
    address         TEXT,
    latitude        NUMERIC,
    longitude       NUMERIC,
    items           JSONB,
    total_units     BIGINT,
    volunteer_id    BIGINT,
    volunteer_name  TEXT
) LANGUAGE plpgsql STABLE AS $$
DECLARE
    t  qr_tokens;
    d  RECORD;
    vp TEXT;
BEGIN
    SELECT * INTO t FROM qr_tokens
     WHERE token_hash = fn_sha256_hex(btrim(p_raw_token));

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Geçersiz QR kodu' USING ERRCODE = 'YA404';
    END IF;

    -- Kullanılabilirlik: hata değil, veri.
    IF    t.used_at    IS NOT NULL THEN vp := 'kullanilmis';
    ELSIF t.revoked_at IS NOT NULL THEN vp := 'iptal_edilmis';
    ELSIF t.expires_at  < now()    THEN vp := 'suresi_dolmus';
    ELSE                                vp := NULL;
    END IF;

    SELECT v.id, v.status::TEXT AS st, v.request_id, v.center_id, v.center_name,
           v.address, v.latitude, v.longitude, v.items, v.total_units,
           v.volunteer_id, v.volunteer_name
      INTO d
      FROM v_delivery_detail v
     WHERE v.id = t.delivery_id;

    delivery_id     := t.delivery_id;
    purpose         := t.purpose::TEXT;
    is_usable       := (vp IS NULL);
    problem         := vp;
    expires_at      := t.expires_at;
    delivery_status := d.st;
    request_id      := d.request_id;
    center_id       := d.center_id;
    center_name     := d.center_name;
    address         := d.address;
    latitude        := d.latitude;
    longitude       := d.longitude;
    items           := d.items;
    total_units     := d.total_units;
    volunteer_id    := d.volunteer_id;
    volunteer_name  := d.volunteer_name;
    RETURN NEXT;
END;
$$;

COMMENT ON FUNCTION fn_inspect_qr_token(TEXT) IS
    'QR''ın neyi gösterdiğini tüketmeden okur. Afetzedenin adı ve '
    'telefonu döndürülmez. Yetki kontrolü uç noktada yapılır.';

-- ---------------------------------------------------------------------
--  sp_confirm_delivery - beklenen teslimat kontrolü
--
--  NEDEN
--  sp_scan_pickup'a eklediğimiz kontrol burada yoktu. Oysa yanlış
--  teslimatı onaylamak, yanlış paketi almaktan daha ağır bir hata:
--  teslimat kapanıyor ve zincire blok yazılıyor, geri alınamıyor.
--
--  NASIL
--  Çağıran, beklediği teslimat numarasını p_delivery_id ile gönderiyor.
--  Yordam token'ı çözdükten sonra karşılaştırıyor, tutmazsa YA409.
--  Boş gönderilirse kontrol yapılmıyor (geriye uyumlu).
--
--  Yeni parametre eklemiyoruz: PostgreSQL bunu aşırı yükleme sayar ve
--  eski çağrılar belirsiz hale gelir. INOUT parametresi "gelen:
--  beklenen, dönen: gerçek" olarak kullanılıyor.
--
--  TOKEN YANMIYOR: kontrol hatası işlemi geri aldığı için kullanıcı
--  doğru ekrana geçip aynı QR'ı tekrar okutabiliyor.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_confirm_delivery(
    IN p_token TEXT,
    IN p_actor_id BIGINT,
    INOUT p_delivery_id BIGINT DEFAULT NULL::BIGINT,
    INOUT p_block_hash TEXT DEFAULT NULL::TEXT
) LANGUAGE plpgsql AS $$
DECLARE
    d          deliveries;
    v_beklenen BIGINT := p_delivery_id;
BEGIN
    PERFORM fn_require_user(p_actor_id, ARRAY['ATTENDANT','ADMIN']::user_role[]);
    PERFORM fn_set_actor(p_actor_id);

    p_delivery_id := fn_consume_qr_token(p_token, 'DROPOFF', p_actor_id);

    IF v_beklenen IS NOT NULL AND v_beklenen <> p_delivery_id THEN
        RAISE EXCEPTION 'Bu QR başka bir teslimata ait (beklenen=%, okunan=%)',
                        v_beklenen, p_delivery_id
            USING ERRCODE = 'YA409';
    END IF;

    SELECT * INTO d FROM deliveries WHERE id = p_delivery_id FOR UPDATE;
    IF d.status <> 'IN_TRANSIT' THEN
        RAISE EXCEPTION 'Teslimat % durumunda; yalnızca IN_TRANSIT teslim edilebilir', d.status
            USING ERRCODE = 'YA422';
    END IF;
    IF d.picked_up_by = p_actor_id THEN
        RAISE EXCEPTION 'Paketi merkezden çıkaran kişi teslimi onaylayamaz; başka bir saha görevlisi onaylamalı'
            USING ERRCODE = 'YA403';
    END IF;

    UPDATE deliveries SET status = 'DELIVERED', delivered_verified_by = p_actor_id
     WHERE id = p_delivery_id;
    SELECT current_hash INTO p_block_hash FROM blocks WHERE delivery_id = p_delivery_id;
END;
$$;

COMMENT ON PROCEDURE sp_confirm_delivery(TEXT, BIGINT, BIGINT, TEXT) IS
    'Teslimi onaylar ve zincire blok yazdırır. p_delivery_id dolu '
    'gönderilirse token o teslimata ait değilse YA409 verir.';
