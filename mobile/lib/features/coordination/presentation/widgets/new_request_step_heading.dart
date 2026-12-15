import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

class NewRequestStepHeading extends StatelessWidget {
  const NewRequestStepHeading({super.key, required this.step});

  final int step;

  static const _titles = [
    'Hangi yardımlara ihtiyaç var?',
    'Yardım nereye ulaştırılacak?',
    'Talep detayları',
  ];
  static const _subtitles = [
    'Yardım türlerini ve ihtiyaç duyulan miktarları belirleyin.',
    'Teslimat noktasını belirleyin.',
    'Yardımın önceliğini ve kapsamını belirtin.',
  ];
  static const _sections = ['İhtiyaç', 'Konum', 'Detaylar'];

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: 'Talep adımı ${step + 1} / 3: ${_sections[step]}',
          excludeSemantics: true,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final stepWidth = constraints.maxWidth / _sections.length;
              const circleSize = 30.0;
              return Stack(
                children: [
                  for (var index = 0; index < _sections.length - 1; index++)
                    Positioned(
                      top: (circleSize - 2) / 2,
                      left: stepWidth * (index + 0.5) + circleSize / 2,
                      width: (stepWidth - circleSize).clamp(
                        0.0,
                        double.infinity,
                      ),
                      height: 2,
                      child: ColoredBox(
                        color: index < step
                            ? AppPalette.progressComplete
                            : AppPalette.divider,
                      ),
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var index = 0; index < _sections.length; index++)
                        Expanded(
                          child: _stepMarker(context, index, circleSize, type),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: AppSpace.lg),
        Text(
          _titles[step],
          style: type.titleLarge?.copyWith(
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _subtitles[step],
          style: type.bodyMedium?.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: AppPalette.muted,
          ),
        ),
      ],
    );
  }

  Widget _stepMarker(
    BuildContext context,
    int index,
    double circleSize,
    TextTheme type,
  ) {
    final active = index == step;
    final complete = index < step;
    return Column(
      children: [
        Container(
          alignment: Alignment.center,
          width: circleSize,
          height: circleSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active
                ? AppPalette.emerald
                : complete
                ? AppPalette.mint
                : AppPalette.canvas,
            border: !active && !complete
                ? Border.all(color: AppPalette.outline)
                : null,
          ),
          child: complete
              ? const Icon(
                  Icons.check_rounded,
                  size: 18,
                  color: AppPalette.emerald,
                )
              : Text(
                  '${index + 1}',
                  // The label below can scale and wrap without resizing the marker.
                  textScaler: MediaQuery.textScalerOf(
                    context,
                  ).clamp(maxScaleFactor: 1.5),
                  style: type.labelLarge?.copyWith(
                    color: active ? Colors.white : AppPalette.muted,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
        ),
        const SizedBox(height: AppSpace.xs),
        Text(
          _sections[index],
          textAlign: TextAlign.center,
          style: type.bodyMedium?.copyWith(
            fontSize: 14,
            color: active ? AppPalette.emerald : AppPalette.muted,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ],
    );
  }
}
