"""
Görevler ve teslimat.

Akış: görev üstlen -> paket hazırla (PICKUP QR) -> merkezden çık (QR okut,
DROPOFF QR al) -> sahada teslim onayla (QR okut) -> zincire blok yazılır.

Stok hareketleri burada YOK. Teslimat satırı değiştikçe tetikleyici
rezerve ediyor, serbest bırakıyor veya düşüyor.
"""
import logging

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field

from .. import anchor
from ..db import get_conn
from ..security import current_user, require_role

log = logging.getLogger("yardimagi.capa")

router = APIRouter(tags=["Görevler ve teslimat"])


class TokenIn(BaseModel):
    """
    QR token'ı gövdede taşınır, adres satırında değil: adres satırındaki
    değerler sunucu günlüklerine ve tarayıcı geçmişine düşer.
    """
    token: str = Field(min_length=16)

    # Ekranda açık olan teslimat numarası. İSTEĞE BAĞLI.
    #
    # Gönderilirse sunucu, okutulan QR'ın gerçekten o teslimata ait olup
    # olmadığını kontrol eder; değilse 409 döner. Gönüllünün ekranda 14
    # numaralı görevi açıkken yanlışlıkla 19 numaralı paketin QR'ını
    # okutmasını yakalar.
    #
    # Gönderilmezse eski davranış sürer, hiçbir şey bozulmaz.
    delivery_id: int | None = Field(
        default=None, description="Ekranda açık olan teslimat; yanlış QR'ı yakalar"
    )


class ReasonIn(BaseModel):
    reason: str = Field(min_length=3, examples=["Araç arızalandı"])


# --------------------------------------------------------------------------
# Listeler
# --------------------------------------------------------------------------

@router.get("/tasks/available", summary="Üstlenilmeyi bekleyen görevler")
async def available_tasks(user=Depends(current_user), conn=Depends(get_conn)):
    """Gönüllünün ana ekranı. Hangi merkezden alınacak, nereye gidecek, kaç km."""
    rows = await conn.fetch("SELECT * FROM v_available_tasks")
    return [dict(r) for r in rows]


@router.get("/tasks/mine", summary="Gönüllünün kendi görevi")
async def my_tasks(
    active_only: bool = True, user=Depends(current_user), conn=Depends(get_conn)
):
    """
    "Şu an bir görevim var mı, hangi aşamada." Adres, kalemler, zaman
    çizelgesi hepsi burada.

    Not: `/tasks/{request_id}/claim` TANIMINDAN ÖNCE gelmeli; sabit
    adresler değişkenlerden önce yazılır, yoksa FastAPI "mine" kelimesini
    id sanar.
    """
    rows = await conn.fetch(
        """
        SELECT * FROM v_delivery_detail
         WHERE volunteer_id = $1
           AND ($2 = FALSE OR status IN ('ASSIGNED','PREPARING','IN_TRANSIT'))
         ORDER BY assigned_at DESC
        """,
        user["id"], active_only,
    )
    return [dict(r) for r in rows]


@router.get("/centers/{center_id}/deliveries", summary="Merkezin teslimat kuyruğu")
async def center_deliveries(
    center_id: int,
    history: bool = False,
    user=Depends(require_role("ATTENDANT", "ADMIN")),
    conn=Depends(get_conn),
):
    """
    Görevlinin ekranı: hangi paket hazırlanmayı bekliyor, hangisi yolda.

    history=true ile TAMAMLANMIŞ teslimatlar dönüyor (teslim edilen ve
    iptal edilen). Varsayılan hâlâ aktif liste; eski çağrılar değişmiyor.

    İki liste ayrı tutuluyor çünkü ekrandaki soru farklı: aktif listede
    "nerede kaldı", geçmişte "ne oldu". Sıralama da buna göre - aktifte
    aciliyet, geçmişte en yeni önce.

    Gönüllüye KAPALI: yanıt gönüllü telefonunu (volunteer_phone) içeriyor
    ve her merkezin kuyruğu sorgulanabiliyor. Gönüllü kendi görevini
    /tasks/mine ile görüyor.
    """
    if history:
        sorgu = """
            SELECT * FROM v_delivery_detail
             WHERE center_id = $1
               AND status IN ('DELIVERED','CANCELLED')
             ORDER BY COALESCE(delivered_at, assigned_at) DESC
             LIMIT 100
        """
    else:
        sorgu = """
            SELECT * FROM v_delivery_detail
             WHERE center_id = $1
               AND status IN ('ASSIGNED','PREPARING','IN_TRANSIT')
             ORDER BY urgency DESC, assigned_at
        """

    rows = await conn.fetch(sorgu, center_id)
    return [dict(r) for r in rows]


# --------------------------------------------------------------------------
# Akış
# --------------------------------------------------------------------------

