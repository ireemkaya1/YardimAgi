# YardımAğı mobil uygulaması

YardımAğı, afet sonrası yardım taleplerini saha görevlileri, yardım merkezleri ve gönüllüler arasında koordine eder. Flutter uygulaması talep oluşturma, görev üstlenme, teslimat takibi ve teslimatın QR kodla onaylanması için kullanılır.

- **Saha görevlisi** bir afetzede adına yardım talebi oluşturur, yetkili talep listelerini ve detaylarını görür, uygun durumdaki teslimatın DROPOFF kodunu inceleyip onaylar.
- **Gönüllü** uygun görevleri inceler, yardım merkezine olan kuş uçuşu mesafeye göre filtreleyebilir, görev üstlenir ve etkin görevinin durumunu izler. Görev, izin verilen aşamalarda bırakılabilir.
- **Yönetici** mobilde web paneline yönlendiren bilgi ekranını görür. Merkez eşleştirme, stok yönetimi ve paket hazırlama web panelindeki işlemlerdir.

## Teknoloji ve klasörler

Flutter ve Dart, Material 3 arayüzünü oluşturur. Riverpod oturum, API verisi ve işlem durumunu yönetir. Dio, FastAPI'ye erişir. GoRouter rol ve oturum durumuna göre yönlendirme yapar. Flutter Secure Storage, JWT bilgisini işletim sisteminin güvenli deposunda tutar.

| Yol | Sorumluluk |
| --- | --- |
| `lib/main.dart` | Uygulama, Riverpod kapsamı ve tema başlangıcı |
| `lib/core/network/`, `lib/core/theme/`, `lib/core/widgets/` | Dio yapılandırması, Material 3 tasarım sistemi ve ortak bileşenler |
| `lib/features/auth/` | Kimlik doğrulama deposu, kullanıcı modeli, oturum ve profil |
| `lib/features/coordination/data/` | Talep, görev, teslimat ve konum modelleri ile API ve platform adaptörleri |
| `lib/features/coordination/presentation/` | Riverpod sağlayıcıları ve denetleyiciler, ekranlar ve bileşenler |
| `lib/routing/` | GoRouter rotaları, rol korumaları ve sekme kabuğu |
| `test/` ve `test/support/` | Bağımsız test girişleri ve her test için yeniden kurulan sahte API ile platform yardımcıları |

## Yerel kurulum

Komutları depo kökündeki `mobile/` dizininde çalıştırın. Flutter SDK, `pubspec.yaml` dosyasındaki Dart sürümüyle uyumlu olmalıdır. Android için bir AVD, iOS için Xcode ve açık bir simülatör gerekir. iOS minimum sürümü 15.0'dır.

```sh
flutter pub get
flutter emulators
flutter devices
```

Android emülatöründe cihaz kimliğini `flutter devices` çıktısından seçin. Emülatörün ana makineye erişim adresi `10.0.2.2` olur.

```sh
flutter run -d "${ANDROID_DEVICE_ID:?Emülatör kimliğini ayarlayın}" \
  --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

iOS simülatöründe FastAPI ile aynı makinedeki döngü adresini kullanın.

```sh
open -a Simulator
flutter devices
flutter run -d "${IOS_SIMULATOR_ID:?Simülatör kimliğini ayarlayın}" \
  --dart-define=API_BASE_URL=http://127.0.0.1:8000
```

Debug derlemelerinde değişken verilmezse uygulama bu yerel adreslere varsayılan olarak bağlanır. Android manifesti yerel HTTP erişimine debug derlemesinde izin verir. Release derlemelerinde `API_BASE_URL` açıkça tanımlanmış, geçerli bir **HTTPS** adresi olmalıdır. Eksik veya geçersiz değerde API istemcisi bağlantı kurmadan hata verir. HTTPS sertifikası işletim sistemi tarafından güvenilir olmalıdır.

```sh
flutter build appbundle --release \
  --dart-define=API_BASE_URL=https://api.example.org
