import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../../auth/presentation/auth_controller.dart';
import '../../data/delivery_confirmation_repository.dart';
import '../delivery_confirmation_controller.dart';
import '../widgets/delivery_qr_camera.dart';
import '../widgets/delivery_qr_page.dart';
import 'delivery_confirmation_result_screen.dart';
import 'delivery_inspection_preview.dart';

class DeliveryConfirmationScannerScreen extends ConsumerWidget {
  const DeliveryConfirmationScannerScreen({super.key, required this._target})
    : _onBack = null,
      _onOpenRequest = null;

  const DeliveryConfirmationScannerScreen.general({
    super.key,
    required this._onBack,
    required this._onOpenRequest,
  }) : _target = null;

  final DeliveryConfirmationTarget? _target;
  final VoidCallback? _onBack;
  final ValueChanged<int>? _onOpenRequest;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attendant = ref.watch(deliveryConfirmationAttendantProvider);
    final repository = ref.watch(deliveryConfirmationRepositoryProvider);
    final target = _target;
    final access = target == null
        ? null
        : ref.watch(deliveryConfirmationTargetProvider(target.requestId));
    final provider = deliveryConfirmationProvider(target?.requestId);
    final confirmation = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final busy = attendant != null && confirmation.busy;
    final authorized =
        attendant != null &&
        repository != null &&
        (target == null || target.matches(access?.asData?.value));
    final back = _onBack ?? () => Navigator.of(context).pop();
    void openRequest(int requestId) {
      final open = _onOpenRequest;
      if (open == null) {
        back();
      } else {
        open(requestId);
      }
    }

    final receipt = confirmation.receipt;
    if (attendant != null && receipt != null) {
      return DeliveryConfirmationResultScreen(
        receipt: receipt,
        onBack: () => openRequest(receipt.requestId),
      );
    }

    final reviewId = confirmation.reviewRequestId;
    final inspection = confirmation.inspection;
    if (authorized && access?.isLoading != true && inspection != null) {
      return DeliveryInspectionPreview(
        inspection: inspection,
        onConfirm: () => controller.confirm(target),
        onCancel: () {
          controller.reset();
          back();
        },
      );
    }

    return PopScope(
      canPop: !busy,
      child: DeliveryQrPage(
        title: 'Teslimatı Doğrula',
        onBack: busy ? null : back,
        children: [
          if (busy)
            AppStatePanel(
              title: confirmation.stage == DeliveryConfirmationStage.inspecting
                  ? 'QR kodu inceleniyor…'
                  : 'Teslimat doğrulanıyor…',
              loading: true,
            )
          else if (attendant != null && reviewId != null)
            _failure(
              confirmation.issue!,
              OutlinedButton(
                onPressed: () => openRequest(reviewId),
                child: const Text('Teslimat Durumunu Kontrol Et'),
              ),
            )
          else if (access?.isLoading == true && attendant != null)
            const AppStatePanel(
              title: 'Teslimat bilgisi kontrol ediliyor…',
              loading: true,
            )
          else if (!authorized)
            const AppStatePanel(
              title: 'Bu teslimat için QR doğrulaması kullanılamıyor.',
              icon: Icons.lock_outline_rounded,
            )
          else if (confirmation.issue case final issue?)
            _failure(
              issue,
              OutlinedButton(
                onPressed: controller.reset,
                child: const Text('Yeniden Okut'),
              ),
            )
          else ...[
            const AppNotice(
              'Teslimat noktasında gönüllünün gösterdiği teslimat QR kodunu çerçevenin içine alın.',
              icon: Icons.qr_code_scanner_rounded,
              tone: AppStatusTone.info,
            ),
            _TokenEntry(
              onToken: (rawToken) => controller.scan(target, rawToken),
            ),
          ],
        ],
      ),
    );
  }

  Widget _failure(DeliveryConfirmationIssue issue, Widget action) =>
      AppStatePanel(
        title: 'Teslimat doğrulanamadı.',
        description: issue.message,
        icon: Icons.info_outline_rounded,
        action: action,
      );
}

class _TokenEntry extends ConsumerStatefulWidget {
  const _TokenEntry({required this.onToken});

  final ValueChanged<String> onToken;

  @override
  ConsumerState<_TokenEntry> createState() => _TokenEntryState();
}

class _TokenEntryState extends ConsumerState<_TokenEntry> {
  bool _manual = false;
  int _cameraGeneration = 0;
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.clear();
    _input.dispose();
    super.dispose();
  }

  void _submit() {
    final token = _input.text;
    _input.clear();
    FocusScope.of(context).unfocus();
    widget.onToken(token);
  }

  @override
  Widget build(BuildContext context) {
    final generation = _cameraGeneration;
    final owner = ref.read(authenticatedUserProvider);
    final route = ModalRoute.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.md,
      children: [
        OutlinedButton.icon(
          onPressed: () => setState(() {
            _input.clear();
            _manual = !_manual;
            _cameraGeneration++;
          }),
          icon: Icon(
            _manual ? Icons.qr_code_scanner_rounded : Icons.keyboard_outlined,
          ),
          label: Text(_manual ? 'Kameraya Dön' : 'QR Kodunu Elle Gir'),
        ),
        if (_manual) ...[
          TextField(
            controller: _input,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: const InputDecoration(labelText: 'Teslimat QR kodu'),
          ),
          FilledButton(
            onPressed: _submit,
            child: const Text('QR Kodunu İncele'),
          ),
        ] else
          ref.watch(deliveryQrCameraProvider)((raw) {
            if (mounted &&
                generation == _cameraGeneration &&
                (route?.isCurrent ?? true) &&
                identical(owner, ref.read(authenticatedUserProvider))) {
              widget.onToken(raw);
            }
          }),
      ],
    );
  }
}
