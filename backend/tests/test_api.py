"""
YardımAğı backend - otomatik API testleri

NE TEST EDİYOR
--------------
Kimlik doğrulama, yetkilendirme, QR teslim döngüsü, görevler ayrılığı,
kişisel veri sızıntısı ve blok zinciri bütünlüğü.

NEDEN pytest DEĞİL
------------------
Yalnızca standart kütüphane kullanılıyor: unittest ve urllib. Kurulması
gereken ek paket yok, her Python 3.11+ kurulumunda doğrudan çalışır.
Testin kendisi bağımlılık gerektirirse "testler çalışmıyor" sorunu
test koduna taşınmış olur.

NASIL ÇALIŞTIRILIR
------------------
1. Veritabanı TEMİZ olmalı (demo verisiyle, teslimatsız):
       docker compose down -v && docker compose up -d
2. Backend ayakta olmalı:
       uvicorn app.main:app --reload
3. backend klasöründe:
       python -m unittest discover -s tests -v

Başka bir adreste çalışıyorsa:
       set YA_BASE_URL=http://127.0.0.1:8000
       python -m unittest discover -s tests -v

NEDEN TEMİZ VERİTABANI
----------------------
Testler blok sayısını ve teslimat numaralarını kontrol ediyor. Önceki
denemelerden kalmış kayıtlar varsa sonuçlar kayar. Testler bunu
başlangıçta kontrol edip anlaşılır bir mesajla duruyor.

ÇAPALAMA KAPALIYKEN DE GEÇER
----------------------------
Blockchain kurulu değilse zincirle ilgili testler atlanıyor (skip),
başarısız olmuyor. Çapalama isteğe bağlı bir katman; testlerin onsuz
da çalışması gerekiyor.
"""
import json
import os
import unittest
import urllib.error
import urllib.request

BASE = os.getenv("YA_BASE_URL", "http://127.0.0.1:8000").rstrip("/")
SIFRE = "Demo123!"

HESAPLAR = {
    "admin": "admin@yardimagi.test",
    "saha1": "saha1@yardimagi.test",      # ATTENDANT, merkez 3
    "saha3": "saha3@yardimagi.test",      # ATTENDANT, merkez 1
    "gonullu1": "gonullu.c1@yardimagi.test",
    "gonullu2": "gonullu.c2@yardimagi.test",
}

# Giriş sonrası token'lar; setUpModule dolduruyor.
TOKEN: dict[str, str] = {}
KULLANICI: dict[str, dict] = {}


# ---------------------------------------------------------------------
# HTTP yardımcıları
# ---------------------------------------------------------------------
class Yanit:
    """İstek sonucu. Hata durumunda da nesne döner, istisna fırlatmaz."""

    def __init__(self, status: int, govde):
        self.status = status
        self.govde = govde

    @property
    def detail(self) -> str:
        if isinstance(self.govde, dict):
            d = self.govde.get("detail")
            return d if isinstance(d, str) else json.dumps(d, ensure_ascii=False)
        return str(self.govde)

    def __repr__(self):
        return f"<{self.status} {str(self.govde)[:120]}>"


def istek(yontem: str, yol: str, govde=None, token: str | None = None) -> Yanit:
    """
    Tek HTTP isteği.

    Hata kodlarını istisna olarak değil yanıt olarak döndürüyor: testlerin
    yarısı zaten 401/403/409 bekliyor, onları try/except ile yakalamak
    testleri okunmaz hale getirirdi.
    """
    veri = None if govde is None else json.dumps(govde).encode()
    r = urllib.request.Request(BASE + yol, data=veri, method=yontem)
    r.add_header("Accept", "application/json")
    if veri is not None:
        r.add_header("Content-Type", "application/json")
    if token:
        r.add_header("Authorization", "Bearer " + token)

    try:
        with urllib.request.urlopen(r, timeout=30) as y:
            ham = y.read().decode()
            return Yanit(y.status, json.loads(ham) if ham else None)
    except urllib.error.HTTPError as e:
        ham = e.read().decode()
        try:
            return Yanit(e.code, json.loads(ham) if ham else None)
        except json.JSONDecodeError:
            return Yanit(e.code, ham)
    except urllib.error.URLError as e:
        raise unittest.SkipTest(
            f"Backend'e ulaşılamadı ({BASE}): {e.reason}. "
            "Sunucu çalışıyor mu? uvicorn app.main:app --reload"
        ) from e


