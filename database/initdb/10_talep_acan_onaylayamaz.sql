-- =====================================================================
--  10_talep_acan_onaylayamaz.sql
--
--  GÖREVLER AYRILIĞI: DÖRDÜNCÜ KENAR
--  ---------------------------------
--  09'dan sonra hâlâ açık kalan yol:
--
--      saha1 talebi açar  ->  gönüllü paketi taşır  ->  saha1 onaylar
--
--  Ne prepared_by ne picked_up_by saha1 olduğu için iki kural da
--  devreye girmiyordu.
--
--  NEDEN ÖNEMLİ
--  ------------
--  Denetim literatüründeki en klasik ayrılık kuralı budur: İHTİYACI
--  BİLDİREN KİŞİ, O İHTİYACIN KARŞILANDIĞINI ONAYLAYAMAZ. Aksi halde
--  şu zincir kurulabilir:
--
--      olmayan bir ihtiyaç kaydedilir
--      -> stoktan mal çıkar
--      -> aynı kişi "teslim edildi" der
--      -> kâğıt üstünde her şey düzgün görünür
--
--  Arada gönüllü var ama gönüllü yalnızca bir kutuyu bir adrese
--  götürüyor; ihtiyacın gerçek olup olmadığını doğrulamıyor.
--
--  BU KURALIN BEDELİ VAR
--  ---------------------
--  Küçük bir ekipte aynı görevli hem telefonla ihtiyacı kaydedip hem
--  sahaya gidip teslimi onaylamak isteyebilir. Bu kural onu engeller
--  ve ikinci bir görevli gerektirir. Sahada bu bir maliyettir;
--  bilerek kabul ediliyor, çünkü kaydın güvenilirliği buna bağlı.
--
--  Kuralı kaldırmak isterseniz tek yapmanız gereken aşağıdaki IF
--  bloğunu silip yordamı yeniden çalıştırmak.
-- =====================================================================

BEGIN;

CREATE OR REPLACE PROCEDURE sp_confirm_delivery(
    IN    p_token       TEXT,
    IN    p_actor_id    BIGINT,
    INOUT p_delivery_id BIGINT DEFAULT NULL,
    INOUT p_block_hash  TEXT   DEFAULT NULL
) LANGUAGE plpgsql AS $$
DECLARE
    d          deliveries;
    v_acan     BIGINT;
BEGIN
    PERFORM fn_require_user(p_actor_id, ARRAY['ATTENDANT','ADMIN']::user_role[]);
    PERFORM fn_set_actor(p_actor_id);

    p_delivery_id := fn_consume_qr_token(p_token, 'DROPOFF', p_actor_id);

    SELECT * INTO d FROM deliveries WHERE id = p_delivery_id FOR UPDATE;
    IF d.status <> 'IN_TRANSIT' THEN
        RAISE EXCEPTION 'Teslimat % durumunda; yalnızca IN_TRANSIT teslim edilebilir', d.status
            USING ERRCODE = 'YA422';
    END IF;

    -- Kurallar en somuttan en soyuta doğru sıralı: iki tanesi birden
    -- geçerliyse kullanıcıya custody'ye en yakın olanı söylenir.

    -- 1) Paketi eline alan kişi kendi teslimini onaylayamaz.
    IF d.picked_up_by = p_actor_id THEN
        RAISE EXCEPTION 'Paketi merkezden çıkaran kişi teslimi onaylayamaz; başka bir saha görevlisi onaylamalı'
            USING ERRCODE = 'YA403';
    END IF;

    -- 2) Paketi hazırlayan kişi de onaylayamaz.
    IF d.prepared_by = p_actor_id THEN
        RAISE EXCEPTION 'Paketi hazırlayan kişi teslimi onaylayamaz; başka bir saha görevlisi onaylamalı'
            USING ERRCODE = 'YA403';
    END IF;

    -- 3) Talebi açan kişi, o talebin karşılandığını onaylayamaz.
    SELECT r.created_by INTO v_acan FROM requests r WHERE r.id = d.request_id;
    IF v_acan = p_actor_id THEN
        RAISE EXCEPTION 'Talebi açan kişi teslimi onaylayamaz; başka bir saha görevlisi onaylamalı'
            USING ERRCODE = 'YA403';
    END IF;

    UPDATE deliveries SET status = 'DELIVERED', delivered_verified_by = p_actor_id
     WHERE id = p_delivery_id;
    SELECT current_hash INTO p_block_hash FROM blocks WHERE delivery_id = p_delivery_id;
END;
$$;

COMMENT ON PROCEDURE sp_confirm_delivery(TEXT, BIGINT, BIGINT, TEXT) IS
    'Teslimi onaylar ve bloğu yazdırır. Talebi açan, paketi hazırlayan ve paketi çıkaran onaylayamaz (YA403).';

COMMIT;
