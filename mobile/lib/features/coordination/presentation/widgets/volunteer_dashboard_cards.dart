import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/volunteer_task.dart';
import 'work_status.dart';

class VolunteerActiveTaskCard extends StatelessWidget {
  const VolunteerActiveTaskCard({
    super.key,
    required this.task,
    required this.onTap,
  });

  final VolunteerTask task;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final onPrimary = Theme.of(context).colorScheme.onPrimary;
    return Card(
      color: AppPalette.emerald,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadius.card)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.lg,
            vertical: AppSpace.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.inventory_2_outlined, color: onPrimary, size: 25),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    flex: 3,
                    child: Text(
                      'Aktif Görevim',
                      style: type.titleMedium?.copyWith(color: onPrimary),
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  if (task.status case final status?)
                    Flexible(
                      flex: 2,
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: _TaskBadge(status.label, AppStatusTone.info),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '#TA-${task.requestId}',
                          style: type.labelLarge?.copyWith(color: onPrimary),
                        ),
                        Text(
                          _routeLabel(task),
                          style: type.bodyLarge?.copyWith(
                            color: onPrimary,
                            height: 1.25,
                          ),
                        ),
                        if (task.supplies.isNotEmpty)
                          Text(
                            _supplySummary(task),
                            style: type.bodyMedium?.copyWith(
                              color: onPrimary,
                              height: 1.25,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Icon(Icons.chevron_right_rounded, color: onPrimary),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class VolunteerTaskPreview extends StatelessWidget {
  const VolunteerTaskPreview({
    super.key,
    required this.task,
    required this.onTap,
  });

  final VolunteerTask task;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final urgency = task.urgency;
    final people = task.peopleNumber;
    final title = Text(_routeLabel(task), style: type.titleSmall);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const AppIconTile(Icons.inventory_2_outlined, size: 40),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (urgency == null)
                      title
                    else
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final badge = _TaskBadge(
                            urgency.label,
                            urgencyTone(urgency.code),
                          );
                          if (constraints.maxWidth <
                              MediaQuery.textScalerOf(context).scale(185)) {
                            return Wrap(
                              spacing: AppSpace.sm,
                              runSpacing: AppSpace.xs,
                              children: [title, badge],
                            );
                          }
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: title),
                              const SizedBox(width: AppSpace.sm),
                              badge,
                            ],
                          );
                        },
                      ),
                    if (task.supplies.isNotEmpty)
                      Text(
                        _supplySummary(task),
                        style: type.bodyMedium?.copyWith(height: 1.25),
                      ),
                    const SizedBox(height: AppSpace.xs),
                    Wrap(
                      spacing: AppSpace.md,
                      runSpacing: AppSpace.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '#TA-${task.requestId}',
                          style: type.labelMedium?.copyWith(
                            color: AppPalette.emerald,
                          ),
                        ),
                        if (people != null)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.people_outline_rounded,
                                size: 18,
                                color: AppPalette.emerald,
                              ),
                              const SizedBox(width: AppSpace.xs),
                              Flexible(
                                child: Text(
                                  '$people kişi',
                                  style: type.bodySmall,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppPalette.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _TaskBadge extends StatelessWidget {
  const _TaskBadge(this.label, this.tone);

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
        horizontal: AppSpace.sm,
        vertical: AppSpace.xs,
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: tone.foreground,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

String _routeLabel(VolunteerTask task) {
  final center = task.centerName?.trim();
  final address = task.address?.trim();
  return '${center == null || center.isEmpty ? 'Merkez belirtilmemiş' : center} '
      '– ${address == null || address.isEmpty ? 'Adres belirtilmemiş' : address}';
}

String _supplySummary(VolunteerTask task) {
  final supplies = task.supplies;
  const visibleItems = 2;
  return [
    for (final supply in supplies.take(visibleItems))
      '${supply.name} · ${supply.quantity} ${supply.unit ?? ''}'.trimRight(),
    if (supplies.length > visibleItems)
      '+${supplies.length - visibleItems} kalem',
  ].join(', ');
}
