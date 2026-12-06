import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/volunteer_task.dart';
import '../request_list_filters.dart' show requestListId;
import 'volunteer_delivery_progress.dart';
import 'volunteer_task_details.dart';
import 'work_list_card_parts.dart';
import 'work_status.dart';

class VolunteerPersonalTaskDetails extends StatelessWidget {
  const VolunteerPersonalTaskDetails({
    super.key,
    required this.task,
    required this.location,
  });

  final VolunteerTask task;
  final VolunteerTaskLocation location;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final address = task.address?.trim();
    final status = task.status;
    final urgency = task.urgency;
    final statusTone = switch (status) {
      VolunteerDeliveryStatus.assigned ||
      VolunteerDeliveryStatus.delivered => AppStatusTone.positive,
      VolunteerDeliveryStatus.preparing ||
      VolunteerDeliveryStatus.inTransit => AppStatusTone.info,
      VolunteerDeliveryStatus.cancelled => AppStatusTone.warning,
      null => AppStatusTone.neutral,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.md,
      children: [
        Card(
          color: AppPalette.mint,
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AppIconTile(
                  Icons.assignment_outlined,
                  background: AppPalette.softMint,
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppSpace.xs,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          requestListId(task.requestId),
                          style: type.headlineSmall,
                        ),
                      ),
                      Wrap(
                        spacing: AppSpace.xs,
                        runSpacing: AppSpace.xs,
                        children: [
                          WorkListPill(
                            status?.label ?? 'Durum belirtilmemiş',
                            statusTone,
                          ),
                          if (urgency != null)
                            WorkListPill(
                              urgency.label,
                              urgencyTone(urgency.code),
                              semanticLabel: 'Aciliyet: ${urgency.label}',
                            ),
                        ],
                      ),
                      Text(
                        address == null || address.isEmpty
                            ? 'Adres belirtilmemiş'
                            : address,
                        style: type.titleSmall,
                      ),
                      WorkListFact(
                        icon: Icons.people_outline_rounded,
                        label: task.peopleNumber == null
                            ? 'Kişi sayısı belirtilmemiş'
                            : '${task.peopleNumber} kişi',
                        color: AppPalette.muted,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        VolunteerDeliveryProgress(task: task),
        location,
        VolunteerTaskSupplies(task: task),
        _DeliveryMetadata(task: task),
      ],
    );
  }
}

class _DeliveryMetadata extends StatelessWidget {
  const _DeliveryMetadata({required this.task});
  final VolunteerTask task;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final reason = task.cancelReason?.trim();
    final dates = [
      if (task.assignedAt case final date?) ('Atanma', date),
      if (task.preparedAt case final date?) ('Hazırlanma', date),
      if (task.pickedUpAt case final date?) ('Merkezden alım', date),
      if (task.deliveredAt case final date?) ('Teslim', date),
      if (task.cancelledAt case final date?) ('İptal', date),
    ];
    final cancelled = task.status == VolunteerDeliveryStatus.cancelled;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.sm,
      children: [
        Semantics(
          header: true,
          child: Text('Teslimat Bilgileri', style: type.titleLarge),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpace.sm,
              children: [
                if (dates.isEmpty)
                  const Text('Teslimat zamanı bilgisi bulunamadı.'),
                for (final (label, date) in dates)
                  WorkListFact(
                    icon: Icons.schedule_rounded,
                    label: '$label: ${workDateLabel(date)}',
                  ),
                if (cancelled && reason != null && reason.isNotEmpty) ...[
                  if (dates.isNotEmpty) const Divider(height: 1),
                  Text('İptal nedeni', style: type.titleSmall),
                  Text(reason),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
