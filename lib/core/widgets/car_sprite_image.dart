import 'package:flutter/material.dart';

import '../../data/car_models.dart';

/// Displays a car's transparent 3D isometric `.webp` sprite with graceful `.png`
/// fallback and optional horizontal flip (so city traffic headlights point forward).
class CarSpriteImage extends StatelessWidget {
  const CarSpriteImage({
    super.key,
    required this.car,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.flipX = false,
  });

  final CarModel car;
  final double? width;
  final double? height;
  final BoxFit fit;
  final bool flipX;

  @override
  Widget build(BuildContext context) {
    final img = Image.asset(
      car.assetPath,
      width: width,
      height: height,
      fit: fit,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, __, ___) => Image.asset(
        car.pngFallbackPath,
        width: width,
        height: height,
        fit: fit,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => SizedBox(
          width: width ?? 64,
          height: height ?? 44,
          child: const FittedBox(
            child: Text('🚗'),
          ),
        ),
      ),
    );

    if (!flipX) return img;
    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.diagonal3Values(-1.0, 1.0, 1.0),
      child: img,
    );
  }
}
