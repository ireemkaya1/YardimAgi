import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../../auth/domain/auth_user.dart';
import '../../../auth/presentation/auth_controller.dart';
import '../../data/volunteer_task.dart';
import '../../data/work_repository.dart';
import '../pickup_qr_controller.dart';
import '../volunteer_leave_controller.dart';
import '../widgets/delivery_qr_camera.dart';
import '../widgets/delivery_qr_page.dart';
import '../work_providers.dart';

part 'dropoff_qr_screen.dart';

final _active = volunteerTasksProvider(VolunteerTaskFeed.active);
final _qrVolunteer = authControllerProvider.select(
  (auth) =>
      auth.status == AuthStatus.authenticated &&
          auth.user?.role == UserRole.volunteer
      ? auth.user
      : null,
);

VolunteerDeliveryStatus? _deliveryStatus(List<VolunteerTask>? tasks, int id) =>
    tasks?.where((task) => task.deliveryId == id).firstOrNull?.status;

class PickupQrScreen extends ConsumerWidget {
  const PickupQrScreen({
    super.key,
    required this.deliveryId,
    required this.onBack,
    required this.onVerified,
  });

  final int deliveryId;
  final VoidCallback onBack;
  final VoidCallback onVerified;

  Future<void> _run(
    BuildContext context,
    Future<PickupQrResult> Function() action,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await action();
    if (result == PickupQrResult.sessionExpired && messenger.mounted) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Oturum süreniz doldu. Lütfen tekrar giriş yapın.'),
        ),
      );
    }
    if (result == PickupQrResult.verified && context.mounted) onVerified();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final owner = ref.watch(_qrVolunteer);
    final route = ModalRoute.of(context);
    final active = ref.watch(_active);
    final scan = ref.watch(pickupQrProvider);
    final current = scan.deliveryId == deliveryId
        ? scan
        : const PickupQrState();
    final busy = current.busy;
    final status = _deliveryStatus(active.asData?.value, deliveryId);
    final token = ref.watch(dropoffQrTokenProvider(deliveryId));
    final leaving = ref.watch(
      volunteerLeaveProvider.select((leave) => leave.busy),
    );
    return PopScope(
      canPop: !busy,
      child: DeliveryQrPage(
        title: 'Paket QR Kodu',
        onBack: busy ? null : onBack,
        children: [
          if (busy)
            const AppStatePanel(
              title: 'Paket teslim alma durumu doğrulanıyor…',
              loading: true,
            )
          else if (token != null)
            FilledButton.icon(
              onPressed: onVerified,
              icon: const Icon(Icons.qr_code_2_rounded),
              label: const Text('Teslimat QR Kodunu Göster'),
            )
          else if (current.needsStatusCheck)
            AppStatePanel(
              title: 'Teslimat durumu doğrulanamadı',
              description: current.issue?.message,
              icon: Icons.info_outline_rounded,
              action: FilledButton(
                onPressed: () => _run(
                  context,
                  () => ref.read(pickupQrProvider.notifier).verify(deliveryId),
                ),
                child: const Text('Teslimat Durumunu Kontrol Et'),
              ),
            )
          else if (active.isLoading)
            const AppStatePanel(
              title: 'Görev durumu yükleniyor…',
              loading: true,
            )
          else if (active.hasError)
            _statusError(() => ref.invalidate(_active))
          else if (status == VolunteerDeliveryStatus.inTransit)
            _MissingDropoffQr(
              action: OutlinedButton(
                onPressed: onVerified,
                child: const Text('Teslimat QR Ekranına Geç'),
              ),
            )
          else if (status != VolunteerDeliveryStatus.preparing || leaving)
            const AppStatePanel(
              title: 'Bu görevde paket QR kodu okutulamıyor.',
              icon: Icons.info_outline_rounded,
              description:
                  'Paket hazırlandıktan sonra yardım merkezinin verdiği kodu okutabilirsiniz.',
            )
          else if (current.issue case final issue?)
            AppStatePanel(
              title: 'Paket QR kodu doğrulanamadı',
              description: issue.message,
              icon: Icons.info_outline_rounded,
              action: OutlinedButton(
                onPressed: () => ref
                    .read(pickupQrProvider.notifier)
                    .restartScanner(deliveryId),
                child: const Text('Yeniden Okut'),
              ),
            )
          else ...[
            const AppNotice(
              'Yardım merkezi görevlisinin verdiği paket QR kodunu çerçevenin içine alın.',
              icon: Icons.qr_code_scanner_rounded,
              tone: AppStatusTone.info,
            ),
            ref.watch(deliveryQrCameraProvider)((raw) {
              if (!context.mounted ||
                  route?.isCurrent == false ||
                  owner == null ||
                  !identical(owner, ref.read(_qrVolunteer))) {
                return;
              }
              _run(
                context,
                () => ref.read(pickupQrProvider.notifier).scan(deliveryId, raw),
              );
            }),
          ],
        ],
      ),
    );
  }
}

class _MissingDropoffQr extends StatelessWidget {
  const _MissingDropoffQr({this.issue, this.action});

  final DropoffQrIssue? issue;
  final Widget? action;

  @override
  Widget build(BuildContext context) => AppStatePanel(
    title: 'Teslimat QR kodu kullanılamıyor',
    description: issue?.message ?? dropoffQrUnavailable,
    icon: Icons.qr_code_2_rounded,
    action: action,
  );
}

Widget _statusError(VoidCallback retry) => AppStatePanel(
  title: 'Görev durumu yüklenemedi',
  icon: Icons.cloud_off_outlined,
  action: OutlinedButton(onPressed: retry, child: const Text('Tekrar Dene')),
);
