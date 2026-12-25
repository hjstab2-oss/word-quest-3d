import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Animated sky-blue parallax cloud background with soft rolling hills.
class SkyParallaxBackground extends StatefulWidget {
  const SkyParallaxBackground({
    super.key,
    required this.child,
    this.showHills = true,
  });

  final Widget child;
  final bool showHills;

  @override
  State<SkyParallaxBackground> createState() => _SkyParallaxBackgroundState();
}

class _SkyParallaxBackgroundState extends State<SkyParallaxBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 26),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Sky gradient
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AppColors.skyTop,
                  AppColors.skyMid,
                  AppColors.skyBottom,
                ],
                stops: [0.0, 0.55, 1.0],
              ),
            ),
          ),
        ),
        // Drifting Parallax Clouds
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                return CustomPaint(
                  painter: _CloudsAndHillsPainter(
                    t: _controller.value,
                    showHills: widget.showHills,
                  ),
                );
              },
            ),
          ),
        ),
        // Foreground content
        widget.child,
      ],
    );
  }
}

class _CloudsAndHillsPainter extends CustomPainter {
  _CloudsAndHillsPainter({required this.t, required this.showHills});
  final double t;
  final bool showHills;

  @override
  void paint(Canvas canvas, Size size) {
    // Soft sun glow top-left
    final sunCenter = Offset(size.width * 0.14, size.height * 0.10);
    canvas.drawCircle(
      sunCenter,
      78,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFEF08A).withValues(alpha: 0.72),
            const Color(0xFFFEF08A).withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: sunCenter, radius: 78)),
    );

    // 3 parallax layers of fluffy 3D clouds
    _drawCloud(canvas, size, ((t * 1.0 + 0.10) % 1.35) - 0.2, 0.12, 1.05, 0.90);
    _drawCloud(canvas, size, ((t * 0.7 + 0.55) % 1.35) - 0.2, 0.24, 0.85, 0.78);
    _drawCloud(canvas, size, ((t * 0.5 + 0.85) % 1.35) - 0.2, 0.36, 0.68, 0.65);

    if (showHills) {
      // Distant soft green hill
      final farHill = Path()
        ..moveTo(0, size.height * 0.88)
        ..quadraticBezierTo(
          size.width * 0.28,
          size.height * 0.79,
          size.width * 0.58,
          size.height * 0.86,
        )
        ..quadraticBezierTo(
          size.width * 0.85,
          size.height * 0.92,
          size.width,
          size.height * 0.83,
        )
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      canvas.drawPath(
        farHill,
        Paint()..color = const Color(0xFF86EFAC).withValues(alpha: 0.65),
      );

      // Foreground lush hill
      final nearHill = Path()
        ..moveTo(0, size.height * 0.93)
        ..quadraticBezierTo(
          size.width * 0.35,
          size.height * 0.86,
          size.width * 0.72,
          size.height * 0.93,
        )
        ..quadraticBezierTo(
          size.width * 0.9,
          size.height * 0.96,
          size.width,
          size.height * 0.91,
        )
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      canvas.drawPath(
        nearHill,
        Paint()..color = const Color(0xFF4ADE80).withValues(alpha: 0.72),
      );
    }
  }

  void _drawCloud(
    Canvas canvas,
    Size size,
    double xFrac,
    double yFrac,
    double scale,
    double opacity,
  ) {
    final x = size.width * xFrac;
    final y = size.height * yFrac + math.sin(t * math.pi * 2 + yFrac * 10) * 4;
    final r = 24.0 * scale;

    final shadowPaint = Paint()
      ..color = const Color(0xFFBAE6FD).withValues(alpha: opacity * 0.55);
    final cloudPaint = Paint()
      ..color = Colors.white.withValues(alpha: opacity);

    // Subtle underside tint
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x, y + r * 0.48), width: r * 4.4, height: r * 1.15),
        Radius.circular(r),
      ),
      shadowPaint,
    );

    // Fluffy puffs
    canvas.drawCircle(Offset(x - r * 1.3, y + r * 0.2), r * 0.85, cloudPaint);
    canvas.drawCircle(Offset(x - r * 0.4, y - r * 0.2), r * 1.15, cloudPaint);
    canvas.drawCircle(Offset(x + r * 0.6, y - r * 0.05), r * 1.0, cloudPaint);
    canvas.drawCircle(Offset(x + r * 1.4, y + r * 0.25), r * 0.78, cloudPaint);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x, y + r * 0.35), width: r * 4.2, height: r * 1.1),
        Radius.circular(r),
      ),
      cloudPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _CloudsAndHillsPainter oldDelegate) =>
      oldDelegate.t != t;
}
