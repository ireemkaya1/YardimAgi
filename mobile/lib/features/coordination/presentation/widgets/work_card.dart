import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../data/request_detail.dart';
import '../../data/work_item.dart';
import 'work_status.dart';

class WorkCard extends StatelessWidget {
  const WorkCard({
    super.key,
    required this.item,
    required this.isTask,
    this.onTap,
  });

  final WorkItem item;
  final bool isTask;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final urgency = switch (item.urgency) {
      'LOW' => 'Düşük',
      'MEDIUM' => 'Orta',
      'HIGH' => 'Yüksek',
      'CRITICAL' => 'Kritik',
      _ => 'Belirtilmemiş',
    };
    final status = RequestStatus.fromCode(item.status);
    final address = item.address?.trim();
    final destination = address != null && address.isNotEmpty
        ? address
        : item.latitude != null && item.longitude != null
        ? '${item.latitude}, ${item.longitude}'
        : 'Adres belirtilmemiş';
    final date = item.createdAt;

    final content = Padding(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpace.sm,
            children: [
              WorkStatusBadge('Aciliyet: $urgency', urgencyTone(item.urgency)),
              if (status != null)
                WorkStatusBadge(status.label, requestStatusTone(status)),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Row(
            children: [
              Expanded(
                child: Text(
                  isTask ? 'Teslimat noktası: $destination' : destination,
                  style: theme.textTheme.titleLarge,
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: AppSpace.sm),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppPalette.emerald,
                ),
              ],
            ],
          ),
          if (item.center case final center?) ...[
            const SizedBox(height: AppSpace.xs),
            Text(
              'Merkez: $center',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppPalette.muted,
              ),
            ),
          ],
          if (item.supplies.isNotEmpty) ...[
            const SizedBox(height: AppSpace.sm),
            const Divider(),
            Text('İhtiyaç kalemleri', style: theme.textTheme.titleSmall),
            const SizedBox(height: AppSpace.xs),
            for (final supply in item.supplies)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.xs),
                child: Text(
                  '${supply.name} · ${supply.quantity} ${supply.unit ?? ''}'
                      .trimRight(),
                  style: theme.textTheme.bodyMedium,
                ),
              ),
          ],
          if (!isTask && date != null) ...[
            const SizedBox(height: AppSpace.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.schedule_rounded,
                  size: 16,
                  color: AppPalette.muted,
                ),
                const SizedBox(width: AppSpace.xs),
                Expanded(
                  child: Text(
                    'Oluşturulma: ${workDateLabel(date)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppPalette.muted,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpace.md),
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }
}
