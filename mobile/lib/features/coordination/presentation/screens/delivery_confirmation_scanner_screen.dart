import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/delivery_confirmation_repository.dart';
import '../delivery_confirmation_controller.dart';
import '../widgets/delivery_qr_camera.dart';
import '../widgets/delivery_qr_page.dart';
import 'delivery_confirmation_result_screen.dart';

class DeliveryConfirmationScannerScreen extends ConsumerWidget {
  const DeliveryConfirmationScannerScreen({super.key, required this.target});

  final DeliveryConfirmationTarget target;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attendant = ref.watch(deliveryConfirmationAttendantProvider);
    final accessProvider = deliveryConfirmationTargetProvider(target.requestId);
    final access = ref.watch(accessProvider);
    final current = access.asData?.value;
    final stateProvider = deliveryConfirmationProvider(target.requestId);
    final confirmation = ref.watch(stateProvider);
    final receipt = confirmation.asData?.value;
    final busy = attendant != null && confirmation.isLoading;
    final authorized =
        attendant != null &&
        current?.deliveryId == target.deliveryId &&
        current?.requestId == target.requestId;
    void back() => Navigator.of(context).pop();

    if (attendant != null &&
        receipt?.deliveryId == target.deliveryId &&
        receipt?.requestId == target.requestId) {
      return DeliveryConfirmationResultScreen(receipt: receipt, onBack: back);
    }

    return PopScope(
      canPop: !busy,
      child: DeliveryQrPage(
        title: 'Teslimatı Doğrula',
        onBack: busy ? null : back,
        children: [
          if (busy)
            const AppStatePanel(title: 'Teslimat doğrulanıyor…', loading: true)
          else if (access.isLoading && attendant != null)
            const AppStatePanel(
              title: 'Teslimat yetkisi kontrol ediliyor…',
              loading: true,
            )
          else if (access.hasError && attendant != null)
            AppStatePanel(
              title: 'Teslimat yetkisi kontrol edilemedi.',
              icon: Icons.cloud_off_outlined,
              action: OutlinedButton(
                onPressed: () => ref.invalidate(accessProvider),
                child: const Text('Tekrar Dene'),
              ),
            )
          else if (!authorized || receipt != null)
            const AppStatePanel(
              title: 'Bu teslimat için QR doğrulaması kullanılamıyor.',
              icon: Icons.lock_outline_rounded,
            )
          else if (confirmation.error
              case final DeliveryConfirmationIssue issue)
            AppStatePanel(
              title: 'Teslimat doğrulanamadı.',
              description: issue.message,
              icon: Icons.info_outline_rounded,
              action: issue == DeliveryConfirmationIssue.invalidCode
                  ? OutlinedButton(
                      onPressed: () =>
                          ref.read(stateProvider.notifier).scanAgain(),
                      child: const Text('Yeniden Okut'),
                    )
                  : null,
            )
          else ...[
            const AppNotice(
              'Teslimat noktasında gönüllünün gösterdiği teslimat QR kodunu çerçevenin içine alın.',
              icon: Icons.qr_code_scanner_rounded,
              tone: AppStatusTone.info,
            ),
            ref.watch(deliveryQrCameraProvider)((raw) {
              if (context.mounted) {
                ref.read(stateProvider.notifier).scan(target, raw);
              }
            }),
          ],
        ],
      ),
    );
  }
}
