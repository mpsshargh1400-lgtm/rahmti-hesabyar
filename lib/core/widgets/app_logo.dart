import 'package:flutter/material.dart';

import '../constants/app_colors.dart';

/// لوگوی موقت برند: حرف R با المان مالی (میله‌های صعودی)
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 48});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [AppColors.navyLight, AppColors.navy],
        ),
        borderRadius: BorderRadius.circular(size * .3),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withOpacity(.25),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(painter: _LogoBarsPainter()),
          ),
          Align(
            alignment: const Alignment(0, -.25),
            child: Text(
              'R',
              style: TextStyle(
                color: Colors.white,
                fontSize: size * .46,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LogoBarsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = AppColors.emerald;
    final barWidth = size.width * .12;
    final gap = size.width * .05;
    final startX = size.width * .16;
    final bottom = size.height * .78;
    const heights = [.16, .24, .32];
    for (var i = 0; i < 3; i++) {
      final barHeight = size.height * heights[i];
      final rect = Rect.fromLTWH(
        startX + i * (barWidth + gap),
        bottom - barHeight,
        barWidth,
        barHeight,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(barWidth * .5)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
