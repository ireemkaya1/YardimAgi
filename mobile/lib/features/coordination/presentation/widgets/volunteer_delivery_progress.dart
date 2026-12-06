import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/volunteer_task.dart';

class VolunteerDeliveryProgress extends StatelessWidget {
  const VolunteerDeliveryProgress({super.key, required this.task});

  final VolunteerTask task;

  static const _steps = [
    'Görev üstlenildi',
    'Paket hazırlanıyor',
    'Yolda',
    'Teslim edildi',
  ];

  @override
  Widget build(BuildContext context) {
    final status = task.status;
    final reached = switch (status) {
      VolunteerDeliveryStatus.assigned => 0,
      VolunteerDeliveryStatus.preparing => 1,
      VolunteerDeliveryStatus.inTransit => 2,
      VolunteerDeliveryStatus.delivered => 3,
      VolunteerDeliveryStatus.cancelled =>
        task.pickedUpAt != null
            ? 2
            : task.preparedAt != null
            ? 1
            : 0,
      null => -1,
    };
    final description = switch (status) {
      VolunteerDeliveryStatus.assigned =>
        'Görev şu anda sizde. Paket hazırlığını yardım merkezi yapar.',
      VolunteerDeliveryStatus.preparing =>
        'Paket yardım merkezinde hazırlanıyor.',
      VolunteerDeliveryStatus.inTransit =>
        'Paket merkezden alındı. Teslimat yolda.',
      VolunteerDeliveryStatus.delivered => 'Teslimat tamamlandı.',
      VolunteerDeliveryStatus.cancelled =>
        'Görev iptal edildi. Teslimat süreci sona erdi.',
      null => 'Teslimat aşaması doğrulanamadı.',
    };
    final cancelled = status == VolunteerDeliveryStatus.cancelled;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpace.md,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.sm,
              vertical: AppSpace.md,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final largeText =
                    MediaQuery.textScalerOf(context).scale(13) > 16;
                if (constraints.maxWidth < 264 || largeText) {
                  return Column(
                    spacing: AppSpace.sm,
                    children: [
                      for (final (index, label) in _steps.indexed)
                        Row(
                          children: [
                            _StageDot(reached: index <= reached),
                            const SizedBox(width: AppSpace.sm),
                            Expanded(
                              child: _StageLabel(
                                label: label,
                                reached: index <= reached,
                                current: index == reached && !cancelled,
                              ),
                            ),
                          ],
                        ),
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (index, label) in _steps.indexed)
                      Expanded(
                        child: Column(
                          spacing: AppSpace.sm,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: _StageLine(
                                    visible: index > 0,
                                    reached: index <= reached,
                                  ),
                                ),
                                _StageDot(reached: index <= reached),
                                Expanded(
                                  child: _StageLine(
                                    visible: index < _steps.length - 1,
                                    reached: index < reached,
                                  ),
                                ),
                              ],
                            ),
                            _StageLabel(
                              label: label,
                              reached: index <= reached,
                              current: index == reached && !cancelled,
                              centered: true,
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
        AppNotice(
          description,
          icon: Icons.info_outline_rounded,
          tone: cancelled ? AppStatusTone.warning : AppStatusTone.info,
        ),
      ],
    );
  }
}

class _StageDot extends StatelessWidget {
  const _StageDot({required this.reached});
  final bool reached;

  @override
  Widget build(BuildContext context) => Container(
    width: 22,
    height: 22,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: reached ? AppPalette.emerald : AppPalette.surface,
      border: Border.all(
        color: reached ? AppPalette.emerald : AppPalette.outline,
        width: 1.5,
      ),
    ),
    child: reached
        ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
        : null,
  );
}

class _StageLine extends StatelessWidget {
  const _StageLine({required this.visible, required this.reached});
  final bool visible;
  final bool reached;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 2,
    child: ColoredBox(
      color: !visible
          ? Colors.transparent
          : reached
          ? AppPalette.emerald
          : AppPalette.divider,
    ),
  );
}

class _StageLabel extends StatelessWidget {
  const _StageLabel({
    required this.label,
    required this.reached,
    required this.current,
    this.centered = false,
  });
  final String label;
  final bool reached;
  final bool current;
  final bool centered;

  @override
  Widget build(BuildContext context) => Semantics(
    label:
        '$label, ${current
            ? 'mevcut aşama'
            : reached
            ? 'ulaşılan aşama'
            : 'bekleyen aşama'}',
    excludeSemantics: true,
    child: Text(
      label,
      textAlign: centered ? TextAlign.center : TextAlign.start,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: reached ? AppPalette.emerald : AppPalette.muted,
        fontWeight: current ? FontWeight.w700 : null,
      ),
    ),
  );
}
