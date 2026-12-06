import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/volunteer_task.dart';
import '../request_list_filters.dart' show requestListId;
import 'work_list_card_parts.dart';
import 'work_status.dart';

class VolunteerTaskCard extends StatelessWidget {
  const VolunteerTaskCard({
    super.key,
    required this.task,
    this.onTap,
    this.volunteerDistanceKm,
  });

  final VolunteerTask task;
  final VoidCallback? onTap;
  final double? volunteerDistanceKm;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final address = task.address?.trim();
    final center = task.centerName?.trim();
    final status = task.status;
    final urgency = task.urgency;
    final distance = task.distanceKm;
    final timestamps = [
      if (task.assignedAt case final date?) ('Atanma', date),
      if (task.preparedAt case final date?) ('Hazırlanma', date),
      if (task.pickedUpAt case final date?) ('Merkezden alım', date),
      if (task.deliveredAt case final date?) ('Teslim', date),
      if (task.cancelledAt case final date?) ('İptal', date),
    ];

    final content = Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppIconTile(Icons.inventory_2_outlined, size: 52),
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
                      Text(
                        requestListId(task.requestId),
                        style: type.titleSmall?.copyWith(
                          color: AppPalette.emerald,
                        ),
                      ),
                      if (status != null)
                        WorkListPill(status.label, _statusTone(status))
                      else if (urgency != null)
                        WorkListPill(
                          urgency.label,
                          urgencyTone(urgency.code),
                          semanticLabel: 'Aciliyet: ${urgency.label}',
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpace.xs),
                Text(
                  address == null || address.isEmpty
                      ? 'Adres belirtilmemiş'
                      : address,
                  style: type.titleMedium,
                ),
                if (center != null && center.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.xs),
                  WorkListFact(
                    icon: Icons.warehouse_outlined,
                    label: 'Merkez: $center',
                    color: AppPalette.muted,
                  ),
                ],
                if (task.peopleNumber != null ||
                    task.supplies.isNotEmpty ||
                    (status != null && urgency != null)) ...[
                  const SizedBox(height: AppSpace.xs),
                  Wrap(
                    spacing: AppSpace.md,
                    runSpacing: AppSpace.xs,
                    children: [
                      if (status != null && urgency != null)
                        WorkListFact(
                          icon: Icons.flag_outlined,
                          label: urgency.label,
                          color: urgencyTone(urgency.code).foreground,
                        ),
                      if (task.peopleNumber case final people?)
                        WorkListFact(
                          icon: Icons.people_outline,
                          label: '$people kişi',
                        ),
                      for (final supply in task.supplies)
                        WorkListFact(
                          icon: workCategoryIcon(supply.code),
                          label:
                              '${supply.name} · ${supply.quantity} ${supply.unit ?? ''}'
                                  .trimRight(),
                        ),
                    ],
                  ),
                ],
                if (volunteerDistanceKm case final nearbyDistance?) ...[
                  const SizedBox(height: AppSpace.xs),
                  WorkListFact(
                    icon: Icons.my_location_rounded,
                    label:
                        'Merkeze uzaklığın: ${workDistanceLabel(nearbyDistance, fractionDigits: 1)}\u00a0km (kuş uçuşu)',
                    color: AppPalette.emerald,
                  ),
                ],
                if (distance != null && distance.isFinite && distance >= 0) ...[
                  const SizedBox(height: AppSpace.xs),
                  WorkListFact(
                    icon: Icons.straighten_rounded,
                    label:
                        'Merkez–teslimat (kuş uçuşu) · ${workDistanceLabel(distance)}\u00a0km',
                    color: AppPalette.muted,
                  ),
                ],
                if (timestamps.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.xs),
                  Wrap(
                    spacing: AppSpace.md,
                    runSpacing: AppSpace.xs,
                    children: [
                      for (final (label, date) in timestamps)
                        WorkListFact(
                          icon: Icons.schedule_rounded,
                          label: '$label: ${workDateLabel(date)}',
                          color: AppPalette.muted,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (onTap != null)
            const Padding(
              padding: EdgeInsetsDirectional.only(
                start: AppSpace.xs,
                top: AppSpace.section,
              ),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AppPalette.emerald,
              ),
            ),
        ],
      ),
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }

  AppStatusTone _statusTone(VolunteerDeliveryStatus status) => switch (status) {
    VolunteerDeliveryStatus.assigned ||
    VolunteerDeliveryStatus.preparing ||
    VolunteerDeliveryStatus.inTransit => AppStatusTone.info,
    VolunteerDeliveryStatus.delivered => AppStatusTone.positive,
    VolunteerDeliveryStatus.cancelled => AppStatusTone.neutral,
  };
}
