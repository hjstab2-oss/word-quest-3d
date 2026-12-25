import 'dart:math' as math;

import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/car_sprite_image.dart';
import '../../../core/widgets/mascot_companion.dart';
import '../../../core/widgets/tactile_3d_button.dart';
import '../../../core/widgets/wood_plaque_header.dart';
import '../../../core/widgets/word_visual_badge.dart';
import '../../../data/car_models.dart';
import '../../../data/models/profile_models.dart';
import '../../../data/models/vocab_models.dart';
import '../../../data/providers/app_providers.dart';
import '../../../providers/garage_providers.dart';
import '../../../services/audio_service.dart';
import '../../../services/srs_service.dart';
import '../../garage/cars_showroom_screen.dart';
import '../driving/driving_hub_screen.dart';
import 'island_buildings.dart';

/// Game 1 — باني المدينة (Arabic City Builder):
/// Living 2.5D Arabic city landscape with sandstone roads, central plaza,
/// waterfront corniche with animated waves & sailboat, city-wide skyline
/// milestones (Lv 3+, 8+, 14+, 21 MAX), and dramatic per-building Lv 0 -> Lv 3
/// visual transformations.
class IslandBuilderScreen extends ConsumerStatefulWidget {
  const IslandBuilderScreen({super.key});

  @override
  ConsumerState<IslandBuilderScreen> createState() =>
      _IslandBuilderScreenState();
}

