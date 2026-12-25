import 'dart:math' as math;

import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
import '../island_builder/island_buildings.dart';

class _TaxiMission {
  const _TaxiMission({
    required this.id,
    required this.titleAr,
    required this.subtitleAr,
    required this.fromBuildingId,
    required this.toBuildingId,
    required this.baseFare,
    required this.color,
  });

  final String id;
  final String titleAr;
  final String subtitleAr;
  final String fromBuildingId;
  final String toBuildingId;
  final int baseFare;
  final Color color;
}

const List<_TaxiMission> _kTaxiMissions = [
  _TaxiMission(
    id: 'school_run',
    titleAr: 'توصيل طالب إلى مدرسة القلعة',
    subtitleAr: 'من بيت القرية إلى مدرسة القلعة',
    fromBuildingId: 'cottage',
    toBuildingId: 'school_castle',
    baseFare: 45,
    color: Color(0xFF8B5CF6),
  ),
  _TaxiMission(
    id: 'souq_delivery',
    titleAr: 'توصيل بضاعة إلى السوق الشعبي',
    subtitleAr: 'من المرفأ والقارب إلى السوق الشعبي',
    fromBuildingId: 'harbor',
    toBuildingId: 'bakery',
    baseFare: 55,
    color: Color(0xFFF97316),
  ),
  _TaxiMission(
    id: 'observatory_trip',
    titleAr: 'رحلة عائلية إلى المرفأ والمرصد',
    subtitleAr: 'من حديقة الحيوان إلى المرصد الفلكي',
    fromBuildingId: 'zoo',
    toBuildingId: 'observatory',
    baseFare: 65,
    color: Color(0xFF0EA5E9),
  ),
];

/// Mode B — 🚕 مهمات التوصيل والتاكسي (City Taxi Missions):
/// Connects two Arabic City landmarks across 4 interactive traffic-light &
/// fuel-station stops with animated car progress.
class CityTaxiScreen extends ConsumerStatefulWidget {
  const CityTaxiScreen({
    super.key,
    required this.car,
  });

  final CarModel car;

  @override
  ConsumerState<CityTaxiScreen> createState() => _CityTaxiScreenState();
}

class _CityTaxiScreenState extends ConsumerState<CityTaxiScreen> {
  static const int _totalStops = 4;

  late final ConfettiController _confetti;
  final math.Random _rng = math.Random();

  _TaxiMission? _activeMission;
  List<VocabWord> _stopWords = [];
  List<VocabWord> _currentOptions = [];
  int _stopIndex = 0; // 0..3 -> 4 = arrived!
  bool _stopCleared = false;
  bool _studyingWrong = false;
  String? _wrongOptId;
  bool _arrived = false;
  int _earnedFare = 0;

  bool get _isTrafficLightStop => _stopIndex.isEven;

  @override
  void initState() {
    super.initState();
    _confetti = ConfettiController(duration: const Duration(seconds: 2));
  }

  @override
  void dispose() {
    _confetti.dispose();
    super.dispose();
  }

  void _startMission(_TaxiMission mission) {
    final pack = ref.read(activePackProvider);
    final profile = ref.read(activeProfileProvider);
    final srs = ref.read(srsServiceProvider);
    final pool = pack.activeWords.isNotEmpty ? pack.activeWords : pack.allWords;
    if (pool.isEmpty) return;

    final selected = srs.selectWordsForRound(
      profileId: profile.id,
      pool: pool,
      count: math.min(_totalStops, pool.length),
    );

    AudioService.instance.playCarEngine(widget.car.enginePitchHz);
    setState(() {
      _activeMission = mission;
      _stopWords = selected;
      _stopIndex = 0;
      _stopCleared = false;
      _wrongOptId = null;
      _arrived = false;
      _earnedFare = 0;
    });
    _prepareCurrentStop();
  }

  void _prepareCurrentStop() {
    if (_stopIndex >= _stopWords.length) return;
    final target = _stopWords[_stopIndex];
    final pack = ref.read(activePackProvider);
    final pool = pack.activeWords.isNotEmpty ? pack.activeWords : pack.allWords;
    final optCount = pack.ageMode == AgeMode.earlyKids ? 3 : 4;
    final distractors = pool.where((w) => w.id != target.id).toList()
      ..shuffle(_rng);
    final options = [target, ...distractors.take(optCount - 1)]..shuffle(_rng);

    setState(() {
      _currentOptions = options;
      _stopCleared = false;
      _studyingWrong = false;
      _wrongOptId = null;
    });
    AudioService.instance.speakWord(target);
  }

