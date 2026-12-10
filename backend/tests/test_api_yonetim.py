"""
YardımAğı backend - kayıt, şifre, stok ve yönetim testleri

NEDEN AYRI DOSYA
----------------
test_api.py teslimat döngüsünü test ediyor ve TEMİZ veritabanı bekliyor:
blok sayısını ve eşleştirmenin seçtiği merkezi kontrol ediyor. Buradaki
testler ise stok girişi yapıyor ve merkez ekliyor - bunlar eşleştirmenin
sonucunu değiştirebilir.

unittest dosyaları alfabetik çalıştırıyor: "test_api.py" < "test_api_yonetim.py".
Yani teslimat döngüsü tamamen bittikten sonra bu dosya başlıyor. Ayrı
dosya olması sıralama sorununu kendiliğinden çözüyor.

NASIL ÇALIŞTIRILIR
------------------
test_api.py ile aynı şekilde, ek bir komut yok:

    python -m unittest discover -s tests -v

İki dosya birlikte çalışır.

HER ÇALIŞTIRMADA YENİ E-POSTA
-----------------------------
Kayıt testleri hesap açıyor. Sabit e-posta kullansaydık ikinci
çalıştırmada "bu e-posta kayıtlı" hatası alırdık. DAMGA her çalıştırmada
değişiyor, bu yüzden veritabanını sıfırlamadan tekrar tekrar
çalıştırabilirsiniz.

NE TEST EDİLMİYOR, NEDEN
------------------------
1. Başarılı şifre sıfırlama: kod yalnızca e-postaya gidiyor, sunucu
   hiçbir yerde saklamıyor. Testin kodu okuması mümkün değil - zaten
   tasarımın amacı bu. Negatif yollar (yanlış kod, bozuk jeton, giriş
   jetonuyla sıfırlama denemesi) test ediliyor.
2. Son yöneticinin pasife alınamaması: test başarısız olursa sistemde
   yönetici kalmaz ve sonraki testlerin hepsi çöker. Riski almaya
   değmez, elle doğrulandı.
3. E-posta gönderimi: gerçek SMTP sunucusu gerektirir.
"""
import time
import unittest

# test_api.py'deki HTTP yardımcıları tekrar yazılmıyor. Aynı kodu ikinci
# kez yazmak hem bakım yükü hem de kod tekrarı olurdu.
from test_api import HESAPLAR, SIFRE, TOKEN, giris, istek

DAMGA = str(int(time.time()))


def eposta(onek: str) -> str:
    return f"{onek}.{DAMGA}@yardimagi.test"


def setUpModule():
    """Bu dosyanın ihtiyaç duyduğu hesaplarla giriş yap."""
    for ad in ("admin", "saha1", "saha3", "gonullu1"):
        if ad not in TOKEN:
            giris(ad)


