import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../../auth/presentation/auth_controller.dart';
import '../../data/request_creation.dart';
import '../../data/request_detail.dart';
import '../../data/work_item.dart';
import '../../data/work_repository.dart';
import '../request_list_filters.dart';
import '../widgets/dashboard_request_group.dart';
import '../work_providers.dart';

class AttendantHomeScreen extends ConsumerWidget {
  const AttendantHomeScreen({
    super.key,
    required this.onViewRequests,
    required this.onOpenRequest,
    required this.onScanDelivery,
  });

  final ValueChanged<RequestListShortcut> onViewRequests;
  final ValueChanged<int> onOpenRequest;
  final VoidCallback onScanDelivery;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(
      authControllerProvider.select((state) => state.user?.name.trim()),
    );
    final type = Theme.of(context).textTheme;
    final open = workFeedProvider(WorkFeed.openRequests);
    final personal = workFeedProvider(WorkFeed.myRequests);
    final openFeed = ref.watch(open);
    final personalFeed = ref.watch(personal);
    final active = openFeed.whenData(_activeRequests);
    final own = personalFeed.whenData(_activeRequests);
    final reachedLimit =
        (openFeed.value?.length ?? 0) >= 50 ||
        (personalFeed.value?.length ?? 0) >= 50;
    final priorities = active.whenData(
      (items) => items.where(_isPriority).toList()..sort(_comparePriority),
    );
    final recent = own.whenData((items) => [...items]..sort(_compareRecent));

    return AppContent(
      child: RefreshIndicator(
        semanticsLabel: 'Ana sayfayı yenile',
        onRefresh: () async {
          await Future.wait([
            ref
                .refresh(open.future)
                .then<void>((_) {}, onError: (Object _, StackTrace _) {}),
            ref
                .refresh(personal.future)
                .then<void>((_) {}, onError: (Object _, StackTrace _) {}),
          ]);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            AppSpace.md,
            AppSpace.lg,
            AppSpace.md,
            AppSpace.md,
          ),
          children: [
            Semantics(
              header: true,
              child: Text('Hoş geldiniz', style: type.titleMedium),
            ),
            if (name != null && name.isNotEmpty) ...[
              const SizedBox(height: AppSpace.xs),
              Text(
                name,
                style: type.bodyMedium?.copyWith(color: AppPalette.muted),
              ),
            ],
            const SizedBox(height: AppSpace.md),
            _SummaryRow(
              first: _SummaryCard(
                shortcut: RequestListShortcut.open,
                title: 'Açık Talepler',
                icon: Icons.fact_check_outlined,
                tone: AppStatusTone.positive,
                count: active.whenData((items) => items.length),
                onTap: onViewRequests,
              ),
              second: _SummaryCard(
                shortcut: RequestListShortcut.critical,
                title: 'Kritik Talepler',
                icon: Icons.warning_amber_rounded,
                tone: AppStatusTone.critical,
                count: active.whenData(
                  (items) => items.where(_isCritical).length,
                ),
                onTap: onViewRequests,
              ),
            ),
            const SizedBox(height: AppSpace.xs),
            _SummaryRow(
              first: _SummaryCard(
                shortcut: RequestListShortcut.personal,
                title: 'Benim Taleplerim',
                icon: Icons.person_outline_rounded,
                tone: AppStatusTone.positive,
                count: own.whenData((items) => items.length),
                onTap: onViewRequests,
              ),
              second: _SummaryCard(
                shortcut: RequestListShortcut.matched,
                title: 'Eşleşen Talepler',
                icon: Icons.sync_alt_rounded,
                tone: AppStatusTone.info,
                count: active.whenData(
                  (items) => items
                      .where(
                        (item) => item.status == RequestStatus.matched.code,
                      )
                      .length,
                ),
                onTap: onViewRequests,
              ),
            ),
            if (reachedLimit) ...[
              const SizedBox(height: AppSpace.sm),
              Text(
                'Sayılar yüklenen talepleri gösterir (liste başına en fazla 50).',
                style: type.bodySmall?.copyWith(color: AppPalette.muted),
              ),
            ],
            const SizedBox(height: AppSpace.sm),
            DashboardRequestGroup(
              title: 'Öncelikli Talepler',
              requests: priorities,
              emptyLabel: 'Öncelikli talep bulunmuyor.',
              showUrgency: true,
              onViewAll: () => onViewRequests(RequestListShortcut.open),
              onOpenRequest: onOpenRequest,
              onRetry: () => ref.invalidate(open),
            ),
            const SizedBox(height: AppSpace.sm),
            DashboardRequestGroup(
              title: 'Son Oluşturduğum Talepler',
              requests: recent,
              emptyLabel: 'Aktif kişisel talep bulunmuyor.',
              showUrgency: false,
              onViewAll: () => onViewRequests(RequestListShortcut.personal),
              onOpenRequest: onOpenRequest,
              onRetry: () => ref.invalidate(personal),
            ),
            const SizedBox(height: AppSpace.md),
            OutlinedButton.icon(
              onPressed: onScanDelivery,
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: const Text('Teslimat QR Kodunu Okut'),
            ),
          ],
        ),
      ),
    );
  }
}