class _IslandBuilderScreenState extends ConsumerState<IslandBuilderScreen>
    with TickerProviderStateMixin {
  late final AnimationController _ambientCtrl;
  late final AnimationController _trafficCtrl;
  late final ConfettiController _starBurstCtrl;
  int _tabIndex = 0; // 0 = Build City, 1 = Earn Resources
  int? _recentlyBuiltPlot;

  // Living city traffic interactive honk/bonus state (15s cooldown)
  String? _honkingCarId;
  int _honkToken = 0;
  DateTime? _lastTrafficBonusAt;
  Offset? _floatingBonusPos;
  bool _showFloatingBonus = false;

  // Earn Resources fast-paced quiz state
  final math.Random _rng = math.Random();
  List<String> _recentWordIds = [];
  VocabWord? _currentWord;
  List<VocabWord> _options = [];
  bool _answered = false;
  String? _selectedOptId;
  int _quizStreak = 0;
  MascotMood _mood = MascotMood.idle;
  String? _quizFeedback;

  @override
  void initState() {
    super.initState();
    _ambientCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat();
    _trafficCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    )..repeat();
    _starBurstCtrl = ConfettiController(
      duration: const Duration(milliseconds: 1100),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadNextQuizWord());
  }

  @override
  void dispose() {
    _ambientCtrl.dispose();
    _trafficCtrl.dispose();
    _starBurstCtrl.dispose();
    super.dispose();
  }

  String _cityRankTitle(int totalLevels) {
    if (totalLevels >= 16) return 'عاصمة الأبطال 👑';
    if (totalLevels >= 9) return 'مدينة مزدهرة';
    if (totalLevels >= 4) return 'بلدة جميلة';
    return 'قرية ناشئة';
  }

  void _loadNextQuizWord() {
    final pack = ref.read(activePackProvider);
    final profile = ref.read(activeProfileProvider);
    final srs = ref.read(srsServiceProvider);
    final pool = pack.activeWords.isNotEmpty ? pack.activeWords : pack.allWords;
    if (pool.isEmpty) return;

    final target = srs.selectNextWord(
      profileId: profile.id,
      pool: pool,
      excludeWordIds: _recentWordIds,
    );
    if (target == null) return;
    _recentWordIds = SrsService.pushRecentWordId(
      _recentWordIds,
      target.id,
      poolSize: pool.length,
    );

    final optCount = pack.ageMode == AgeMode.earlyKids ? 3 : 4;
    final distractors = pool.where((w) => w.id != target.id).toList()
      ..shuffle(_rng);
    final options = [target, ...distractors.take(optCount - 1)]..shuffle(_rng);

    setState(() {
      _currentWord = target;
      _options = options;
      _answered = false;
      _selectedOptId = null;
      _mood = MascotMood.idle;
      _quizFeedback = null;
    });

    if (_tabIndex == 1) {
      AudioService.instance.speakWord(target);
    }
  }

  Future<void> _onQuizOptionTap(VocabWord picked) async {
    if (_answered || _currentWord == null) return;
    final target = _currentWord!;
    final isCorrect = picked.id == target.id;
    final profile = ref.read(activeProfileProvider);
    final srs = ref.read(srsServiceProvider);

    await srs.recordAnswer(
      profileId: profile.id,
      word: target,
      isCorrect: isCorrect,
    );
    ref.read(srsVersionProvider.notifier).state++;

    if (isCorrect) {
      _quizStreak++;
      final woodGain = 8 + (_quizStreak >= 3 ? 4 : 0);
      final coinGain = 6 + (_quizStreak >= 3 ? 3 : 0);
      AudioService.instance.playCombo(_quizStreak);
      await ref
          .read(islandStateProvider.notifier)
          .addResources(wood: woodGain, stars: 1);
      await ref
          .read(profilesProvider.notifier)
          .awardRewards(coins: coinGain, xp: 8);

      setState(() {
        _answered = true;
        _selectedOptId = picked.id;
        _mood = MascotMood.happy;
        _quizFeedback =
            '+$woodGain 🪵  +$coinGain 🪙  +1 ⭐ (سلسلة $_quizStreak 🔥)';
      });
    } else {
      _quizStreak = 0;
      AudioService.instance.playWrong();
      final pack = ref.read(activePackProvider);
      setState(() {
        _answered = true;
        _selectedOptId = picked.id;
        _mood = MascotMood.encouraging;
        _quizFeedback =
            pack.ageMode == AgeMode.earlyKids && WordVisualBadge.hasVisual(target)
                ? '❌ خطأ! ✅ الإجابة الصحيحة: ${target.cleanEn} = ${target.visual}'
                : '❌ خطأ! ✅ الإجابة الصحيحة: ${target.shortAr}';
      });
      Future<void>.delayed(const Duration(milliseconds: 260), () {
        if (mounted) AudioService.instance.speakWord(target);
      });
    }

    await Future<void>.delayed(Duration(milliseconds: isCorrect ? 750 : 2200));
    if (!mounted) return;
    _loadNextQuizWord();
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(activeProfileProvider);
    final city = ref.watch(islandStateProvider);

    return Scaffold(
      body: Stack(
        children: [
          // Living Arabic City Sky + Corniche Waterfront Backdrop
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _ambientCtrl,
              builder: (context, _) {
                return CustomPaint(
                  painter: _CityBackdropPainter(
                    t: _ambientCtrl.value,
                    totalLevels: city.totalLevels,
                  ),
                );
              },
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                WoodPlaqueHeader(
                  title: 'باني المدينة',
                  subtitle: 'مدينة ${profile.name} • ${city.totalBuildings}/7 معالم',
                  compact: true,
                  onBack: () => Navigator.of(context).pop(),
                ),
                // Resource Bar (Wood, Coins, Stars)
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _ResourcePill(
                        emoji: '🪵',
                        label: '${city.wood}',
                        bg: const Color(0xFFFEF3C7),
                        border: AppColors.woodBase,
                      ),
                      const SizedBox(width: 8),
                      _ResourcePill(
                        spriteAsset: AppAssets.goldCoin,
                        label: '${profile.coins}',
                        bg: const Color(0xFFFEF9C3),
                        border: AppColors.sunnyDark,
                      ),
                      const SizedBox(width: 8),
                      _ResourcePill(
                        spriteAsset: AppAssets.rewardStar,
                        label: '${city.stars}',
                        bg: const Color(0xFFEDE9FE),
                        border: AppColors.royal,
                      ),
                    ],
                  ),
                ),
                // Mode Tabs + Quick Showroom & Driving Arena Shortcuts
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 5, 12, 6),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Tactile3DButton(
                          color: _tabIndex == 0
                              ? AppColors.emerald
                              : Colors.white.withValues(alpha: 0.92),
                          shadowColor:
                              _tabIndex == 0 ? null : const Color(0xFFCBD5E1),
                          depth: 4,
                          padding: const EdgeInsets.symmetric(
                            vertical: 9,
                            horizontal: 6,
                          ),
                          onPressed: () => setState(() => _tabIndex = 0),
                          child: Text(
                            '🏙️ مدينتك',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.arabicText(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w900,
                              color: _tabIndex == 0
                                  ? Colors.white
                                  : AppColors.textDark,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        flex: 3,
                        child: Tactile3DButton(
                          color: _tabIndex == 1
                              ? AppColors.sunny
                              : Colors.white.withValues(alpha: 0.92),
                          shadowColor:
                              _tabIndex == 1 ? null : const Color(0xFFCBD5E1),
                          depth: 4,
                          padding: const EdgeInsets.symmetric(
                            vertical: 9,
                            horizontal: 6,
                          ),
                          onPressed: () {
                            setState(() => _tabIndex = 1);
                            if (_currentWord != null) {
                              AudioService.instance.speakWord(_currentWord!);
                            }
                          },
                          child: Text(
                            '⚡ موارد',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.arabicText(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w900,
                              color: _tabIndex == 1
                                  ? AppColors.woodDark
                                  : AppColors.textDark,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        flex: 3,
                        child: Tactile3DButton(
                          color: const Color(0xFF1E293B),
                          depth: 4,
                          padding: const EdgeInsets.symmetric(
                            vertical: 9,
                            horizontal: 6,
                          ),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const CarsShowroomScreen(),
                            ),
                          ),
                          child: Text(
                            '🚗 المعرض',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.arabicText(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w900,
                              color: AppColors.sunny,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        flex: 3,
                        child: Tactile3DButton(
                          color: const Color(0xFFDC2626),
                          depth: 4,
                          padding: const EdgeInsets.symmetric(
                            vertical: 9,
                            horizontal: 6,
                          ),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const DrivingHubScreen(),
                            ),
                          ),
                          child: Text(
                            '🏁 قيادة',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.arabicText(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _tabIndex == 0
                      ? _buildCityCanvas(city, profile)
                      : _buildEarnResourcesTab(),
                ),
              ],
            ),
          ),
          // Celebratory Star Burst on Build / Upgrade
          Align(
            alignment: Alignment.center,
            child: ConfettiWidget(
              confettiController: _starBurstCtrl,
              blastDirectionality: BlastDirectionality.explosive,
              numberOfParticles: 28,
              colors: const [
                Color(0xFFFACC15),
                Color(0xFF4ADE80),
                Color(0xFF38BDF8),
                Color(0xFFF472B6),
              ],
              shouldLoop: false,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCityCanvas(IslandState city, ChildProfile profile) {
    // 7 balanced district plots connected by sandstone roads around the central plaza
    const plotCoords = <Offset>[
      Offset(0.50, 0.16), // Royal Summit
      Offset(0.20, 0.32), // West Quarter
      Offset(0.80, 0.32), // East Quarter
      Offset(0.50, 0.43), // Central Plaza
      Offset(0.20, 0.58), // Market District
      Offset(0.80, 0.58), // Park District
      Offset(0.50, 0.71), // Corniche Harbor
    ];

    final totalLevels = city.totalLevels;
    final rankTitle = _cityRankTitle(totalLevels);
    final garage = ref.watch(garageProvider);
    final catalog = ref.watch(iraqiCarsCatalogProvider).valueOrNull;
    final ownedCars = <CarModel>[];
    if (catalog != null) {
      for (final id in garage.ownedCarIds) {
        final found = catalog.findCarById(id);
        if (found != null) ownedCars.add(found);
        if (ownedCars.length == 4) break;
      }
    }

    return Column(
      children: [
        // City Progress Bar + High-Contrast Instruction Pill
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: AppColors.sunnyDark.withValues(alpha: 0.6),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.10),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Image.asset(AppAssets.rewardStar, width: 18, height: 18),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        'مستوى المدينة: $totalLevels / 21 ⭐ — $rankTitle',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.arabicText(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900,
                          color: AppColors.textDark,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    minHeight: 7,
                    value: (totalLevels / 21.0).clamp(0.0, 1.0),
                    backgroundColor: const Color(0xFFE2E8F0),
                    valueColor: AlwaysStoppedAnimation(
                      totalLevels >= 16
                          ? AppColors.sunnyDark
                          : AppColors.emerald,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final h = constraints.maxHeight;
              final plotSize = (w * 0.25).clamp(84.0, 102.0);
              final halfPlot = plotSize * 0.5;
              return AnimatedBuilder(
                animation: Listenable.merge([_ambientCtrl, _trafficCtrl]),
                builder: (context, _) {
                  final t = _ambientCtrl.value;
                  final trafficT = _trafficCtrl.value;
                  final glow = 0.55 + 0.45 * math.sin(t * math.pi * 4);
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // Living 2.5D Arabic City Landscape (Roads, Plaza, Fountain, Palms, Lanterns)
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _ArabicCityLandscapePainter(
                            t: t,
                            totalLevels: totalLevels,
                          ),
                        ),
                      ),
                      // 7 Interactive City Plots with Dramatic Lv 0 -> Lv 3 Visual Upgrades
                      for (var i = 0; i < plotCoords.length; i++)
                        _buildCityPlotWidget(
                          plotIndex: i,
                          left: (w * plotCoords[i].dx - halfPlot)
                              .clamp(4.0, math.max(4.0, w - plotSize - 4.0)),
                          top: (h * plotCoords[i].dy - halfPlot)
                              .clamp(4.0, math.max(4.0, h - plotSize - 8.0)),
                          plotSize: plotSize,
                          placement: city.plots[i],
                          glow: glow,
                          t: t,
                          city: city,
                          profile: profile,
                        ),
                      // Living City Traffic: Up to 4 owned cars cruising on the sandstone roads!
                      for (var cIdx = 0; cIdx < ownedCars.length; cIdx++)
                        _buildRoamingCarWidget(
                          car: ownedCars[cIdx],
                          routeIndex: cIdx,
                          trafficT: trafficT,
                          w: w,
                          h: h,
                        ),
                      // Floating +2 🪙 sparkle bonus popup when tapping a roaming car
                      if (_showFloatingBonus && _floatingBonusPos != null)
                        Positioned(
                          left: (_floatingBonusPos!.dx - 30).clamp(8.0, w - 76),
                          top: (_floatingBonusPos!.dy - 46).clamp(8.0, h - 40),
                          child: IgnorePointer(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.sunny,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: Colors.white,
                                  width: 1.8,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.25),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Text(
                                '+2 🪙 ✨',
                                style: AppTheme.arabicText(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.woodDark,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildCityPlotWidget({
    required int plotIndex,
    required double left,
    required double top,
    required double plotSize,
    required IslandBuildingPlacement? placement,
    required double glow,
    required double t,
    required IslandState city,
    required ChildProfile profile,
  }) {
    final spec =
        placement != null ? findBuildingById(placement.buildingId) : null;
    final isJustBuilt = _recentlyBuiltPlot == plotIndex;

    return Positioned(
      left: left,
      top: top,
      width: plotSize,
      height: plotSize + 10,
      child: GestureDetector(
        onTap: () => _openPlotSheet(plotIndex, placement, city, profile),
        child: TweenAnimationBuilder<double>(
          key: ValueKey(
            'city_plot_${plotIndex}_${placement?.level ?? 0}_${isJustBuilt ? 1 : 0}',
          ),
          tween: Tween(begin: isJustBuilt ? 0.55 : 1.0, end: 1.0),
          duration: const Duration(milliseconds: 520),
          curve: Curves.elasticOut,
          builder: (context, scale, child) =>
              Transform.scale(scale: scale, child: child),
          child: spec == null
              // LEVEL 0: Blueprint plot pad with pulsing golden border & high-contrast badge
              ? Center(
                  child: Container(
                    width: plotSize * 0.76,
                    height: plotSize * 0.76,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFFFEF3C7)
                          .withValues(alpha: 0.78 + glow * 0.18),
                      border: Border.all(
                        color: AppColors.woodBase,
                        width: 2.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFFDE047)
                              .withValues(alpha: glow * 0.55),
                          blurRadius: 12,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.add_circle_rounded,
                          color: AppColors.woodDark,
                          size: 24,
                        ),
                        Container(
                          margin: const EdgeInsets.only(top: 2),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'ابنِ هنا',
                            style: AppTheme.arabicText(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              color: AppColors.woodDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : _CityBuildingTile(
                  spec: spec,
                  level: placement!.level,
                  plotSize: plotSize,
                  t: t,
                ),
        ),
      ),
    );
  }

  Future<void> _openPlotSheet(
    int plotIndex,
    IslandBuildingPlacement? existing,
    IslandState city,
    ChildProfile profile,
  ) async {
    AudioService.instance.playPop();

    if (existing != null) {
      final spec = findBuildingById(existing.buildingId);
      if (spec == null) return;
      final isMax = existing.level >= 3;
      final woodNeed = spec.upgradeWoodCost(existing.level);
      final coinNeed = spec.upgradeCoinCost(existing.level);
      final canAfford = city.wood >= woodNeed && profile.coins >= coinNeed;

      final tierLabel = existing.level == 1
          ? 'التأسيس 🥉'
          : (existing.level == 2 ? 'الازدهار 🥈' : 'المَعلَم الملكي 🥇 MAX');

      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.transparent,
        builder: (ctx) => Container(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 26),
          decoration: const BoxDecoration(
            color: AppColors.cream,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                spec.spriteAsset,
                width: 98,
                height: 98,
                fit: BoxFit.contain,
              ),
              Text(
                '${spec.titleAr} — $tierLabel',
                style: AppTheme.arabicText(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                'محور المفردات: ${spec.categoryAr}',
                style: AppTheme.arabicText(
                  fontSize: 13.5,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 16),
              if (isMax)
                Text(
                  '👑 وصل هذا المَعلَم للمستوى الملكي الأقصى (Lv 3)!',
                  textAlign: TextAlign.center,
                  style: AppTheme.arabicText(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: AppColors.sunnyDark,
                  ),
                )
              else
                Tactile3DButton(
                  color: canAfford ? AppColors.emerald : AppColors.slate,
                  onPressed: canAfford
                      ? () async {
                          final spent = await ref
                              .read(profilesProvider.notifier)
                              .spendCoins(coinNeed);
                          if (!spent) return;
                          await ref
                              .read(islandStateProvider.notifier)
                              .placeOrUpgrade(
                                plotIndex: plotIndex,
                                buildingId: spec.id,
                                woodCost: woodNeed,
                              );
                          await ref
                              .read(profilesProvider.notifier)
                              .awardRewards(xp: 25);
                          if (ctx.mounted) Navigator.of(ctx).pop();
                          _triggerBuildCelebration(plotIndex);
                        }
                      : null,
                  child: Text(
                    'ترقية للمستوى ${existing.level + 1} ($woodNeed 🪵 + $coinNeed 🪙)',
                    style: AppTheme.arabicText(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: canAfford ? Colors.white : const Color(0xFF475569),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
      return;
    }

    // Empty plot -> Choose an Arabic architectural building to build
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 22),
        decoration: const BoxDecoration(
          color: AppColors.cream,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'اختر معلماً لبنائه في مدينتك',
              style: AppTheme.arabicText(
                fontSize: 19,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: kIslandBuildings.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, index) {
                  final b = kIslandBuildings[index];
                  final canAfford =
                      city.wood >= b.woodCost && profile.coins >= b.coinCost;
                  return Tactile3DCard(
                    color: Colors.white,
                    rimColor: canAfford ? b.color : const Color(0xFFCBD5E1),
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: b.color.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          padding: const EdgeInsets.all(4),
                          child: Image.asset(
                            b.spriteAsset,
                            fit: BoxFit.contain,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                b.titleAr,
                                style: AppTheme.arabicText(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              Text(
                                '${b.categoryAr} • ${b.woodCost} 🪵 + ${b.coinCost} 🪙',
                                style: AppTheme.arabicText(
                                  fontSize: 12,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Tactile3DButton(
                          color: canAfford ? AppColors.emerald : AppColors.slate,
                          depth: 4,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          onPressed: canAfford
                              ? () async {
                                  final spent = await ref
                                      .read(profilesProvider.notifier)
                                      .spendCoins(b.coinCost);
                                  if (!spent) return;
                                  await ref
                                      .read(islandStateProvider.notifier)
                                      .placeOrUpgrade(
                                        plotIndex: plotIndex,
                                        buildingId: b.id,
                                        woodCost: b.woodCost,
                                      );
                                  await ref
                                      .read(profilesProvider.notifier)
                                      .awardRewards(xp: 20);
                                  if (ctx.mounted) Navigator.of(ctx).pop();
                                  _triggerBuildCelebration(plotIndex);
                                }
                              : null,
                          child: Text(
                            'بناء',
                            style: AppTheme.arabicText(
                              fontSize: 14,
                              color: canAfford
                                  ? Colors.white
                                  : const Color(0xFF475569),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _triggerBuildCelebration(int plotIndex) {
    AudioService.instance.playBuild();
    _starBurstCtrl.play();
    setState(() => _recentlyBuiltPlot = plotIndex);
  }

  /// Computes smooth (position, movingRight) along the city's paved sandstone roads
  /// for each of up to 4 roaming owned cars.
  (Offset pos, bool movingRight) _sampleCityRoadPose(
    int routeIndex,
    double trafficT,
    double w,
    double h,
  ) {
    final phase = (trafficT + routeIndex * 0.27) % 1.0;

    if (routeIndex == 0) {
      // Upper sandstone boulevard: (0.20 -> 0.80 -> 0.20) at y = 0.32
      final goingRight = phase < 0.5;
      final u = goingRight ? (phase * 2.0) : ((1.0 - phase) * 2.0);
      return (Offset(w * (0.20 + 0.60 * u), h * 0.32), goingRight);
    }
    if (routeIndex == 1) {
      // Lower sandstone boulevard: (0.80 -> 0.20 -> 0.80) at y = 0.58
      final goingLeft = phase < 0.5;
      final u = goingLeft ? (phase * 2.0) : ((1.0 - phase) * 2.0);
      return (Offset(w * (0.80 - 0.60 * u), h * 0.58), !goingLeft);
    }

    // Perimeter loop along all 4 connected district avenues
    final waypoints = routeIndex == 2
        ? const [
            Offset(0.20, 0.32),
            Offset(0.80, 0.32),
            Offset(0.80, 0.58),
            Offset(0.20, 0.58),
          ]
        : const [
            Offset(0.80, 0.58),
            Offset(0.20, 0.58),
            Offset(0.20, 0.32),
            Offset(0.80, 0.32),
          ];

    final segFloat = phase * 4.0;
    final segIdx = segFloat.floor() % 4;
    final segU = segFloat - segFloat.floor();
    final a = waypoints[segIdx];
    final b = waypoints[(segIdx + 1) % 4];
    final x = a.dx + (b.dx - a.dx) * segU;
    final y = a.dy + (b.dy - a.dy) * segU;
    final dx = b.dx - a.dx;
    final movingRight = dx == 0 ? (a.dx >= 0.5) : dx > 0;
    return (Offset(w * x, h * y), movingRight);
  }

  Widget _buildRoamingCarWidget({
    required CarModel car,
    required int routeIndex,
    required double trafficT,
    required double w,
    required double h,
  }) {
    final (pos, movingRight) = _sampleCityRoadPose(routeIndex, trafficT, w, h);
    const carW = 54.0;
    const carH = 38.0;
    final isHonking = _honkingCarId == car.id;

    return Positioned(
      left: (pos.dx - carW * 0.5).clamp(2.0, math.max(2.0, w - carW - 2.0)),
      top: (pos.dy - carH * 0.55).clamp(2.0, math.max(2.0, h - carH - 2.0)),
      width: carW,
      height: carH,
      child: GestureDetector(
        onTap: () => _onRoamingCarTap(car, pos),
        child: TweenAnimationBuilder<double>(
          key: ValueKey('city_car_${car.id}_${isHonking ? _honkToken : 0}'),
          tween: Tween(begin: isHonking ? -11.0 : 0.0, end: 0.0),
          duration: const Duration(milliseconds: 360),
          curve: Curves.bounceOut,
          builder: (context, hopY, child) => Transform.translate(
            offset: Offset(0, hopY),
            child: child,
          ),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              // Subtle ground shadow under roaming car
              Positioned(
                bottom: 2,
                child: Container(
                  width: 38,
                  height: 8,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              // Car sprite naturally faces LEFT; flip horizontally when driving RIGHT
              CarSpriteImage(
                car: car,
                width: carW,
                height: carH,
                flipX: movingRight,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _onRoamingCarTap(CarModel car, Offset pos) async {
    AudioService.instance.playCarHorn(car.hornPitchHz);
    final now = DateTime.now();
    final canAwardBonus = _lastTrafficBonusAt == null ||
        now.difference(_lastTrafficBonusAt!).inSeconds >= 15;

    setState(() {
      _honkingCarId = car.id;
      _honkToken++;
      if (canAwardBonus) {
        _lastTrafficBonusAt = now;
        _floatingBonusPos = pos;
        _showFloatingBonus = true;
      }
    });

    if (canAwardBonus) {
      await ref.read(profilesProvider.notifier).awardRewards(
            coins: 2,
            xp: 2,
            refillFuelOnRound: false,
          );
      Future<void>.delayed(const Duration(milliseconds: 1100), () {
        if (mounted) setState(() => _showFloatingBonus = false);
      });
    }
  }

  Widget _buildEarnResourcesTab() {
    final word = _currentWord;
    if (word == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final pack = ref.watch(activePackProvider);
    final visualMode =
        pack.ageMode == AgeMode.earlyKids && WordVisualBadge.hasVisual(word);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        MascotCompanion(
          size: 78,
          mood: _mood,
          speechBubble: _quizFeedback ??
              'أجب بسرعة لتجمع الخشب 🪵 والعملات 🪙 والنجوم ⭐ لمدينتك!',
        ),
        const SizedBox(height: 12),
        // Prompt Card (playSfx: false on speaker button so speech is never masked!)
        Tactile3DCard(
          color: Colors.white,
          rimColor: AppColors.ocean,
          borderRadius: 24,
          padding: const EdgeInsets.all(18),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Tactile3DButton(
                color: AppColors.ocean,
                borderRadius: 16,
                depth: 4,
                playSfx: false,
                padding: const EdgeInsets.all(10),
                onPressed: () => AudioService.instance.speakWord(word),
                child: const Icon(
                  Icons.volume_up_rounded,
                  color: Colors.white,
                  size: 28,
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: EnText(
                  word.en,
                  textAlign: TextAlign.center,
                  style: AppTheme.englishText(
                    fontSize: visualMode ? 34 : 30,
                    fontWeight: FontWeight.w900,
                    color: AppColors.oceanDark,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (visualMode)
          Row(
            children: [
              for (final opt in _options)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: Tactile3DButton(
                      color: _answered
                          ? (opt.id == word.id
                              ? AppColors.emerald
                              : (opt.id == _selectedOptId
                                  ? AppColors.coral
                                  : Colors.white))
                          : Colors.white,
                      shadowColor: !_answered ? const Color(0xFFCBD5E1) : null,
                      depth: 6,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 18,
                      ),
                      onPressed: _answered ? null : () => _onQuizOptionTap(opt),
                      child: WordVisualBadge(
                        word: opt,
                        size: 72,
                        showContainer: false,
                      ),
                    ),
                  ),
                ),
            ],
          )
        else
          for (final opt in _options) ...[
            Tactile3DButton(
              color: _answered
                  ? (opt.id == word.id
                      ? AppColors.emerald
                      : (opt.id == _selectedOptId
                          ? AppColors.coral
                          : Colors.white))
                  : Colors.white,
              shadowColor: !_answered ? const Color(0xFFCBD5E1) : null,
              depth: 5,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              onPressed: _answered ? null : () => _onQuizOptionTap(opt),
              child: Text(
                opt.ar,
                textAlign: TextAlign.center,
                style: AppTheme.arabicText(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: _answered &&
                          (opt.id == word.id || opt.id == _selectedOptId)
                      ? Colors.white
                      : AppColors.textDark,
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

/// Renders a placed city building with dramatic Lv 1 / Lv 2 / Lv 3 visual
/// transformations and auto-loads `_lv2.webp` / `_lv3.webp` if added later.
class _CityBuildingTile extends StatelessWidget {
  const _CityBuildingTile({
    required this.spec,
    required this.level,
    required this.plotSize,
    required this.t,
  });

  final IslandBuildingSpec spec;
  final int level;
  final double plotSize;
  final double t;

  String get _tieredSpritePath {
    if (level >= 2 && spec.spriteAsset.endsWith('.webp')) {
      return spec.spriteAsset.replaceFirst('.webp', '_lv$level.webp');
    }
    return spec.spriteAsset;
  }

  @override
  Widget build(BuildContext context) {
    final double scale = level == 1 ? 0.84 : (level == 2 ? 0.98 : 1.12);
    final double pulse = 0.65 + 0.35 * math.sin(t * math.pi * 4);
    final double baseSpriteDim = plotSize * 0.78 * scale;

    final Color badgeColor = level == 1
        ? const Color(0xFFB45309) // Bronze
        : (level == 2
            ? const Color(0xFF2563EB) // Sapphire
            : const Color(0xFFD97706)); // Royal Gold

    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        // LEVEL 3: Radiant Golden Aura + Pulsing Light Rays + Orbiting Sparkles
        if (level >= 3) ...[
          Positioned(
            top: -10,
            child: Transform.rotate(
              angle: t * math.pi * 2,
              child: CustomPaint(
                size: Size(plotSize * 1.05, plotSize * 1.05),
                painter: _RoyalRaysPainter(pulse: pulse),
              ),
            ),
          ),
          // Orbiting sparkle stars
          for (var s = 0; s < 3; s++)
            Positioned(
              left: plotSize * 0.5 +
                  math.cos(t * math.pi * 2 + s * 2.1) * (plotSize * 0.44) -
                  6,
              top: plotSize * 0.38 +
                  math.sin(t * math.pi * 2 + s * 2.1) * (plotSize * 0.28) -
                  6,
              child: const Text('✨', style: TextStyle(fontSize: 12)),
            ),
        ],

        // Sandstone Foundation Ring (Lv 1+) + Expanded Courtyard Glow (Lv 2+)
        Positioned(
          bottom: 18,
          child: Container(
            width: plotSize * (level == 1 ? 0.74 : (level == 2 ? 0.86 : 0.96)),
            height: 20,
            decoration: BoxDecoration(
              color: level >= 3
                  ? const Color(0xFFFEF08A).withValues(alpha: 0.78)
                  : (level == 2
                      ? const Color(0xFFFDE68A).withValues(alpha: 0.75)
                      : const Color(0xFFD6B98C).withValues(alpha: 0.70)),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(
                color: level >= 3
                    ? const Color(0xFFF59E0B)
                    : (level == 2 ? AppColors.ocean : AppColors.woodBase),
                width: level >= 3 ? 2.0 : 1.4,
              ),
              boxShadow: [
                BoxShadow(
                  color: (level >= 3 ? const Color(0xFFFACC15) : Colors.black)
                      .withValues(alpha: level >= 3 ? 0.45 : 0.22),
                  blurRadius: level >= 3 ? 12 : 5,
                ),
              ],
            ),
          ),
        ),

        // LEVEL 2+: Side Palm Trees & Glowing Warm Arabic Lanterns
        if (level >= 2) ...[
          Positioned(
            left: -4,
            bottom: 24,
            child: Text(
              level >= 3 ? '🌴' : '🌿',
              style: const TextStyle(fontSize: 16),
            ),
          ),
          Positioned(
            right: -4,
            bottom: 24,
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFFDE047).withValues(alpha: pulse * 0.7),
                    blurRadius: 8,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: const Text('🏮', style: TextStyle(fontSize: 15)),
            ),
          ),
        ],

        // 3D Architectural Sprite (tries `_lv2`/`_lv3` first, falls back to base)
        Positioned(
          top: level == 3 ? -6 : (level == 2 ? 0 : 6),
          child: Image.asset(
            _tieredSpritePath,
            width: baseSpriteDim,
            height: baseSpriteDim,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, __, ___) => Image.asset(
              spec.spriteAsset,
              width: baseSpriteDim,
              height: baseSpriteDim,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
            ),
          ),
        ),

        // LEVEL 3: Floating 3-Star Gold Crown Crest at top
        if (level >= 3)
          Positioned(
            top: -16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFDE047), Color(0xFFD97706)],
                ),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white, width: 1.2),
              ),
              child: const Text(
                '👑 ★★★',
                style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900),
              ),
            ),
          ),

        // Tiered Label Badge at Bottom
        Positioned(
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: badgeColor, width: 1.6),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.16),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  level == 1 ? '🥉' : (level == 2 ? '🥈' : '🥇'),
                  style: const TextStyle(fontSize: 9.5),
                ),
                const SizedBox(width: 2),
                Text(
                  spec.titleAr,
                  style: AppTheme.arabicText(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    color: AppColors.textDark,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RoyalRaysPainter extends CustomPainter {
  _RoyalRaysPainter({required this.pulse});
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.48;
    final rayPaint = Paint()
      ..color = const Color(0xFFFDE047).withValues(alpha: 0.24 * pulse)
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < 12; i++) {
      final a = (i / 12) * math.pi * 2;
      canvas.drawLine(
        center + Offset(math.cos(a) * (radius * 0.35), math.sin(a) * (radius * 0.35)),
        center + Offset(math.cos(a) * radius, math.sin(a) * radius),
        rayPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RoyalRaysPainter oldDelegate) =>
      oldDelegate.pulse != pulse;
}

class _ResourcePill extends StatelessWidget {
  const _ResourcePill({
    this.emoji,
    this.spriteAsset,
    required this.label,
    required this.bg,
    required this.border,
  });

  final String? emoji;
  final String? spriteAsset;
  final String label;
  final Color bg;
  final Color border;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (spriteAsset != null)
            Image.asset(spriteAsset!, width: 19, height: 19, fit: BoxFit.contain)
          else if (emoji != null)
            Text(emoji!, style: const TextStyle(fontSize: 16)),
          const SizedBox(width: 5),
          Text(
            label,
            style: AppTheme.arabicText(fontSize: 14, fontWeight: FontWeight.w900),
          ),
        ],
      ),
    );
  }
}

/// Warm Arabic sky, gliding birds (Lv 14+), and sparkling waterfront corniche
/// with animated waves and a drifting traditional wooden sailboat.
class _CityBackdropPainter extends CustomPainter {
  _CityBackdropPainter({required this.t, required this.totalLevels});
  final double t;
  final int totalLevels;

  @override
  void paint(Canvas canvas, Size size) {
    // Warm sunlit sky
    final skyRect = Rect.fromLTWH(0, 0, size.width, size.height * 0.80);
    canvas.drawRect(
      skyRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: totalLevels >= 21
              ? const [Color(0xFF0EA5E9), Color(0xFF7DD3FC), Color(0xFFFEF08A)]
              : const [Color(0xFF38BDF8), Color(0xFF7DD3FC), Color(0xFFE0F2FE)],
        ).createShader(skyRect),
    );

    // Drifting clouds
    final cloudPaint = Paint()..color = Colors.white.withValues(alpha: 0.82);
    for (var i = 0; i < 3; i++) {
      final cx =
          ((t * size.width * 1.15 + i * size.width * 0.40) % (size.width + 120)) -
              60;
      final cy = size.height * (0.12 + i * 0.07);
      canvas.drawCircle(Offset(cx, cy), 20, cloudPaint);
      canvas.drawCircle(Offset(cx + 18, cy - 5), 24, cloudPaint);
      canvas.drawCircle(Offset(cx + 38, cy + 2), 18, cloudPaint);
    }

    // Lv 14+: Gliding birds across the sky
    if (totalLevels >= 14) {
      final birdPaint = Paint()
        ..color = const Color(0xFF334155).withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      for (var b = 0; b < 3; b++) {
        final bx =
            ((t * size.width * 1.4 + b * 75) % (size.width + 80)) - 40;
        final by = size.height * (0.18 + b * 0.03) +
            math.sin(t * math.pi * 6 + b) * 4;
        final wing = math.sin(t * math.pi * 12 + b) * 4;
        canvas.drawLine(Offset(bx - 7, by - wing), Offset(bx, by), birdPaint);
        canvas.drawLine(Offset(bx, by), Offset(bx + 7, by - wing), birdPaint);
      }
    }

    // Waterfront Corniche / River Edge at bottom
    final waterTop = size.height * 0.78;
    final waterRect =
        Rect.fromLTWH(0, waterTop, size.width, size.height - waterTop);
    canvas.drawRect(
      waterRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF06B6D4), Color(0xFF0284C7), Color(0xFF0369A1)],
        ).createShader(waterRect),
    );

    // Stone Corniche Promenade wall
    canvas.drawRect(
      Rect.fromLTWH(0, waterTop - 10, size.width, 12),
      Paint()..color = const Color(0xFFE7C89A),
    );

    // Animated sparkling waves
    final wavePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.30)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    for (var row = 0; row < 3; row++) {
      final baseY = waterTop + 18 + row * 24;
      final path = Path();
      for (double x = 0; x <= size.width; x += 18) {
        final y =
            baseY + math.sin((x / 36) + t * math.pi * 2 + row * 1.4) * 3.5;
        if (x == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(path, wavePaint);
    }

    // Drifting small traditional sailboat silhouette on the corniche water
    final boatX = ((t * size.width * 0.85) % (size.width + 60)) - 30;
    final boatY = waterTop + 34 + math.sin(t * math.pi * 4) * 2.5;
    final hull = Path()
      ..moveTo(boatX - 18, boatY)
      ..lineTo(boatX + 18, boatY)
      ..lineTo(boatX + 12, boatY + 8)
      ..lineTo(boatX - 12, boatY + 8)
      ..close();
    canvas.drawPath(hull, Paint()..color = const Color(0xFF78350F));
    final sail = Path()
      ..moveTo(boatX, boatY - 22)
      ..lineTo(boatX + 14, boatY - 2)
      ..lineTo(boatX, boatY - 2)
      ..close();
    canvas.drawPath(sail, Paint()..color = const Color(0xFFFFFBEB));
  }

  @override
  bool shouldRepaint(covariant _CityBackdropPainter oldDelegate) =>
      oldDelegate.t != t || oldDelegate.totalLevels != totalLevels;
}

/// Illustrated 2.5D Arabic City Terrain: sandstone terrace, paved roads,
/// central octagonal plaza, animated fountain (Lv 8+), palm boulevards & street
/// lanterns (Lv 3+), and golden capital glow (Lv 21).
class _ArabicCityLandscapePainter extends CustomPainter {
  _ArabicCityLandscapePainter({required this.t, required this.totalLevels});
  final double t;
  final int totalLevels;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.44;
    final rx = math.min(size.width * 0.47, 225.0);
    final ry = math.min(size.height * 0.36, 175.0);

    // Warm sandstone city terrace base with 2.5D depth
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy + 12), width: rx * 2.0, height: ry * 1.98),
        const Radius.circular(42),
      ),
      Paint()..color = const Color(0xFFB4834D),
    );

    final terraceRect = Rect.fromCenter(
      center: Offset(cx, cy),
      width: rx * 1.98,
      height: ry * 1.94,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(terraceRect, const Radius.circular(40)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFBBF7D0), Color(0xFF86EFAC), Color(0xFFFDE68A)],
          stops: [0.0, 0.58, 1.0],
        ).createShader(terraceRect),
    );

    // Paved Sandstone Roads connecting the 7 city districts
    final roadBorder = Paint()
      ..color = const Color(0xFFD6B98C)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 22
      ..strokeCap = StrokeCap.round;
    final roadSurface = Paint()
      ..color = const Color(0xFFFEF3C7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 15
      ..strokeCap = StrokeCap.round;

    final roads = [
      (Offset(cx, size.height * 0.16), Offset(cx, size.height * 0.72)),
      (Offset(size.width * 0.20, size.height * 0.32), Offset(size.width * 0.80, size.height * 0.32)),
      (Offset(size.width * 0.20, size.height * 0.58), Offset(size.width * 0.80, size.height * 0.58)),
      (Offset(size.width * 0.20, size.height * 0.32), Offset(size.width * 0.20, size.height * 0.58)),
      (Offset(size.width * 0.80, size.height * 0.32), Offset(size.width * 0.80, size.height * 0.58)),
    ];
    for (final r in roads) {
      canvas.drawLine(r.$1, r.$2, roadBorder);
      canvas.drawLine(r.$1, r.$2, roadSurface);
    }

    // Central Tiled Plaza
    final plazaCenter = Offset(cx, size.height * 0.43);
    canvas.drawCircle(plazaCenter, 42, Paint()..color = const Color(0xFFE7C89A));
    canvas.drawCircle(plazaCenter, 35, Paint()..color = const Color(0xFFFFFBEB));

    // Lv 8+: Animated Central Fountain in the Plaza
    if (totalLevels >= 8) {
      final ripple = 8.0 + math.sin(t * math.pi * 6) * 4.0;
      canvas.drawCircle(
        plazaCenter,
        18,
        Paint()..color = const Color(0xFF38BDF8).withValues(alpha: 0.75),
      );
      canvas.drawCircle(
        plazaCenter,
        ripple,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }

    // Lv 3+: Street Lanterns & Palm Boulevards along the terrace edge
    if (totalLevels >= 3) {
      final lanternGlow = Paint()
        ..color = const Color(0xFFFDE047)
            .withValues(alpha: 0.45 + 0.30 * math.sin(t * math.pi * 4))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
      for (final xFrac in const [0.15, 0.36, 0.64, 0.85]) {
        final p = Offset(size.width * xFrac, size.height * 0.74);
        canvas.drawCircle(p, 7, lanternGlow);
        canvas.drawCircle(p, 3.2, Paint()..color = const Color(0xFFFEF08A));
      }
    }

    // Lv 21 MAX: Golden Capital Shimmer Border
    if (totalLevels >= 21) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(terraceRect, const Radius.circular(40)),
        Paint()
          ..color = const Color(0xFFFACC15)
              .withValues(alpha: 0.55 + 0.35 * math.sin(t * math.pi * 4))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.5,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ArabicCityLandscapePainter oldDelegate) =>
      oldDelegate.t != t || oldDelegate.totalLevels != totalLevels;
}
