import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:yardim_agi/core/theme/app_theme.dart';
import 'package:yardim_agi/core/widgets/app_surfaces.dart';
import 'package:yardim_agi/features/auth/domain/auth_user.dart';
import 'package:yardim_agi/features/auth/presentation/auth_controller.dart';
import 'package:yardim_agi/features/coordination/data/delivery_confirmation_repository.dart';
import 'package:yardim_agi/features/coordination/data/delivery_token_inspection.dart';
import 'package:yardim_agi/features/coordination/data/request_detail.dart';
import 'package:yardim_agi/features/coordination/presentation/delivery_confirmation_controller.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/delivery_confirmation_result_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/delivery_confirmation_scanner_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/delivery_map_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/screens/request_detail_screen.dart';
import 'package:yardim_agi/features/coordination/presentation/widgets/delivery_qr_camera.dart';
import 'package:yardim_agi/features/coordination/presentation/work_providers.dart';

const _requestId = 24;
const _deliveryId = 724;
const _token = '  synthetic_dropoff_code  ';
final _blockHash = 'ab' * 32;
final _txHash = '0x${'cd' * 32}';
final _receipt = DeliveryConfirmationReceipt.fromJson({
  'delivery_id': _deliveryId,
  'block_index': 15,
  'block_hash': _blockHash,
  'tx_hash': _txHash,
  'capa': 'capalandi',
}, requestId: _requestId);

RequestDetail _detail({
  int requestId = _requestId,
  Object? deliveryId = _deliveryId,
  String? status = 'IN_TRANSIT',
  String? deliveryStatus = 'IN_TRANSIT',
}) => RequestDetail.fromJson({
  'id': requestId,
  'delivery_id': deliveryId,
  'status': status,
  'delivery_status': deliveryStatus,
});

class _Auth extends AuthController {
  _Auth(this.role);
  final UserRole? role;

  @override
  AuthState build() => role == null
      ? const AuthState(AuthStatus.unauthenticated)
      : AuthState(
          AuthStatus.authenticated,
          user: AuthUser(
            name: 'Test kullanıcısı',
            email: 'test@example.test',
            role: role!,
          ),
        );

  void signOut() => state = const AuthState(AuthStatus.unauthenticated);
}

class _Repository implements DeliveryConfirmationRepository {
  _Repository({this.onInspect});
  final Future<DeliveryTokenInspection> Function()? onInspect;
  final inspections = <String>[];
  final confirmations = <(DeliveryConfirmationTarget, String)>[];
  final reply = Completer<DeliveryConfirmationReceipt>();

  @override
  Future<DeliveryTokenInspection> inspect(String rawToken) async {
    inspections.add(rawToken);
    return onInspect == null ? _inspection() : onInspect!();
  }

  @override
  Future<DeliveryConfirmationReceipt> confirm({
    required DeliveryConfirmationTarget target,
    required String rawToken,
  }) {
    confirmations.add((target, rawToken));
    return reply.future;
  }
}

DeliveryTokenInspection _inspection([
  Map<String, Object?> overrides = const {},
]) => DeliveryTokenInspection.fromJson({
  'delivery_id': _deliveryId,
  'purpose': 'DROPOFF',
  'is_usable': true,
  'problem': null,
  'expires_at': '2026-12-11T12:18:47.877720+00:00',
  'delivery_status': 'IN_TRANSIT',
  'request_id': _requestId,
  'center_id': 7,
  'center_name': 'Test Yardım Merkezi',
  'address': 'Test Teslimat Adresi',
  'latitude': 36.824018,
  'longitude': 28.762933,
  'items': [
    {
      'category_id': 4,
      'code': 'HYGIENE',
      'name': 'Hijyen paketi',
      'quantity': 2,
      'unit': 'paket',
    },
    {
      'category_id': 5,
      'code': 'WATER',
      'name': 'İçme suyu',
      'quantity': 3,
      'unit': 'litre',
    },
  ],
  'total_units': 5,
  'volunteer_id': 19,
  'volunteer_name': 'Test Gönüllüsü',
  ...overrides,
});

DioException _httpError(int status) {
  final request = RequestOptions();
  return DioException.badResponse(
    statusCode: status,
    requestOptions: request,
    response: Response(requestOptions: request, statusCode: status),
  );
}

class _CameraPlatform extends MobileScannerPlatform {
  final frames = StreamController<BarcodeCapture?>.broadcast();
  final torches = StreamController<TorchState>.broadcast();
  int starts = 0;
  int stops = 0;
  int disposals = 0;
  Rect? scanWindow;
  bool denied = false;
  bool torchFails = false;
  Completer<void>? pendingStart;
  Completer<void>? pendingStop;

  @override
  Stream<BarcodeCapture?> get barcodesStream => frames.stream;
  @override
  Stream<TorchState> get torchStateStream => torches.stream;
  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();

