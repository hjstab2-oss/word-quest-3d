import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../constants/app_assets.dart';
import '../theme/app_theme.dart';

enum MascotMood {
  idle,
  happy,
  encouraging,
  celebrating,
}

/// Animated 3D Explorer Boy & Helper Robot companion rendered directly from
/// production WebP sprites (`explorer_boy.webp` & `helper_robot.webp`) with
/// smooth breathing, floating, happy jump, and encouraging tilt animations.
class MascotCompanion extends StatefulWidget {
  const MascotCompanion({
    super.key,
    this.mood = MascotMood.idle,
    this.size = 110,
    this.speechBubble,
    this.showRobot = true,
  });

  final MascotMood mood;
  final double size;
  final String? speechBubble;
  final bool showRobot;

  @override
  State<MascotCompanion> createState() => _MascotCompanionState();
}

class _MascotCompanionState extends State<MascotCompanion>
    with TickerProviderStateMixin {
  late final AnimationController _idleController;
  late final AnimationController _reactController;

  @override
  void initState() {
    super.initState();
    _idleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);

    _reactController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
    );
  }

  @override
  void didUpdateWidget(covariant MascotCompanion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mood != oldWidget.mood && widget.mood != MascotMood.idle) {
      _reactController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _idleController.dispose();
    _reactController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        AnimatedBuilder(
          animation: Listenable.merge([_idleController, _reactController]),
          builder: (context, child) {
            final breathe = math.sin(_idleController.value * math.pi);
            final react = _reactController.value;

            double dy = -breathe * 4.0;
            double tilt = 0.0;
            double scale = 1.0 + breathe * 0.025;

            if (widget.mood == MascotMood.happy ||
                widget.mood == MascotMood.celebrating) {
              final jump = math.sin(react * math.pi);
              dy -= jump * (widget.mood == MascotMood.celebrating ? 22.0 : 14.0);
              scale += jump * 0.08;
            } else if (widget.mood == MascotMood.encouraging) {
              tilt = math.sin(react * math.pi * 2) * 0.14;
            }

            final robotHover =
                math.cos(_idleController.value * math.pi * 2) * 5.0;
            final robotScale = 1.0 +
                (widget.mood == MascotMood.happy ||
                        widget.mood == MascotMood.celebrating
                    ? math.sin(react * math.pi) * 0.10
                    : 0.0);

            return SizedBox(
              width: widget.showRobot ? widget.size * 1.32 : widget.size,
              height: widget.size,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  // Soft grounded floor shadow
                  Positioned(
                    bottom: 2,
                    child: Container(
                      width: widget.size * 0.68,
                      height: widget.size * 0.12,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  // Explorer Boy 3D WebP Sprite
                  Transform.translate(
                    offset:
                        Offset(widget.showRobot ? -widget.size * 0.14 : 0, dy),
                    child: Transform.rotate(
                      angle: tilt,
                      child: Transform.scale(
                        scale: scale,
                        child: Image.asset(
                          AppAssets.explorerBoy,
                          width: widget.size,
                          height: widget.size,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.medium,
                        ),
                      ),
                    ),
                  ),
                  // Floating Helper Robot 3D WebP Sprite
                  if (widget.showRobot)
                    Positioned(
                      right: -4,
                      bottom: widget.size * 0.08 - robotHover,
                      child: Transform.scale(
                        scale: robotScale,
                        child: Image.asset(
                          AppAssets.helperRobot,
                          width: widget.size * 0.54,
                          height: widget.size * 0.54,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.medium,
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
        if (widget.speechBubble != null && widget.speechBubble!.isNotEmpty) ...[
          const SizedBox(width: 8),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: AppColors.skyMid,
                  width: 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.10),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Text(
                widget.speechBubble!,
                style: AppTheme.arabicText(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