@router.post("/tasks/{request_id}/claim", summary="Görevi üstlen")
async def claim_task(
    request_id: int, user=Depends(current_user), conn=Depends(get_conn)
):
    """
    Stok rezervasyonunu tetikleyici yapıyor, ayrı çağrı yok.
    İki gönüllü aynı anda basarsa ikincisi 409 alır.
    """
    row = await conn.fetchrow("CALL sp_claim_task($1, $2)", request_id, user["id"])
    return {"delivery_id": row["p_delivery_id"]}


@router.post("/deliveries/{delivery_id}/prepare", summary="Paket hazır, PICKUP QR üret")
async def mark_prepared(
    delivery_id: int, user=Depends(current_user), conn=Depends(get_conn)
):
    """
    Ham token yalnızca burada bir kez döner; veritabanında hash'i saklanır.

    Yalnızca o merkezin görevlisi veya yönetici çağırabilir. Gönüllü
    çağırırsa 403 alır: paket merkezde, merkezin görevlisi tarafından
    hazırlanıyor.

    Tek seferliktir. Token kaybolursa ikinci kez çağırmayın, 422 verir —
    bunun yerine /deliveries/{id}/reissue-token kullanın.
    """
    row = await conn.fetchrow("CALL sp_mark_prepared($1, $2)", delivery_id, user["id"])
    return {"pickup_token": row["p_pickup_token"]}


@router.post("/deliveries/{delivery_id}/reissue-token", summary="QR'ı yenile")
async def reissue_qr(
    delivery_id: int, user=Depends(current_user), conn=Depends(get_conn)
):
    """
    Kaybolan veya süresi dolan QR'ın yerine yenisini üretir.

    NEDEN GEREKLİ
    -------------
    Ham token ekranda bir kez görünüyor ve veritabanında yalnızca hash'i
    duruyor, yani geri alınamıyor. Uygulama kapanır, ekran kilitlenir
    veya 24 saatlik süre dolarsa teslimat ortada kalırdı.

    HANGİ TOKEN ÜRETİLİR
    --------------------
    Teslimatın durumuna göre yordam kendisi karar veriyor:
        PREPARING  -> yeni PICKUP token'ı
        IN_TRANSIT -> yeni DROPOFF token'ı
    Başka bir durumda 403 döner.

    KİM ÇAĞIRABİLİR
    ---------------
    Görevi üstlenen gönüllü veya yönetici (görevli/admin).

    GÜVENLİK
    --------
    Yeni token üretilirken aynı amaca sahip eski token iptal ediliyor,
    yani ortada aynı anda iki geçerli QR kalmıyor.
    """
    row = await conn.fetchrow("CALL sp_reissue_qr($1, $2)", delivery_id, user["id"])
    durum = await conn.fetchval(
        "SELECT status::text FROM deliveries WHERE id = $1", delivery_id
    )
    return {
        "token": row["p_token"],
        "purpose": "PICKUP" if durum == "PREPARING" else "DROPOFF",
        "delivery_status": durum,
    }


@router.post("/deliveries/inspect-token", summary="QR'ı okut, onaylamadan önce ne olduğunu gör")
async def inspect_token(
    body: TokenIn,
    user=Depends(require_role("VOLUNTEER", "ATTENDANT", "ADMIN")),
    conn=Depends(get_conn),
):
    """
    QR'ın hangi teslimata ait olduğunu TÜKETMEDEN döndürür.

    NEDEN GEREKLİ
    -------------
    Teslim yerindeki görevli, gönüllünün ekranındaki QR'ı okutuyor ve
    elinde yalnızca anlamsız bir metin oluyor. Bu uç nokta olmadan
    onaylamadan önce "bu hangi teslimat, hangi adrese, hangi malzeme"
    sorusunun cevabı yok; okuttuğu anda iş bitiyor ve geri dönüşü
    olmuyor.

    Arayüzde sıra: önce bunu çağır, "Teslimatı onayla: #14, Yıldırım
    mah., 2 su" ekranını göster, kullanıcı onaylayınca /deliveries/confirm
    çağır.

    KİM ÇAĞIRABİLİR
    ---------------
    Giriş yapmış görevli ve yönetici, bir de o teslimatın gönüllüsü.
    Gönüllü başkasının token'ını sorgularsa 403 alır.

    Yetki kontrolü tek başına yeterli değil, o yüzden içerik de
    daraltıldı: afetzedenin ADI VE TELEFONU döndürülmüyor. Görevlinin
    karar vermek için adres, kalemler ve teslimat numarası yeterli.
    Token fotoğraflanıp yetkili birine okutulsa bile elde edilecek bilgi
    sınırlı kalıyor.

    SÜRESİ DOLMUŞ TOKEN HATA DEĞİL
    ------------------------------
    `is_usable` ve `problem` alanlarıyla dönüyor, böylece arayüz
    "bu QR'ın süresi dolmuş, yenisini isteyin" diyebiliyor.
    Yalnızca hiç var olmayan token 404 verir.
    """
    row = await conn.fetchrow("SELECT * FROM fn_inspect_qr_token($1)", body.token)

    # Gönüllü yalnızca KENDİ teslimatının token'ını görebilir.
    if user["role"] == "VOLUNTEER" and row["volunteer_id"] != user["id"]:
        raise HTTPException(403, "Bu QR size ait bir teslimata ait değil")

    return dict(row)


