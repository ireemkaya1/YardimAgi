import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/request_creation.dart';
import '../../data/request_detail.dart';
import '../../data/work_item.dart';
import '../request_list_filters.dart';
import 'work_status.dart';

class DashboardRequestGroup extends StatelessWidget {
  const DashboardRequestGroup({
    super.key,
    required this.title,
    required this.requests,
    required this.emptyLabel,
    required this.showUrgency,
    required this.onViewAll,
    required this.onOpenRequest,
    required this.onRetry,
  });

  final String title;
  final AsyncValue<List<WorkItem>> requests;
  final String emptyLabel;
  final bool showUrgency;
  final VoidCallback onViewAll;
  final ValueChanged<int> onOpenRequest;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: AppSpace.xs),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: type.titleMedium?.copyWith(
                      fontSize: 17,
                      height: 1.2,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 122),
                child: TextButton(
                  onPressed: onViewAll,
                  style: TextButton.styleFrom(
                    foregroundColor: AppPalette.emerald,
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.only(left: AppSpace.xs),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text('Tümünü Gör', textAlign: TextAlign.end),
                      ),
                      Icon(Icons.chevron_right_rounded, size: 18),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Card(
          color: Colors.white,
          shape: AppTheme.cardShape.copyWith(
            borderRadius: BorderRadius.circular(AppRadius.field),
          ),
          clipBehavior: Clip.antiAlias,
          child: requests.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(AppSpace.lg),
              child: AppStatePanel(title: 'Talepler yükleniyor', loading: true),
            ),
            error: (_, _) => Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: AppStatePanel(
                title: 'Talepler yüklenemedi.',
                icon: Icons.cloud_off_outlined,
                action: TextButton(
                  onPressed: onRetry,
                  child: const Text('Tekrar Dene'),
                ),
              ),
            ),
            data: (items) => items.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(AppSpace.lg),
                    child: Text(
                      emptyLabel,
                      style: type.bodyMedium?.copyWith(color: AppPalette.muted),
                    ),
                  )
                : Column(
                    children: [
                      for (final (index, item) in items.take(2).indexed) ...[
                        if (index > 0) const Divider(height: 1, indent: 62),
                        _RequestPreview(
                          item: item,
                          showUrgency: showUrgency,
                          onOpenRequest: onOpenRequest,
                        ),
                      ],
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _RequestPreview extends StatelessWidget {
  const _RequestPreview({
    required this.item,
    required this.showUrgency,
    required this.onOpenRequest,
  });

  final WorkItem item;
  final bool showUrgency;
  final ValueChanged<int> onOpenRequest;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final id = item.requestId;
    final address = item.address?.trim();
    final date = !showUrgency ? item.createdAt : null;
    final status = RequestStatus.fromCode(item.status);
    final urgency = RequestUrgency.values
        .where((urgency) => urgency.code == item.urgency)
        .firstOrNull;
    final label = showUrgency ? urgency?.label : status?.label;
    final tone = showUrgency
        ? urgencyTone(item.urgency)
        : requestStatusTone(status);
    final supplies = [
      for (final supply in item.supplies.take(2))
        '${supply.name} · ${supply.quantity} ${supply.unit ?? ''}'.trimRight(),
      if (item.supplies.length > 2) '+${item.supplies.length - 2} kalem',
    ].join('  •  ');

    return InkWell(
      onTap: id == null ? null : () => onOpenRequest(id),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md,
          vertical: AppSpace.sm,
        ),
        child: Row(
          children: [
            const AppIconTile(Icons.inventory_2_outlined, size: 36),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: AppSpace.sm,
                      runSpacing: AppSpace.xs,
                      children: [
                        if (id != null)
                          Text(
                            requestListId(id),
                            style: type.labelLarge?.copyWith(
                              color: AppPalette.emerald,
                              height: 1.15,
                            ),
                          ),
                        if (label != null)
                          DecoratedBox(
                            decoration: ShapeDecoration(
                              color: tone.background,
                              shape: const StadiumBorder(),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpace.sm,
                                vertical: 2,
                              ),
                              child: Text(
                                label,
                                style: type.labelMedium?.copyWith(
                                  color: tone.foreground,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    address == null || address.isEmpty
                        ? 'Adres belirtilmemiş'
                        : address,
                    style: type.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                  if (supplies.isNotEmpty || date != null) ...[
                    const SizedBox(height: AppSpace.xs),
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: AppSpace.md,
                        runSpacing: AppSpace.xs,
                        children: [
                          if (supplies.isNotEmpty)
                            _PreviewDetail(
                              Icons.inventory_2_outlined,
                              supplies,
                            ),
                          if (date != null)
                            _PreviewDetail(
                              Icons.schedule_rounded,
                              workDateLabel(date),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (id != null)
              const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AppPalette.emerald,
              ),
          ],
        ),
      ),
    );
  }
}

class _PreviewDetail extends StatelessWidget {
  const _PreviewDetail(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 14, color: AppPalette.muted),
      const SizedBox(width: AppSpace.xs),
      Flexible(
        child: Text(
          text,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.2),
        ),
      ),
    ],
  );
}
