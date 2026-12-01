import 'package:flutter/material.dart';

import '../../data/work_item.dart';

class WorkCard extends StatelessWidget {
  const WorkCard({super.key, required this.item, required this.isTask});

  final WorkItem item;
  final bool isTask;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final urgent = item.urgency == 'HIGH' || item.urgency == 'CRITICAL';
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
    final address = item.address?.trim();
    final destination = address != null && address.isNotEmpty
        ? address
        : item.latitude != null && item.longitude != null
        ? '${item.latitude}, ${item.longitude}'
        : 'Adres belirtilmemiş';
    final date = item.createdAt?.toLocal();

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              children: [
                Chip(
                  label: Text('Aciliyet: $urgency'),
                  backgroundColor: urgent
                      ? colors.errorContainer
                      : colors.secondaryContainer,
                  labelStyle: TextStyle(
                    color: urgent
                        ? colors.onErrorContainer
                        : colors.onSecondaryContainer,
                  ),
                ),
                if (status != null) Chip(label: Text(status)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              isTask ? 'Teslimat noktası: $destination' : destination,
              style: theme.textTheme.titleMedium,
            ),
            if (item.center case final center?) Text('Merkez: $center'),
            if (item.supplies.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('İhtiyaç kalemleri', style: theme.textTheme.titleSmall),
              for (final supply in item.supplies)
                Text(
                  '${supply.name} · ${supply.quantity} ${supply.unit ?? ''}'
                      .trimRight(),
                ),
            ],
            if (!isTask && date != null) ...[
              const SizedBox(height: 12),
              Text(
                'Oluşturulma: ${_dateLabel(date)}',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _dateLabel(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(date.day)}.${two(date.month)}.${date.year} '
        '${two(date.hour)}:${two(date.minute)}';
  }
}
