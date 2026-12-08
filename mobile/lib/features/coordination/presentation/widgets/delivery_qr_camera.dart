import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';

final deliveryQrCameraProvider =
    Provider<Widget Function(ValueChanged<String>)>(
      (_) =>
          (onCode) => DeliveryQrCamera(onCode: onCode),
    );

class DeliveryQrCamera extends StatefulWidget {
  const DeliveryQrCamera({super.key, required this.onCode});

  final ValueChanged<String> onCode;

  @override
  State<DeliveryQrCamera> createState() => _DeliveryQrCameraState();
}

class _DeliveryQrCameraState extends State<DeliveryQrCamera>
    with WidgetsBindingObserver {
  final _camera = MobileScannerController(
    autoStart: false,
    formats: const [BarcodeFormat.qrCode],
  );
  bool _foreground = true;
  bool _starting = false;
  bool _returningFromSettings = false;
  bool _received = false;
  bool _startFailed = false;
  String? _cameraNotice;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_start()));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _foreground = true;
      if (_camera.value.hasCameraPermission || _returningFromSettings) {
        _returningFromSettings = false;
        unawaited(_start());
      }
    } else if ((state == AppLifecycleState.inactive &&
            _camera.value.isRunning) ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _foreground = false;
      unawaited(_stop());
    }
  }

  Future<void> _start() async {
    if (!mounted || !_foreground || _starting || _received) return;
    _starting = true;
    if (_startFailed) setState(() => _startFailed = false);
    try {
      await _camera.start();
    } catch (_) {
      if (mounted) setState(() => _startFailed = true);
    } finally {
      _starting = false;
      if (mounted && !_foreground) await _stop();
    }
  }

  Future<void> _stop() async {
    try {
      await _camera.stop();
    } catch (_) {
      // A platform pause or disposal may already have released the camera.
    }
  }

  Future<void> _toggleTorch() async {
    try {
      await _camera.toggleTorch();
    } catch (_) {
      if (mounted) setState(() => _cameraNotice = 'El feneri kullanılamadı.');
    }
  }

  Future<void> _openSettings() async {
    _returningFromSettings = true;
    try {
      if (await Geolocator.openAppSettings()) return;
    } catch (_) {
      // If the system does not offer a shortcut, give manual instructions.
    }
    _returningFromSettings = false;
    if (mounted) {
      setState(
        () => _cameraNotice =
            'Cihaz ayarlarından YardımAğı için kamera iznini açın.',
      );
    }
  }

  void _detect(BarcodeCapture capture) {
    if (!_foreground || _received) return;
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
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_camera.dispose());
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
              ? 'Paket kodunu okutmak için YardımAğı’nın kamera iznini açın.'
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