```

Örnek alan adı yerine kendi dağıtımınızdaki API adresini kullanın.

## Oturum ve teslimat

- Giriş, `POST /auth/login` ve `GET /auth/me` ile doğrulanır. Geri yüklemede saklanan JWT ile sunucudan kullanıcı bilgisi yeniden alınır. Rol korumaları doğrulanmış oturumu esas alır.
- Dio yetkilendirmeyi yapılandırılmış API kökeniyle sınırlar. Oturuma bağlı yazma işlemleri başka hesaba ait JWT ile gönderilmez. Önceki oturumun gecikmiş 401 yanıtı yeni oturumu kapatmaz.
- Çıkış, korumalı içeriği bellekten hemen kaldırır. Güvenli depoda önce kapatma işareti yazılır, ardından kayıt silinir. İki işlem de başarısız olursa eski kimlik bilgisinin sonraki açılışta kaldırılamaması riski vardır.
- Paket hazırlanınca gönüllü merkez görevlisinin **PICKUP** kodunu okutur. Uygulama `POST /deliveries/scan-pickup` yanıtını etkin teslimat durumuyla kontrol eder. Teslimat yoldaysa **DROPOFF** kodu gösterilebilir.
- DROPOFF kodu oturum ve teslimat bazında bellekte tutulur. Gönüllü gerektiğinde `POST /deliveries/{delivery_id}/reissue-token` ile yeni kod ister. Ekran ön plandayken yaklaşık 10 saniye arayla durum kontrol edilir. Bu sorgular yeni kod üretmez. Teslimatın tamamlandığı veya iptal edildiği doğrulanırsa kod kaldırılır.
- Saha görevlisi kameradan veya elle girilen kodu önce `POST /deliveries/inspect-token` ile önizler. Uygun kod, geçerli teslimat kimliği ve açık kullanıcı onayıyla `POST /deliveries/confirm` çağrılır. Önizleme QR kodunu tüketmez.
- Teslimatın tamamlanması, PostgreSQL'deki yerel blok kaydı ve Ethereum çapası ayrı sonuçlardır. Uygulama makbuz üstverisinin biçimini ve tutarlılığını kontrol eder, ardından sunucunun bildirdiği sonucu gösterir. Bağımsız Ethereum RPC doğrulaması yapmaz.

## Konum ve harita

Konum, kullanıcı teslimat noktası için cihaz konumunu seçtiğinde veya gönüllü yakındaki görevleri etkinleştirdiğinde ön plan izniyle alınır. Adres araması ve ters adres araması işletim sisteminin geocoding hizmetini kullanır. Elle girilen adres, haritadaki nokta kullanıcı tarafından onaylandıktan sonra korunur. Harita kareleri OpenStreetMap üzerinden yüklenir. Gönüllünün yardım merkezine olan uzaklığı cihazda kuş uçuşu hesaplanır ve gönüllü koordinatları bu hesap için API'ye gönderilmez.

## Analiz ve test

```sh
flutter analyze
flutter test
flutter test test/new_request_widget_test.dart
flutter test --coverage
```

Varsayılan LCOV çıktısı `coverage/lcov.info` dosyasıdır. Testler sahte API ve platform yanıtlarıyla çalışır. Kritik kontroller oturum değişimini, hatalı API yanıtlarını, QR yarışlarını, konum izinlerini ve harita karesi hatalarını kapsar.

### SonarQube analizini yeniden üretme

Referans ortam SonarQube Community Edition 10.5.1 ve üçüncü taraf Sonar Flutter Plugin 0.5.1'dir. Tarayıcı `lib/` kaynaklarını ve `test/` testlerini, projedeki `sonar-project.properties` ayarlarıyla kullanır. SonarQube adresi `SONAR_HOST_URL`, erişim bilgisi `SONAR_TOKEN` ortam değişkeninden sağlanır. Yerel sunucu adresi örneğin `http://localhost:9000` olabilir. Erişim bilgisini güvenli oturum ortamına yükleyin.

Aşağıdaki komutları `mobile/` dizininde aynı kabuk oturumunda çalıştırın. Önce yeni raporlar ayrı bir çalışma dizininde üretilir. Test başarısızsa tarama başlamaz. Başlangıç ve önceki fazların arşivleri ayrı yerde tutulmalıdır.

```sh
(
  set -eu
  : "${SONAR_HOST_URL:?SonarQube adresini ortam değişkeniyle verin}"
  : "${SONAR_TOKEN:?SonarQube erişim bilgisini ortam değişkeniyle verin}"
  mkdir -p build coverage
  report_dir="$(mktemp -d build/sonar.XXXXXX)"
  flutter test --coverage --coverage-path "$report_dir/lcov.info" --machine \
    > "$report_dir/tests.json"
  test -s "$report_dir/lcov.info"
  test -s "$report_dir/tests.json"
  cp "$report_dir/lcov.info" coverage/lcov.info
  cp "$report_dir/tests.json" build/sonar-tests.json
  sonar-scanner
)
```

Üretilen `build/`, `coverage/` ve `.scannerwork/` dizinleri sürüm kontrolü dışında tutulur. Üçüncü taraf eklenti Dart 3'ün örüntü eşleştirme ve `switch` ifadeleri gibi yapılarında dalları veya diğer statik analiz metriklerini eksik sayabilir. Cyclomatic Complexity ve Quality Gate sonuçlarını kod incelemesi ve regresyon testleriyle birlikte yorumlayın.

## Bilinen sınırlılıklar

- Fiziksel Android/iOS cihazlarda kamera, GPS ve release HTTPS bağlantısı henüz doğrulanmadı. Sahte platform testleri, işletim sistemi izin ekranlarının ve donanımın gerçek davranışını kapsamaz.
- Ağ hatasından sonra yardım talebinin sunucuda oluşturulup oluşturulmadığı her zaman belirlenemez. Uygulama otomatik ikinci POST göndermez ve kullanıcıdan açık yeniden gönderim onayı alır.
- Backend tarafında JWT iptali ve talep yazmalarında `Idempotency-Key` desteği geliştirme önerileridir.
