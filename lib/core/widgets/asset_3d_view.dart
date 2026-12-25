import 'dart:io';

import 'package:flutter/material.dart';

import '../constants/app_assets.dart';
import '../theme/app_theme.dart';

/// Displays a 3D asset from `assets/images/3d/<name>.webp` when bundled,
/// a custom local image file path if provided, an emoji badge if [name] is an
/// emoji/visual string, or a lush 3D-shaded procedural clay illustration fallback
/// so nothing ever breaks or renders a missing-image box.
class Asset3DView extends StatelessWidget {
  const Asset3DView({
    super.key,
    required this.name,
    this.size = 64,
    this.fallbackColor,
    this.borderRadius = 18,
  });

  /// Can be:
  /// - A logical 3D asset key like `book_3d`, `island_3d`, `galaxy_3d`
  /// - A local file path (e.g. from Parent Studio's `image_picker`)
  /// - An emoji string like `🐱`, `🍎`
  final String name;
  final double size;
  final Color? fallbackColor;
  final double borderRadius;

  bool get _isFilePath {
    if (name.isEmpty) return false;
    return name.contains('/') || name.contains('\\');
  }

  bool get _looksLikeAssetKey {
    if (name.isEmpty) return false;
    return RegExp(r'^[a-zA-Z0-9_\-]+(\.webp|\.png)?$').hasMatch(name.trim());
  }

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return _Procedural3DBadge(
        assetKey: 'sparkle_3d',
        size: size,
        overrideColor: fallbackColor,
        borderRadius: borderRadius,
      );
    }

    // 1. Custom image saved from gallery by Parent Studio
    if (_isFilePath && !trimmed.startsWith('assets/')) {
      final file = File(trimmed);
      if (file.existsSync()) {
        return Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(borderRadius),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 8,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(borderRadius),
            child: Image.file(
              file,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _Procedural3DBadge(
                assetKey: 'sparkle_3d',
                size: size,
                overrideColor: fallbackColor,
                borderRadius: borderRadius,
              ),
            ),
          ),
        );
      }
    }

    // 2. Emoji or short visual symbol (e.g. "🐱", "🍎")
    if (!_looksLikeAssetKey && !trimmed.startsWith('assets/')) {
      return _Emoji3DMedallion(
        emoji: trimmed,
        size: size,
        color: fallbackColor ?? AppColors.sunny,
        borderRadius: borderRadius,
      );
    }

    // 3. Map legacy/logical keys to real 3D WebP sprites where available
    final mappedPath = _resolveLogicalSprite(trimmed);
    final assetPath = mappedPath ??
        (trimmed.startsWith('assets/')
            ? trimmed
            : trimmed.endsWith('.webp') || trimmed.endsWith('.png')
                ? 'assets/images/3d/$trimmed'
                : 'assets/images/3d/$trimmed.webp');

    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        assetPath,
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => _Procedural3DBadge(
          assetKey: trimmed,
          size: size,
          overrideColor: fallbackColor,
          borderRadius: borderRadius,
        ),
      ),
    );
  }

  String? _resolveLogicalSprite(String key) {
    switch (key.toLowerCase()) {
      case 'avatar_boy':
      case 'explorer_boy':
        return AppAssets.explorerBoy;
      case 'avatar_robot':
      case 'helper_robot':
        return AppAssets.helperRobot;
      case 'avatar_star':
      case 'star_3d':
      case 'reward_star':
        return AppAssets.rewardStar;
      case 'chest_3d':
      case 'treasure_chest':
      case 'map_3d':
        return AppAssets.treasureChest;
      case 'island_3d':
      case 'school_3d':
        return AppAssets.buildingCastleSchool;
      case 'galaxy_3d':
      case 'spaceship':
        return AppAssets.spaceship;
      case 'duel_3d':
        return AppAssets.explorerBoy;
      case 'memory_3d':
        return AppAssets.rewardStar;
      case 'animal_3d':
        return AppAssets.buildingAnimalPark;
      case 'coin_3d':
      case 'gold_coin':
        return AppAssets.goldCoin;
      case 'heart_3d':
      case 'heart_energy':
        return AppAssets.heartEnergy;
      case 'app_logo':
        return AppAssets.appLogo;
      default:
        return null;
    }
  }
}

class _Emoji3DMedallion extends StatelessWidget {
  const _Emoji3DMedallion({
    required this.emoji,
    required this.size,
    required this.color,
    required this.borderRadius,
  });

