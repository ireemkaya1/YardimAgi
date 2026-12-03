import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../data/volunteer_task.dart';
import 'work_status.dart';

class WorkCard extends StatelessWidget {
  const WorkCard({super.key, required this.item});

  final VolunteerTask item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final urgency = item.urgency;
    final status = item.status;
    final address = item.address?.trim();
    final destination = address != null && address.isNotEmpty
        ? address
        : item.latitude != null && item.longitude != null
        ? '${item.latitude}, ${item.longitude}'
        : 'Adres belirtilmemiş';

    final content = Padding(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpace.sm,
            children: [
              WorkStatusBadge(
                'Aciliyet: ${urgency?.label ?? 'Belirtilmemiş'}',
                urgencyTone(urgency?.code),
              ),
              if (status != null)
                WorkStatusBadge(status.label, AppStatusTone.info),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Text(
            'Teslimat noktası: $destination',
            style: theme.textTheme.titleLarge,
          ),
          if (item.centerName case final center?) ...[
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
        ],
      ),
    );
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpace.md),
      clipBehavior: Clip.antiAlias,
      child: content,
    );
  }
}
