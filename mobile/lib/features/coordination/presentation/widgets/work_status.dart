import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../data/request_detail.dart';

AppStatusTone urgencyTone(String? code) => switch (code) {
  'CRITICAL' => AppStatusTone.critical,
  'HIGH' => AppStatusTone.warning,
  'MEDIUM' => AppStatusTone.info,
  _ => AppStatusTone.neutral,
};

AppStatusTone requestStatusTone(RequestStatus? status) => switch (status) {
  RequestStatus.open || RequestStatus.delivered => AppStatusTone.positive,
  RequestStatus.matched ||
  RequestStatus.assigned ||
  RequestStatus.preparing ||
  RequestStatus.inTransit => AppStatusTone.info,
  _ => AppStatusTone.neutral,
};

String workDateLabel(DateTime date) {
  final local = date.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(local.day)}.${two(local.month)}.${local.year} '
      '${two(local.hour)}:${two(local.minute)}';
}

String workDistanceLabel(num distance, {int fractionDigits = 3}) {
  final formatted = distance.toStringAsFixed(fractionDigits);
  return fractionDigits == 0
      ? formatted
      : formatted.replaceFirst(RegExp(r'\.?0+$'), '').replaceFirst('.', ',');
}

class WorkStatusBadge extends StatelessWidget {
  const WorkStatusBadge(this.label, this.tone, {super.key, this.textStyle});

  final String label;
  final AppStatusTone tone;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) => Chip(
    label: Text(label),
    backgroundColor: tone.background,
    labelStyle: (textStyle ?? Theme.of(context).textTheme.labelMedium)
        ?.copyWith(color: tone.foreground, fontWeight: FontWeight.w700),
    visualDensity: VisualDensity.compact,
  );
}
