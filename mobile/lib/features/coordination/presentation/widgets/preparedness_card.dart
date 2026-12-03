import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

class PreparednessCard extends StatelessWidget {
  const PreparednessCard({super.key});

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppPalette.mint,
        borderRadius: BorderRadius.circular(AppRadius.field),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: IntrinsicHeight(
          child: Row(
            children: [
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 105),
                  child: const AspectRatio(
                    aspectRatio: 100 / 76,
                    child: CustomPaint(painter: _EmergencyBag()),
                  ),
                ),
              ),
              const VerticalDivider(
                width: 16,
                indent: 4,
                endIndent: 4,
                color: AppPalette.mintOutline,
              ),
              Expanded(
                flex: 3,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Afet Çantanızı Hazır Tutun',
                      style: type.titleMedium?.copyWith(height: 1.2),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      'Su, fener, ilk yardım malzemeleri ve temel ihtiyaçlarınızı içeren bir afet çantası bulundurun.',
                      style: type.bodyMedium?.copyWith(height: 1.3),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmergencyBag extends CustomPainter {
  const _EmergencyBag();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 76);
    const red = Color(0xFFF23C36);
    const deepRed = Color(0xFF9F2224);
    const green = Color(0xFF205950);

    void draw(Path path, Color fill, Color edge) {
      canvas.drawPath(path, Paint()..color = fill);
      canvas.drawPath(
        path,
        Paint()
          ..color = edge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeJoin = StrokeJoin.round,
      );
    }

    Path rounded(double x, double y, double w, double h, double radius) =>
        Path()..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(radius),
          ),
        );

    // Backpack handle, strap, body and front pocket.
    draw(rounded(28, 2, 25, 20, 8), red, deepRed);
    draw(rounded(32, 6, 17, 15, 5), AppPalette.mint, deepRed);
    final strap = Path()
      ..moveTo(16, 24)
      ..quadraticBezierTo(2, 38, 5, 65)
      ..quadraticBezierTo(6, 72, 17, 69)
      ..close();
    draw(strap, const Color(0xFFC72B29), deepRed);
    draw(rounded(13, 14, 52, 56, 14), red, deepRed);
    draw(rounded(22, 46, 36, 19, 5), const Color(0xFFF75A4D), deepRed);
    canvas.drawLine(
      const Offset(24, 50),
      const Offset(56, 50),
      Paint()
        ..color = deepRed
        ..strokeWidth = 1.5,
    );
    final cross = Path()
      ..addRRect(RRect.fromLTRBR(36, 23, 42, 42, const Radius.circular(2)))
      ..addRRect(
        RRect.fromLTRBR(29.5, 29.5, 48.5, 35.5, const Radius.circular(2)),
      );
    canvas.drawPath(cross, Paint()..color = Colors.white);

    // Water bottle and label.
    final bottle = Path()
      ..moveTo(77, 25)
      ..lineTo(77, 19)
      ..lineTo(86, 19)
      ..lineTo(86, 25)
      ..quadraticBezierTo(92, 31, 92, 37)
      ..lineTo(92, 64)
      ..quadraticBezierTo(92, 69, 87, 69)
      ..lineTo(76, 69)
      ..quadraticBezierTo(71, 69, 71, 64)
      ..lineTo(71, 37)
      ..quadraticBezierTo(71, 31, 77, 25)
      ..close();
    draw(bottle, const Color(0xFFBDE3EA), green);
    draw(rounded(77, 16, 9, 5, 1), const Color(0xFF64B2D4), green);
    draw(rounded(71, 37, 21, 16, 2), const Color(0xFFE8F8FA), green);

    // Flashlight in front of the bag and bottle.
    final flashlight = Path()
      ..moveTo(38, 56)
      ..lineTo(52, 59)
      ..lineTo(76, 59)
      ..quadraticBezierTo(82, 59, 82, 65)
      ..quadraticBezierTo(82, 72, 76, 72)
      ..lineTo(52, 72)
      ..lineTo(38, 75)
      ..close();
    draw(flashlight, const Color(0xFFFFC43E), green);
    draw(
      Path()..addOval(const Rect.fromLTWH(31, 55, 12, 20)),
      const Color(0xFF254C49),
      green,
    );
    canvas.drawOval(
      const Rect.fromLTWH(33.5, 58, 4.5, 14),
      Paint()..color = const Color(0xFFFFE57B),
    );
    canvas.drawRRect(
      RRect.fromLTRBR(63, 62, 69, 66, const Radius.circular(1.5)),
      Paint()..color = const Color(0xFFC67712),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_EmergencyBag oldDelegate) => false;
}
