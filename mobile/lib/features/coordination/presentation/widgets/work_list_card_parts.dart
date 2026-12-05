import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

class WorkListPill extends StatelessWidget {
  const WorkListPill(this.label, this.tone, {super.key, this.semanticLabel});

  final String label;
  final AppStatusTone tone;
  final String? semanticLabel;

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
        label: semanticLabel ?? label,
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

class WorkListFact extends StatelessWidget {
  const WorkListFact({
    super.key,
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

IconData workCategoryIcon(String? code) => switch (code) {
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
