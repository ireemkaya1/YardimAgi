import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/request_creation.dart';
import '../../data/request_detail.dart';
import '../../data/work_item.dart';
import '../request_list_filters.dart';
import 'work_list_card_parts.dart';
import 'work_status.dart';

class RequestListCard extends StatelessWidget {
  const RequestListCard({super.key, required this.item, required this.onTap});

  final WorkItem item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final id = item.requestId;
    final status = RequestStatus.fromCode(item.status);
    final urgency = RequestUrgency.values
        .where((urgency) => urgency.code == item.urgency)
        .firstOrNull;
    final address = item.address?.trim();
    final heroCode = item.supplies.length == 1
        ? item.supplies.single.code
        : null;
    final tileTone = switch (heroCode) {
      'MEDICAL' || 'WATER' => AppStatusTone.info,
      'FOOD' => AppStatusTone.critical,
      _ => AppStatusTone.positive,
    };

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppIconTile(
                workCategoryIcon(heroCode),
                background: tileTone.background,
                foreground: tileTone.foreground,
                size: 56,
              ),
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
                              style: type.titleSmall?.copyWith(
                                color: AppPalette.emerald,
                              ),
                            ),
                          if (urgency != null)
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
                    if (status != null ||
                        item.peopleNumber != null ||
                        item.supplies.isNotEmpty) ...[
                      const SizedBox(height: AppSpace.xs),
                      Wrap(
                        spacing: AppSpace.md,
                        runSpacing: AppSpace.xs,
                        children: [
                          if (status != null)
                            WorkListFact(
                              icon: Icons.circle,
                              iconSize: 8,
                              label: status.label,
                              color: requestStatusTone(status).foreground,
                            ),
                          if (item.peopleNumber case final count?)
                            WorkListFact(
                              icon: Icons.people_outline,
                              label: '$count kişi',
                            ),
                          for (final supply in item.supplies)
                            WorkListFact(
                              icon: workCategoryIcon(supply.code),
                              label:
                                  '${supply.name} · ${supply.quantity} ${supply.unit ?? ''}'
                                      .trimRight(),
                            ),
                        ],
                      ),
                    ],
                    if (item.createdAt case final date?) ...[
                      const SizedBox(height: AppSpace.xs),
                      WorkListFact(
                        icon: Icons.schedule_rounded,
                        label: 'Oluşturulma: ${workDateLabel(date)}',
                        color: AppPalette.muted,
                      ),
                    ],
                  ],
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: AppSpace.xs),
                const Padding(
                  padding: EdgeInsets.only(top: AppSpace.section),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: AppPalette.emerald,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
