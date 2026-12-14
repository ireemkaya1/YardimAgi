"""
Yönetim — admin web panelinin kullanacağı uç noktalar.

Hepsi ADMIN rolü ister, ama kontrol iki ayrı yerden geliyor:

  YAZMA  (`CALL sp_admin_...`) -> yordamın ilk satırı rolü doğruluyor.
  OKUMA  (doğrudan SELECT)     -> `Depends(require_role("ADMIN"))`.

Okuma uç noktalarında yordam yok, dolayısıyla onları açıkta bırakmak
geçerli token'ı olan her rolün kullanıcı listesini (e-posta, telefon)
okuyabilmesi demekti. require_role aynı veritabanı fonksiyonunu çağırıyor,
yani kural hâlâ tek yerde duruyor.

PAROLA: Python'da değil, SQL tarafında crypt(..., gen_salt('bf',10)) ile
hash'leniyor — giriş sorgusunun kullandığı yöntemle birebir aynı olsun diye.
"""
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field

from .. import anchor
from ..db import get_conn
from ..security import current_user, require_role

# E-posta alanı: EmailStr DEĞİL.
#
# email-validator paketi ".test" uzantısını reddediyor - RFC 2606'da test
# amaçlı ayrılmış özel bir alan adı olduğu için. Oysa demo verimiz tam da
# o yüzden ".test" kullanıyor; doğru olan seçim bizimki.
#
# Bunun yerine veritabanındaki ck_users_email_format kısıtıyla AYNI deseni
# kullanıyoruz. Böylece API ve veritabanı aynı kurala bakıyor; API erken ve
# anlaşılır bir hata veriyor, son söz yine veritabanında.
EPOSTA = r"^[^@\s]+@[^@\s]+\.[^@\s]+$"

router = APIRouter(prefix="/admin", tags=["Yönetim"])


class UserIn(BaseModel):
    full_name: str = Field(min_length=2)
    email: str = Field(pattern=EPOSTA, examples=["yeni.gorevli@yardimagi.test"])
    password: str = Field(min_length=6)
    role: str = Field(examples=["VOLUNTEER"],
                      description="ATTENDANT | VOLUNTEER | ADMIN")
    phone: str | None = None
    center_id: int | None = Field(
        default=None, description="Yalnızca ATTENDANT için; diğer rollerde boş"
    )


class ActiveIn(BaseModel):
    is_active: bool


class PasswordIn(BaseModel):
    password: str = Field(min_length=6)


class CenterIn(BaseModel):
    name: str = Field(min_length=2)
    address: str
    latitude: float = Field(examples=[36.2025])
    longitude: float = Field(examples=[36.1606])
    phone: str | None = None
    center_id: int | None = Field(
        default=None, description="Doluysa günceller, boşsa yeni açar"
    )


@router.get("/dashboard", summary="Yönetici özeti")
async def dashboard(user=Depends(require_role("ADMIN")), conn=Depends(get_conn)):
    """Açık talep, yoldaki teslimat, kritik stok, zincir uzunluğu — tek satır."""
    row = await conn.fetchrow("SELECT * FROM v_admin_dashboard")
    return dict(row)


@router.get("/users", summary="Kullanıcı listesi")
async def list_users(user=Depends(require_role("ADMIN")), conn=Depends(get_conn)):
    # password_hash sorguya hiç konmuyor.
    rows = await conn.fetch(
        """
        SELECT u.id, u.full_name, u.email, u.phone, u.role::text AS role,
               u.center_id, c.name AS center_name, u.is_active
          FROM users u
          LEFT JOIN centers c ON c.id = u.center_id
         ORDER BY u.role, u.full_name
        """
    )
    return [dict(r) for r in rows]