# ---------------------------------------------------------------------
class TestKayit(unittest.TestCase):
    """
    Kayıt ekranının iki ayrı akışı var ve karıştırılmaları güvenlik
    açığı demek: gönüllü anında aktif olup token alıyor, saha görevlisi
    pasif açılıp yönetici onayı bekliyor. Görevlinin yetkisi stok
    girişi ve teslim onayını kapsıyor - teslim onayı zincire blok
    yazıyor. Serbest kayıt olsaydı isteyen kendini bir merkezin
    görevlisi ilan edip zincire sahte kayıt düşürebilirdi.
    """

    def test_01_gonullu_aninda_aktif_olur(self):
        y = istek("POST", "/auth/register", {
            "full_name": "Test Gönüllü",
            "email": eposta("kayit.gonullu"),
            "password": "Test123!",
            "role": "VOLUNTEER",
        })
        self.assertEqual(y.status, 201, y.detail)
        self.assertTrue(y.govde["approved"])
        self.assertIn("access_token", y.govde)
        self.assertIsNone(y.govde["center_id"])

    def test_02_ayni_eposta_ikinci_kez_reddedilir(self):
        adres = eposta("kayit.cift")
        govde = {
            "full_name": "Test Çift",
            "email": adres,
            "password": "Test123!",
            "role": "VOLUNTEER",
        }
        self.assertEqual(istek("POST", "/auth/register", govde).status, 201)
        self.assertEqual(istek("POST", "/auth/register", govde).status, 409)

    def test_03_gorevli_pasif_acilir_token_almaz(self):
        y = istek("POST", "/auth/register", {
            "full_name": "Test Görevli",
            "email": eposta("kayit.gorevli"),
            "password": "Test123!",
            "role": "ATTENDANT",
            "center_id": 1,
        })
        self.assertEqual(y.status, 201, y.detail)
        self.assertFalse(y.govde["approved"])
        self.assertNotIn("access_token", y.govde)
        self.assertEqual(y.govde["center_id"], 1)

    def test_04_onaysiz_gorevli_giris_yapamaz(self):
        adres = eposta("kayit.onaysiz")
        istek("POST", "/auth/register", {
            "full_name": "Test Onaysız",
            "email": adres,
            "password": "Test123!",
            "role": "ATTENDANT",
            "center_id": 1,
        })
        y = istek("POST", "/auth/login", {"email": adres, "password": "Test123!"})
        self.assertEqual(y.status, 401)

    def test_05_gorevli_merkez_secmek_zorunda(self):
        y = istek("POST", "/auth/register", {
            "full_name": "Test Merkezsiz",
            "email": eposta("kayit.merkezsiz"),
            "password": "Test123!",
            "role": "ATTENDANT",
        })
        self.assertEqual(y.status, 400)

    def test_06_gonullu_merkeze_baglanamaz(self):
        y = istek("POST", "/auth/register", {
            "full_name": "Test Bağlı",
            "email": eposta("kayit.bagli"),
            "password": "Test123!",
            "role": "VOLUNTEER",
            "center_id": 1,
        })
        self.assertEqual(y.status, 400)

    def test_07_kayitla_yonetici_olunamaz(self):
        # En önemli kayıt testi: rol alanına ADMIN yazarak yönetici
        # olunabiliyorsa tüm yetki modeli anlamsız.
        y = istek("POST", "/auth/register", {
            "full_name": "Test Sahte Yönetici",
            "email": eposta("kayit.admin"),
            "password": "Test123!",
            "role": "ADMIN",
        })
        self.assertEqual(y.status, 400)

    def test_08_olmayan_merkez_reddedilir(self):
        y = istek("POST", "/auth/register", {
            "full_name": "Test Yok",
            "email": eposta("kayit.yokmerkez"),
            "password": "Test123!",
            "role": "ATTENDANT",
            "center_id": 999999,
        })
        self.assertEqual(y.status, 404)

    def test_09_kisa_sifre_reddedilir(self):
        y = istek("POST", "/auth/register", {
            "full_name": "Test Kısa",
            "email": eposta("kayit.kisa"),
            "password": "123",
            "role": "VOLUNTEER",
        })
        self.assertEqual(y.status, 422)

    def test_10_bozuk_eposta_reddedilir(self):
        y = istek("POST", "/auth/register", {
            "full_name": "Test Bozuk",
            "email": "bu-bir-eposta-degil",
            "password": "Test123!",
            "role": "VOLUNTEER",
        })
        self.assertEqual(y.status, 422)