def giris(kisa_ad: str) -> None:
    y = istek("POST", "/auth/login",
              {"email": HESAPLAR[kisa_ad], "password": SIFRE})
    if y.status != 200:
        raise RuntimeError(
            f"{kisa_ad} girişi başarısız ({y.status}): {y.detail}. "
            "Veritabanı demo verisiyle kurulu mu?"
        )
    TOKEN[kisa_ad] = y.govde["access_token"]
    KULLANICI[kisa_ad] = y.govde


def setUpModule():
    """Tüm hesaplarla bir kez giriş yap ve ön koşulları doğrula."""
    for ad in HESAPLAR:
        giris(ad)

    y = istek("GET", "/admin/chain", token=TOKEN["admin"])
    if y.status != 200:
        raise RuntimeError(f"/admin/chain okunamadı: {y.status} {y.detail}")

    bloklar = y.govde["blocks"]
    if len(bloklar) > 1:
        raise RuntimeError(
            f"Veritabanında zaten {len(bloklar) - 1} teslimat bloğu var. "
            "Testler temiz veritabanı bekliyor: docker compose down -v && up -d"
        )


# ---------------------------------------------------------------------
class TestKimlik(unittest.TestCase):
    """Giriş ve oturum."""

    def test_dogru_bilgiyle_giris(self):
        y = istek("POST", "/auth/login",
                  {"email": HESAPLAR["saha1"], "password": SIFRE})
        self.assertEqual(y.status, 200)
        self.assertIn("access_token", y.govde)
        self.assertEqual(y.govde["role"], "ATTENDANT")

    def test_yanlis_sifre_reddedilir(self):
        y = istek("POST", "/auth/login",
                  {"email": HESAPLAR["saha1"], "password": "yanlis"})
        self.assertEqual(y.status, 401)

    def test_olmayan_hesap_reddedilir(self):
        y = istek("POST", "/auth/login",
                  {"email": "yok@yardimagi.test", "password": SIFRE})
        self.assertEqual(y.status, 401)

    def test_tokensiz_istek_reddedilir(self):
        y = istek("GET", "/auth/me")
        self.assertIn(y.status, (401, 403))

    def test_bozuk_token_reddedilir(self):
        y = istek("GET", "/auth/me", token="bu.gecerli.degil")
        self.assertEqual(y.status, 401)

    def test_merkez_listesi_girissiz_acik(self):
        # Kayıt ekranı için; kullanıcının henüz token'ı yok.
        y = istek("GET", "/auth/centers")
        self.assertEqual(y.status, 200)
        self.assertGreater(len(y.govde), 0)
        # Yalnızca id ve ad dönmeli, adres ve telefon dönmemeli.
        self.assertEqual(set(y.govde[0].keys()), {"id", "name"})


