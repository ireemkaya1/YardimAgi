import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../data/work_item.dart';

class WorkCard extends StatelessWidget {
  const WorkCard({super.key, required this.item, required this.isTask});

  final WorkItem item;
  final bool isTask;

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
    final status = switch (item.status) {
      'OPEN' => 'Açık',
      'MATCHED' => 'Eşleşti',
      'ASSIGNED' => 'Atandı',
      'PREPARING' => 'Hazırlanıyor',
      'IN_TRANSIT' => 'Yolda',
      'DELIVERED' => 'Teslim edildi',
      'CANCELLED' => 'İptal edildi',
      _ => null,
    };
    final urgencyTone = switch (item.urgency) {
      'CRITICAL' => AppStatusTone.critical,
      'HIGH' => AppStatusTone.warning,
      'MEDIUM' => AppStatusTone.info,
      _ => AppStatusTone.neutral,
    };
    final statusTone = switch (item.status) {
      'OPEN' || 'DELIVERED' => AppStatusTone.positive,
      'MATCHED' ||
      'ASSIGNED' ||
      'PREPARING' ||
      'IN_TRANSIT' => AppStatusTone.info,
      _ => AppStatusTone.neutral,
    };
    final address = item.address?.trim();
    final destination = address != null && address.isNotEmpty
        ? address
        : item.latitude != null && item.longitude != null
        ? '${item.latitude}, ${item.longitude}'
        : 'Adres belirtilmemiş';
    final date = item.createdAt?.toLocal();

    return Card(
      margin: const EdgeInsets.only(bottom: AppSpace.md),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: AppSpace.sm,
              children: [
                _statusChip(context, 'Aciliyet: $urgency', urgencyTone),
                if (status != null) _statusChip(context, status, statusTone),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              isTask ? 'Teslimat noktası: $destination' : destination,
              style: theme.textTheme.titleLarge,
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
                      'Oluşturulma: ${_dateLabel(date)}',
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
      ),
    );
  }

  Widget _statusChip(BuildContext context, String label, AppStatusTone tone) =>
      Chip(
        label: Text(label),
        backgroundColor: tone.background,
        labelStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: tone.foreground,
          fontWeight: FontWeight.w700,
        ),
        visualDensity: VisualDensity.compact,
      );

  String _dateLabel(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(date.day)}.${two(date.month)}.${date.year} '
        '${two(date.hour)}:${two(date.minute)}';
  }
}