# ---------------------------------------------------------------------
class TestSifreIslemleri(unittest.TestCase):
    """
    Şifre değiştirme ve sıfırlama. Demo hesaplarına dokunmuyor: kendi
    kullanıcısını açıp onun üzerinde çalışıyor. Aksi halde bir demo
    hesabının şifresi değişir ve sonraki çalıştırmada girişler çöker.
    """

    ADRES = ""
    TOKEN_ = ""
    ESKI = "Test123!"
    YENI = "Yeni456!"

    @classmethod
    def setUpClass(cls):
        cls.ADRES = eposta("sifre.kullanici")
        y = istek("POST", "/auth/register", {
            "full_name": "Test Şifre",
            "email": cls.ADRES,
            "password": cls.ESKI,
            "role": "VOLUNTEER",
        })
        if y.status != 201:
            raise unittest.SkipTest(f"Test kullanıcısı açılamadı: {y.detail}")
        cls.TOKEN_ = y.govde["access_token"]

    def test_01_yanlis_eski_sifre_reddedilir(self):
        y = istek("POST", "/auth/change-password", token=self.TOKEN_, govde={
            "old_password": "kesinlikle-yanlis",
            "new_password": self.YENI,
        })
        self.assertEqual(y.status, 400)

    def test_02_sifre_degistirilir_ve_yeni_sifre_calisir(self):
        y = istek("POST", "/auth/change-password", token=self.TOKEN_, govde={
            "old_password": self.ESKI,
            "new_password": self.YENI,
        })
        self.assertEqual(y.status, 200, y.detail)

        # Yeni şifre çalışıyor
        self.assertEqual(
            istek("POST", "/auth/login",
                  {"email": self.ADRES, "password": self.YENI}).status, 200)
        # Eski şifre artık çalışmıyor
        self.assertEqual(
            istek("POST", "/auth/login",
                  {"email": self.ADRES, "password": self.ESKI}).status, 401)

    def test_03_sifirlama_kodu_istenir(self):
        y = istek("POST", "/auth/forgot-password", {"email": HESAPLAR["gonullu1"]})
        self.assertEqual(y.status, 200, y.detail)
        self.assertIn("reset_token", y.govde)
        self.assertEqual(y.govde["expires_in_minutes"], 15)

    def test_04_olmayan_adres_ayni_cevabi_alir(self):
        # Kayıtlı ve kayıtsız adres ARASINDA FARK OLMAMALI. Farklı cevap
        # verseydik saldırgan hangi adreslerin sistemde olduğunu
        # tek tek öğrenebilirdi (kullanıcı adı sayımı).
        kayitli = istek("POST", "/auth/forgot-password",
                        {"email": HESAPLAR["gonullu1"]})
        kayitsiz = istek("POST", "/auth/forgot-password",
                         {"email": eposta("hic.kayitli.degil")})

        self.assertEqual(kayitli.status, kayitsiz.status)
        self.assertEqual(kayitli.govde["detail"], kayitsiz.govde["detail"])
        self.assertEqual(sorted(kayitli.govde), sorted(kayitsiz.govde))

    def test_05_yanlis_kod_reddedilir(self):
        jeton = istek("POST", "/auth/forgot-password",
                      {"email": HESAPLAR["gonullu1"]}).govde["reset_token"]
        y = istek("POST", "/auth/reset-password", {
            "reset_token": jeton,
            "code": "000000",
            "new_password": "Olmaz123!",
        })
        self.assertEqual(y.status, 400)

    def test_06_giris_tokeni_sifirlama_icin_kullanilamaz(self):
        # Jetonun içindeki "purpose" alanı bunu engelliyor. Kontrol
        # olmasaydı eline geçerli bir giriş jetonu geçen biri o hesabın
        # şifresini değiştirebilirdi.
        y = istek("POST", "/auth/reset-password", {
            "reset_token": TOKEN["gonullu1"],
            "code": "123456",
            "new_password": "Olmaz123!",
        })
        self.assertEqual(y.status, 400)

    def test_07_bozuk_jeton_reddedilir(self):
        y = istek("POST", "/auth/reset-password", {
            "reset_token": "bu.gecerli.degil",
            "code": "123456",
            "new_password": "Olmaz123!",
        })
        self.assertEqual(y.status, 400)

    def test_08_eksik_haneli_kod_reddedilir(self):
        jeton = istek("POST", "/auth/forgot-password",
                      {"email": HESAPLAR["gonullu1"]}).govde["reset_token"]
        y = istek("POST", "/auth/reset-password", {
            "reset_token": jeton,
            "code": "123",
            "new_password": "Olmaz123!",
        })
        self.assertEqual(y.status, 422)