  final String emoji;
  final double size;
  final Color color;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final light = AppColors.lighten(color, 0.25);
    final dark = AppColors.darken(color, 0.18);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: RadialGradient(
          center: const Alignment(-0.35, -0.4),
          radius: 1.0,
          colors: [Colors.white, light, color],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.8),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: dark.withValues(alpha: 0.35),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        emoji,
        style: TextStyle(fontSize: size * 0.56),
      ),
    );
  }
}

class _Procedural3DBadge extends StatelessWidget {
  const _Procedural3DBadge({
    required this.assetKey,
    required this.size,
    required this.borderRadius,
    this.overrideColor,
  });

  final String assetKey;
  final double size;
  final double borderRadius;
  final Color? overrideColor;

  _BadgeSpec _resolveSpec(String key) {
    final k = key.toLowerCase();
    if (k.contains('island')) {
      return const _BadgeSpec(Icons.landscape_rounded, Color(0xFF10B981), '🏝️');
    }
    if (k.contains('galaxy') || k.contains('space')) {
      return const _BadgeSpec(Icons.rocket_launch_rounded, Color(0xFF6366F1), '🚀');
    }
    if (k.contains('duel') || k.contains('hero')) {
      return const _BadgeSpec(Icons.shield_rounded, Color(0xFFF43F5E), '⚔️');
    }
    if (k.contains('map') || k.contains('explorer')) {
      return const _BadgeSpec(Icons.explore_rounded, Color(0xFFF59E0B), '🗺️');
    }
    if (k.contains('memory') || k.contains('puzzle')) {
      return const _BadgeSpec(Icons.extension_rounded, Color(0xFFA855F7), '🧩');
    }
    if (k.contains('book') || k.contains('school')) {
      return const _BadgeSpec(Icons.menu_book_rounded, Color(0xFF2563EB), '📘');
    }
    if (k.contains('mic') || k.contains('speak')) {
      return const _BadgeSpec(Icons.mic_rounded, Color(0xFF0D9488), '🎙️');
    }
    if (k.contains('toy') || k.contains('kg')) {
      return const _BadgeSpec(Icons.toys_rounded, Color(0xFFF59E0B), '🧸');
    }
    if (k.contains('animal')) {
      return const _BadgeSpec(Icons.pets_rounded, Color(0xFF22C55E), '🦁');
    }
    if (k.contains('chest') || k.contains('treasure')) {
      return const _BadgeSpec(Icons.card_giftcard_rounded, Color(0xFFD97706), '🎁');
    }
    if (k.contains('avatar_boy')) {
      return const _BadgeSpec(Icons.face_rounded, Color(0xFF38BDF8), '🧑‍🚀');
    }
    if (k.contains('avatar_girl')) {
      return const _BadgeSpec(Icons.face_3_rounded, Color(0xFFEC4899), '👧');
    }
    if (k.contains('avatar_robot')) {
      return const _BadgeSpec(Icons.smart_toy_rounded, Color(0xFF14B8A6), '🤖');
    }
    if (k.contains('avatar_lion')) {
      return const _BadgeSpec(Icons.pets_rounded, Color(0xFFF59E0B), '🦁');
    }
    if (k.contains('avatar_owl')) {
      return const _BadgeSpec(Icons.auto_stories_rounded, Color(0xFF8B5CF6), '🦉');
    }
    if (k.contains('avatar_star')) {
      return const _BadgeSpec(Icons.star_rounded, Color(0xFFEAB308), '⭐');
    }
    return const _BadgeSpec(Icons.auto_awesome_rounded, Color(0xFF3B82F6), '✨');
  }

  @override
  Widget build(BuildContext context) {
    final spec = _resolveSpec(assetKey);
    final base = overrideColor ?? spec.color;
    final light = AppColors.lighten(base, 0.24);
    final dark = AppColors.darken(base, 0.24);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: dark,
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: dark.withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      padding: EdgeInsets.only(bottom: (size * 0.08).clamp(3.0, 7.0)),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(borderRadius),
          gradient: RadialGradient(
            center: const Alignment(-0.35, -0.45),
            radius: 1.05,
            colors: [light, base, dark],
            stops: const [0.0, 0.62, 1.0],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.55),
            width: 1.6,
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Glossy curved specular highlight
            Positioned(
              top: size * 0.08,
              left: size * 0.16,
              right: size * 0.16,
              height: size * 0.22,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(99),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.white.withValues(alpha: 0.52),
                      Colors.white.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
            Icon(
              spec.icon,
              size: size * 0.52,
              color: Colors.white,
              shadows: [
                Shadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  offset: const Offset(0, 2),
                  blurRadius: 4,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BadgeSpec {
  const _BadgeSpec(this.icon, this.color, this.emoji);
  final IconData icon;
  final Color color;
  final String emoji;
}