# ---------------------------------------------------------------------
class TestYetki(unittest.TestCase):
    """
    Kasım denetiminde bulunan açık: okuma uç noktalarında rol kontrolü
    yoktu, geçerli token'ı olan her rol yönetim verisini ve afetzede
    telefonunu okuyabiliyordu.
    """

    def test_gonullu_kullanici_listesini_goremez(self):
        y = istek("GET", "/admin/users", token=TOKEN["gonullu1"])
        self.assertEqual(y.status, 403)

    def test_gonullu_yonetim_ozetini_goremez(self):
        y = istek("GET", "/admin/dashboard", token=TOKEN["gonullu1"])
        self.assertEqual(y.status, 403)

    def test_gonullu_acik_talepleri_goremez(self):
        # v_open_requests afetzede adı ve telefonu içeriyor.
        y = istek("GET", "/requests/open", token=TOKEN["gonullu1"])
        self.assertEqual(y.status, 403)

    def test_gonullu_talep_acamaz(self):
        y = istek("POST", "/requests", token=TOKEN["gonullu1"], govde={
            "latitude": 36.2, "longitude": 36.16,
            "items": [{"category_code": "WATER", "quantity": 1}],
        })
        self.assertEqual(y.status, 403)

    def test_gorevli_acik_talepleri_gorebilir(self):
        y = istek("GET", "/requests/open", token=TOKEN["saha1"])
        self.assertEqual(y.status, 200)

    def test_admin_kullanici_listesini_gorebilir(self):
        y = istek("GET", "/admin/users", token=TOKEN["admin"])
        self.assertEqual(y.status, 200)

    def test_gonulluye_acik_olan_kendi_gorev_listesi(self):
        y = istek("GET", "/tasks/available", token=TOKEN["gonullu1"])
        self.assertEqual(y.status, 200)


