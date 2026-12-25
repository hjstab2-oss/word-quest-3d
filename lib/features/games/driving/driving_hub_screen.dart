import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/car_sprite_image.dart';
import '../../../core/widgets/sky_parallax_background.dart';
import '../../../core/widgets/tactile_3d_button.dart';
import '../../../core/widgets/wood_plaque_header.dart';
import '../../../core/widgets/word_visual_badge.dart';
import '../../../data/car_models.dart';
import '../../../data/models/vocab_models.dart';
import '../../../data/providers/app_providers.dart';
import '../../../providers/garage_providers.dart';
import '../../../services/audio_service.dart';
import '../../garage/cars_showroom_screen.dart';
import 'city_taxi_screen.dart';
import 'driving_3d_screen.dart';
import 'live_radar_game.dart';
import 'word_highway_game.dart';

/// 7th Game Mode Hub — ساحة القيادة التعليمية (Educational Driving Arena):
/// Shows the child's active car (or free Loaner Chery QQ), daily educational
/// Fuel Tank (`⛽ 3/3` + instant 3-word Fuel Station mini-quiz), and all 3
/// driving experiences sharing the active car's stats.
class DrivingHubScreen extends ConsumerStatefulWidget {
  const DrivingHubScreen({super.key});

  @override
  ConsumerState<DrivingHubScreen> createState() => _DrivingHubScreenState();
}

class _DrivingHubScreenState extends ConsumerState<DrivingHubScreen> {
  DrivingTheme _selectedTheme = DrivingTheme.desertDay;
  bool _use3DEngine = true;

