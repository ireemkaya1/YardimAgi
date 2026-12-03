import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/request_creation.dart';
import '../../data/request_detail.dart';
import '../../data/work_item.dart';
import '../request_list_filters.dart';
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
                _categoryIcon(heroCode),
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
                            _UrgencyPill(
                              urgency.label,
                              urgencyTone(urgency.code),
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
                            _CardFact(
                              icon: Icons.circle,
                              iconSize: 8,
                              label: status.label,
                              color: requestStatusTone(status).foreground,
                            ),
                          if (item.peopleNumber case final count?)
                            _CardFact(
                              icon: Icons.people_outline,
                              label: '$count kişi',
                            ),
                          for (final supply in item.supplies)
                            _CardFact(
                              icon: _categoryIcon(supply.code),
                              label:
                                  '${supply.name} · ${supply.quantity} ${supply.unit ?? ''}'
                                      .trimRight(),
                            ),
                        ],
                      ),
                    ],
                    if (item.createdAt case final date?) ...[
                      const SizedBox(height: AppSpace.xs),
                      _CardFact(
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

class _UrgencyPill extends StatelessWidget {
  const _UrgencyPill(this.label, this.tone);

  final String label;
  final AppStatusTone tone;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      color: tone.background,
      shape: const StadiumBorder(),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: AppSpace.xs,
      ),
      child: Semantics(
        label: 'Aciliyet: $label',
        excludeSemantics: true,
        child: Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.labelLarge?.copyWith(color: tone.foreground),
        ),
      ),
    ),
  );
}

class _CardFact extends StatelessWidget {
  const _CardFact({
    required this.icon,
    required this.label,
    this.color = AppPalette.ink,
    this.iconSize = 16,
  });

  final IconData icon;
  final String label;
  final Color color;
  final double iconSize;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: iconSize, color: color),
      const SizedBox(width: AppSpace.xs),
      Flexible(
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: color),
        ),
      ),
    ],
  );
}

IconData _categoryIcon(String? code) => switch (code) {
  'WATER' => Icons.water_drop_outlined,
  'FOOD' => Icons.restaurant_outlined,
  'BLANKET' => Icons.bed_outlined,
  'HYGIENE' => Icons.soap_outlined,
  'BABY_SUPPLY' => Icons.child_care_outlined,
  'MEDICAL' => Icons.medical_services_outlined,
  'CLOTHING' => Icons.checkroom_outlined,
  'SHELTER' => Icons.cottage_outlined,
  _ => Icons.inventory_2_outlined,
};