@router.post("/deliveries/scan-pickup", summary="Merkezden çıkış: PICKUP QR okut")
async def scan_pickup(body: TokenIn, user=Depends(current_user), conn=Depends(get_conn)):
    """
    Karşılığında DROPOFF token'ı döner — sahada teslim ederken o okutulacak.

    Gövdede `delivery_id` gönderirseniz (ekranda açık olan görev), sunucu
    QR'ın gerçekten o teslimata ait olduğunu doğrular ve değilse 409
    verir. Alan boş bırakılırsa bu kontrol yapılmaz.

    Yanlış QR okutulduğunda token YANMAZ: kontrol hatası işlemi geri
    aldığı için kullanıcı doğru ekrana geçip aynı QR'ı tekrar okutabilir.
    """
    row = await conn.fetchrow(
        "CALL sp_scan_pickup($1, $2, $3)",
        body.token, user["id"], body.delivery_id,
    )
    return {
        "delivery_id": row["p_delivery_id"],
        "dropoff_token": row["p_dropoff_token"],
    }


@router.post("/deliveries/confirm", summary="Teslimi onayla, zincire yaz")
async def confirm_delivery(
    body: TokenIn, user=Depends(current_user), conn=Depends(get_conn)
):
    """
    Tek çağrıyla: stok düşer, teslimat ve talep DELIVERED olur, blok
    zincire yazılır. Hepsini tetikleyiciler yapıyor.

    GÖREVLER AYRILIĞI: paketi merkezden çıkaran kişi aynı teslimatı
    onaylayamaz, denerse 403 alır. Test ederken iki farklı görevli
    hesabı kullanmanız gerekir.

    ÇAPALAMA: blok yazıldıktan sonra hash'i akıllı kontrata gönderiliyor.

    Çapalama NEDEN aynı işlemin içinde değil
    ----------------------------------------
    Çapalama başarısız olursa teslimat onayı GERİ ALINMIYOR. Sahada
    paketi teslim etmiş bir gönüllü varken "blockchain'e ulaşılamadı"
    diye onayı iptal etmek yanlış olurdu; teslimatın kaydedilmesi
    çapadan önemli.

    Bunun yerine çapasızlık görünür kılınıyor: yanıttaki `capa` alanı ve
    GET /admin/chain bunu bildiriyor, POST /admin/chain/anchor-missing
    ile sonradan tamamlanıyor.
    """
    row = await conn.fetchrow(
        "CALL sp_confirm_delivery($1, $2, $3)",
        body.token, user["id"], body.delivery_id,
    )
    delivery_id = row["p_delivery_id"]
    block_hash = row["p_block_hash"]

    capa_durumu = "kapali"      # CHAIN_RPC_URL tanımlı değil
    tx_hash = None
    block_index = None

    if block_hash and anchor.capalama_acik():
        try:
            block_index = await conn.fetchval(
                "SELECT block_index FROM blocks WHERE current_hash = $1", block_hash
            )
            sonuc = await anchor.capala(block_index, block_hash)
            await conn.execute(
                "CALL sp_add_chain_anchor($1, $2, $3, $4)",
                block_index, sonuc["chain_id"], sonuc["tx_hash"], sonuc["contract"],
            )
            tx_hash = sonuc["tx_hash"]
            capa_durumu = "capalandi"
        except Exception:
            # Teslimat onayı korunuyor, çapasızlık raporlanıyor.
            log.exception("Blok çapalanamadı: delivery_id=%s", delivery_id)
            capa_durumu = "atilamadi"

    return {
        "delivery_id": delivery_id,
        "block_hash": block_hash,
        "block_index": block_index,
        "capa": capa_durumu,
        "tx_hash": tx_hash,
    }


@router.post("/deliveries/{delivery_id}/cancel", summary="Görevi bırak / iptal et")
async def cancel_delivery(
    delivery_id: int, body: ReasonIn, user=Depends(current_user), conn=Depends(get_conn)
):
    """Rezerve stok serbest bırakılır, talep yeniden açık görev olur."""
    await conn.execute(
        "CALL sp_cancel_delivery($1, $2, $3)", delivery_id, user["id"], body.reason
    )
    return {"ok": True}