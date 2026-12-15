-- =====================================================================
--  09_hazirlayan_onaylayamaz.sql
--
--  GÖREVLER AYRILIĞI: İKİNCİ UÇ
--  ----------------------------
--  Bir teslimatta üç ayrı rol var:
--
--      prepared_by           paketi hazırlayan (merkezde)
--      picked_up_by          paketi merkezden çıkaran (custody alır)
--      delivered_verified_by teslimi onaylayan (afetzedenin yanında)
--
--  Mevcut kural yalnızca ikincisini üçüncüsüne karşı koruyordu:
--  paketi çıkaran kişi teslimi onaylayamıyordu. Bu doğru ve en önemli
--  kural - paketi eline alan kişi "teslim ettim" diyebilseydi, hiç
--  teslim etmeden kaydı kapatabilirdi.
--
--  Ama hazırlayan ile onaylayan aynı kişi olabiliyordu. Yani bir saha
--  görevlisi paketi hazırlayıp, sonra teslimi onaylayıp bloğa
--  yazdırabiliyordu. Aradaki tek bağımsız adım gönüllünün QR okutması
--  oluyordu.
--
--  Bu göç üçüncü kenarı da kapatıyor: hazırlayan da onaylayamaz.
--
--  NE KAZANDIRIR, NE KAZANDIRMAZ
--  -----------------------------
--  Kazandırır: tek bir kişi teslimatın iki ucuna birden dokunamaz.
--  Kayıtta her zaman en az iki farklı kişi görünür.
--
--  Kazandırmaz: iki kişi anlaşırsa yine sahte kayıt üretilebilir.
--  Hiçbir görevler ayrılığı kuralı bunu engellemez. Sistemin buna
--  cevabı engellemek değil, SORUMLULUĞU KAYDETMEK: blok hangi kaydın
--  kim tarafından hangi anda onaylandığını içeriyor ve blok özeti
--  kontrata yazıldığı için sonradan değiştirilemiyor.
--
--  ADMIN'E MUAFİYET YOK
--  --------------------
--  Admin de bu kurala tabi. Bütünlüğü satan bir sistemde en yetkili
--  hesabın denetimden muaf olması, denetimin kendisini anlamsız kılar.
-- =====================================================================

BEGIN;

CREATE OR REPLACE PROCEDURE sp_confirm_delivery(
    IN    p_token       TEXT,
    IN    p_actor_id    BIGINT,
    INOUT p_delivery_id BIGINT DEFAULT NULL,
    INOUT p_block_hash  TEXT   DEFAULT NULL
) LANGUAGE plpgsql AS $$
DECLARE
    d deliveries;
BEGIN
    PERFORM fn_require_user(p_actor_id, ARRAY['ATTENDANT','ADMIN']::user_role[]);
    PERFORM fn_set_actor(p_actor_id);

    p_delivery_id := fn_consume_qr_token(p_token, 'DROPOFF', p_actor_id);

    SELECT * INTO d FROM deliveries WHERE id = p_delivery_id FOR UPDATE;
    IF d.status <> 'IN_TRANSIT' THEN
        RAISE EXCEPTION 'Teslimat % durumunda; yalnızca IN_TRANSIT teslim edilebilir', d.status
            USING ERRCODE = 'YA422';
    END IF;

    -- En önemli kural önce: paketi eline alan kişi kendi teslimini
    -- onaylayamaz. İki kural birden geçerliyse bu mesaj görünsün.
    IF d.picked_up_by = p_actor_id THEN
        RAISE EXCEPTION 'Paketi merkezden çıkaran kişi teslimi onaylayamaz; başka bir saha görevlisi onaylamalı'
            USING ERRCODE = 'YA403';
    END IF;

    -- Yeni: hazırlayan da onaylayamaz.
    IF d.prepared_by = p_actor_id THEN
        RAISE EXCEPTION 'Paketi hazırlayan kişi teslimi onaylayamaz; başka bir saha görevlisi onaylamalı'
            USING ERRCODE = 'YA403';
    END IF;

    UPDATE deliveries SET status = 'DELIVERED', delivered_verified_by = p_actor_id
     WHERE id = p_delivery_id;
    SELECT current_hash INTO p_block_hash FROM blocks WHERE delivery_id = p_delivery_id;
END;
$$;

COMMENT ON PROCEDURE sp_confirm_delivery(TEXT, BIGINT, BIGINT, TEXT) IS
    'Teslimi onaylar ve bloğu yazdırır. Hazırlayan da paketi çıkaran da onaylayamaz (YA403).';

COMMIT;
