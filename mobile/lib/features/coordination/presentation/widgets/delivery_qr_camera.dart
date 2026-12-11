import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../../auth/presentation/auth_controller.dart';

final deliveryQrCameraProvider =
    Provider<Widget Function(ValueChanged<String>)>(
      (_) =>
          (onCode) => DeliveryQrCamera(onCode: onCode),
    );

class DeliveryQrCamera extends ConsumerStatefulWidget {
  const DeliveryQrCamera({super.key, required this.onCode});

  final ValueChanged<String> onCode;

  @override
  ConsumerState<DeliveryQrCamera> createState() => _DeliveryQrCameraState();
}

class _DeliveryQrCameraState extends ConsumerState<DeliveryQrCamera>
    with WidgetsBindingObserver {
  final _camera = MobileScannerController(
    autoStart: false,
    formats: const [BarcodeFormat.qrCode],
  );
  // Multiple scanner widgets can briefly coexist during a route transition.
  // All of them share the same native camera.
  static Future<void>? _operation;

  late final _owner = ref.read(authenticatedUserProvider);
  late bool _foreground;
  ModalRoute<dynamic>? _route;
  bool _visible = false;
  bool _disposed = false;
  bool _attemptedStart = false;
  bool _acceptFrames = false;
  int _generation = 0;
  bool _returningFromSettings = false;
  bool _received = false;
  bool _startFailed = false;
  String? _cameraNotice;

  bool get _canUseCamera =>
      !_disposed &&
      mounted &&
      _visible &&
      (_route?.isCurrent ?? true) &&
      _foreground &&
      !_received &&
      _owner != null &&
      identical(_owner, ref.read(authenticatedUserProvider));

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    final owner = _owner;
    ref.listenManual(authenticatedUserProvider, (_, user) {
      if (!identical(owner, user)) _stop();
    });
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    final visible = ModalRoute.isCurrentOf(context) ?? true;
    if (_visible == visible) return;
    _visible = visible;
    if (visible) {
      final generation = _generation;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (generation == _generation && _canUseCamera) {
          _start(allowPermissionRequest: !_attemptedStart);
        }
      });
    } else {
      _stop();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (_foreground == foreground) return;
    _foreground = foreground;
    if (foreground) {
      _start(
        allowPermissionRequest: !_attemptedStart || _returningFromSettings,
      );
      _returningFromSettings = false;
    } else {
      _stop();
    }
  }

  static Future<void> _enqueue(Future<void> Function() action) async {
    final previous = _operation;
    final done = Completer<void>();
    _operation = done.future;
    try {
      if (previous != null) await previous;
      await action();
    } finally {
      done.complete();
      if (identical(_operation, done.future)) _operation = null;
    }
  }

  void _start({bool allowPermissionRequest = true}) {
    final generation = _generation;
    bool isCurrent() => generation == _generation && _canUseCamera;
    _enqueue(() async {
      if (!isCurrent() ||
          (!allowPermissionRequest && !_camera.value.hasCameraPermission)) {
        return;
      }
      _attemptedStart = true;
      if (_startFailed) setState(() => _startFailed = false);
      _acceptFrames = true;
      try {
        await _camera.start();
      } catch (_) {
        if (isCurrent()) {
          _acceptFrames = false;
          setState(() => _startFailed = true);
        }
      }
    });
  }

  void _stop() {
    _generation++;
    _acceptFrames = false;
    _enqueue(() async {
      try {
        await _camera.stop();
      } catch (_) {
        // The platform may have released the camera during suspension.
      }
    });
  }

  void _toggleTorch() {
    final generation = _generation;
    _enqueue(() async {
      if (generation != _generation || !_canUseCamera || !_acceptFrames) return;
      try {
        await _camera.toggleTorch();
      } catch (_) {
        if (generation == _generation && _canUseCamera) {
          setState(() => _cameraNotice = 'El feneri kullanılamadı.');
        }
      }
    });
  }

  Future<void> _openSettings() async {
    _returningFromSettings = true;
    try {
      if (await Geolocator.openAppSettings()) return;
    } catch (_) {
      // If the system does not offer a shortcut, give manual instructions.
    }
    _returningFromSettings = false;
    if (_canUseCamera) {
      setState(
        () => _cameraNotice =
            'Cihaz ayarlarından YardımAğı için kamera iznini açın.',
      );
    }
  }

  void _detect(BarcodeCapture capture) {
    if (!_acceptFrames || !_canUseCamera || !_camera.value.isRunning) return;
    final token = capture.barcodes
        .map((barcode) => barcode.rawValue)
        .nonNulls
        .firstOrNull;
    if (token == null) return;
    _received = true;
    widget.onCode(token);
  }

  @override
  void dispose() {
    _disposed = true;
    _acceptFrames = false;
    WidgetsBinding.instance.removeObserver(this);
    _enqueue(() async {
      try {
        await _camera.dispose();
      } catch (_) {
        // The native session may already have been released.
      }
    });
    super.dispose();
  }

  Widget _cameraError({bool denied = false}) => Padding(
    padding: const EdgeInsets.all(AppSpace.md),
    child: Center(
      child: SingleChildScrollView(
        child: AppStatePanel(
          title: denied ? 'Kamera izni gerekli' : 'Kamera kullanılamıyor',
          icon: denied
              ? Icons.no_photography_outlined
              : Icons.videocam_off_outlined,
          description: denied
              ? 'QR kodunu okutmak için YardımAğı’nın kamera iznini açın.'
              : 'Cihazın kamerasını kontrol edip tekrar deneyin.',
          action: Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpace.sm,
            children: [
              if (denied)
                TextButton(
                  onPressed: _openSettings,
                  child: const Text('Ayarları Aç'),
                ),
              TextButton(onPressed: _start, child: const Text('Tekrar Dene')),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpace.md,
    children: [
      LayoutBuilder(
        builder: (context, constraints) {
          final side = math.min(400.0, constraints.maxWidth);
          final window = Rect.fromCenter(
            center: Offset(side / 2, side / 2),
            width: side * .72,
            height: side * .72,
          );
          return Align(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.card),
              child: SizedBox.square(
                dimension: side,
                child: MobileScanner(
                  controller: _camera,
                  scanWindow: window,
                  onDetect: _detect,
                  placeholderBuilder: (_) => _startFailed
                      ? _cameraError()
                      : const Center(
                          child: CircularProgressIndicator(
                            semanticsLabel: 'Kamera açılıyor',
                          ),
                        ),
                  errorBuilder: (_, error) => _cameraError(
                    denied:
                        error.errorCode ==
                        MobileScannerErrorCode.permissionDenied,
                  ),
                  overlayBuilder: (context, _) => IgnorePointer(
                    child: ScanWindowOverlay(
                      controller: _camera,
                      scanWindow: window,
                      borderColor: AppPalette.mint,
                      borderWidth: 3,
                      borderRadius: BorderRadius.circular(AppRadius.card),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
      if (_cameraNotice case final notice?)
        AppNotice(
          notice,
          icon: Icons.info_outline_rounded,
          tone: AppStatusTone.warning,
        ),
      ValueListenableBuilder<MobileScannerState>(
        valueListenable: _camera,
        builder: (context, camera, _) {
          if (!camera.isRunning ||
              camera.torchState == TorchState.unavailable) {
            return const SizedBox.shrink();
          }
          final on = camera.torchState == TorchState.on;
          return Align(
            child: OutlinedButton.icon(
              onPressed: _toggleTorch,
              icon: Icon(
                on ? Icons.flashlight_off_rounded : Icons.flashlight_on_rounded,
              ),
              label: Text(on ? 'El Fenerini Kapat' : 'El Fenerini Aç'),
            ),
          );
        },
      ),
    ],
  );
}