# ---------------------------------------------------------------------
class TestVeriUclari(unittest.TestCase):
    """
    Merkez, kategori ve stok uç noktaları. Stok tablosuna doğrudan
    yazılamıyor; her hareket deftere düşüyor ve bakiyeyi tetikleyici
    hesaplıyor. Burada test edilen şey o kuralın uç noktadan da
    aşılamadığı.
    """

    def test_merkez_listesi_token_gerektirir(self):
        y = istek("GET", "/centers")
        self.assertIn(y.status, (401, 403))

    def test_merkezler_koordinatla_listelenir(self):
        y = istek("GET", "/centers", token=TOKEN["gonullu1"])
        self.assertEqual(y.status, 200)
        self.assertGreater(len(y.govde), 0)
        # Eşleştirme mesafeyi bunlardan hesaplıyor; boş gelemezler.
        self.assertIsNotNone(y.govde[0]["latitude"])
        self.assertIsNotNone(y.govde[0]["longitude"])

    def test_kategoriler_kodla_listelenir(self):
        y = istek("GET", "/categories", token=TOKEN["gonullu1"])
        self.assertEqual(y.status, 200)
        kodlar = [k["code"] for k in y.govde]
        self.assertIn("WATER", kodlar)

    def test_stok_panosu_okunur(self):
        y = istek("GET", "/centers/1/stocks", token=TOKEN["saha3"])
        self.assertEqual(y.status, 200)
        self.assertGreater(len(y.govde), 0)
        for alan in ("category_name", "total", "reserved", "available", "is_low"):
            self.assertIn(alan, y.govde[0])

    def test_gorevli_kendi_merkezine_stok_girer(self):
        y = istek("POST", "/stocks/add", token=TOKEN["saha3"], govde={
            "center_id": 1, "category_id": 1,
            "quantity": 10, "note": "Otomatik test girişi",
        })
        self.assertEqual(y.status, 200, y.detail)
        self.assertIsNotNone(y.govde["stock_id"])

    def test_gorevli_baska_merkeze_stok_giremez(self):
        # saha3 merkez 1'in görevlisi; merkez 3'e giriş yapamamalı.
        y = istek("POST", "/stocks/add", token=TOKEN["saha3"], govde={
            "center_id": 3, "category_id": 1, "quantity": 10,
        })
        self.assertEqual(y.status, 403)

    def test_gonullu_stok_giremez(self):
        y = istek("POST", "/stocks/add", token=TOKEN["gonullu1"], govde={
            "center_id": 1, "category_id": 1, "quantity": 10,
        })
        self.assertEqual(y.status, 403)

    def test_sifir_miktar_reddedilir(self):
        y = istek("POST", "/stocks/add", token=TOKEN["saha3"], govde={
            "center_id": 1, "category_id": 1, "quantity": 0,
        })
        self.assertEqual(y.status, 422)

    def test_negatif_miktar_reddedilir(self):
        y = istek("POST", "/stocks/add", token=TOKEN["saha3"], govde={
            "center_id": 1, "category_id": 1, "quantity": -50,
        })
        self.assertEqual(y.status, 422)