@router.get("/users/pending", summary="Onay bekleyen hesaplar")
async def pending_users(user=Depends(require_role("ADMIN")), conn=Depends(get_conn)):
    """
    Kayıt olmuş ama henüz aktif edilmemiş hesaplar - çoğunlukla onay
    bekleyen saha görevlileri.

    Onaylamak için `PATCH /admin/users/{id}/active` ile is_active=true
    gönderin. Reddetmek için hiçbir şey yapmayın ya da hesabı silin.

    Not: yönetici tarafından sonradan pasife alınmış hesaplar da burada
    görünür; `created_at` ikisini ayırmanıza yardım eder.
    """
    rows = await conn.fetch(
        """
        SELECT u.id, u.full_name, u.email, u.phone, u.role::text AS role,
               u.center_id, c.name AS center_name, u.created_at
          FROM users u
          LEFT JOIN centers c ON c.id = u.center_id
         WHERE NOT u.is_active
         ORDER BY u.created_at DESC
        """
    )
    return [dict(r) for r in rows]


@router.post("/users", summary="Yeni kullanıcı aç")
async def create_user(body: UserIn, user=Depends(current_user), conn=Depends(get_conn)):
    row = await conn.fetchrow(
        """
        CALL sp_admin_create_user($1, $2, $3, crypt($4, gen_salt('bf', 10)),
                                  $5::user_role, $6, $7)
        """,
        user["id"], body.full_name, body.email, body.password,
        body.role, body.phone, body.center_id,
    )
    return {"user_id": row["p_user_id"]}


@router.patch("/users/{user_id}/active", summary="Pasife al / geri aç")
async def set_user_active(
    user_id: int, body: ActiveIn, user=Depends(current_user), conn=Depends(get_conn)
):
    """
    Silmek yerine pasife almak tercih edilir: geçmiş teslimat kayıtları
    sahipli kalır. Son aktif admin pasife alınamaz.
    """
    await conn.execute(
        "CALL sp_admin_set_user_active($1, $2, $3)", user["id"], user_id, body.is_active
    )
    return {"ok": True}


@router.post("/centers", summary="Merkez ekle veya güncelle")
async def save_center(
    body: CenterIn, user=Depends(current_user), conn=Depends(get_conn)
):
    """Koordinatlar doğru olmalı: eşleştirme mesafesi bunlardan hesaplanıyor."""
    row = await conn.fetchrow(
        "CALL sp_admin_save_center($1, $2, $3, $4, $5, $6, $7)",
        user["id"], body.name, body.address, body.latitude, body.longitude,
        body.phone, body.center_id,
    )
    return {"center_id": row["p_center_id"]}