  Future<void> _launchWithFuelCheck(
    BuildContext context,
    CarModel car,
    Widget Function() builder, {
    bool deferFuelTo3DReady = false,
  }) async {
    final garage = ref.read(garageProvider);
    if (garage.dailyFuel <= 0) {
      final refilled = await _openFuelStationQuiz(context);
      if (!refilled || !context.mounted) return;
      if (ref.read(garageProvider).dailyFuel <= 0) return;
    }

    if (!deferFuelTo3DReady) {
      final ok = await ref.read(garageProvider.notifier).consumeFuel();
      if (!ok || !context.mounted) return;
    }
    try {
      AudioService.instance.playCarEngine(car.enginePitchHz);
    } catch (_) {}
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => builder()),
    );
  }

  Future<bool> _openFuelStationQuiz(BuildContext context) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const FuelStationQuizSheet(),
    );
    if (result == true && context.mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.emeraldDark,
          content: Text(
            '⛽ أحسنت! تم شحن +1 وقود بنجاح وأصبحت سيارتك جاهزة للانطلاق!',
            style: AppTheme.arabicText(
              fontSize: 13.5,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(iraqiCarsCatalogProvider);
    final garage = ref.watch(garageProvider);
    final activeCar = ref.watch(activeCarProvider);

    return Scaffold(
      body: SkyParallaxBackground(
        child: SafeArea(
          child: catalogAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Column(
              children: [
                WoodPlaqueHeader(
                  title: 'ساحة القيادة 🏁',
                  onBack: () => Navigator.of(context).pop(),
                ),
                Expanded(child: Center(child: Text('تعذر التحميل: $err'))),
              ],
            ),
            data: (catalog) {
              final car = activeCar ?? catalog.loanerCar;
              final isLoaner = garage.isUsingLoaner;

              return Column(
                children: [
                  WoodPlaqueHeader(
                    compact: true,
                    title: 'ساحة القيادة التعليمية 🏁',
                    subtitle: 'قُد سيارتك العراقية وتعلّم الإنجليزية!',
                    onBack: () => Navigator.of(context).pop(),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.cream,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.sunny, width: 1.6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Image.asset(
                            AppAssets.rewardStar,
                            width: 16,
                            height: 16,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${garage.driverStars}',
                            style: AppTheme.arabicText(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w900,
                              color: AppColors.woodDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
                      children: [
                        // Active Car Showcase Card (with Loaner Notice if not owned yet)
                        Tactile3DCard(
                          color: const Color(0xFF0F172A),
                          rimColor: AppColors.sunnyDark,
                          borderRadius: 24,
                          depth: 5,
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  GestureDetector(
                                    onTap: () => AudioService.instance
                                        .playCarHorn(car.hornPitchHz),
                                    child: CarSpriteImage(
                                      car: car,
                                      width: 96,
                                      height: 68,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          isLoaner
                                              ? 'سيارة التدريب (${car.iraqiNickname})'
                                              : car.iraqiNickname,
                                          style: AppTheme.arabicText(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w900,
                                            color: Colors.white,
                                          ),
                                        ),
                                        EnText(
                                          car.nameEn,
                                          style: AppTheme.englishText(
                                            fontSize: 13,
                                            color: AppColors.skyMid,
                                          ),
                                        ),
                                        const SizedBox(height: 5),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          children: [
                                            _MiniStatTag(
                                              text:
                                                  '🪙 ×${car.coinMultiplier}',
                                              bg: AppColors.sunny,
                                              fg: AppColors.woodDark,
                                            ),
                                            _MiniStatTag(
                                              text:
                                                  '🛡️ درع ${car.shieldHits}',
                                              bg: AppColors.ocean,
                                              fg: Colors.white,
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  Tactile3DButton(
                                    color: AppColors.sunny,
                                    borderRadius: 14,
                                    depth: 3,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                    onPressed: () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            const CarsShowroomScreen(),
                                      ),
                                    ),
                                    child: Text(
                                      'المعرض 🚗',
                                      style: AppTheme.arabicText(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w900,
                                        color: AppColors.woodDark,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (isLoaner) ...[
                                const SizedBox(height: 8),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        AppColors.sunny.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: AppColors.sunny
                                          .withValues(alpha: 0.7),
                                    ),
                                  ),
                                  child: Text(
                                    'مستعارة للتدريب — اشترِ سيارتك من المعرض!',
                                    textAlign: TextAlign.center,
                                    style: AppTheme.arabicText(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.cream,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),

                        const SizedBox(height: 12),

                        // Educational Fuel Tank Bar + Instant Fuel Station Refill
                        Tactile3DCard(
                          color: Colors.white,
                          rimColor: garage.dailyFuel > 0
                              ? AppColors.emerald
                              : AppColors.coral,
                          borderRadius: 20,
                          depth: 4,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              const Text('⛽', style: TextStyle(fontSize: 28)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'خزان الوقود اليومي (${garage.dailyFuel} / ${GarageState.maxFuel})',
                                      style: AppTheme.arabicText(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        for (var i = 0;
                                            i < GarageState.maxFuel;
                                            i++)
                                          Expanded(
                                            child: Container(
                                              height: 10,
                                              margin: const EdgeInsets.only(
                                                left: 4,
                                              ),
                                              decoration: BoxDecoration(
                                                color: i < garage.dailyFuel
                                                    ? AppColors.emerald
                                                    : const Color(0xFFE2E8F0),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              if (garage.dailyFuel < GarageState.maxFuel) ...[
                                const SizedBox(width: 8),
                                Tactile3DButton(
                                  color: AppColors.orange,
                                  borderRadius: 14,
                                  depth: 4,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  onPressed: () =>
                                      _openFuelStationQuiz(context),
                                  child: Text(
                                    'اشحن بكلمات ⛽',
                                    style: AppTheme.arabicText(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),

                        const SizedBox(height: 14),

                        // 3 Selectable Pseudo-3D Highway Themes
                        Text(
                          'اختر بيئة الطريق (منظور Traffic Racer 3D):',
                          style: AppTheme.arabicText(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            for (final theme in DrivingTheme.values) ...[
                              if (theme != DrivingTheme.values.first)
                                const SizedBox(width: 6),
                              Expanded(
                                child: GestureDetector(
                                  onTap: () {
                                    globalButtonSfxCallback?.call();
                                    setState(() => _selectedTheme = theme);
                                  },
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 9,
                                      horizontal: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _selectedTheme == theme
                                          ? const Color(0xFF0F172A)
                                          : Colors.white.withValues(alpha: 0.92),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: _selectedTheme == theme
                                            ? AppColors.sunny
                                            : Colors.white,
                                        width: 2,
                                      ),
                                    ),
                                    child: Column(
                                      children: [
                                        Text(
                                          theme.emoji,
                                          style: const TextStyle(fontSize: 20),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          theme.titleAr,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTheme.arabicText(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w900,
                                            color: _selectedTheme == theme
                                                ? AppColors.sunny
                                                : AppColors.textDark,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),

                        const SizedBox(height: 12),

                        // Toggle between True 3D Three.js Traffic-Racer Engine & Lightweight 2.5D Flame Mode
                        Tactile3DCard(
                          color: _use3DEngine
                              ? const Color(0xFF0F172A)
                              : Colors.white,
                          rimColor: _use3DEngine
                              ? AppColors.ocean
                              : const Color(0xFFCBD5E1),
                          borderRadius: 18,
                          depth: 4,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          child: Row(
                            children: [
                              Text(
                                _use3DEngine ? '🏎️' : '⚡',
                                style: const TextStyle(fontSize: 24),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'المحرك ثلاثي الأبعاد 3D (Traffic Racer)',
                                      style: AppTheme.arabicText(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w900,
                                        color: _use3DEngine
                                            ? Colors.white
                                            : AppColors.textDark,
                                      ),
                                    ),
                                    Text(
                                      _use3DEngine
                                          ? 'مفعّل — 17 سيارة ثلاثية الأبعاد 60 FPS بدون إنترنت'
                                          : 'وضع خفيف 2.5D مناسب للأجهزة الضعيفة',
                                      style: AppTheme.arabicText(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: _use3DEngine
                                            ? AppColors.skyMid
                                            : AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Switch.adaptive(
                                value: _use3DEngine,
                                activeTrackColor: AppColors.emerald,
                                onChanged: (v) {
                                  globalButtonSfxCallback?.call();
                                  setState(() => _use3DEngine = v);
                                },
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 12),

                        Text(
                          'اختر تحدي القيادة:',
                          style: AppTheme.arabicText(
                            fontSize: 18.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 10),

                        // Mode A: Word Highway (3D Three.js or 2.5D Flame)
                        _DrivingModeCard(
                          index: 0,
                          emoji: '🛣️',
                          title: 'طريق الكلمات السريع',
                          subtitle:
                              'اسمع الكلمة الإنجليزية وانعطف نحو البوابة الصحيحة مع التيربو والدرع!',
                          color: const Color(0xFF059669),
                          gradientColors: const [
                            Color(0xFF10B981),
                            Color(0xFF047857),
                          ],
                          onTap: () => _launchWithFuelCheck(
                            context,
                            car,
                            () => _use3DEngine
                                ? Driving3DScreen(
                                    car: car,
                                    theme: _selectedTheme,
                                    mode: Driving3DMode.highway,
                                    npcTraffic: catalog.npcTraffic,
                                    consumeFuelOnReady: true,
                                  )
                                : WordHighwayScreen(
                                    car: car,
                                    theme: _selectedTheme,
                                    npcTraffic: catalog.npcTraffic,
                                  ),
                            deferFuelTo3DReady: _use3DEngine,
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Mode B: City Taxi Missions
                        _DrivingModeCard(
                          index: 1,
                          emoji: '🚕',
                          title: 'مهمات التوصيل والتاكسي',
                          subtitle:
                              'وصّل الركاب والبضائع بين معالم مدينتك عبر إشارات المرور ومحطات الوقود!',
                          color: const Color(0xFFD97706),
                          gradientColors: const [
                            Color(0xFFF59E0B),
                            Color(0xFFEA580C),
                          ],
                          onTap: () => _launchWithFuelCheck(
                            context,
                            car,
                            () => CityTaxiScreen(car: car),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Mode C: Live English Radar (3D Three.js or 2.5D Flame)
                        _DrivingModeCard(
                          index: 2,
                          emoji: '📡',
                          title: 'رادار الإنجليزية الحية',
                          subtitle:
                              'نفّذ أوامر الروبوت الصوتية بالإنجليزية (Turn left, Stop, Turbo) واربح رخصة القيادة!',
                          color: const Color(0xFF2563EB),
                          gradientColors: const [
                            Color(0xFF3B82F6),
                            Color(0xFF6366F1),
                          ],
                          onTap: () => _launchWithFuelCheck(
                            context,
                            car,
                            () => _use3DEngine
                                ? Driving3DScreen(
                                    car: car,
                                    theme: _selectedTheme,
                                    mode: Driving3DMode.radar,
                                    commands: catalog.drivingCommands,
                                    npcTraffic: catalog.npcTraffic,
                                    consumeFuelOnReady: true,
                                  )
                                : LiveRadarScreen(
                                    car: car,
                                    commands: catalog.drivingCommands,
                                    theme: _selectedTheme,
                                    npcTraffic: catalog.npcTraffic,
                                  ),
                            deferFuelTo3DReady: _use3DEngine,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _MiniStatTag extends StatelessWidget {
  const _MiniStatTag({
    required this.text,
    required this.bg,
    required this.fg,
  });

  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: AppTheme.arabicText(
          fontSize: 11,
          fontWeight: FontWeight.w900,
          color: fg,
        ),
      ),
    );
  }
}

class _DrivingModeCard extends StatelessWidget {
  const _DrivingModeCard({
    required this.index,
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.gradientColors,
    required this.onTap,
  });

  final int index;
  final String emoji;
  final String title;
  final String subtitle;
  final Color color;
  final List<Color> gradientColors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tactile3DButton(
      color: color,
      gradientColors: gradientColors,
      borderRadius: 24,
      depth: 6,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      onPressed: onTap,
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(18),
            ),
            alignment: Alignment.center,
            child: Text(emoji, style: const TextStyle(fontSize: 32)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTheme.arabicText(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: AppTheme.arabicText(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.white.withValues(alpha: 0.92),
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.play_arrow_rounded,
            color: Colors.white,
            size: 30,
          ),
        ],
      ),
    ).animate().fadeIn(delay: (index * 70).ms).slideX(begin: 0.06, end: 0);
  }
}

/// Instant 3-word "محطة الوقود" mini-quiz modal to refill +1 driving fuel on the spot.
/// Strictly requires 3 correct answers (`1/3 -> 2/3 -> 3/3`), guards against
/// double-taps and audio/TTS exceptions, keeps the 2.2s wrong-answer study pause,
/// and credits +1 fuel to Hive before closing.
class FuelStationQuizSheet extends ConsumerStatefulWidget {
  const FuelStationQuizSheet({super.key});

  static const int requiredCorrect = 3;

  @override
  ConsumerState<FuelStationQuizSheet> createState() =>
      _FuelStationQuizSheetState();
}

class _FuelStationQuizSheetState extends ConsumerState<FuelStationQuizSheet> {
  final math.Random _rng = math.Random();
  List<VocabWord> _words = [];
  List<VocabWord> _options = [];
  int _index = 0;
  int _correctCount = 0;
  String? _wrongId;
  String? _correctPickedId;
  bool _studyingWrong = false;
  bool _isTransitioning = false;

  @override
  void initState() {
    super.initState();
    final pack = ref.read(activePackProvider);
    final profile = ref.read(activeProfileProvider);
    final srs = ref.read(srsServiceProvider);
    final pool = pack.activeWords.isNotEmpty ? pack.activeWords : pack.allWords;
    final picked = srs.selectWordsForRound(
      profileId: profile.id,
      pool: pool,
      count: math.min(FuelStationQuizSheet.requiredCorrect, pool.length),
    );
    // Guarantee 3 quiz slots even if a custom test pack has fewer than 3 words
    _words = List<VocabWord>.from(picked);
    while (_words.length < FuelStationQuizSheet.requiredCorrect &&
        pool.isNotEmpty) {
      _words.add(pool[_words.length % pool.length]);
    }
    _buildOptionsForCurrentWord();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _words.isNotEmpty) {
        _safeSpeakWord(_words[_index]);
      }
    });
  }

  void _buildOptionsForCurrentWord() {
    if (_words.isEmpty) return;
    final target = _words[_index.clamp(0, _words.length - 1)];
    final pack = ref.read(activePackProvider);
    final pool = pack.activeWords.isNotEmpty ? pack.activeWords : pack.allWords;
    final distractors = <VocabWord>[];
    final shuffled = List<VocabWord>.from(pool)..shuffle(_rng);
    for (final w in shuffled) {
      if (w.id != target.id &&
          w.shortAr.toLowerCase() != target.shortAr.toLowerCase()) {
        distractors.add(w);
        if (distractors.length >= 2) break;
      }
    }
    _options = <VocabWord>[target, ...distractors]..shuffle(_rng);
    _wrongId = null;
    _correctPickedId = null;
    _studyingWrong = false;
  }

  Future<void> _safeSpeakWord(VocabWord word) async {
    try {
      await AudioService.instance.speakWord(word);
    } catch (_) {
      // Never let a missing audio file or TTS failure crash or dismiss the modal
    }
  }

  Future<void> _pick(VocabWord opt) async {
    if (_studyingWrong || _isTransitioning || _words.isEmpty) return;
    final target = _words[_index];
    final isCorrect = opt.id == target.id;

    setState(() {
      _isTransitioning = true;
      if (isCorrect) {
        _correctPickedId = opt.id;
      } else {
        _wrongId = opt.id;
        _studyingWrong = true;
      }
    });

    try {
      final profile = ref.read(activeProfileProvider);
      final srs = ref.read(srsServiceProvider);
      await srs.recordAnswer(
        profileId: profile.id,
        word: target,
        isCorrect: isCorrect,
      );
      if (mounted) {
        ref.read(srsVersionProvider.notifier).state++;
      }
    } catch (_) {}

    if (!mounted) return;

    if (isCorrect) {
      final nextCorrect = _correctCount + 1;
      try {
        AudioService.instance.playCombo(nextCorrect);
      } catch (_) {}

      // Brief crisp green feedback flash before advancing or finishing
      await Future<void>.delayed(const Duration(milliseconds: 420));
      if (!mounted) return;

      if (nextCorrect >= FuelStationQuizSheet.requiredCorrect) {
        setState(() => _correctCount = nextCorrect);
        await ref.read(garageProvider.notifier).addFuel(1);
        try {
          AudioService.instance.playVictory();
        } catch (_) {}
        if (mounted) {
          Navigator.of(context).pop(true);
        }
      } else {
        setState(() {
          _correctCount = nextCorrect;
          _index = math.min(_index + 1, _words.length - 1);
          _buildOptionsForCurrentWord();
          _isTransitioning = false;
        });
        await _safeSpeakWord(_words[_index]);
      }
    } else {
      try {
        AudioService.instance.playWrong();
      } catch (_) {}
      Future<void>.delayed(const Duration(milliseconds: 260), () {
        if (mounted) _safeSpeakWord(target);
      });
      await Future<void>.delayed(const Duration(milliseconds: 2200));
      if (!mounted) return;
      setState(() {
        _wrongId = null;
        _studyingWrong = false;
        _isTransitioning = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pack = ref.watch(activePackProvider);
    final isEarlyKids = pack.ageMode == AgeMode.earlyKids;
    if (_words.isEmpty) {
      return const SizedBox.shrink();
    }
    final target = _words[_index];
    final currentStep = math.min(
      _correctCount + 1,
      FuelStationQuizSheet.requiredCorrect,
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
      decoration: const BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '⛽ محطة الوقود السريعة ($currentStep / ${FuelStationQuizSheet.requiredCorrect})',
            style: AppTheme.arabicText(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: AppColors.woodDark,
            ),
          ),
          Text(
            'أجب على 3 كلمات لتعبئة +1 وقود والانطلاق فوراً!',
            style: AppTheme.arabicText(
              fontSize: 12.5,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Tactile3DButton(
                color: AppColors.ocean,
                borderRadius: 14,
                depth: 3,
                playSfx: false,
                padding: const EdgeInsets.all(8),
                onPressed: () => _safeSpeakWord(target),
                child: const Icon(Icons.volume_up_rounded, color: Colors.white),
              ),
              const SizedBox(width: 10),
              EnText(
                target.cleanEn,
                style: AppTheme.englishText(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          if (_studyingWrong) ...[
            const SizedBox(height: 6),
            Text(
              '✅ الإجابة الصحيحة: ${isEarlyKids && WordVisualBadge.hasVisual(target) ? target.visual : target.shortAr}',
              style: AppTheme.arabicText(
                fontSize: 13.5,
                fontWeight: FontWeight.w900,
                color: AppColors.emeraldDark,
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (isEarlyKids && WordVisualBadge.hasVisual(target))
            Row(
              children: [
                for (var i = 0; i < _options.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: Tactile3DButton(
                      color: ((_studyingWrong && _options[i].id == target.id) ||
                              _correctPickedId == _options[i].id)
                          ? AppColors.emerald
                          : (_wrongId == _options[i].id
                              ? AppColors.coral
                              : Colors.white),
                      shadowColor: const Color(0xFFCBD5E1),
                      borderRadius: 18,
                      depth: 4,
                      padding: const EdgeInsets.all(10),
                      onPressed: () => _pick(_options[i]),
                      child: WordVisualBadge(
                        word: _options[i],
                        size: 56,
                        showContainer: false,
                      ),
                    ),
                  ),
                ],
              ],
            )
          else
            for (final opt in _options)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Tactile3DButton(
                  color: ((_studyingWrong && opt.id == target.id) ||
                          _correctPickedId == opt.id)
                      ? AppColors.emerald
                      : (_wrongId == opt.id ? AppColors.coral : Colors.white),
                  shadowColor: const Color(0xFFCBD5E1),
                  borderRadius: 16,
                  depth: 4,
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  onPressed: () => _pick(opt),
                  child: Text(
                    ((_studyingWrong && opt.id == target.id) ||
                            _correctPickedId == opt.id)
                        ? '✅ ${opt.shortAr}'
                        : (_wrongId == opt.id
                            ? '❌ ${opt.shortAr}'
                            : opt.shortAr),
                    style: AppTheme.arabicText(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: _wrongId == opt.id ||
                              _correctPickedId == opt.id ||
                              (_studyingWrong && opt.id == target.id)
                          ? Colors.white
                          : AppColors.textDark,
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
