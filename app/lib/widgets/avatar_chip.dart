import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/theme/app_colors.dart';

class AvatarChip extends StatelessWidget {
  const AvatarChip({
    super.key,
    required this.label,
    this.hue = 200,
    this.size = 48,
  });

  final String label;
  final double hue;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fill = HSLColor.fromAHSL(1, hue % 360, 0.42, 0.72).toColor();
    final ink = HSLColor.fromAHSL(1, hue % 360, 0.35, 0.28).toColor();

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(size * 0.32),
        border: Border.all(color: AppColors.surface, width: 2),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: GoogleFonts.syne(
          color: ink,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.34,
        ),
      ),
    );
  }
}
