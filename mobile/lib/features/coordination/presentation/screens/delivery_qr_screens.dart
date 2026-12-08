import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/volunteer_task.dart';
import '../../data/work_repository.dart';
import '../pickup_qr_controller.dart';
import '../volunteer_leave_controller.dart';
import '../widgets/delivery_qr_camera.dart';
import '../work_providers.dart';

final _active = volunteerTasksProvider(VolunteerTaskFeed.active);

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
      child: _DeliveryQrPage(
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
            const _MissingDropoffQr()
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
              if (!context.mounted) return;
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

class DropoffQrScreen extends ConsumerWidget {
  const DropoffQrScreen({
    super.key,
    required this.deliveryId,
    required this.onBack,
  });

  final int deliveryId;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(_active);
    final token = ref.watch(dropoffQrTokenProvider(deliveryId));
    return _DeliveryQrPage(
      title: 'Teslimat QR Kodu',
      onBack: onBack,
      onRefresh: active.isLoading ? null : () => ref.invalidate(_active),
      children: [
        if (active.isLoading)
          const AppStatePanel(title: 'Görev durumu yükleniyor…', loading: true)
        else if (active.hasError)
          _statusError(() => ref.invalidate(_active))
        else if (token == null)
          const _MissingDropoffQr()
        else ...[
          const AppNotice(
            'Teslimat noktasına ulaştığınızda bu QR kodunu teslimatı doğrulayacak görevliye gösterin.',
            icon: Icons.info_outline_rounded,
            tone: AppStatusTone.info,
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 300),
              child: Card(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.lg),
                  child: QrImageView(
                    data: token,
                    backgroundColor: Colors.white,
                    semanticsLabel: 'Teslimat doğrulama QR kodu',
                    errorStateBuilder: (_, _) => const _MissingDropoffQr(),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _MissingDropoffQr extends StatelessWidget {
  const _MissingDropoffQr();

  @override
  Widget build(BuildContext context) => const AppStatePanel(
    title: 'Teslimat QR kodu kullanılamıyor',
    description: dropoffQrUnavailable,
    icon: Icons.qr_code_2_rounded,
  );
}

Widget _statusError(VoidCallback retry) => AppStatePanel(
  title: 'Görev durumu yüklenemedi',
  icon: Icons.cloud_off_outlined,
  action: OutlinedButton(onPressed: retry, child: const Text('Tekrar Dene')),
);

class _DeliveryQrPage extends StatelessWidget {
  const _DeliveryQrPage({
    required this.title,
    required this.onBack,
    required this.children,
    this.onRefresh,
  });

  final String title;
  final VoidCallback? onBack;
  final List<Widget> children;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppPalette.canvas,
    appBar: AppBar(
      backgroundColor: Colors.white,
      foregroundColor: AppPalette.emerald,
      titleTextStyle: Theme.of(
        context,
      ).textTheme.titleLarge?.copyWith(color: AppPalette.emerald),
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      leading: IconButton(
        onPressed: onBack,
        tooltip: 'Geri',
        icon: const BackButtonIcon(),
      ),
      title: Text(title),
      actions: [
        if (onRefresh != null)
          IconButton(
            onPressed: onRefresh,
            tooltip: 'Teslimat durumunu yenile',
            icon: const Icon(Icons.refresh_rounded),
          ),
      ],
    ),
    body: SafeArea(
      top: false,
      child: AppContent(
        maxWidth: 480,
        child: ListView.separated(
          padding: const EdgeInsets.all(AppSpace.lg),
          itemCount: children.length,
          separatorBuilder: (_, _) => const SizedBox(height: AppSpace.lg),
          itemBuilder: (_, index) => children[index],
        ),
      ),
    ),
  );
}