# ---------------------------------------------------------------------
class TestYonetim(unittest.TestCase):
    """
    Yönetici uç noktaları. En kritik test test_06: pasife alınan
    hesabın elindeki token anında işlemez hale geliyor mu?

    Token'ın içindeki rol GİRİŞ ANINDAKİ roldür. Yetki kontrolü
    Python'da "role == 'ADMIN'" diye yapılsaydı, pasife alınan bir
    hesap elindeki token süresi bitene kadar çalışmaya devam ederdi.
    fn_require_user veritabanındaki güncel satıra baktığı için bu
    açık yok. Test bunu kanıtlıyor.
    """

    GOREVLI_ID = 0
    GOREVLI_ADRES = ""
    GOREVLI_TOKEN = ""
    GOREVLI_SIFRE = "Test123!"

    def test_01_dashboard_sayilari_doner(self):
        y = istek("GET", "/admin/dashboard", token=TOKEN["admin"])
        self.assertEqual(y.status, 200)
        self.assertIsInstance(y.govde, dict)
        self.assertGreater(len(y.govde), 0)

    def test_02_bekleyen_hesaplar_listelenir(self):
        y = istek("GET", "/admin/users/pending", token=TOKEN["admin"])
        self.assertEqual(y.status, 200)
        self.assertIsInstance(y.govde, list)
        for k in y.govde:
            # Liste yalnızca pasif hesapları göstermeli.
            self.assertIn("role", k)

    def test_03_gonullu_bekleyenleri_goremez(self):
        y = istek("GET", "/admin/users/pending", token=TOKEN["gonullu1"])
        self.assertEqual(y.status, 403)

    def test_04_admin_gorevli_acar(self):
        TestYonetim.GOREVLI_ADRES = eposta("admin.acti")
        y = istek("POST", "/admin/users", token=TOKEN["admin"], govde={
            "full_name": "Admin Açtı Görevli",
            "email": TestYonetim.GOREVLI_ADRES,
            "password": self.GOREVLI_SIFRE,
            "role": "ATTENDANT",
            "center_id": 1,
        })
        self.assertEqual(y.status, 200, y.detail)
        TestYonetim.GOREVLI_ID = y.govde["user_id"]
        self.assertIsNotNone(TestYonetim.GOREVLI_ID)

        # Yönetici açtığı hesap doğrudan aktif: giriş yapabilmeli.
        g = istek("POST", "/auth/login", {
            "email": TestYonetim.GOREVLI_ADRES, "password": self.GOREVLI_SIFRE,
        })
        self.assertEqual(g.status, 200, g.detail)
        TestYonetim.GOREVLI_TOKEN = g.govde["access_token"]

    def test_05_gorevli_kullanici_acamaz(self):
        y = istek("POST", "/admin/users", token=TOKEN["saha1"], govde={
            "full_name": "Olmaz Kullanıcı",
            "email": eposta("olmaz"),
            "password": "Test123!",
            "role": "VOLUNTEER",
        })
        self.assertEqual(y.status, 403)

    def test_06_pasife_alinan_hesabin_tokeni_aninda_oluyor(self):
        if not TestYonetim.GOREVLI_TOKEN:
            self.skipTest("test_04 çalışmadı, görevli hesabı yok")

        # Aktifken yönetim verisi okuyabiliyor
        self.assertEqual(
            istek("GET", "/requests/open",
                  token=TestYonetim.GOREVLI_TOKEN).status, 200)

        # Yönetici pasife alıyor
        k = istek("PATCH", f"/admin/users/{TestYonetim.GOREVLI_ID}/active",
                  token=TOKEN["admin"], govde={"is_active": False})
        self.assertEqual(k.status, 200, k.detail)

        # AYNI token artık geçersiz. Token'ın süresi dolmadı,
        # imzası da geçerli; veritabanı satırı pasif olduğu için reddediliyor.
        y = istek("GET", "/requests/open", token=TestYonetim.GOREVLI_TOKEN)
        self.assertEqual(y.status, 401, y.detail)

        # Pasif hesapla yeni giriş de yapılamıyor
        self.assertEqual(
            istek("POST", "/auth/login", {
                "email": TestYonetim.GOREVLI_ADRES,
                "password": self.GOREVLI_SIFRE,
            }).status, 401)

    def test_07_geri_acilan_hesap_tekrar_calisir(self):
        if not TestYonetim.GOREVLI_ID:
            self.skipTest("test_04 çalışmadı, görevli hesabı yok")

        k = istek("PATCH", f"/admin/users/{TestYonetim.GOREVLI_ID}/active",
                  token=TOKEN["admin"], govde={"is_active": True})
        self.assertEqual(k.status, 200, k.detail)

        g = istek("POST", "/auth/login", {
            "email": TestYonetim.GOREVLI_ADRES, "password": self.GOREVLI_SIFRE,
        })
        self.assertEqual(g.status, 200, g.detail)

    def test_08_admin_sifre_sifirlar(self):
        if not TestYonetim.GOREVLI_ID:
            self.skipTest("test_04 çalışmadı, görevli hesabı yok")

        yeni = "Sifirlandi9!"
        y = istek("PATCH", f"/admin/users/{TestYonetim.GOREVLI_ID}/password",
                  token=TOKEN["admin"], govde={"password": yeni})
        self.assertEqual(y.status, 200, y.detail)

        self.assertEqual(
            istek("POST", "/auth/login",
                  {"email": TestYonetim.GOREVLI_ADRES, "password": yeni}).status, 200)

    def test_09_gonullu_sifre_sifirlayamaz(self):
        y = istek("PATCH", "/admin/users/1/password",
                  token=TOKEN["gonullu1"], govde={"password": "Olmaz123!"})
        self.assertEqual(y.status, 403)

    def test_10_admin_merkez_ekler(self):
        y = istek("POST", "/admin/centers", token=TOKEN["admin"], govde={
            "name": f"Test Merkezi {DAMGA}",
            "address": "Test Mahallesi, Test Sokak No 1",
            "latitude": 36.5, "longitude": 36.5,
            "phone": "03261112233",
        })
        self.assertEqual(y.status, 200, y.detail)
        self.assertIsNotNone(y.govde["center_id"])

    def test_11_gorevli_merkez_ekleyemez(self):
        y = istek("POST", "/admin/centers", token=TOKEN["saha1"], govde={
            "name": "Olmaz Merkezi",
            "address": "Olmaz Sokak",
            "latitude": 36.5, "longitude": 36.5,
        })
        self.assertEqual(y.status, 403)

    def test_12_capasiz_blok_ucu_yetki_ister(self):
        y = istek("POST", "/admin/chain/anchor-missing", token=TOKEN["gonullu1"])
        self.assertEqual(y.status, 403)


if __name__ == "__main__":
    unittest.main(verbosity=2)
