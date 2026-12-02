import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../../auth/domain/auth_user.dart';
import '../../../auth/presentation/auth_controller.dart';
import '../../data/work_repository.dart';
import '../work_providers.dart';

class WorkHomeScreen extends ConsumerWidget {
  const WorkHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).user;
    if (user == null) return const SizedBox.shrink();
    final attendant = user.role == UserRole.attendant;
    final type = Theme.of(context).textTheme;
    return AppContent(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.page,
          AppSpace.lg,
          AppSpace.page,
          AppSpace.page,
        ),
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpace.page),
            decoration: BoxDecoration(
              color: AppPalette.mint,
              borderRadius: BorderRadius.circular(AppRadius.card),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.role.label,
                  style: type.labelLarge?.copyWith(color: AppPalette.emerald),
                ),
                const SizedBox(height: AppSpace.sm),
                Text(user.name, style: type.headlineMedium),
                if (attendant && user.center != null) ...[
                  const SizedBox(height: AppSpace.sm),
                  Text(
                    'Merkez: ${user.center}',
                    style: type.bodyMedium?.copyWith(color: AppPalette.muted),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpace.xl),
          Text(
            attendant ? 'Talep durumu' : 'Görev durumu',
            style: type.titleLarge,
          ),
          const SizedBox(height: AppSpace.md),
          Card(
            child: Column(
              children: [
                if (attendant)
                  const _Summary(
                    feed: WorkFeed.openRequests,
                    title: 'Açık talepler',
                    unit: 'listelenen talep',
                    icon: Icons.list_alt_rounded,
                  )
                else ...[
                  const _Summary(
                    feed: WorkFeed.availableTasks,
                    title: 'Uygun görevler',
                    unit: 'görev',
                    icon: Icons.assignment_outlined,
                  ),
                  const Divider(
                    height: 1,
                    indent: AppSpace.lg,
                    endIndent: AppSpace.lg,
                  ),
                  const _Summary(
                    feed: WorkFeed.myTasks,
                    title: 'Aktif görevlerim',
                    unit: 'görev',
                    icon: Icons.local_shipping_outlined,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpace.lg),
          FilledButton.icon(
            onPressed: () => context.goNamed(attendant ? 'requests' : 'tasks'),
            icon: const Icon(Icons.arrow_forward_rounded),
            iconAlignment: IconAlignment.end,
            label: Text(attendant ? 'Talepleri Gör' : 'Görevleri Gör'),
          ),
        ],
      ),
    );
  }
}

class _Summary extends ConsumerWidget {
  const _Summary({
    required this.feed,
    required this.title,
    required this.unit,
    required this.icon,
  });

  final WorkFeed feed;
  final String title;
  final String unit;
  final IconData icon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(workFeedProvider(feed));
    final type = Theme.of(context).textTheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpace.lg,
        vertical: AppSpace.sm,
      ),
      leading: AppIconTile(icon),
      title: Text(title, style: type.titleSmall),
      subtitle: result.when(
        data: (items) => Text(
          '${items.length} $unit',
          style: type.titleMedium?.copyWith(color: AppPalette.emerald),
        ),
        loading: () => const Text('Yükleniyor…'),
        error: (_, _) => const Text('Özet yüklenemedi.'),
      ),
      trailing: result.hasError
          ? IconButton(
              tooltip: 'Tekrar Dene',
              onPressed: () => ref.invalidate(workFeedProvider(feed)),
              icon: const Icon(Icons.refresh),
            )
          : null,
    );
  }
}
