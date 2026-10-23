import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/theme/app_colors.dart';

class BrandMark extends StatelessWidget {
  const BrandMark({
    super.key,
    this.size = 56,
    this.showWordmark = true,
    this.compact = false,
  });

  final double size;
  final bool showWordmark;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: AppColors.ink,
            borderRadius: BorderRadius.circular(size * 0.28),
          ),
          child: Center(
            child: CustomPaint(
              size: Size(size * 0.48, size * 0.48),
              painter: _RelayGlyphPainter(color: AppColors.signal),
            ),
          ),
        ),
        if (showWordmark) ...[
          SizedBox(width: compact ? 10 : 14),
          Text(
            'Relay',
            style: GoogleFonts.syne(
              fontSize: compact ? 22 : 34,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
              letterSpacing: -0.8,
              height: 1,
            ),
          ),
        ],
      ],
    );
  }
}

class _RelayGlyphPainter extends CustomPainter {
  _RelayGlyphPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.18
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(size.width * 0.15, size.height * 0.55)
      ..lineTo(size.width * 0.42, size.height * 0.28)
      ..lineTo(size.width * 0.58, size.height * 0.72)
      ..lineTo(size.width * 0.85, size.height * 0.42);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _RelayGlyphPainter oldDelegate) =>
      oldDelegate.color != color;
}