# ---------------------------------------------------------------------
class TestTeslimatDongusu(unittest.TestCase):
    """
    Uçtan uca QR akışı. Sıra önemli olduğu için metot adları numaralı:
    unittest bir sınıf içindeki testleri alfabetik çalıştırıyor.
    """

    ortak: dict = {}

    def test_01_talep_acilir(self):
        y = istek("POST", "/requests", token=TOKEN["saha1"], govde={
            "latitude": 36.2025, "longitude": 36.1606,
            "items": [{"category_code": "WATER", "quantity": 2}],
            "people_number": 4, "urgency": "HIGH",
            "address": "Test mahallesi",
            "contact_name": "Ayse Yilmaz",
            "contact_phone": "05551112233",
        })
        self.assertEqual(y.status, 200, y.detail)
        self.ortak["request_id"] = y.govde["request_id"]

    def test_02_eslestirme_merkez_bulur(self):
        rid = self.ortak["request_id"]
        y = istek("POST", f"/requests/{rid}/match", token=TOKEN["saha1"])
        self.assertEqual(y.status, 200, y.detail)
        self.assertTrue(y.govde["matched"], "Uygun merkez bulunamadı")
        self.ortak["center_id"] = y.govde["center_id"]

    def test_03_gonullu_gorevi_ustlenir(self):
        rid = self.ortak["request_id"]
        y = istek("POST", f"/tasks/{rid}/claim", token=TOKEN["gonullu1"])
        self.assertEqual(y.status, 200, y.detail)
        self.ortak["delivery_id"] = y.govde["delivery_id"]

    def test_04_ikinci_gonullu_ayni_gorevi_alamaz(self):
        rid = self.ortak["request_id"]
        y = istek("POST", f"/tasks/{rid}/claim", token=TOKEN["gonullu2"])
        self.assertEqual(y.status, 409, y.detail)

    def test_05_gonullu_paket_hazirlayamaz(self):
        # Paket merkezde, merkezin görevlisi tarafından hazırlanıyor.
        did = self.ortak["delivery_id"]
        y = istek("POST", f"/deliveries/{did}/prepare", token=TOKEN["gonullu1"])
        self.assertEqual(y.status, 403, y.detail)

    def test_06_baska_merkezin_gorevlisi_hazirlayamaz(self):
        did = self.ortak["delivery_id"]
        y = istek("POST", f"/deliveries/{did}/prepare", token=TOKEN["saha3"])
        self.assertEqual(y.status, 403, y.detail)

    def test_07_merkez_gorevlisi_hazirlar(self):
        did = self.ortak["delivery_id"]
        y = istek("POST", f"/deliveries/{did}/prepare", token=TOKEN["saha1"])
        self.assertEqual(y.status, 200, y.detail)
        self.assertTrue(y.govde["pickup_token"])
        self.ortak["pickup"] = y.govde["pickup_token"]

    def test_08_ikinci_hazirlama_reddedilir(self):
        did = self.ortak["delivery_id"]
        y = istek("POST", f"/deliveries/{did}/prepare", token=TOKEN["saha1"])
        self.assertEqual(y.status, 422, y.detail)

    def test_09_onizleme_tokeni_tuketmez(self):
        y = istek("POST", "/deliveries/inspect-token",
                  token=TOKEN["gonullu1"], govde={"token": self.ortak["pickup"]})
        self.assertEqual(y.status, 200, y.detail)
        self.assertEqual(y.govde["purpose"], "PICKUP")
        self.assertTrue(y.govde["is_usable"])
        self.assertEqual(y.govde["delivery_id"], self.ortak["delivery_id"])

    def test_10_onizleme_kisisel_veri_sizdirmaz(self):
        y = istek("POST", "/deliveries/inspect-token",
                  token=TOKEN["saha1"], govde={"token": self.ortak["pickup"]})
        self.assertEqual(y.status, 200, y.detail)
        metin = json.dumps(y.govde, ensure_ascii=False)
        self.assertNotIn("contact_name", y.govde)
        self.assertNotIn("contact_phone", y.govde)
        self.assertNotIn("Ayse Yilmaz", metin)
        self.assertNotIn("05551112233", metin)

    def test_11_baska_gonullu_tokeni_onizleyemez(self):
        y = istek("POST", "/deliveries/inspect-token",
                  token=TOKEN["gonullu2"], govde={"token": self.ortak["pickup"]})
        self.assertEqual(y.status, 403, y.detail)

    def test_12_yanlis_teslimat_numarasi_yakalanir(self):
        y = istek("POST", "/deliveries/scan-pickup", token=TOKEN["gonullu1"],
                  govde={"token": self.ortak["pickup"], "delivery_id": 9999})
        self.assertEqual(y.status, 409, y.detail)

    def test_13_yanlis_denemeden_sonra_token_hala_gecerli(self):
        # Kontrol hatası işlemi geri aldığı için token yanmamalı.
        y = istek("POST", "/deliveries/scan-pickup", token=TOKEN["gonullu1"],
                  govde={"token": self.ortak["pickup"],
                         "delivery_id": self.ortak["delivery_id"]})
        self.assertEqual(y.status, 200, y.detail)
        self.assertTrue(y.govde["dropoff_token"])
        self.ortak["dropoff"] = y.govde["dropoff_token"]

    def test_14_kullanilmis_token_tekrar_okutulamaz(self):
        y = istek("POST", "/deliveries/scan-pickup", token=TOKEN["gonullu1"],
                  govde={"token": self.ortak["pickup"]})
        self.assertEqual(y.status, 409, y.detail)

    def test_15_cikaran_kisi_onaylayamaz(self):
        # Görevler ayrılığı: paketi çıkaran gönüllüydü, ama rolü de yetmiyor.
        y = istek("POST", "/deliveries/confirm", token=TOKEN["gonullu1"],
                  govde={"token": self.ortak["dropoff"]})
        self.assertEqual(y.status, 403, y.detail)

    def test_16_confirm_yanlis_teslimat_numarasini_yakalar(self):
        y = istek("POST", "/deliveries/confirm", token=TOKEN["saha3"],
                  govde={"token": self.ortak["dropoff"], "delivery_id": 9999})
        self.assertEqual(y.status, 409, y.detail)

    def test_17_gorevli_teslimi_onaylar(self):
        y = istek("POST", "/deliveries/confirm", token=TOKEN["saha3"],
                  govde={"token": self.ortak["dropoff"],
                         "delivery_id": self.ortak["delivery_id"]})
        self.assertEqual(y.status, 200, y.detail)
        self.assertTrue(y.govde["block_hash"], "Blok yazılmadı")
        self.ortak["block_hash"] = y.govde["block_hash"]
        self.ortak["capa"] = y.govde.get("capa")

    def test_18_kullanilmis_dropoff_tekrar_onaylanamaz(self):
        y = istek("POST", "/deliveries/confirm", token=TOKEN["saha3"],
                  govde={"token": self.ortak["dropoff"]})
        self.assertEqual(y.status, 409, y.detail)


