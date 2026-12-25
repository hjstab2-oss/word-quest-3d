import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/material.dart';

import '../../../data/car_models.dart';

/// Shared Traffic-Racer Pseudo-3D perspective highway projection & scenery
/// renderer supporting 3 Iraqi driving themes (Desert Day, River Bridge,
/// Night City), metallic steel 3D guardrails, perspective-foreshortened
/// lane markings, roadside props scaling by depth `z`, and turbo speed lines.
class PerspectiveHighwayComponent extends Component {
  PerspectiveHighwayComponent({
    required this.theme,
    required this.laneCount,
    required this.getViewportSize,
  });

  final DrivingTheme theme;
  final int laneCount;
  final Vector2 Function() getViewportSize;

  static const double maxZ = 14.0;
  static const double minZ = 1.0;

  double scrollDistance = 0.0;
  double turboIntensity = 0.0;
  double clock = 0.0;

  double get horizonY => getViewportSize().y * 0.22;

  /// Maps depth `z` in `[minZ, maxZ]` to normalized perspective depth `p` in
  /// `[0.0 (horizon), 1.0 (bottom camera plane)]` using inverse-Z projection.
  double projectP(double z) {
    final clamped = z.clamp(minZ, maxZ);
    const invMax = 1.0 / maxZ;
    return ((1.0 / clamped) - invMax) / (1.0 - invMax);
  }

  /// Screen Y for depth `z`.
  double projectY(double z) {
    final h = getViewportSize().y;
    final hY = horizonY;
    return hY + (h - hY) * projectP(z);
  }

  /// Visual scale multiplier (`1 / z` curve mapped smoothly to `0.13..1.05`).
  double projectScale(double z) {
    final p = projectP(z);
    return 0.13 + 0.92 * p;
  }

  /// Road half-width at normalized depth `p`.
  double roadHalfWidthAtP(double p) {
    final w = getViewportSize().x;
    final bottomHalf = w * 0.48;
    final topHalf = w * 0.055;
    return topHalf + (bottomHalf - topHalf) * p;
  }

  /// Screen X for [lane] (`0 .. laneCount - 1`) at depth `z`.
  double laneCenterX(int lane, double z) {
    final p = projectP(z);
    final cx = getViewportSize().x * 0.5;
    final halfW = roadHalfWidthAtP(p);
    final laneW = (halfW * 2.0) / laneCount;
    return (cx - halfW) + laneW * (lane + 0.5);
  }

  void advance(double dt, double speedUnitsPerSec, {double turbo = 0.0}) {
    clock += dt;
    scrollDistance += speedUnitsPerSec * dt;
    turboIntensity += (turbo - turboIntensity) * math.min(1.0, dt * 8.0);
  }

  @override
  void render(Canvas canvas) {
    final size = getViewportSize();
    final w = size.x;
    final h = size.y;
    if (w <= 0 || h <= 0) return;
    final cx = w * 0.5;
    final hY = horizonY;

    _drawSkyAndHorizon(canvas, w, h, hY);
    _drawGroundTerrain(canvas, w, h, hY);
    _drawPerspectiveAsphalt(canvas, w, h, cx, hY);
    _drawGuardrailsAndProps(canvas, w, h, cx, hY);
    if (turboIntensity > 0.08) {
      _drawTurboSpeedLines(canvas, w, h, cx, hY);
    }
  }

  void _drawSkyAndHorizon(Canvas canvas, double w, double h, double hY) {
    final skyRect = Rect.fromLTWH(0, 0, w, hY + 4);
    final skyColors = switch (theme) {
      DrivingTheme.desertDay => const [
          Color(0xFF0284C7),
          Color(0xFF38BDF8),
          Color(0xFFFDE68A),
        ],
      DrivingTheme.riverBridge => const [
          Color(0xFF0369A1),
          Color(0xFF38BDF8),
          Color(0xFFBAE6FD),
        ],
      DrivingTheme.nightCity => const [
          Color(0xFF020617),
          Color(0xFF0F172A),
          Color(0xFF312E81),
        ],
    };

    canvas.drawRect(
      skyRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: skyColors,
        ).createShader(skyRect),
    );

