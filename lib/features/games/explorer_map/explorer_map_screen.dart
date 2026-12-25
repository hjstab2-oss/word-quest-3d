import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/asset_3d_view.dart';
import '../../../core/widgets/tactile_3d_button.dart';
import '../../../core/widgets/wood_plaque_header.dart';
import '../../../data/models/profile_models.dart';
import '../../../data/models/vocab_models.dart';
import '../../../data/providers/app_providers.dart';
import '../../../services/audio_service.dart';
import 'explorer_expedition_screen.dart';

/// Game 4: Winding illustrated 3D adventure path generated dynamically from
/// the active pack's enabled units (4 stops for Grade 4, 18 for A2, 3 for KG).
class ExplorerMapScreen extends ConsumerWidget {
  const ExplorerMapScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pack = ref.watch(activePackProvider);
    final units = pack.enabledUnits;
    final progressMap = ref.watch(mapProgressProvider);
    final settings = ref.watch(parentSettingsProvider);

    final totalStars = units.fold<int>(
      0,
      (sum, u) => sum + (progressMap[u.unitId]?.stars ?? 0),
    );

    const double stepHeight = 148.0;
    final double mapHeight = math.max(520.0, units.length * stepHeight + 130.0);

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF7DD3FC),
              Color(0xFF86EFAC),
              Color(0xFF4ADE80),
              Color(0xFF22C55E),
            ],
            stops: [0.0, 0.20, 0.65, 1.0],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              WoodPlaqueHeader(
                title: 'خريطة المستكشف',
                subtitle:
                    '${pack.title} • ⭐ $totalStars / ${units.length * 3}',
                compact: true,
                onBack: () => Navigator.of(context).pop(),
              ),
              if (units.isEmpty)
                Expanded(
                  child: Center(
                    child: Tactile3DCard(
                      color: AppColors.cream,
                      child: Text(
                        'لا توجد وحدات مفعلة في هذه الحزمة.\nيمكن تفعيل الوحدات من استوديو الأهل.',
                        textAlign: TextAlign.center,
                        style: AppTheme.arabicText(fontSize: 16),
                      ),
                    ),
                  ),
                )
              else
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: 32),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.maxWidth;
                        final nodeOffsets = _computeNodeOffsets(
                          units.length,
                          width,
                          stepHeight,
                        );

                        return SizedBox(
                          width: width,
                          height: mapHeight,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              // Winding Illustrated Trail + Meadow Decorations
                              Positioned.fill(
                                child: CustomPaint(
                                  painter: _WindingTrailPainter(
                                    points: nodeOffsets,
                                  ),
                                ),
                              ),
                              // Interactive Unit Stops & Treasure Chests
                              for (var i = 0; i < units.length; i++) ...[
                                _buildStopNode(
                                  context: context,
                                  ref: ref,
                                  index: i,
                                  unit: units[i],
                                  pack: pack,
                                  offset: nodeOffsets[i],
                                  progress: progressMap[units[i].unitId] ??
                                      UnitMapProgress(unitId: units[i].unitId),
                                  isUnlocked: settings.unlockAllUnits ||
                                      i == 0 ||
                                      (progressMap[units[i - 1].unitId]
                                              ?.completed ==
                                          true),
                                  hasChest: (i + 1) % 3 == 0 ||
                                      i == units.length - 1,
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Offset> _computeNodeOffsets(int count, double width, double stepHeight) {
    final centerX = width * 0.5;
    final swing = math.min(110.0, width * 0.25);
    return [
      for (var i = 0; i < count; i++)
        Offset(
          centerX + math.sin(i * 1.15) * swing,
          82.0 + i * stepHeight,
        ),
    ];
  }

  Widget _buildStopNode({
    required BuildContext context,
    required WidgetRef ref,
    required int index,
    required VocabUnit unit,
    required VocabPack pack,
    required Offset offset,
    required UnitMapProgress progress,
    required bool isUnlocked,
    required bool hasChest,
  }) {
    final bool canClaimChest =
        hasChest && progress.completed && !progress.chestClaimed;

    return Positioned(
      left: offset.dx - 84,
      top: offset.dy - 46,
      width: 168,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 0-3 Glowing 3D WebP Stars
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var s = 1; s <= 3; s++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Opacity(
                    opacity: s <= progress.stars ? 1.0 : 0.25,
                    child: Image.asset(
                      AppAssets.rewardStar,
                      width: s == 2 ? 28 : 22,
                      height: s == 2 ? 28 : 22,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          // Stop Node Button + Optional Treasure Chest Milestone
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Tactile3DButton(
                width: 82,
                height: 76,
                borderRadius: 28,
                depth: 6,
                color: isUnlocked
                    ? (progress.completed ? AppColors.emerald : AppColors.sunny)
                    : AppColors.slate,
                onPressed: () {
                  if (!isUnlocked) {
                    AudioService.instance.playWrong();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'أكمل المحطة السابقة أولاً لفتح هذه المغامرة! 🔒',
                        ),
                      ),
                    );
                    return;
                  }
                  if (unit.words.isEmpty) return;
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ExplorerExpeditionScreen(
                        unit: unit,
                        pack: pack,
                      ),
                    ),
                  );
                },
                padding: EdgeInsets.zero,
                child: isUnlocked
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Asset3DView(
                            name: unit.themeIcon,
                            size: 38,
                            borderRadius: 12,
                          ),
                          Text(
                            '${index + 1}',
                            style: AppTheme.englishText(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      )
                    : const Icon(
                        Icons.lock_rounded,
                        color: Colors.white70,
                        size: 32,
                      ),
              ),
              // Treasure Chest Milestone Badge
              if (hasChest)
                Positioned(
                  right: -28,
                  bottom: 2,
                  child: GestureDetector(
                    onTap: () async {
                      if (canClaimChest) {
                        AudioService.instance.playVictory();
                        await ref
                            .read(mapProgressProvider.notifier)
                            .claimChest(unit.unitId);
                        await ref
                            .read(profilesProvider.notifier)
                            .awardRewards(coins: 40, xp: 30);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                '🎉 فتحت صندوق الكنز! حصلت على 40 عملة و 30 خبرة!',
                              ),
                            ),
                          );
                        }
                      } else if (!progress.completed) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'أكمل هذه المحطة لفتح صندوق الكنز الذهبي! 🎁',
                            ),
                          ),
                        );
                      }
                    },
                    child: Opacity(
                      opacity: progress.chestClaimed ? 0.45 : 1.0,
                      child: Image.asset(
                        AppAssets.treasureChest,
                        width: canClaimChest ? 52 : 42,
                        height: canClaimChest ? 52 : 42,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 5),
          // Unit Title Label Pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 5,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Text(
              unit.title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.arabicText(
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WindingTrailPainter extends CustomPainter {
  _WindingTrailPainter({required this.points});
  final List<Offset> points;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;

    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 0; i < points.length - 1; i++) {
      final p0 = points[i];
      final p1 = points[i + 1];
      final midY = (p0.dy + p1.dy) / 2;
      path.cubicTo(p0.dx, midY, p1.dx, midY, p1.dx, p1.dy);
    }

    // Outer warm dirt border
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFB45309).withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 28
        ..strokeCap = StrokeCap.round,
    );

    // Sandy golden path core
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFFDE68A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 20
        ..strokeCap = StrokeCap.round,
    );

    // Decorative stepping stones / trees along the meadow
    final treePaint = Paint()..color = const Color(0xFF15803D).withValues(alpha: 0.45);
    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      final treeX = p.dx > size.width * 0.5 ? 36.0 : size.width - 36.0;
      canvas.drawCircle(Offset(treeX, p.dy), 18, treePaint);
      canvas.drawCircle(Offset(treeX + 10, p.dy + 8), 13, treePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _WindingTrailPainter oldDelegate) =>
      oldDelegate.points.length != points.length;
}