  @override
  Future<MobileScannerViewAttributes> start(StartOptions options) async {
    starts++;
    expectSync(options.formats, [BarcodeFormat.qrCode]);
    await pendingStart?.future;
    if (denied) {
      throw const MobileScannerException(
        errorCode: MobileScannerErrorCode.permissionDenied,
      );
    }
    return const MobileScannerViewAttributes(
      cameraDirection: CameraFacing.back,
      currentTorchMode: TorchState.off,
      size: Size(400, 400),
    );
  }

  @override
  Future<void> stop() async {
    stops++;
    await pendingStop?.future;
  }

  @override
  Future<void> dispose() async => disposals++;
  @override
  Future<void> updateScanWindow(Rect? window) async => scanWindow = window;
  @override
  Future<void> toggleTorch() async {
    if (torchFails) throw StateError('synthetic torch failure');
    torches.add(TorchState.on);
  }

  @override
  Widget buildCameraView() => const ColoredBox(color: Colors.black);

  void emit(String text) =>
      frames.add(BarcodeCapture(barcodes: [Barcode(rawValue: text)]));
}

void main() {
  final action = find.widgetWithText(FilledButton, 'Teslimatı Doğrula');
  final confirm = find.widgetWithText(FilledButton, 'Teslimatı Onayla');

  test(
    'inspection yanıtı kimlikleri, konumu ve malzeme birimlerini ayrıştırır',
    () {
      final value = _inspection();
      expect((value.requestId, value.deliveryId), (_requestId, _deliveryId));
      expect(value.purpose, DeliveryQrPurpose.dropoff);
      expect(value.isUsable, isTrue);
      expect(value.problem, isNull);
      expect(value.expiresAt, DateTime.utc(2026, 12, 11, 12, 18, 47, 877, 720));
      expect((value.centerId, value.centerName), (7, 'Test Yardım Merkezi'));
      expect((value.volunteerId, value.volunteerName), (19, 'Test Gönüllüsü'));
      expect(
        (value.address, value.latitude, value.longitude),
        ('Test Teslimat Adresi', 36.824018, 28.762933),
      );
      expect(
        value.items.map(
          (item) =>
              (item.categoryId, item.code, item.name, item.quantity, item.unit),
        ),
        [
          (4, 'HYGIENE', 'Hijyen paketi', 2, 'paket'),
          (5, 'WATER', 'İçme suyu', 3, 'litre'),
        ],
      );
      expect(value.totalUnits, 5);
    },
  );

  test(
    'inspection eksik değerleri, bozuk koordinatları ve malzemeleri güvenli işler',
    () {
      final empty = DeliveryTokenInspection.fromJson({});
      expect(empty.expiresAt, isNull);
      expect(empty.latitude, isNull);
      expect(empty.items, isEmpty);
      expect(DeliveryConfirmationTarget.fromInspection(empty), isNull);
      final malformed = _inspection({
        'latitude': double.nan,
        'longitude': '28',
      });
      expect(malformed.latitude, isNull);
      expect(malformed.longitude, isNull);
      expect(
        () => _inspection({
          'items': [
            {'name': 'Su', 'quantity': '2'},
          ],
        }),
        throwsFormatException,
      );
    },
  );

  for (final (code, expected) in [
    ('capalandi', DeliveryAnchoringStatus.anchored),
    ('kapali', DeliveryAnchoringStatus.disabled),
    ('atilamadi', DeliveryAnchoringStatus.failed),
    (null, DeliveryAnchoringStatus.unavailable),
    ('other', DeliveryAnchoringStatus.unavailable),
  ]) {
    test('onay yanıtı çapalama sonucunu ayrıştırır ($code)', () {
      final receipt = DeliveryConfirmationReceipt.fromJson({
        'delivery_id': _deliveryId,
        'block_index': code == 'kapali' ? null : 15,
        'block_hash': _blockHash,
        'tx_hash': code == 'capalandi' ? _txHash : null,
        'capa': code,
      }, requestId: _requestId);
      expect(
        (receipt.requestId, receipt.deliveryId),
        (_requestId, _deliveryId),
      );
      expect(receipt.anchoring, expected);
      expect(receipt.localBlockNumber, code == 'kapali' ? null : 15);
      expect(receipt.blockHash, _blockHash);
    });
  }

  for (final (label, overrides, expected) in [
    (
      'eksik işlem kimliği',
      <String, Object?>{'tx_hash': null},
      DeliveryAnchoringStatus.unavailable,
    ),
    (
      'bozuk işlem kimliği',
      <String, Object?>{'tx_hash': '0xxyz'},
      DeliveryAnchoringStatus.unavailable,
    ),
    (
      'geçersiz yerel blok numarası',
      <String, Object?>{'block_index': 0},
      DeliveryAnchoringStatus.unavailable,
    ),
    (
      'bloğu olmayan çapa',
      <String, Object?>{'block_hash': null},
      DeliveryAnchoringStatus.unavailable,
    ),
    (
      'bozuk yerel hash',
      <String, Object?>{'block_hash': '0x123'},
      DeliveryAnchoringStatus.unavailable,
    ),
    (
      'başarısız durum ile işlem kimliği çelişiyor',
      <String, Object?>{'capa': 'atilamadi'},
      DeliveryAnchoringStatus.unavailable,
    ),
    (
      'kapalı durum ile blok numarası çelişiyor',
      <String, Object?>{'capa': 'kapali', 'tx_hash': null},
      DeliveryAnchoringStatus.unavailable,
    ),
    (
      'tanınmayan çapa durumu',
      <String, Object?>{'capa': 'PENDING'},
      DeliveryAnchoringStatus.unavailable,
    ),
    (
      'başarısız çapada blok bilgisi eksik',
      <String, Object?>{
        'capa': 'atilamadi',
        'block_hash': null,
        'block_index': null,
        'tx_hash': null,
      },
      DeliveryAnchoringStatus.failed,
    ),
  ]) {
    test('makbuzda $label fiziksel onayı değiştirmez', () {
      final receipt = DeliveryConfirmationReceipt.fromJson({
        'delivery_id': _deliveryId,
        'block_index': 12,
        'block_hash': 'ab' * 32,
        'tx_hash': '0x${'cd' * 32}',
        'capa': 'capalandi',
        ...overrides,
      }, requestId: _requestId);
      expect(
        (receipt.requestId, receipt.deliveryId),
        (_requestId, _deliveryId),
      );
      expect(receipt.anchoring, expected);
      expect(receipt.ethereumTransactionHash, isNull);
    });
  }

  Future<ProviderContainer> mount(
    WidgetTester tester, {
    UserRole? role = UserRole.attendant,
    RequestDetail? detail,
    _Repository? repository,
    Widget? screen,
    Widget Function(ValueChanged<String>)? camera,
  }) async {
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => _Auth(role)),
        requestDetailProvider(
          _requestId,
        ).overrideWith((_) async => detail ?? _detail()),
        if (repository != null)
          deliveryConfirmationRepositoryProvider.overrideWithValue(repository),
        if (camera != null) deliveryQrCameraProvider.overrideWithValue(camera),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: screen ?? const RequestDetailScreen(requestId: _requestId),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  void useCamera(_CameraPlatform platform) {
    final previous = MobileScannerPlatform.instance;
    MobileScannerController.resetPlatformSessionOwner();
    MobileScannerPlatform.instance = platform;
    addTearDown(() async {
      MobileScannerController.resetPlatformSessionOwner();
      MobileScannerPlatform.instance = previous;
      await platform.frames.close();
      await platform.torches.close();
    });
  }

  test(
    'hedef yalnız pozitif teslimat kimliği ve iki Yolda durumu ile oluşur',
    () {
      final valid = DeliveryConfirmationTarget.fromRequest(_detail())!;
      expect((valid.requestId, valid.deliveryId), (_requestId, _deliveryId));
      expect(
        () => DeliveryConfirmationTarget.fromRequest(_detail(requestId: 0)),
        throwsFormatException,
      );
      for (final detail in [
        _detail(deliveryId: null),
        _detail(deliveryId: '724'),
        _detail(deliveryId: 0),
        _detail(status: 'DELIVERED'),
        _detail(deliveryStatus: 'PREPARING'),
        _detail(deliveryStatus: null),
      ]) {
        expect(DeliveryConfirmationTarget.fromRequest(detail), isNull);
      }
    },
  );

  testWidgets(
    'üretim bağlantısı olmadan Yolda teslimat doğrulama eylemi yoktur',
    (tester) async {
      await mount(tester);
      expect(find.text('Yolda'), findsOneWidget);
      expect(action, findsNothing);
      expect(find.byType(DeliveryQrCamera), findsNothing);
    },
  );

  for (final role in [UserRole.volunteer, UserRole.admin, null]) {
    testWidgets('yalnız oturumdaki saha görevlisi tarayıcıya erişir ($role)', (
      tester,
    ) async {
      final repository = _Repository();
      await mount(
        tester,
        role: role,
        repository: repository,
        screen: DeliveryConfirmationScannerScreen(
          target: DeliveryConfirmationTarget.fromRequest(_detail())!,
        ),
      );
      expect(
        find.text('Bu teslimat için QR doğrulaması kullanılamıyor.'),
        findsOneWidget,
      );
      expect(find.byType(DeliveryQrCamera), findsNothing);
      expect(repository.inspections, isEmpty);
      expect(repository.confirmations, isEmpty);
    });
  }

  for (final (detail, authorized) in [
    (_detail(), false),
    (_detail(deliveryId: null), true),
    (_detail(deliveryStatus: 'PREPARING'), true),
    (_detail(requestId: 25), true),
  ]) {
    testWidgets(
      'eylem yetki, geçerli kimlik ve Yolda durumu gerektirir (${detail.id}, ${detail.deliveryId}, ${detail.deliveryStatus}, $authorized)',
      (tester) async {
        final repository = _Repository();
        await mount(
          tester,
          repository: authorized ? repository : null,
          detail: detail,
        );
        expect(action, findsNothing);
        expect(repository.confirmations, isEmpty);
        expect(repository.inspections, isEmpty);
      },
    );
  }

  testWidgets('açık tarayıcı başka bir teslimatı doğrulamaya geçmez', (
    tester,
  ) async {
    final replaced = DeliveryConfirmationTarget.fromRequest(
      _detail(deliveryId: 725),
    )!;
    final repository = _Repository();
    final container = await mount(
      tester,
      repository: repository,
      screen: DeliveryConfirmationScannerScreen(target: replaced),
    );
    final current = container
        .read(deliveryConfirmationTargetProvider(_requestId))
        .requireValue;
    expect(current?.deliveryId, _deliveryId);
    expect(find.byType(DeliveryQrCamera), findsNothing);
    await container
        .read(deliveryConfirmationProvider(_requestId).notifier)
        .scan(replaced, _token);
    expect(repository.inspections, isEmpty);
    expect(repository.confirmations, isEmpty);
  });

  testWidgets(
    'ortak kamera izin, fener, arka plan ve çift tarama akışlarını korur',
    (tester) async {
      final platform = _CameraPlatform()..denied = true;
      useCamera(platform);
      final repository = _Repository();
      await mount(tester, repository: repository);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(find.byType(DeliveryConfirmationScannerScreen), findsOneWidget);
      expect(
        tester.widget<AppBar>(find.byType(AppBar)).backgroundColor,
        Colors.white,
      );
      expect(find.text('Kamera izni gerekli'), findsOneWidget);
      expect(find.text('Ayarları Aç'), findsOneWidget);
      platform.denied = false;
      await tester.tap(find.text('Tekrar Dene'));
      await tester.pumpAndSettle();
      expect(platform.scanWindow, isNotNull);
      expect(platform.starts, 2);
      final torch = find.text('El Fenerini Aç');
      await Scrollable.ensureVisible(tester.element(torch), alignment: .5);
      await tester.pumpAndSettle();
      await tester.tap(torch.hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('El Fenerini Kapat'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pumpAndSettle();
      expect(platform.stops, 1);
      platform.emit(_token);
      await tester.pump();
      expect(repository.confirmations, isEmpty);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(platform.starts, 3);

      platform.emit(_token);
      platform.emit(_token);
      await tester.pumpAndSettle();
      expect(repository.inspections, [_token]);
      expect(repository.confirmations, isEmpty);
      expect(find.text('Teslimat Önizlemesi'), findsOneWidget);
      expect(find.byType(DeliveryQrCamera), findsNothing);
      expect(platform.disposals, 1);
      await tester.tap(confirm);
      await tester.tap(confirm);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(repository.confirmations, hasLength(1));
      final (target, raw) = repository.confirmations.single;
      expect(
        (target.requestId, target.deliveryId, raw),
        (_requestId, _deliveryId, _token),
      );
      expect(find.text('Teslimat doğrulanıyor…'), findsOneWidget);
      repository.reply.complete(_receipt);
      await tester.pumpAndSettle();
      expect(find.text('Teslimat Tamamlandı'), findsOneWidget);
      expect(find.text('Yardım paketi başarıyla doğrulandı.'), findsOneWidget);
      expect(find.text('#724'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Talep Detayına Dön'));
      await tester.pumpAndSettle();
      expect(find.byType(RequestDetailScreen), findsOneWidget);
      expect(find.text('Talep #24'), findsOneWidget);
    },
  );

  testWidgets('kamera devam etmeden önce geciken native stop tamamlanır', (
    tester,
  ) async {
    final platform = _CameraPlatform();
    useCamera(platform);
    final repository = _Repository();
    await mount(tester, repository: repository);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(platform.starts, 1);
    final pending = platform.pendingStop = Completer<void>();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(platform.stops, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(platform.starts, 1);
    platform.emit(_token);
    await tester.pump();
    expect(repository.inspections, isEmpty);
    pending.complete();
    await tester.pumpAndSettle();
    expect(platform.starts, 2);
    await tester.pump();
    expect(find.text('El Fenerini Aç'), findsOneWidget);
    platform.emit(_token);
    await tester.pumpAndSettle();
    expect(repository.inspections, [_token]);
  });

  testWidgets(
    'kamera kapatılırken geciken native start ile temizlik çakışmaz',
    (tester) async {
      final platform = _CameraPlatform();
      final pending = platform.pendingStart = Completer<void>();
      useCamera(platform);
      final repository = _Repository();
      await mount(tester, repository: repository);
      await tester.tap(action);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(platform.starts, 1);
      await tester.tap(find.byTooltip('Geri'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(platform.disposals + platform.stops, 0);
      platform.emit(_token);
      pending.complete();
      await tester.pumpAndSettle();
      expect(platform.disposals, 1);
      expect(repository.inspections, isEmpty);
      expect(find.byType(DeliveryConfirmationScannerScreen), findsNothing);
    },
  );

  testWidgets('fener hatasından sonra aynı kamera QR okuyabilir', (
    tester,
  ) async {
    final platform = _CameraPlatform()..torchFails = true;
    useCamera(platform);
    final repository = _Repository();
    await mount(tester, repository: repository);
    await tester.tap(action);
    await tester.pumpAndSettle();
    final torch = find.text('El Fenerini Aç');
    await Scrollable.ensureVisible(tester.element(torch), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(torch.hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('El feneri kullanılamadı.'), findsOneWidget);
    platform.emit(_token);
    await tester.pumpAndSettle();
    expect(repository.inspections, [_token]);
  });

  testWidgets('elle girişe geçince eski kamera callback’i önizleme başlatmaz', (
    tester,
  ) async {
    ValueChanged<String>? scan;
    final repository = _Repository();
    await mount(
      tester,
      repository: repository,
      camera: (callback) {
        scan = callback;
        return const SizedBox();
      },
    );
    await tester.tap(action);
    await tester.pumpAndSettle();
    final oldScan = scan!;
    await tester.tap(find.text('QR Kodunu Elle Gir'));
    await tester.pumpAndSettle();
    oldScan(_token);
    await tester.pumpAndSettle();
    expect(repository.inspections, isEmpty);
    expect(find.text('Kameraya Dön'), findsOneWidget);
  });

  testWidgets(
    'kamera izni reddedilince ön plana dönüş izin istemini yinelemez',
    (tester) async {
      final platform = _CameraPlatform()..denied = true;
      useCamera(platform);
      await mount(tester, repository: _Repository());
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(find.text('Kamera izni gerekli'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(platform.starts, 1);
      expect(find.text('Kamera izni gerekli'), findsOneWidget);
      platform.denied = false;
      await tester.tap(find.text('Tekrar Dene'));
      await tester.pumpAndSettle();
      expect(platform.starts, 2);
      await tester.tap(find.byTooltip('Geri'));
      await tester.pumpAndSettle();
    },
  );

  testWidgets('kamera beklerken doğrulanmış oturum kapanırsa tekrar başlamaz', (
    tester,
  ) async {
    final platform = _CameraPlatform();
    final pending = platform.pendingStart = Completer<void>();
    useCamera(platform);
    final repository = _Repository();
    final container = await mount(tester, repository: repository);
    await tester.tap(action);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(platform.starts, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    (container.read(authControllerProvider.notifier) as _Auth).signOut();
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    pending.complete();
    platform.emit(_token);
    await tester.pumpAndSettle();
    expect(platform.starts, 1);
    expect(platform.disposals, 1);
    expect(repository.inspections, isEmpty);
    expect(find.byType(DeliveryQrCamera), findsNothing);
  });

  for (final wrongResponse in [true, false]) {
    testWidgets(
      'hatalı veya belirsiz sonuç tekrar gönderilmez ($wrongResponse)',
      (tester) async {
        ValueChanged<String>? scan;
        final repository = _Repository();
        await mount(
          tester,
          repository: repository,
          camera: (callback) {
            scan = callback;
            return const SizedBox();
          },
        );
        await tester.tap(action);
        await tester.pumpAndSettle();
        scan!('abc');
        await tester.pumpAndSettle();
        expect(
          find.text(DeliveryConfirmationIssue.invalidCode.message),
          findsOneWidget,
        );
        expect(repository.confirmations, isEmpty);
        await tester.tap(find.text('Yeniden Okut'));
        await tester.pumpAndSettle();
        scan!(_token);
        await tester.pumpAndSettle();
        await tester.tap(confirm);
        if (wrongResponse) {
          repository.reply.complete(
            DeliveryConfirmationReceipt.fromJson({
              'delivery_id': 725,
            }, requestId: _requestId),
          );
        } else {
          repository.reply.completeError(TimeoutException('internal details'));
        }
        await tester.pumpAndSettle();
        expect(find.text('Teslimat doğrulanamadı.'), findsOneWidget);
        final issue = wrongResponse
            ? DeliveryConfirmationIssue.wrongDelivery
            : DeliveryConfirmationIssue.unverified;
        expect(find.text(issue.message), findsOneWidget);
        expect(find.text('Yeniden Okut'), findsNothing);
        expect(find.text('Teslimat Durumunu Kontrol Et'), findsOneWidget);
        expect(find.text('Teslimat Tamamlandı'), findsNothing);
        scan!(_token);
        await tester.pumpAndSettle();
        expect(repository.confirmations, hasLength(1));
      },
    );
  }

  testWidgets(
    'sunucu onaydan önce değişen teslimatı reddederse tek POST ve durum kontrolü kalır',
    (tester) async {
      ValueChanged<String>? scan;
      final repository = _Repository();
      await mount(
        tester,
        repository: repository,
        camera: (callback) {
          scan = callback;
          return const SizedBox();
        },
      );
      await tester.tap(action);
      await tester.pumpAndSettle();
      scan!(_token);
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.pump();
      repository.reply.completeError(_httpError(409));
      await tester.pumpAndSettle();
      expect(
        find.text(DeliveryConfirmationIssue.conflict.message),
        findsOneWidget,
      );
      expect(find.text('Teslimat Durumunu Kontrol Et'), findsOneWidget);
      expect(find.text('Teslimat Tamamlandı'), findsNothing);
      expect(confirm, findsNothing);
      expect(repository.confirmations, hasLength(1));
    },
  );

  testWidgets('çıkıştan sonra eski onay sonucu gösterilmez', (tester) async {
    ValueChanged<String>? scan;
    final repository = _Repository();
    final container = await mount(
      tester,
      repository: repository,
      camera: (callback) {
        scan = callback;
        return const SizedBox();
      },
    );
    await tester.tap(action);
    await tester.pumpAndSettle();
    scan!(_token);
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pump();
    expect(repository.confirmations, hasLength(1));
    (container.read(authControllerProvider.notifier) as _Auth).signOut();
    repository.reply.complete(_receipt);
    await tester.pumpAndSettle();
    expect(find.text('Teslimat Tamamlandı'), findsNothing);
    expect(
      find.text('Bu teslimat için QR doğrulaması kullanılamıyor.'),
      findsOneWidget,
    );
  });

  for (final (payload, issue)
      in <(Map<String, Object?>, DeliveryConfirmationIssue)>[
        (
          {'is_usable': false, 'problem': 'suresi_dolmus'},
          DeliveryConfirmationIssue.expired,
        ),
        (
          {'is_usable': false, 'problem': 'kullanilmis'},
          DeliveryConfirmationIssue.used,
        ),
        (
          {'is_usable': false, 'problem': 'iptal_edilmis'},
          DeliveryConfirmationIssue.revoked,
        ),
        ({'purpose': 'PICKUP'}, DeliveryConfirmationIssue.wrongPurpose),
        (
          {'delivery_id': _deliveryId + 1},
          DeliveryConfirmationIssue.wrongDelivery,
        ),
        (
          {'request_id': _requestId + 1},
          DeliveryConfirmationIssue.wrongDelivery,
        ),
        (
          {'delivery_status': 'DELIVERED'},
          DeliveryConfirmationIssue.invalidStatus,
        ),
        ({'is_usable': false}, DeliveryConfirmationIssue.invalidResponse),
        ({'is_usable': 'true'}, DeliveryConfirmationIssue.invalidResponse),
        ({'delivery_id': 0}, DeliveryConfirmationIssue.invalidResponse),
        ({'request_id': null}, DeliveryConfirmationIssue.invalidResponse),
        (
          {'delivery_status': 'FUTURE_STATE'},
          DeliveryConfirmationIssue.invalidResponse,
        ),
      ]) {
    testWidgets('HTTP 200 üstünden geçersiz QR onaya açılmaz ($payload)', (
      tester,
    ) async {
      ValueChanged<String>? scan;
      final repository = _Repository(
        onInspect: () async => _inspection(payload),
      );
      await mount(
        tester,
        repository: repository,
        camera: (callback) {
          scan = callback;
          return const SizedBox();
        },
      );
      await tester.tap(action);
      await tester.pumpAndSettle();
      scan!(_token);
      await tester.pumpAndSettle();
      expect(find.text(issue.message), findsOneWidget);
      expect(confirm, findsNothing);
      expect(repository.confirmations, isEmpty);
    });
  }

  for (final (status, issue) in [
    (404, DeliveryConfirmationIssue.invalidCode),
    (403, DeliveryConfirmationIssue.unauthorized),
    (409, DeliveryConfirmationIssue.conflict),
    (422, DeliveryConfirmationIssue.invalidStatus),
  ]) {
    testWidgets('inceleme HTTP $status hatasında onay göndermez', (
      tester,
    ) async {
      ValueChanged<String>? scan;
      final repository = _Repository(
        onInspect: () async => throw _httpError(status),
      );
      await mount(
        tester,
        repository: repository,
        camera: (callback) {
          scan = callback;
          return const SizedBox();
        },
      );
      await tester.tap(action);
      await tester.pumpAndSettle();
      scan!(_token);
      await tester.pumpAndSettle();
      expect(find.text(issue.message), findsOneWidget);
      expect(find.text('Yeniden Okut'), findsOneWidget);
      expect(confirm, findsNothing);
      expect(repository.confirmations, isEmpty);
    });
  }

  for (final (type, issue) in [
    (DioExceptionType.connectionError, DeliveryConfirmationIssue.network),
    (DioExceptionType.receiveTimeout, DeliveryConfirmationIssue.timeout),
  ]) {
    testWidgets(
      'QR inceleme $type sonrasında açık işlemle yeniden denenebilir',
      (tester) async {
        var attempts = 0;
        final repository = _Repository(
          onInspect: () async {
            if (++attempts == 1) {
              throw DioException(requestOptions: RequestOptions(), type: type);
            }
            return _inspection();
          },
        );
        ValueChanged<String>? scan;
        await mount(
          tester,
          repository: repository,
          camera: (callback) {
            scan = callback;
            return const SizedBox();
          },
        );
        await tester.tap(action);
        await tester.pumpAndSettle();
        scan!(_token);
        await tester.pumpAndSettle();
        expect(find.text(issue.message), findsOneWidget);
        expect(attempts, 1);
        await tester.tap(find.text('Yeniden Okut'));
        await tester.pumpAndSettle();
        scan!(_token);
        await tester.pumpAndSettle();
        expect(find.text('Teslimat Önizlemesi'), findsOneWidget);
        expect(repository.inspections, [_token, _token]);
        expect(repository.confirmations, isEmpty);
      },
    );
  }

  testWidgets(
    'elle giriş önizleme gösterir, aynı kaydı haritada açar ve vazgeçince onay göndermez',
    (tester) async {
      final repository = _Repository();
      await mount(
        tester,
        repository: repository,
        camera: (_) => const SizedBox(),
      );
      await tester.tap(action);
      await tester.pumpAndSettle();
      await tester.tap(find.text('QR Kodunu Elle Gir'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), _token);
      await tester.tap(find.text('QR Kodunu İncele'));
      await tester.pumpAndSettle();
      expect(find.text('Teslimat Önizlemesi'), findsOneWidget);
      expect(find.text('#724'), findsOneWidget);
      expect(find.text('#24'), findsOneWidget);
      expect(find.text('Test Yardım Merkezi'), findsOneWidget);
      expect(find.text('Test Gönüllüsü'), findsOneWidget);
      expect(find.text('Test Teslimat Adresi'), findsOneWidget);
      expect(repository.confirmations, isEmpty);
      final mapAction = find.widgetWithText(OutlinedButton, 'Haritada Gör');
      await tester.scrollUntilVisible(mapAction, 120);
      await tester.tap(mapAction);
      await tester.pumpAndSettle();
      final map = tester.widget<DeliveryMapScreen>(
        find.byType(DeliveryMapScreen),
      );
      expect(map.readOnly, isTrue);
      expect(find.text('Teslimat Noktası'), findsOneWidget);
      expect(find.text('Onaylanan Teslimat Noktası'), findsNothing);
      expect(
        (map.initialPoint?.latitude, map.initialPoint?.longitude),
        (36.824018, 28.762933),
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Vazgeç'), 180);
      expect(find.text('Toplam birim'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(find.byType(RequestDetailScreen), findsOneWidget);
      expect(repository.inspections, [_token]);
      expect(repository.confirmations, isEmpty);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(find.text('Teslimat Önizlemesi'), findsNothing);
    },
  );

  for (final (anchoring, hasTxHash, label, tone) in [
    (
      DeliveryAnchoringStatus.anchored,
      true,
      'Sunucu Ethereum çapasının kaydedildiğini bildirdi.',
      AppStatusTone.positive,
    ),
    (
      DeliveryAnchoringStatus.failed,
      false,
      'Ethereum çapası kaydedilemedi. Sunucu yerel blok kaydı bildirdi.',
      AppStatusTone.warning,
    ),
    (
      DeliveryAnchoringStatus.disabled,
      false,
      'Ethereum çapalama etkin değil.',
      AppStatusTone.neutral,
    ),
    (
      DeliveryAnchoringStatus.unavailable,
      false,
      'Ethereum çapalama bilgisi doğrulanamadı.',
      AppStatusTone.neutral,
    ),
    (
      DeliveryAnchoringStatus.anchored,
      false,
      'Ethereum çapalama bilgisi doğrulanamadı.',
      AppStatusTone.neutral,
    ),
  ]) {
    testWidgets(
      '$anchoring durumu (işlem kimliği: $hasTxHash) fiziksel teslimat onayından ayrı gösterilir',
      (tester) async {
        final hasLocal =
            anchoring == DeliveryAnchoringStatus.failed || hasTxHash;
        await mount(
          tester,
          screen: DeliveryConfirmationResultScreen(
            receipt: DeliveryConfirmationReceipt.fromJson({
              'delivery_id': _deliveryId,
              'capa': switch (anchoring) {
                DeliveryAnchoringStatus.anchored => 'capalandi',
                DeliveryAnchoringStatus.failed => 'atilamadi',
                DeliveryAnchoringStatus.disabled => 'kapali',
                _ => null,
              },
              if (hasLocal) ...{'block_index': 15, 'block_hash': _blockHash},
              if (hasTxHash) 'tx_hash': _txHash,
            }, requestId: _requestId),
            onBack: () {},
          ),
        );
        expect(find.text('Teslimat Tamamlandı'), findsOneWidget);
        await tester.scrollUntilVisible(find.text(label), 200);
        final notice = find.widgetWithText(AppNotice, label);
        expect(notice, findsOneWidget);
        expect(tester.widget<AppNotice>(notice).tone, tone);
        expect(
          find.byIcon(Icons.copy_rounded),
          findsNWidgets((hasTxHash ? 1 : 0) + (hasLocal ? 1 : 0)),
        );
        if (!hasTxHash) {
          expect(find.text('Belirtilmedi'), findsAtLeastNWidgets(1));
        }
      },
    );
  }

  testWidgets('çapa başarısızken yerel blok eksikse kayıt korunuyor denmez', (
    tester,
  ) async {
    final receipt = DeliveryConfirmationReceipt.fromJson({
      'delivery_id': _deliveryId,
      'capa': 'atilamadi',
    }, requestId: _requestId);
    await mount(
      tester,
      screen: DeliveryConfirmationResultScreen(receipt: receipt, onBack: () {}),
    );
    expect(find.text('Teslimat Tamamlandı'), findsOneWidget);
    expect(
      find.text('Ethereum çapası kaydedilemedi. Yerel blok bilgisi eksik.'),
      findsOneWidget,
    );
    expect(find.textContaining('kayıt korunuyor'), findsNothing);
  });

  testWidgets(
    'panoya yazma hatası fiziksel onayı veya çapa bilgisini değiştirmez',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      final attempted = <String>[];
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          attempted.add((call.arguments as Map)['text'] as String);
          throw PlatformException(code: 'clipboard-unavailable');
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await mount(
        tester,
        screen: DeliveryConfirmationResultScreen(
          receipt: _receipt,
          onBack: () {},
        ),
      );
      for (final label in [
        'Blok hash değerini kopyala',
        'Ethereum işlem kimliğini kopyala',
      ]) {
        final button = find.byTooltip(label);
        await tester.scrollUntilVisible(button, 100);
        await Scrollable.ensureVisible(tester.element(button), alignment: .5);
        await tester.pumpAndSettle();
        await tester.tap(button.hitTestable());
        await tester.pumpAndSettle();
        expect(find.text('Panoya kopyalanamadı.'), findsOneWidget);
        expect(find.text('Panoya kopyalandı.'), findsNothing);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      }
      expect(attempted, [_receipt.blockHash, _receipt.ethereumTransactionHash]);
      final completed = find.text('Teslimat Tamamlandı');
      await tester.scrollUntilVisible(completed, -100);
      expect(completed, findsOneWidget);
    },
  );

  testWidgets('sonuç yoksa onay gösterilmez', (tester) async {
    await mount(
      tester,
      screen: DeliveryConfirmationResultScreen(receipt: null, onBack: () {}),
    );
    expect(find.text('Teslimat sonucu bulunamadı.'), findsOneWidget);
    expect(find.text('Teslimat Tamamlandı'), findsNothing);
  });

  testWidgets(
    '320 dp ve büyük metinde kısa hash görünür, tam değer açılır ve kopyalanır',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 680);
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final clipboard = <Object?>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard.add((call.arguments as Map)['text']);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await mount(
        tester,
        screen: DeliveryConfirmationResultScreen(
          receipt: _receipt,
          onBack: () {},
        ),
      );
      expect(find.text('#24'), findsOneWidget);
      expect(find.text('#724'), findsOneWidget);
      expect(find.text('Teslimat Özeti'), findsOneWidget);
      expect(find.text('15'), findsNothing);
      expect(find.text(_receipt.blockHash!), findsNothing);
      expect(find.text(_receipt.ethereumTransactionHash!), findsNothing);
      final back = find.widgetWithText(FilledButton, 'Talep Detayına Dön');
      final buttonBounds = tester.getRect(back);
      for (final label in [
        'Blok hash değerini kopyala',
        'Ethereum işlem kimliğini kopyala',
      ]) {
        final button = find.byTooltip(label);
        await tester.scrollUntilVisible(button, 100);
        await Scrollable.ensureVisible(tester.element(button), alignment: .5);
        await tester.pumpAndSettle();
        await tester.tap(button.hitTestable());
        await tester.pumpAndSettle();
      }
      expect(find.text('ababababab…abababab'), findsOneWidget);
      expect(find.text('0xcdcdcdcd…cdcdcdcd'), findsOneWidget);
      final expansion = find.text('Teknik detayları görüntüle');
      await tester.scrollUntilVisible(expansion, 100);
      await Scrollable.ensureVisible(tester.element(expansion), alignment: .4);
      await tester.pumpAndSettle();
      await tester.tap(expansion.hitTestable());
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Çapalama durumu'), 100);
      expect(find.text(_receipt.blockHash!), findsOneWidget);
      expect(find.text(_receipt.ethereumTransactionHash!), findsOneWidget);
      expect(find.text('15'), findsOneWidget);
      expect(find.text('Kaydedildi'), findsOneWidget);
      expect(clipboard, [_receipt.blockHash, _receipt.ethereumTransactionHash]);
      expect(tester.getRect(back), buttonBounds);
      expect(tester.takeException(), isNull);
    },
  );
}