@router.get("/chain", summary="Blok zinciri denetimi")
async def chain_audit(user=Depends(require_role("ADMIN")), conn=Depends(get_conn)):
    """
    Sunumda gösterilecek ekran. Zincirin sağlam olup olmadığı ve blok
    blok döküm tek yanıtta.

    Her blok için DÖRT kontrol:
      delivery_hash_ok : teslimat kaydı sonradan değişmiş mi
      link_ok          : bir önceki bloğa doğru bağlı mı
      block_hash_ok    : bloğun kendi hash'i tutuyor mu
      anchor_ok        : blockchain'deki hash ile aynı mı

    İLK ÜÇÜ İLE DÖRDÜNCÜSÜNÜN FARKI
    -------------------------------
    İlk üçü veritabanının kendi içinde hesaplanıyor. Bir şeyin
    değiştiğini söylerler, ama yeterince yetkili biri kaydı değiştirip
    zinciri baştan yeniden hesaplarsa üçü de yeniden "tamam" görünür -
    hash üretmek için anahtar gerekmiyor.

    Dördüncüsü veritabanının dışına bakıyor. Zincir yeniden hesaplansa
    bile kontrattaki hash değişmediği için uyuşmaz.

    Sunumdaki ikinci kurcalama gösterimi tam olarak bu farkı gösteriyor.

    anchor_ok üç değer alabilir:
      true  : uyuşuyor
      false : UYUŞMUYOR, kayıt değiştirilmiş
      null  : bu blok çapalanmamış, hüküm verilemez
    """
    valid = await conn.fetchval("SELECT fn_chain_is_valid()")
    # v_chain_audit yalnızca current_hash'i ve üç kontrolü veriyor.
    # Panelde bloğun yapısını göstermek için ham alanlar da lazım:
    # delivery_hash (veri özeti) ve previous_hash (zincir bağı).
    # Görünümü değiştirmek yerine blocks tablosuna katılıyoruz -
    # şema değişmiyor, veritabanı sıfırlaması gerekmiyor.
    rows = await conn.fetch(
        """
        SELECT v.*, b.delivery_hash, b.previous_hash,
               -- Bloğun hashlenen İÇERİĞİ. Panelde yalnızca özetler
               -- görünüyordu; "blokta tam olarak ne var" sorusunun
               -- cevabı yoktu. Yükün kendisi gösterilince hem içerik
               -- hem de kişisel verinin burada OLMADIĞI görülüyor.
               fn_delivery_payload(v.delivery_id) AS payload
          FROM v_chain_audit v
          JOIN blocks b ON b.block_index = v.block_index
         ORDER BY v.block_index
        """
    )

    # OKUNUR GÖRÜNÜM İÇİN ADLAR
    # -------------------------
    # Blok yükü yalnızca kimlik NUMARALARI tutuyor; adlar orada bilerek
    # yok. Ad değişebilir, numara değişmez - özet sabit kalsın diye.
    #
    # Panelde "prepared_by: 2" yerine "Ayşe Demir" yazmak için adlar
    # ayrıca okunuyor. Bu adlar BUGÜNKÜ veritabanından geliyor, bloğun
    # içinden değil: kullanıcı sonradan adını değiştirirse ekranda yeni
    # ad görünür ama özet değişmez. Doğrulanan şey ham kayıt, bu
    # gösterim değil - arayüz bunu açıkça söylüyor.
    etiketler = {
        r["delivery_id"]: dict(r)
        for r in await conn.fetch(
            """
            SELECT d.id            AS delivery_id,
                   c.name          AS center_name,
                   up.full_name    AS prepared_name,
                   uk.full_name    AS picked_name,
                   uv.full_name    AS verified_name,
                   ug.full_name    AS volunteer_name,
                   ua.full_name    AS creator_name,
                   (SELECT string_agg(cat.name || ' x' || ri.quantity ||
                                      COALESCE(' ' || cat.unit, ''), ', '
                                      ORDER BY cat.name)
                      FROM request_items ri
                      JOIN categories cat ON cat.id = ri.category_id
                     WHERE ri.request_id = d.request_id) AS items_text
              FROM deliveries d
              LEFT JOIN centers c  ON c.id  = d.center_id
              LEFT JOIN users   up ON up.id = d.prepared_by
              LEFT JOIN users   uk ON uk.id = d.picked_up_by
              LEFT JOIN users   uv ON uv.id = d.delivered_verified_by
              LEFT JOIN users   ug ON ug.id = d.volunteer_id
              LEFT JOIN requests rq ON rq.id = d.request_id
              LEFT JOIN users   ua ON ua.id = rq.created_by
             WHERE d.status = 'DELIVERED'
            """
        )
    }

    acik = anchor.capalama_acik()

    # Hangi ağ ve hangi kontrat ŞU AN geçerli? Çapa kayıtları buna göre
    # süzülecek. Zincire ulaşılamazsa süzgeç yok, hiçbir çapa geçerli
    # sayılmıyor - uydurmak yerine "hüküm yok" demek doğrusu.
    aktif_zincir, aktif_kontrat, zincir_bilgi = None, None, None
    if acik:
        try:
            zincir_bilgi = await anchor.bilgi()
            aktif_zincir = zincir_bilgi["chain_id"]
            aktif_kontrat = zincir_bilgi["contract"]
        except Exception:
            zincir_bilgi = {"error": "zincire ulasilamadi"}

    # NEDEN SÜZÜYORUZ
    # ---------------
    # Hardhat her yeniden başlatıldığında zincirdeki veriler siliniyor
    # ve kontrat yeni bir adrese kuruluyor. Veritabanındaki eski çapa
    # kaydı duruyor. Süzgeç olmadan panel "bu blok çapalı" sanıyordu,
    # oysa yeni kontratta kayıt yok: "Eksikleri çapala" düğmesi
    # çıkmıyor, zincir de doğrulanamıyordu.
    #
    # Adres karşılaştırması büyük/küçük harfe duyarlı olmasın diye
    # ikisi de küçültülüyor; web3 checksum biçiminde döndürüyor,
    # veritabanındaki kayıt ise yazıldığı andaki biçimde duruyor.
    capalar, baska_agda = {}, {}
    for a in await conn.fetch(
        "SELECT block_index, chain_id, tx_hash, contract, anchored_at FROM chain_anchors"
    ):
        i = a["block_index"]
        ayni = (
            aktif_zincir is not None
            and a["chain_id"] == aktif_zincir
            and (a["contract"] or "").lower() == (aktif_kontrat or "").lower()
        )
        if ayni:
            capalar[i] = a
        else:
            baska_agda.setdefault(i, []).append(a["chain_id"])

    bloklar = []
    uyusmayan = 0   # gerçekten bozuk çapa
    bekleyen = 0    # henüz bu kontrata çapalanmamış

    for r in rows:
        b = dict(r)
        a = capalar.get(b["block_index"])
        b["anchored"] = a is not None

        # makbuz_var, anchored ile aynı değer - açık adı.
        #
        # DİKKAT: ikisi de yalnızca "VERİTABANINDA makbuz var mı" diyor.
        # Blok kontratta gerçekten var mı sorusunun cevabı değil:
        # Hardhat yeniden kurulduğunda makbuz duruyor ama kontrat boş
        # kalıyor (anchor_state = 'kontratta_yok'). Karar verirken
        # anchor_state kullanın, bu alanı değil.
        #
        # anchored adı testlerde kullanıldığı için korunuyor.
        b["makbuz_var"] = b["anchored"]
        b["labels"] = etiketler.get(b["delivery_id"])
        b["tx_hash"] = a["tx_hash"] if a else None
        b["chain_id"] = a["chain_id"] if a else None

        # Bu blok başka bir ağda çapalıysa panelde söylenebilsin.
        # Bilgi değerli: "eski ağda çapalıydı, bu ağda değil".
        b["other_chains"] = sorted(set(baska_agda.get(b["block_index"], [])))

        if not acik:
            b["anchor_state"] = "kapali"
            b["anchor_ok"] = None
        elif a is None:
            # Aktif kontratta çapası yok. Bozuk değil, eksik.
            b["anchor_state"] = "capalanmamis"
            b["anchor_ok"] = None
            bekleyen += 1
        else:
            try:
                sonuc = await anchor.dogrula(b["block_index"], b["current_hash"])
                b["anchor_ok"] = sonuc
                if sonuc is True:
                    b["anchor_state"] = "dogrulandi"
                elif sonuc is False:
                    # Kontratta kayıt var ama hash farklı: KURCALAMA.
                    b["anchor_state"] = "uyusmuyor"
                    uyusmayan += 1
                else:
                    # Kontratta hiç kayıt yok - veritabanı çapalı sanıyor.
                    b["anchor_state"] = "kontratta_yok"
                    bekleyen += 1
            except Exception:
                # Zincire ulaşılamadı: "bozuk" demek yanlış alarm olurdu.
                b["anchor_ok"] = None
                b["anchor_state"] = "dogrulanamadi"
                b["anchor_error"] = "zincire ulasilamadi"

        bloklar.append(b)

    # anchors_valid artık yalnızca GERÇEK uyuşmazlığa bakıyor.
    # Çapalanmamış blok "geçersiz" değil, "henüz çapalanmamış" -
    # ikisini aynı kefeye koymak sunumda yanlış alarm veriyordu.
    yanit = {
        "valid": valid,
        "anchoring_enabled": acik,
        "anchors_valid": (uyusmayan == 0) if acik else None,
        "anchors_pending": bekleyen if acik else None,
        "anchors_mismatched": uyusmayan if acik else None,
        "blocks": bloklar,
    }

    if acik:
        yanit["chain"] = zincir_bilgi or {"error": "zincire ulasilamadi"}

    return yanit