    // Sun / Crescent Moon & Stars
    if (theme == DrivingTheme.nightCity) {
      final starPaint = Paint()..color = Colors.white.withValues(alpha: 0.8);
      for (var i = 0; i < 24; i++) {
        final sx = ((i * 73.7) % 1.0) * w;
        final sy = ((i * 41.3) % 0.85) * hY;
        final r = (i % 3 == 0) ? 1.8 : 1.1;
        canvas.drawCircle(Offset(sx, sy), r, starPaint);
      }
      final moonCenter = Offset(w * 0.82, hY * 0.34);
      canvas.drawCircle(
        moonCenter,
        15,
        Paint()..color = const Color(0xFFFEF08A),
      );
      canvas.drawCircle(
        moonCenter + const Offset(-6, -3),
        13,
        Paint()..color = const Color(0xFF0F172A),
      );
    } else {
      final sunCenter = Offset(w * 0.18, hY * 0.42);
      canvas.drawCircle(
        sunCenter,
        36,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFFEF08A).withValues(alpha: 0.9),
              const Color(0xFFFEF08A).withValues(alpha: 0.0),
            ],
          ).createShader(Rect.fromCircle(center: sunCenter, radius: 36)),
      );
      canvas.drawCircle(
        sunCenter,
        14,
        Paint()..color = const Color(0xFFFFFBEB),
      );
    }

    // Distant Iraqi City Skyline + Domes on Horizon
    final skylineColor = switch (theme) {
      DrivingTheme.desertDay => const Color(0xFFB45309).withValues(alpha: 0.45),
      DrivingTheme.riverBridge => const Color(0xFF0E7490).withValues(alpha: 0.42),
      DrivingTheme.nightCity => const Color(0xFF1E1B4B),
    };
    final skylinePaint = Paint()..color = skylineColor;
    const heights = [26.0, 40.0, 22.0, 48.0, 30.0, 36.0, 24.0, 44.0, 28.0];
    final segW = w / heights.length;
    for (var i = 0; i < heights.length; i++) {
      final bx = i * segW;
      final bh = heights[i];
      canvas.drawRect(
        Rect.fromLTWH(bx + 2, hY - bh, segW - 6, bh + 2),
        skylinePaint,
      );
      if (i % 3 == 1) {
        canvas.drawCircle(
          Offset(bx + segW * 0.5, hY - bh),
          segW * 0.28,
          skylinePaint,
        );
      }
      if (theme == DrivingTheme.nightCity) {
        final winPaint = Paint()..color = const Color(0xFFFDE047).withValues(alpha: 0.72);
        for (double wy = hY - bh + 6; wy < hY - 6; wy += 9) {
          canvas.drawRect(Rect.fromLTWH(bx + 7, wy, 4, 4), winPaint);
          canvas.drawRect(Rect.fromLTWH(bx + segW - 15, wy, 4, 4), winPaint);
        }
      }
    }
  }

  void _drawGroundTerrain(Canvas canvas, double w, double h, double hY) {
    final groundRect = Rect.fromLTWH(0, hY, w, h - hY);
    final groundColors = switch (theme) {
      DrivingTheme.desertDay => const [
          Color(0xFFEAB676),
          Color(0xFFD99B58),
          Color(0xFFC07A3E),
        ],
      DrivingTheme.riverBridge => const [
          Color(0xFF0284C7),
          Color(0xFF0369A1),
          Color(0xFF075985),
        ],
      DrivingTheme.nightCity => const [
          Color(0xFF0F172A),
          Color(0xFF1E293B),
          Color(0xFF020617),
        ],
    };

    canvas.drawRect(
      groundRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: groundColors,
        ).createShader(groundRect),
    );

    // Sparkling water ripples for River Bridge theme
    if (theme == DrivingTheme.riverBridge) {
      final ripplePaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.28)
        ..strokeWidth = 2;
      for (var i = 0; i < 12; i++) {
        final z = 1.6 + ((i * 1.15 - (scrollDistance % 1.15)) % 12.0);
        if (z < 1.2 || z > maxZ) continue;
        final y = projectY(z);
        final s = projectScale(z);
        canvas.drawLine(
          Offset(w * 0.04, y),
          Offset(w * 0.04 + 28 * s, y),
          ripplePaint,
        );
        canvas.drawLine(
          Offset(w * 0.96 - 28 * s, y),
          Offset(w * 0.96, y),
          ripplePaint,
        );
      }
    }
  }

  void _drawPerspectiveAsphalt(
    Canvas canvas,
    double w,
    double h,
    double cx,
    double hY,
  ) {
    const slices = 28;
    for (var i = 0; i < slices; i++) {
      final p0 = i / slices;
      final p1 = (i + 1) / slices;
      final y0 = hY + (h - hY) * p0;
      final y1 = hY + (h - hY) * p1;
      final hw0 = roadHalfWidthAtP(p0);
      final hw1 = roadHalfWidthAtP(p1);

      // Compute depth index for alternating asphalt texture bands
      final zMid = 1.0 / (0.071 + ((p0 + p1) * 0.5) * 0.929);
      final band = ((zMid + scrollDistance * 0.95) * 0.9).floor().isEven;

      final Color roadColor;
      if (theme == DrivingTheme.nightCity) {
        roadColor = band ? const Color(0xFF1E293B) : const Color(0xFF273449);
      } else if (theme == DrivingTheme.riverBridge) {
        roadColor = band ? const Color(0xFF334155) : const Color(0xFF3E4E64);
      } else {
        roadColor = band ? const Color(0xFF2B3544) : const Color(0xFF364254);
      }

      // Shoulder curb strip
      final curbColor = band ? const Color(0xFFEF4444) : Colors.white;
      final curbW0 = 3.0 + 10.0 * p0;
      final curbW1 = 3.0 + 10.0 * p1;

      final curbPath = Path()
        ..moveTo(cx - hw0 - curbW0, y0)
        ..lineTo(cx + hw0 + curbW0, y0)
        ..lineTo(cx + hw1 + curbW1, y1 + 0.6)
        ..lineTo(cx - hw1 - curbW1, y1 + 0.6)
        ..close();
      canvas.drawPath(curbPath, Paint()..color = curbColor);

      // Asphalt trapezoid slice
      final roadPath = Path()
        ..moveTo(cx - hw0, y0)
        ..lineTo(cx + hw0, y0)
        ..lineTo(cx + hw1, y1 + 0.6)
        ..lineTo(cx - hw1, y1 + 0.6)
        ..close();
      canvas.drawPath(roadPath, Paint()..color = roadColor);

      // Perspective-foreshortened dashed lane markings
      if (band) {
        final dashColor = theme == DrivingTheme.nightCity
            ? const Color(0xFFFEF08A).withValues(alpha: 0.88)
            : Colors.white.withValues(alpha: 0.88);
        final dashPaint = Paint()..color = dashColor;
        for (var l = 1; l < laneCount; l++) {
          final frac = (l / laneCount) * 2.0 - 1.0; // -1..+1
          final x0 = cx + hw0 * frac;
          final x1 = cx + hw1 * frac;
          final dw0 = 1.0 + 2.2 * p0;
          final dw1 = 1.0 + 2.2 * p1;
          final dashPath = Path()
            ..moveTo(x0 - dw0, y0)
            ..lineTo(x0 + dw0, y0)
            ..lineTo(x1 + dw1, y1)
            ..lineTo(x1 - dw1, y1)
            ..close();
          canvas.drawPath(dashPath, dashPaint);
        }
      }
    }
  }

  void _drawGuardrailsAndProps(
    Canvas canvas,
    double w,
    double h,
    double cx,
    double hY,
  ) {
    // Metallic 3D steel guardrail top beams on both road shoulders
    final topHw = roadHalfWidthAtP(0.0);
    final botHw = roadHalfWidthAtP(1.0);
    final railPaint = Paint()
      ..color = theme == DrivingTheme.nightCity
          ? const Color(0xFF94A3B8)
          : const Color(0xFFE2E8F0)
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round;
    final railShadow = Paint()
      ..color = const Color(0xFF475569)
      ..strokeWidth = 7.0;

    // Left steel beam
    canvas.drawLine(
      Offset(cx - topHw - 5, hY - 2),
      Offset(cx - botHw - 16, h - 18),
      railShadow,
    );
    canvas.drawLine(
      Offset(cx - topHw - 5, hY - 3),
      Offset(cx - botHw - 16, h - 20),
      railPaint,
    );
    // Right steel beam
    canvas.drawLine(
      Offset(cx + topHw + 5, hY - 2),
      Offset(cx + botHw + 16, h - 18),
      railShadow,
    );
    canvas.drawLine(
      Offset(cx + topHw + 5, hY - 3),
      Offset(cx + botHw + 16, h - 20),
      railPaint,
    );

    // Depth-sorted roadside props (back-to-front so nearer props draw over farther)
    const propSpacing = 1.8;
    final offset = scrollDistance % propSpacing;
    final zList = <double>[];
    for (double z = maxZ - offset; z >= 1.15; z -= propSpacing) {
      zList.add(z);
    }

    for (final z in zList) {
      final p = projectP(z);
      final y = projectY(z);
      final s = projectScale(z);
      final hw = roadHalfWidthAtP(p);

      // Guardrail vertical steel posts
      final postH = 18.0 * s;
      final postPaint = Paint()
        ..color = const Color(0xFF64748B)
        ..strokeWidth = math.max(1.5, 4.0 * s);
      canvas.drawLine(
        Offset(cx - hw - 14 * s, y),
        Offset(cx - hw - 14 * s, y - postH),
        postPaint,
      );
      canvas.drawLine(
        Offset(cx + hw + 14 * s, y),
        Offset(cx + hw + 14 * s, y - postH),
        postPaint,
      );

      // Theme-specific roadside landmark props
      final leftPropX = cx - hw - 36 * s;
      final rightPropX = cx + hw + 36 * s;

      if (theme == DrivingTheme.desertDay) {
        _drawPerspectivePalm(canvas, leftPropX, y, s);
        _drawPerspectivePalm(canvas, rightPropX, y, s);
      } else if (theme == DrivingTheme.nightCity) {
        _drawStreetLamp(canvas, leftPropX + 10 * s, y, s, pointRight: true);
        _drawStreetLamp(canvas, rightPropX - 10 * s, y, s, pointRight: false);
      } else {
        // River Bridge concrete suspension pylons
        _drawBridgePillar(canvas, leftPropX + 12 * s, y, s);
        _drawBridgePillar(canvas, rightPropX - 12 * s, y, s);
      }
    }
  }

  void _drawPerspectivePalm(Canvas canvas, double x, double y, double s) {
    final trunkH = 58.0 * s;
    canvas.drawLine(
      Offset(x, y),
      Offset(x, y - trunkH),
      Paint()
        ..color = const Color(0xFF92400E)
        ..strokeWidth = math.max(2.0, 7.0 * s)
        ..strokeCap = StrokeCap.round,
    );
    final crownY = y - trunkH;
    final frondPaint = Paint()..color = const Color(0xFF15803D);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(x - 16 * s, crownY + 4 * s), width: 32 * s, height: 11 * s),
      frondPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(x + 16 * s, crownY + 4 * s), width: 32 * s, height: 11 * s),
      frondPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(x, crownY - 6 * s), width: 22 * s, height: 15 * s),
      Paint()..color = const Color(0xFF22C55E),
    );
  }

  void _drawStreetLamp(
    Canvas canvas,
    double x,
    double y,
    double s, {
    required bool pointRight,
  }) {
    final poleH = 74.0 * s;
    final dir = pointRight ? 1.0 : -1.0;
    final polePaint = Paint()
      ..color = const Color(0xFF94A3B8)
      ..strokeWidth = math.max(1.5, 4.5 * s)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(x, y), Offset(x, y - poleH), polePaint);
    final lampTip = Offset(x + dir * 20 * s, y - poleH + 3 * s);
    canvas.drawLine(Offset(x, y - poleH), lampTip, polePaint);

    // Warm streetlight glow halo
    canvas.drawCircle(
      lampTip,
      20 * s,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFEF08A).withValues(alpha: 0.78),
            const Color(0xFFFEF08A).withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: lampTip, radius: 20 * s)),
    );
    canvas.drawCircle(
      lampTip,
      math.max(1.8, 4.2 * s),
      Paint()..color = Colors.white,
    );
  }

  void _drawBridgePillar(Canvas canvas, double x, double y, double s) {
    final pillarH = 54.0 * s;
    final w = math.max(3.0, 10.0 * s);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x - w * 0.5, y - pillarH, w, pillarH + 6 * s),
        Radius.circular(3 * s),
      ),
      Paint()..color = const Color(0xFFCBD5E1),
    );
    canvas.drawCircle(
      Offset(x, y - pillarH),
      math.max(2.0, 4.5 * s),
      Paint()..color = const Color(0xFFF59E0B),
    );
  }

  void _drawTurboSpeedLines(
    Canvas canvas,
    double w,
    double h,
    double cx,
    double hY,
  ) {
    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.36 * turboIntensity)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    final origin = Offset(cx, hY);
    for (var i = 0; i < 12; i++) {
      final angle = -0.15 + (i / 11.0) * (math.pi + 0.30);
      final r1 = 90 + ((clock * 600 + i * 55) % 140);
      final r2 = r1 + 65 * turboIntensity;
      canvas.drawLine(
        origin + Offset(math.cos(angle) * r1, math.sin(angle) * r1),
        origin + Offset(math.cos(angle) * r2, math.sin(angle) * r2),
        linePaint,
      );
    }
  }
}