# ---------------------------------------------------------------------
class TestQRYenileme(unittest.TestCase):
    """Token kaybolursa yenisi üretilebilmeli."""

    def test_kaybolan_pickup_tokeni_yenilenir(self):
        y = istek("POST", "/requests", token=TOKEN["saha1"], govde={
            "latitude": 36.203, "longitude": 36.161,
            "items": [{"category_code": "WATER", "quantity": 1}],
            "address": "Yenileme testi",
        })
        self.assertEqual(y.status, 200, y.detail)
        rid = y.govde["request_id"]

        y = istek("POST", f"/requests/{rid}/match", token=TOKEN["saha1"])
        self.assertTrue(y.govde["matched"], "Uygun merkez bulunamadı")

        y = istek("POST", f"/tasks/{rid}/claim", token=TOKEN["gonullu2"])
        self.assertEqual(y.status, 200, y.detail)
        did = y.govde["delivery_id"]

        # Hazırla ve token'ı "kaybet"
        y = istek("POST", f"/deliveries/{did}/prepare", token=TOKEN["saha1"])
        self.assertEqual(y.status, 200, y.detail)

        y = istek("POST", f"/deliveries/{did}/reissue-token", token=TOKEN["saha1"])
        self.assertEqual(y.status, 200, y.detail)
        self.assertEqual(y.govde["purpose"], "PICKUP")

        # Yeni token çalışmalı
        y = istek("POST", "/deliveries/scan-pickup", token=TOKEN["gonullu2"],
                  govde={"token": y.govde["token"], "delivery_id": did})
        self.assertEqual(y.status, 200, y.detail)


# ---------------------------------------------------------------------
class TestZincir(unittest.TestCase):
    """Blok zinciri bütünlüğü ve blockchain çapası."""

    def test_zincir_gecerli(self):
        y = istek("GET", "/admin/chain", token=TOKEN["admin"])
        self.assertEqual(y.status, 200, y.detail)
        self.assertTrue(y.govde["valid"], "Zincir geçersiz")

    def test_her_blok_dogrulanir(self):
        y = istek("GET", "/admin/chain", token=TOKEN["admin"])
        for b in y.govde["blocks"]:
            with self.subTest(blok=b["block_index"]):
                self.assertTrue(b["delivery_hash_ok"])
                self.assertTrue(b["link_ok"])
                self.assertTrue(b["block_hash_ok"])

    def test_teslimat_blok_yazdirir(self):
        y = istek("GET", "/admin/chain", token=TOKEN["admin"])
        # Başlangıç bloğu + yukarıdaki testlerin açtığı teslimatlar
        self.assertGreater(len(y.govde["blocks"]), 1,
                           "Teslimat yapıldı ama blok yazılmamış")

    def test_gonullu_zinciri_goremez(self):
        y = istek("GET", "/admin/chain", token=TOKEN["gonullu1"])
        self.assertEqual(y.status, 403)

    def test_capalama_acikken_bloklar_capalanir(self):
        y = istek("GET", "/admin/chain", token=TOKEN["admin"])
        if not y.govde.get("anchoring_enabled"):
            self.skipTest("Çapalama kapalı (CHAIN_RPC_URL tanımlı değil)")

        teslimat_bloklari = [b for b in y.govde["blocks"] if b["delivery_id"]]
        self.assertTrue(teslimat_bloklari, "Teslimat bloğu yok")
        for b in teslimat_bloklari:
            with self.subTest(blok=b["block_index"]):
                self.assertTrue(b["anchored"], "Blok çapalanmamış")
                self.assertTrue(b["anchor_ok"], "Çapa hash'i uyuşmuyor")


if __name__ == "__main__":
    unittest.main(verbosity=2)