@router.post("/chain/anchor-missing", summary="Çapasız blokları çapala")
async def anchor_missing(
    user=Depends(require_role("ADMIN")), conn=Depends(get_conn)
):
    """
    Çapası olmayan blokları blockchain'e yazar.

    İKİ DURUMDA GEREKİYOR
    ---------------------
    1. Başlangıç bloğu (index 0) şema kurulurken yazılıyor, teslimat
       akışından geçmiyor ve çapasız kalıyor.
    2. Teslim onayı sırasında zincire ulaşılamadıysa (yanıtta
       `capa: "atilamadi"` görünür) o blok çapasız kalıyor.

    Sonradan çapalamak güvenliği zayıflatmıyor: çapa bloğun hash'i
    üzerine atılıyor ve hash zaten değişmez. Geç atılan çapa da aynı
    şeyi kanıtlıyor; yalnızca zincirdeki zaman damgası bloğun yazıldığı
    andan sonra görünüyor.
    """
    if not anchor.capalama_acik():
        raise HTTPException(
            503,
            "Çapalama kapalı: .env dosyasında CHAIN_RPC_URL ve "
            "CHAIN_CONTRACT_ADDRESS tanımlı değil.",
        )

    # EKSİĞİ KİM BİLİR: VERİTABANI DEĞİL, KONTRAT
    # -------------------------------------------
    # Eskiden eksik listesi veritabanındaki çapa kayıtlarından
    # çıkarılıyordu. Hardhat'in yerel düğümü deterministik olduğu için
    # bu yanlış sonuç veriyordu: düğüm silinip yeniden kurulsa da
    # chain_id (31337) ve ilk kurulum adresi aynı kalıyor, yani eski
    # kayıt yeni kurulumdan ayırt edilemiyor. Veritabanı "çapalı"
    # diyordu, kontratta ise hiçbir kayıt yoktu.
    #
    # Çapa kaydı bir makbuz; kanıt kontratın kendisinde. O yüzden eksik
    # listesi doğrudan kontrata sorularak çıkarılıyor.
    #
    # v_chain_audit kullanılıyor çünkü bloğun KENDİ bütünlüğü de
    # gerekiyor: is_valid, üç iç kontrolün (veri özeti, zincir bağı,
    # blok özeti) birleşimi.
    rows = await conn.fetch(
        "SELECT block_index, current_hash, is_valid FROM v_chain_audit"
        " ORDER BY block_index"
    )

    eksikler, kurcalanan, bozuk = [], [], []
    for b in rows:
        # ---- 1) Bloğun kendi bütünlüğü ----------------------------
        #
        # BOZUK BLOK ÇAPALANMAZ
        # ---------------------
        # Çapalamak, bir özeti kontrata kalıcı olarak yazmak demek.
        # İç denetimden geçmeyen bir bloğu çapalamak, sahte veriyi
        # kalıcı olarak ONAYLAMAK olurdu - üstelik zincir üzerinde,
        # yani geri alınamaz biçimde.
        #
        # Bu, teorik bir endişe değil. Şu sıra mümkün: Hardhat yeniden
        # kurulur (tüm bloklar "kontratta kayıt yok" olur), bu arada
        # veritabanındaki bir blok değiştirilir, sonra "Eksikleri
        # çapala" denir. Kontrolsüz kalsaydı sahte özet zincire
        # yazılırdı.
        #
        # Kurcalanmış blok önce düzeltilmeli (ya da kurcalama kabul
        # edilip raporlanmalı); çapalama onu onarmaz, mühürler.
        if b["is_valid"] is False:
            bozuk.append(b["block_index"])
            continue

        # ---- 2) Kontratta ne var ----------------------------------
        try:
            sonuc = await anchor.dogrula(b["block_index"], b["current_hash"])
        except Exception:
            raise HTTPException(
                503, "Zincire ulaşılamadı. Hardhat düğümü çalışıyor mu?"
            )

        if sonuc is True:
            continue          # kontratta var ve özet tutuyor
        if sonuc is False:
            # Kontratta kayıt var ama özet farklı. Bu kurcalama işareti.
            # Üzerine yazmaya çalışmak hem kontrat tarafından reddedilir
            # hem de kanıtı gizlemiş oluruz: dokunmuyoruz, bildiriyoruz.
            kurcalanan.append(b["block_index"])
            continue
        eksikler.append(b)    # sonuc is None -> kontratta kayıt yok

    capalanan, hatalar = [], []
    for b in eksikler:
        # 1) İşlemi zincire gönder.
        try:
            sonuc = await anchor.capala(b["block_index"], b["current_hash"])
        except Exception as e:
            hatalar.append({"block_index": b["block_index"], "hata": str(e)})
            continue

        # 2) Makbuzu kaydet.
        #
        # YA409 BURADA HATA DEĞİL
        # -----------------------
        # Hardhat uçtan uca deterministik: temiz düğüm, aynı hesap, aynı
        # nonce, aynı kontrat adresi ve aynı veri verilince ÜRETİLEN
        # İŞLEM NUMARASI DA AYNI oluyor. Düğüm silinip yeniden
        # kurulduğunda gönderilen işlem, eski makbuzdaki tx_hash ile
        # birebir aynı çıkıyor.
        #
        # Yani makbuz zaten doğru; yeni satır açmak aynı işlemi iki kez
        # kaydetmek olurdu. Çapalama başarılı sayılıyor, yalnızca
        # makbuzun zaten var olduğu belirtiliyor.
        makbuz_vardi = False
        try:
            await conn.execute(
                "CALL sp_add_chain_anchor($1, $2, $3, $4)",
                b["block_index"], sonuc["chain_id"], sonuc["tx_hash"], sonuc["contract"],
            )
        except Exception as e:
            if getattr(e, "sqlstate", None) != "YA409":
                hatalar.append({"block_index": b["block_index"], "hata": str(e)})
                continue
            makbuz_vardi = True

        capalanan.append({
            "block_index": b["block_index"],
            "tx_hash": sonuc["tx_hash"],
            "makbuz_zaten_vardi": makbuz_vardi,
        })

    return {
        "capalanan_sayisi": len(capalanan),
        "capalananlar": capalanan,
        # Kontratta kaydı var ama özet tutmuyor: kurcalama işareti.
        "kurcalanan_bloklar": kurcalanan,
        # İç denetimden geçmedi: çapalanmadı, çünkü çapalamak sahte
        # veriyi zincire kalıcı olarak yazmak olurdu.
        "bozuk_bloklar": bozuk,
        "hatalar": hatalar,
    }


@router.patch("/users/{user_id}/password", summary="Kullanıcının şifresini sıfırla")
async def reset_user_password(
    user_id: int, body: PasswordIn, user=Depends(current_user), conn=Depends(get_conn)
):
    """
    E-posta ile sıfırlamanın yedek yolu. Sunum sırasında ağ e-postayı
    engellerse veya kullanıcı e-postasına erişemiyorsa yönetici buradan
    sıfırlar.

    Parola SQL tarafında hash'leniyor - giriş sorgusunun kullandığı
    yöntemle aynı.
    """
    await conn.execute(
        "CALL sp_admin_reset_password($1, $2, crypt($3, gen_salt('bf', 10)))",
        user["id"], user_id, body.password,
    )
    return {"ok": True}