List<WorkItem> _activeRequests(List<WorkItem> items) =>
    items.where(isActiveRequest).toList();

bool _isCritical(WorkItem item) => item.urgency == RequestUrgency.critical.code;

bool _isPriority(WorkItem item) =>
    _isCritical(item) || item.urgency == RequestUrgency.high.code;

int _comparePriority(WorkItem a, WorkItem b) {
  if (a.urgency != b.urgency) return _isCritical(a) ? -1 : 1;
  return _compareDate(a, b);
}

int _compareRecent(WorkItem a, WorkItem b) => _compareDate(a, b, newest: true);

int _compareDate(WorkItem a, WorkItem b, {bool newest = false}) {
  final left = a.createdAt;
  final right = b.createdAt;
  if (left == null && right != null) return 1;
  if (left != null && right == null) return -1;
  if (left != null && right != null) {
    final result = newest ? right.compareTo(left) : left.compareTo(right);
    if (result != 0) return result;
  }
  return (a.requestId ?? 0).compareTo(b.requestId ?? 0);
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.first, required this.second});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: first),
        const SizedBox(width: AppSpace.sm),
        Expanded(child: second),
      ],
    ),
  );
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.shortcut,
    required this.title,
    required this.icon,
    required this.tone,
    required this.count,
    required this.onTap,
  });

  final RequestListShortcut shortcut;
  final String title;
  final IconData icon;
  final AppStatusTone tone;
  final AsyncValue<int> count;
  final ValueChanged<RequestListShortcut> onTap;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final numberStyle = type.headlineSmall?.copyWith(
      fontSize: 22,
      height: 1.05,
      color: tone == AppStatusTone.critical ? tone.foreground : AppPalette.ink,
    );
    return Material(
      color: Color.lerp(tone.background, Colors.white, 0.32),
      borderRadius: BorderRadius.circular(AppRadius.field),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey(shortcut),
        onTap: () => onTap(shortcut),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.md,
              vertical: 6,
            ),
            child: Row(
              children: [
                AppIconTile(
                  icon,
                  background: tone.background,
                  foreground: tone.foreground,
                  size: 36,
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: type.titleSmall?.copyWith(
                          height: 1.15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: AppSpace.xs),
                      count.when(
                        data: (value) => Text('$value', style: numberStyle),
                        error: (_, _) => Text(
                          '—',
                          style: numberStyle,
                          semanticsLabel: 'Sayı yüklenemedi',
                        ),
                        loading: () => SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: tone.foreground,
                            semanticsLabel: 'Sayı yükleniyor',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
