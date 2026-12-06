import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../../auth/domain/auth_user.dart';
import '../../../auth/presentation/auth_controller.dart';
import '../../data/request_creation.dart';
import '../../data/volunteer_task.dart';
import '../../data/work_repository.dart';
import '../widgets/volunteer_dashboard_cards.dart';
import '../work_providers.dart';

class VolunteerHomeScreen extends ConsumerWidget {
  const VolunteerHomeScreen({
    super.key,
    required this.onViewAvailable,
    required this.onOpenDelivery,
    required this.onOpenTask,
  });

  final VoidCallback onViewAvailable;
  final ValueChanged<int> onOpenDelivery;
  final ValueChanged<int> onOpenTask;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(
      authControllerProvider.select((state) => state.user),
    );
    if (user == null || user.role != UserRole.volunteer) {
      return const SizedBox.shrink();
    }
    final availableProvider = volunteerTasksProvider(
      VolunteerTaskFeed.available,
    );
    final activeProvider = volunteerTasksProvider(VolunteerTaskFeed.active);
    final historyProvider = volunteerTasksProvider(VolunteerTaskFeed.history);
    final available = ref.watch(availableProvider);
    final active = ref.watch(activeProvider);
    final history = ref
        .watch(historyProvider)
        .whenData((tasks) => volunteerCompletionCounts(tasks, DateTime.now()));
    final name = user.name.trim();
    final type = Theme.of(context).textTheme;

