import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// Optional global hook so [Tactile3DButton] can trigger the pop SFX without
/// creating a circular import on the audio service.
VoidCallback? globalButtonSfxCallback;

/// Global haptics toggle controlled by the in-app Sound & Haptics toggle.
bool globalHapticsEnabled = true;

/// A chunky, joyful 3D extruded toy button with glossy top specular highlight,
/// physical press-down depth animation, haptic feedback, and pop SFX.
class Tactile3DButton extends StatefulWidget {
  const Tactile3DButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.color = AppColors.emerald,
    this.gradientColors,
    this.shadowColor,
    this.borderRadius = 20,
    this.depth = 6,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    this.width,
    this.height,
    this.enabled = true,
    this.playSfx = true,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final Color color;
  final List<Color>? gradientColors;
  final Color? shadowColor;
  final double borderRadius;
  final double depth;
  final EdgeInsetsGeometry padding;
  final double? width;
  final double? height;
  final bool enabled;
  final bool playSfx;

  @override
  State<Tactile3DButton> createState() => _Tactile3DButtonState();
}

class _Tactile3DButtonState extends State<Tactile3DButton> {
  bool _isPressed = false;

  bool get _isInteractive => widget.enabled && widget.onPressed != null;

  void _handleTapDown(TapDownDetails _) {
    if (!_isInteractive) return;
    setState(() => _isPressed = true);
    if (globalHapticsEnabled) {
      HapticFeedback.lightImpact();
    }
  }

  void _handleTapUp(TapUpDetails _) {
    if (!_isInteractive) return;
    setState(() => _isPressed = false);
    if (widget.playSfx) {
      globalButtonSfxCallback?.call();
    }
    widget.onPressed?.call();
  }

  void _handleTapCancel() {
    if (_isPressed) {
      setState(() => _isPressed = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final baseColor = _isInteractive ? widget.color : const Color(0xFFCBD5E1);
    final depthColor = _isInteractive
        ? (widget.shadowColor ?? AppColors.darken(baseColor, 0.22))
        : const Color(0xFF94A3B8);
    final highlightColor = AppColors.lighten(baseColor, 0.14);
    final currentOffset = _isPressed ? widget.depth : 0.0;

    return GestureDetector(
      onTapDown: _handleTapDown,
      onTapUp: _handleTapUp,
      onTapCancel: _handleTapCancel,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: widget.width,
        height: widget.height != null ? widget.height! + widget.depth : null,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // 3D Extruded Bottom Lip + Soft Floor Shadow
            Positioned.fill(
              top: widget.depth,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: depthColor,
                  borderRadius: BorderRadius.circular(widget.borderRadius),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: _isPressed ? 0.10 : 0.22),
                      blurRadius: _isPressed ? 4 : 10,
                      offset: Offset(0, _isPressed ? 2 : 5),
                    ),
                  ],
                ),
              ),
            ),
            // Animated Main Toy Surface
            AnimatedContainer(
              duration: const Duration(milliseconds: 80),
              curve: Curves.easeOut,
              transform: Matrix4.translationValues(0, currentOffset, 0),
              margin: EdgeInsets.only(bottom: widget.depth),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: widget.gradientColors != null
                      ? Alignment.centerRight
                      : Alignment.topCenter,
                  end: widget.gradientColors != null
                      ? Alignment.centerLeft
                      : Alignment.bottomCenter,
                  colors: (_isInteractive && widget.gradientColors != null)
                      ? widget.gradientColors!
                      : [highlightColor, baseColor],
                ),
                borderRadius: BorderRadius.circular(widget.borderRadius),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.35),
                  width: 1.5,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(widget.borderRadius - 1),
                child: Stack(
                  children: [
                    // Glossy Top Specular Strip
                    Positioned(
                      top: 3,
                      left: 10,
                      right: 10,
                      height: 9,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(99),
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.white.withValues(alpha: 0.45),
                              Colors.white.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Content
                    Container(
                      width: widget.width,
                      height: widget.height,
                      padding: widget.padding,
                      alignment: Alignment.center,
                      child: widget.child,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A soft 3D toy container card with extruded rim and glossy top highlight.
class Tactile3DCard extends StatelessWidget {
  const Tactile3DCard({
    super.key,
    required this.child,
    this.color = Colors.white,
    this.rimColor,
    this.borderRadius = 24,
    this.depth = 5,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });

  final Widget child;
  final Color color;
  final Color? rimColor;
  final double borderRadius;
  final double depth;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final effectiveRim = rimColor ?? AppColors.darken(color, 0.14);
    final body = Container(
      decoration: BoxDecoration(
        color: effectiveRim,
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      padding: EdgeInsets.only(bottom: depth),
      child: Container(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.65),
            width: 1.5,
          ),
        ),
        padding: padding,
        child: child,
      ),
    );

    if (onTap == null) return body;
    return GestureDetector(
      onTap: () {
        if (globalHapticsEnabled) {
          HapticFeedback.selectionClick();
        }
        globalButtonSfxCallback?.call();
        onTap?.call();
      },
      child: body,
    );
  }
}