  Future<void> _onOptionTap(VocabWord picked) async {
    if (_stopCleared || _studyingWrong || _arrived || _stopIndex >= _stopWords.length) {
      return;
    }
    final target = _stopWords[_stopIndex];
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
      setState(() {
        _stopCleared = true;
        _studyingWrong = false;
        _wrongOptId = null;
      });
      AudioService.instance.playCombo(_stopIndex + 1);
      await Future<void>.delayed(const Duration(milliseconds: 350));
      AudioService.instance.playCarEngine(widget.car.enginePitchHz);
      await Future<void>.delayed(const Duration(milliseconds: 650));
      if (!mounted) return;

      if (_stopIndex + 1 >= _stopWords.length) {
        await _completeMission();
      } else {
        setState(() => _stopIndex++);
        _prepareCurrentStop();
      }
    } else {
      AudioService.instance.playWrong();
      setState(() {
        _studyingWrong = true;
        _wrongOptId = picked.id;
      });
      // Replay English pronunciation during the 2.2s study pause
      Future<void>.delayed(const Duration(milliseconds: 260), () {
        if (mounted) AudioService.instance.speakWord(target);
      });
      await Future<void>.delayed(const Duration(milliseconds: 2200));
      if (!mounted) return;
      setState(() {
        _studyingWrong = false;
        _wrongOptId = null;
      });
    }
  }

  Future<void> _completeMission() async {
    final mission = _activeMission!;
    final fare = (mission.baseFare * widget.car.coinMultiplier).round();
    await ref.read(profilesProvider.notifier).awardRewards(
          coins: fare,
          xp: 30,
          refillFuelOnRound: false,
        );
    await ref.read(islandStateProvider.notifier).addResources(wood: 10, stars: 2);
    await ref.read(garageProvider.notifier).addDriverStar();

    AudioService.instance.playVictory();
    _confetti.play();
    if (!mounted) return;
    setState(() {
      _arrived = true;
      _earnedFare = fare;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pack = ref.watch(activePackProvider);
    final isEarlyKids = pack.ageMode == AgeMode.earlyKids;

    return Scaffold(
      body: SkyParallaxBackground(
        showHills: false,
        child: Stack(
          children: [
            SafeArea(
              child: Column(
                children: [
                  WoodPlaqueHeader(
                    compact: true,
                    title: 'تاكسي المدينة 🚕',
                    subtitle: _activeMission?.titleAr ??
                        'اختر رحلة توصيل في مدينتك العربية',
                    onBack: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: _activeMission == null
                        ? _buildMissionPicker()
                        : (_arrived
                            ? _buildArrivalSummary()
                            : _buildActiveTrip(isEarlyKids)),
                  ),
                ],
              ),
            ),
            Align(
              alignment: Alignment.topCenter,
              child: ConfettiWidget(
                confettiController: _confetti,
                blastDirectionality: BlastDirectionality.explosive,
                shouldLoop: false,
                numberOfParticles: 28,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMissionPicker() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
      children: [
        // Active Taxi Banner
        Tactile3DCard(
          color: const Color(0xFF0F172A),
          rimColor: AppColors.sunnyDark,
          borderRadius: 22,
          depth: 4,
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              CarSpriteImage(car: widget.car, width: 78, height: 54),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'سيارة التوصيل: ${widget.car.iraqiNickname}',
                      style: AppTheme.arabicText(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      'مضاعف الأجرة: ×${widget.car.coinMultiplier} • 4 محطات ممتعة في كل رحلة',
                      style: AppTheme.arabicText(
                        fontSize: 12,
                        color: AppColors.creamDark,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'اختر مهمة التوصيل:',
          style: AppTheme.arabicText(
            fontSize: 18,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 10),
        for (final m in _kTaxiMissions) ...[
          Builder(
            builder: (context) {
              final fromSpec = findBuildingById(m.fromBuildingId)!;
              final toSpec = findBuildingById(m.toBuildingId)!;
              final fare = (m.baseFare * widget.car.coinMultiplier).round();

              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Tactile3DCard(
                  color: Colors.white,
                  rimColor: m.color,
                  borderRadius: 22,
                  depth: 5,
                  padding: const EdgeInsets.all(14),
                  onTap: () => _startMission(m),
                  child: Row(
                    children: [
                      Column(
                        children: [
                          Image.asset(fromSpec.spriteAsset, width: 38, height: 38),
                          const Icon(Icons.arrow_downward_rounded, size: 16),
                          Image.asset(toSpec.spriteAsset, width: 38, height: 38),
                        ],
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              m.titleAr,
                              style: AppTheme.arabicText(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              m.subtitleAr,
                              style: AppTheme.arabicText(
                                fontSize: 12.5,
                                color: AppColors.textMuted,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.creamDark,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                'الأجرة: +$fare 🪙  •  +2 ⭐ للمدينة',
                                style: AppTheme.arabicText(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.woodDark,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.play_circle_fill_rounded,
                        color: m.color,
                        size: 36,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildActiveTrip(bool isEarlyKids) {
    final mission = _activeMission!;
    final fromSpec = findBuildingById(mission.fromBuildingId)!;
    final toSpec = findBuildingById(mission.toBuildingId)!;
    final target = _stopWords[_stopIndex];
    final carProgress =
        ((_stopIndex + (_stopCleared ? 0.8 : 0.15)) / _stopWords.length)
            .clamp(0.0, 1.0);

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
      children: [
        // Animated Progress Road: Start Landmark -> 4 Stops -> Destination Landmark
        Tactile3DCard(
          color: const Color(0xFF1E293B),
          rimColor: mission.color,
          borderRadius: 22,
          depth: 5,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Image.asset(fromSpec.spriteAsset, width: 34, height: 34),
                      const SizedBox(width: 6),
                      Text(
                        fromSpec.titleAr,
                        style: AppTheme.arabicText(
                          fontSize: 12,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Text(
                        toSpec.titleAr,
                        style: AppTheme.arabicText(
                          fontSize: 12,
                          color: AppColors.sunny,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Image.asset(toSpec.spriteAsset, width: 34, height: 34),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // LTR road track with moving car sprite
              Directionality(
                textDirection: TextDirection.ltr,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final roadW = constraints.maxWidth;
                    final carLeft = (roadW - 64) * carProgress;
                    return SizedBox(
                      height: 62,
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.centerLeft,
                        children: [
                          // Paved asphalt highway road strip with dashed center divider
                          Positioned(
                            left: 6,
                            right: 6,
                            bottom: 8,
                            height: 24,
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [Color(0xFF334155), Color(0xFF1E293B)],
                                ),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AppColors.sunny.withValues(alpha: 0.7),
                                  width: 1.8,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                children: [
                                  for (var d = 0; d < 8; d++)
                                    Container(
                                      width: 14,
                                      height: 3,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.72),
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          // 4 Stop Markers (Traffic Lights & Fuel Stations)
                          for (var i = 0; i < _stopWords.length; i++)
                            Positioned(
                              left: 16 +
                                  ((roadW - 56) * ((i + 0.5) / _stopWords.length)),
                              bottom: 24,
                              child: Text(
                                i < _stopIndex
                                    ? '🟢'
                                    : (i == _stopIndex && _stopCleared
                                        ? '🟢'
                                        : (i.isEven ? '🚦' : '⛽')),
                                style: const TextStyle(fontSize: 18),
                              ),
                            ),
                          // Gliding Active Car (flipped to face RIGHT toward destination!)
                          AnimatedPositioned(
                            duration: const Duration(milliseconds: 520),
                            curve: Curves.easeInOut,
                            left: carLeft,
                            bottom: 6,
                            child: CarSpriteImage(
                              car: widget.car,
                              width: 62,
                              height: 44,
                              flipX: true,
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

        const SizedBox(height: 12),

        // Stop Status & Word Prompt Card
        Tactile3DCard(
          color: _stopCleared ? const Color(0xFFECFDF5) : Colors.white,
          rimColor: _stopCleared
              ? AppColors.emerald
              : (_isTrafficLightStop ? AppColors.coral : AppColors.sunnyDark),
          borderRadius: 24,
          depth: 5,
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: _stopCleared
                      ? AppColors.emerald.withValues(alpha: 0.16)
                      : (_isTrafficLightStop
                          ? AppColors.coral.withValues(alpha: 0.14)
                          : AppColors.sunny.withValues(alpha: 0.25)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _stopCleared
                      ? '🟢 الطريق مفتوح! تنطلق السيارة الآن...'
                      : (_studyingWrong
                          ? '✅ الإجابة الصحيحة: ${isEarlyKids && WordVisualBadge.hasVisual(target) ? target.visual : target.shortAr}'
                          : (_isTrafficLightStop
                              ? '🚦 إشارة مرور حمراء (${_stopIndex + 1}/${_stopWords.length}) — أجب لتصبح خضراء!'
                              : '⛽ محطة وقود (${_stopIndex + 1}/${_stopWords.length}) — أجب للتزود بالوقود!')),
                  textAlign: TextAlign.center,
                  style: AppTheme.arabicText(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: _stopCleared
                        ? AppColors.emeraldDark
                        : (_isTrafficLightStop
                            ? AppColors.coralDark
                            : AppColors.woodDark),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Tactile3DButton(
                    color: AppColors.ocean,
                    borderRadius: 16,
                    depth: 4,
                    playSfx: false,
                    padding: const EdgeInsets.all(10),
                    onPressed: () => AudioService.instance.speakWord(target),
                    child: const Icon(
                      Icons.volume_up_rounded,
                      color: Colors.white,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: EnText(
                      target.cleanEn,
                      style: AppTheme.englishText(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // Answer Options (Visual-first for early_kids, Arabic for standard)
        if (isEarlyKids && WordVisualBadge.hasVisual(target))
          GridView.count(
            crossAxisCount: _currentOptions.length == 3 ? 3 : 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            children: [
              for (final opt in _currentOptions)
                AnimatedScale(
                  scale: (_studyingWrong || _stopCleared) && opt.id == target.id
                      ? 1.07
                      : 1.0,
                  duration: const Duration(milliseconds: 200),
                  child: Tactile3DButton(
                    color: (_stopCleared || _studyingWrong) && opt.id == target.id
                        ? AppColors.emerald
                        : (_wrongOptId == opt.id
                            ? AppColors.coral
                            : Colors.white),
                    shadowColor:
                        (_stopCleared || _studyingWrong) && opt.id == target.id
                            ? AppColors.emeraldDark
                            : const Color(0xFFCBD5E1),
                    borderRadius: 20,
                    depth: 5,
                    padding: const EdgeInsets.all(8),
                    onPressed: () => _onOptionTap(opt),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        WordVisualBadge(
                          word: opt,
                          size: 72,
                          showContainer: false,
                        ),
                        if ((_stopCleared || _studyingWrong) &&
                            opt.id == target.id)
                          const Positioned(
                            top: 0,
                            right: 0,
                            child: Text('✅', style: TextStyle(fontSize: 20)),
                          ),
                        if (_wrongOptId == opt.id)
                          const Positioned(
                            top: 0,
                            right: 0,
                            child: Text('❌', style: TextStyle(fontSize: 20)),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          )
        else
          for (final opt in _currentOptions) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Tactile3DButton(
                color: (_stopCleared || _studyingWrong) && opt.id == target.id
                    ? AppColors.emerald
                    : (_wrongOptId == opt.id ? AppColors.coral : Colors.white),
                shadowColor:
                    (_stopCleared || _studyingWrong) && opt.id == target.id
                        ? AppColors.emeraldDark
                        : const Color(0xFFCBD5E1),
                borderRadius: 18,
                depth: 5,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                onPressed: () => _onOptionTap(opt),
                child: Text(
                  (_stopCleared || _studyingWrong) && opt.id == target.id
                      ? '✅ ${opt.shortAr}'
                      : (_wrongOptId == opt.id
                          ? '❌ ${opt.shortAr}'
                          : opt.shortAr),
                  style: AppTheme.arabicText(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: ((_stopCleared || _studyingWrong) &&
                                opt.id == target.id) ||
                            _wrongOptId == opt.id
                        ? Colors.white
                        : AppColors.textDark,
                  ),
                ),
              ),
            ),
          ],
      ],
    );
  }

  Widget _buildArrivalSummary() {
    final mission = _activeMission!;
    final toSpec = findBuildingById(mission.toBuildingId)!;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
      children: [
        Tactile3DCard(
          color: AppColors.cream,
          rimColor: AppColors.emerald,
          borderRadius: 28,
          depth: 6,
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CarSpriteImage(car: widget.car, height: 74, flipX: true),
                  const SizedBox(width: 10),
                  Image.asset(toSpec.spriteAsset, width: 76, height: 76),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'تم التوصيل بنجاح! 🚕🎉',
                textAlign: TextAlign.center,
                style: AppTheme.arabicText(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: AppColors.emeraldDark,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'وصلت بسلام إلى ${toSpec.titleAr}!\nربحت +$_earnedFare 🪙 أجرة توصيل  •  +10 🪵 و +2 ⭐ لمدينتك!',
                textAlign: TextAlign.center,
                style: AppTheme.arabicText(
                  fontSize: 14.5,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 18),
              Tactile3DButton(
                color: AppColors.emerald,
                borderRadius: 18,
                depth: 5,
                onPressed: () => setState(() => _activeMission = null),
                child: Text(
                  'اختر مهمة توصيل أخرى 🚕',
                  style: AppTheme.arabicText(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  'العودة إلى ساحة القيادة 🏁',
                  style: AppTheme.arabicText(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