    return AppContent(
      child: RefreshIndicator(
        semanticsLabel: 'Ana sayfayı yenile',
        onRefresh: () async {
          await Future.wait<void>([
            for (final provider in [
              availableProvider,
              activeProvider,
              historyProvider,
            ])
              ref
                  .refresh(provider.future)
                  .then<void>((_) {}, onError: (Object _, StackTrace _) {}),
          ]);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            AppSpace.lg,
            AppSpace.lg,
            AppSpace.lg,
            AppSpace.xl,
          ),
          children: [
            Semantics(
              header: true,
              child: Text.rich(
                TextSpan(
                  text: name.isEmpty ? 'Merhaba' : 'Merhaba $name',
                  children: [
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: ExcludeSemantics(
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(
                            start: AppSpace.sm,
                          ),
                          child: Icon(
                            Icons.waving_hand_rounded,
                            size: 22,
                            color: Colors.amber.shade800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                style: type.headlineSmall,
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Chip(
                label: Text(user.role.label),
                avatar: const Icon(
                  Icons.person_outline_rounded,
                  color: AppPalette.emerald,
                  size: 18,
                ),
                labelStyle: type.labelLarge?.copyWith(
                  color: AppPalette.emerald,
                ),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            const SizedBox(height: AppSpace.lg),
            active.when(
              skipLoadingOnRefresh: false,
              data: (tasks) {
                final task = tasks
                    .where((task) => task.status?.isActive == true)
                    .firstOrNull;
                final deliveryId = task?.deliveryId;
                return task == null || deliveryId == null
                    ? _NoActiveTaskCard(onViewAvailable: onViewAvailable)
                    : VolunteerActiveTaskCard(
                        task: task,
                        onTap: () => onOpenDelivery(deliveryId),
                      );
              },
              loading: () => const _DashboardMessage(
                title: 'Aktif görev yükleniyor…',
                loading: true,
              ),
              error: (_, _) => _DashboardMessage(
                title: 'Aktif görev yüklenemedi.',
                action: _retry(() => ref.invalidate(activeProvider)),
              ),
            ),
            const SizedBox(height: AppSpace.md),
            _SummaryRow(
              first: _SummaryCard(
                title: 'Uygun Görevler',
                icon: Icons.inventory_2_outlined,
                count: available.whenData((tasks) => tasks.length),
                onTap: onViewAvailable,
              ),
              second: _SummaryCard(
                title: 'Kritik Görevler',
                icon: Icons.bolt_outlined,
                tone: AppStatusTone.critical,
                count: available.whenData(
                  (tasks) => tasks
                      .where((task) => task.urgency == RequestUrgency.critical)
                      .length,
                ),
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            _SummaryRow(
              first: _SummaryCard(
                title: 'Tamamlanan Görevler',
                icon: Icons.check_rounded,
                count: history.whenData((counts) => counts.total),
              ),
              second: _SummaryCard(
                title: 'Bu Ay Tamamlanan',
                icon: Icons.schedule_rounded,
                count: history.whenData((counts) => counts.thisMonth),
              ),
            ),
            if (history.hasError && !history.isLoading) ...[
              const SizedBox(height: AppSpace.sm),
              _DashboardMessage(
                title: 'Görev geçmişi yüklenemedi.',
                action: _retry(() => ref.invalidate(historyProvider)),
              ),
            ],
            const SizedBox(height: AppSpace.lg),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Semantics(
                    header: true,
                    child: Text('Öncelikli Görevler', style: type.titleLarge),
                  ),
                ),
                const SizedBox(width: AppSpace.xs),
                Flexible(
                  flex: 2,
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: onViewAvailable,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsetsDirectional.only(
                          start: AppSpace.sm,
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text('Tümünü Gör', textAlign: TextAlign.end),
                          ),
                          Icon(Icons.chevron_right_rounded),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.xs),
            ...available.when(
              skipLoadingOnRefresh: false,
              data: (tasks) => tasks.isEmpty
                  ? const [
                      _DashboardMessage(
                        title: 'Şu anda uygun görev bulunmuyor.',
                        icon: Icons.inventory_2_outlined,
                      ),
                    ]
                  : [
                      for (final task in tasks.take(2))
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpace.sm),
                          child: VolunteerTaskPreview(
                            task: task,
                            onTap: () => onOpenTask(task.requestId),
                          ),
                        ),
                    ],
              loading: () => const [
                _DashboardMessage(title: 'Görevler yükleniyor…', loading: true),
              ],
              error: (_, _) => [
                _DashboardMessage(
                  title: 'Görevler yüklenemedi.',
                  action: _retry(() => ref.invalidate(availableProvider)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _retry(VoidCallback onPressed) =>
      TextButton(onPressed: onPressed, child: const Text('Tekrar Dene'));
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.first, required this.second});

  final _SummaryCard first;
  final _SummaryCard second;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final cardWidth = (constraints.maxWidth - AppSpace.sm) / 2;
      final labelWidth =
          cardWidth - AppSpace.md * 2 - _SummaryCard.iconSize - AppSpace.sm;
      final stacked = labelWidth < MediaQuery.textScalerOf(context).scale(84);
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: first.buildCard(context, stacked: stacked)),
            const SizedBox(width: AppSpace.sm),
            Expanded(child: second.buildCard(context, stacked: stacked)),
          ],
        ),
      );
    },
  );
}

class _SummaryCard {
  const _SummaryCard({
    required this.title,
    required this.icon,
    required this.count,
    this.tone = AppStatusTone.positive,
    this.onTap,
  });

  static const iconSize = 36.0;
  final String title;
  final IconData icon;
  final AsyncValue<int> count;
  final AppStatusTone tone;
  final VoidCallback? onTap;

  Widget buildCard(BuildContext context, {required bool stacked}) {
    final type = Theme.of(context).textTheme;
    final tile = AppIconTile(
      icon,
      size: iconSize,
      background: tone.background,
      foreground: tone.foreground,
    );
    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(title, style: type.titleSmall?.copyWith(height: 1.15)),
        const SizedBox(height: AppSpace.xs),
        count.when(
          skipLoadingOnRefresh: false,
          data: (value) => Text('$value', style: type.headlineSmall),
          loading: () => const SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              semanticsLabel: 'Sayı yükleniyor',
            ),
          ),
          error: (_, _) => Text(
            'Yüklenemedi',
            style: type.bodySmall?.copyWith(color: AppPalette.muted),
          ),
        ),
      ],
    );
    final content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: 10,
      ),
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                tile,
                const SizedBox(height: AppSpace.sm),
                label,
              ],
            )
          : Row(
              children: [
                tile,
                const SizedBox(width: AppSpace.sm),
                Expanded(child: label),
              ],
            ),
    );
    return Card(
      key: ValueKey(title),
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }
}

class _NoActiveTaskCard extends StatelessWidget {
  const _NoActiveTaskCard({required this.onViewAvailable});

  final VoidCallback onViewAvailable;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.md,
        AppSpace.md,
        AppSpace.md,
        AppSpace.xs,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppIconTile(Icons.assignment_outlined),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Şu anda aktif göreviniz bulunmuyor.',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                TextButton(
                  onPressed: onViewAvailable,
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  child: const Text('Görevleri Gör'),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _DashboardMessage extends StatelessWidget {
  const _DashboardMessage({
    required this.title,
    this.icon,
    this.action,
    this.loading = false,
  });

  final String title;
  final IconData? icon;
  final Widget? action;
  final bool loading;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(
        vertical: AppSpace.sm,
        horizontal: AppSpace.lg,
      ),
      child: AppStatePanel(
        title: title,
        icon: icon,
        action: action,
        loading: loading,
      ),
    ),
  );
}
