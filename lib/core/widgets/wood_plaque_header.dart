import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'tactile_3d_button.dart';

/// Warm wooden 3D banner header styled like studio kids games, with subtle
/// wood grain, corner brass rivets, and an optional back button & trailing widget.
class WoodPlaqueHeader extends StatelessWidget {
  const WoodPlaqueHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.trailing,
    this.compact = false,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final Widget? trailing;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.woodDark,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.only(bottom: 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: CustomPaint(
          painter: _WoodGrainPainter(),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: 14,
              vertical: compact ? 10 : 14,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: AppColors.woodHighlight.withValues(alpha: 0.8),
                width: 2.2,
              ),
            ),
            child: Stack(
              children: [
                // Corner brass rivets
                const Positioned(top: 0, left: 0, child: _BrassRivet()),
                const Positioned(top: 0, right: 0, child: _BrassRivet()),
                const Positioned(bottom: 0, left: 0, child: _BrassRivet()),
                const Positioned(bottom: 0, right: 0, child: _BrassRivet()),
                Row(
                  children: [
                    if (onBack != null) ...[
                      Tactile3DButton(
                        onPressed: onBack,
                        color: AppColors.sunny,
                        borderRadius: 14,
                        depth: 4,
                        padding: const EdgeInsets.all(8),
                        child: const Icon(
                          Icons.arrow_back_rounded,
                          color: AppColors.woodDark,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 10),
                    ] else
                      const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.arabicText(
                              fontSize: compact ? 18 : 21,
                              fontWeight: FontWeight.w900,
                              color: AppColors.textOnWood,
                            ).copyWith(
                              shadows: [
                                Shadow(
                                  color: Colors.black.withValues(alpha: 0.45),
                                  offset: const Offset(0, 2),
                                  blurRadius: 3,
                                ),
                              ],
                            ),
                          ),
                          if (subtitle != null && subtitle!.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              subtitle!,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.arabicText(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.creamDark,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: 10),
                      trailing!,
                    ] else if (onBack != null) ...[
                      const SizedBox(width: 48),
                    ] else
                      const SizedBox(width: 8),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BrassRivet extends StatelessWidget {
  const _BrassRivet();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const RadialGradient(
          center: Alignment(-0.3, -0.3),
          colors: [Color(0xFFFEF08A), Color(0xFFD97706), Color(0xFF78350F)],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
    );
  }
}

class _WoodGrainPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          AppColors.woodHighlight,
          AppColors.woodBase,
          AppColors.woodMid,
        ],
        stops: [0.0, 0.38, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, bgPaint);

    // Subtle organic wood grain arcs
    final grainPaint = Paint()
      ..color = AppColors.woodDark.withValues(alpha: 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    for (var i = 1; i <= 4; i++) {
      final y = size.height * (i / 5.0);
      final path = Path()..moveTo(0, y);
      path.cubicTo(
        size.width * 0.3,
        y - 4,
        size.width * 0.7,
        y + 5,
        size.width,
        y - 1,
      );
      canvas.drawPath(path, grainPaint);
    }

    // Top specular gloss
    final glossRect = Rect.fromLTWH(14, 3, size.width - 28, 7);
    final glossPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: 0.32),
          Colors.white.withValues(alpha: 0.0),
        ],
      ).createShader(glossRect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(glossRect, const Radius.circular(8)),
      glossPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
