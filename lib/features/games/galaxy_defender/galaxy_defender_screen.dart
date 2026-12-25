import 'dart:math';

import 'package:confetti/confetti.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/tactile_3d_button.dart';
import '../../../data/models/vocab_models.dart';
import '../../../data/providers/app_providers.dart';
import '../../../services/audio_service.dart';
import 'galaxy_defender_game.dart';

/// Game 3 — مدافع المجرة (Galaxy Defender):
/// Flutter HUD overlay hosting the high-FPS Flame [GalaxyDefenderGame] scene.
class GalaxyDefenderScreen extends ConsumerStatefulWidget {
  const GalaxyDefenderScreen({super.key});

  @override
  ConsumerState<GalaxyDefenderScreen> createState() =>
      _GalaxyDefenderScreenState();
}

class _GalaxyDefenderScreenState extends ConsumerState<GalaxyDefenderScreen> {
  static const int _totalWaves = 10;
  static const int _maxHearts = 5;

  late final GalaxyDefenderGame _game;
  late final ConfettiController _confetti;
  final Random _rng = Random();

  List<VocabWord> _missionWords = [];
  List<String> _recentWordIds = [];
  int _waveIndex = 0;
  int _hearts = _maxHearts;
  int _score = 0;
  int _combo = 0;
  bool _isFastMode = false;
  bool _missionEnded = false;
  bool _missionWon = false;

  VocabWord? get _currentTarget =>
      _missionWords.isNotEmpty && _waveIndex < _missionWords.length
          ? _missionWords[_waveIndex]
          : null;

  bool get _isBossWave =>
      _missionWords.isNotEmpty && _waveIndex == _missionWords.length - 1;

  @override
  void initState() {
    super.initState();
    _confetti = ConfettiController(duration: const Duration(seconds: 2));
    final isEarlyKids =
        ref.read(activePackProvider).ageMode == AgeMode.earlyKids;

    _game = GalaxyDefenderGame(
      isEarlyKids: isEarlyKids,
      onMeteorTapped: _handleMeteorTapped,
      onWaveMissed: _handleWaveMissed,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Allow Flame GameWidget to lay out before spawning first wave
      Future<void>.delayed(const Duration(milliseconds: 220), () {
        if (mounted) _startMission();
      });
    });
  }

  @override
  void dispose() {
    _game.clearMeteors();
    _confetti.dispose();
    super.dispose();
  }

  void _startMission() {
    final pack = ref.read(activePackProvider);
    final profile = ref.read(activeProfileProvider);
    final srs = ref.read(srsServiceProvider);
    final pool = pack.activeWords.isNotEmpty ? pack.activeWords : pack.allWords;
    if (pool.isEmpty) return;

    final count = min(_totalWaves, pool.length);
    final selected = srs.selectWordsForRound(
      profileId: profile.id,
      pool: pool,
      count: count,
      excludeWordIds: _recentWordIds,
    );
    _recentWordIds = selected.map((w) => w.id).toList();

    setState(() {
      _missionWords = selected;
      _waveIndex = 0;
      _hearts = _maxHearts;
      _score = 0;
      _combo = 0;
      _missionEnded = false;
      _missionWon = false;
    });

    _launchCurrentWave();
  }

  void _launchCurrentWave() {
    final target = _currentTarget;
    if (target == null) return;

    final pack = ref.read(activePackProvider);
    final pool = pack.activeWords.isNotEmpty ? pack.activeWords : pack.allWords;
    final meteorCount = pack.ageMode == AgeMode.earlyKids ? 3 : 4;
    final distractors = pool.where((w) => w.id != target.id).toList()
      ..shuffle(_rng);
    final options = [target, ...distractors.take(meteorCount - 1)]
      ..shuffle(_rng);

    AudioService.instance.speakWord(target);
    _game.spawnWave(
      target: target,
      options: options,
      isBossWave: _isBossWave,
    );
  }

  Future<void> _handleMeteorTapped(VocabWord tapped, bool isCorrect) async {
    final target = _currentTarget;
    if (target == null || _missionEnded) return;

    final profile = ref.read(activeProfileProvider);
    final srs = ref.read(srsServiceProvider);

    if (isCorrect) {
      _combo++;
      final wavePoints = (_isBossWave ? 30 : 10) * _combo;
      AudioService.instance.playLaser();
      AudioService.instance.playCombo(_combo);
      if (globalHapticsEnabled) HapticFeedback.lightImpact();

      await srs.recordAnswer(
        profileId: profile.id,
        word: target,
        isCorrect: true,
      );
      ref.read(srsVersionProvider.notifier).state++;

      setState(() => _score += wavePoints);

      await Future<void>.delayed(const Duration(milliseconds: 520));
      if (!mounted || _missionEnded) return;

      if (_waveIndex + 1 < _missionWords.length) {
        setState(() => _waveIndex++);
        _launchCurrentWave();
      } else {
        await _finishMission(won: true);
      }
    } else {
      _combo = 0;
      AudioService.instance.playWrong();
      await srs.recordAnswer(
        profileId: profile.id,
        word: target,
        isCorrect: false,
      );
      ref.read(srsVersionProvider.notifier).state++;

      // Freeze meteors for 2.2s study pause & replay English pronunciation
      _game.studyPaused = true;
      setState(() => _hearts = max(0, _hearts - 1));
      Future<void>.delayed(const Duration(milliseconds: 260), () {
        if (mounted) AudioService.instance.speakWord(target);
      });
      await Future<void>.delayed(const Duration(milliseconds: 2200));
      if (!mounted || _missionEnded) return;
      _game.studyPaused = false;

      if (_hearts <= 0) {
        _game.clearMeteors();
        await _finishMission(won: false);
      }
    }
  }

  Future<void> _handleWaveMissed() async {
    final target = _currentTarget;
    if (target == null || _missionEnded) return;

    _combo = 0;
    AudioService.instance.playWrong();
    final profile = ref.read(activeProfileProvider);
    await ref.read(srsServiceProvider).recordAnswer(
          profileId: profile.id,
          word: target,
          isCorrect: false,
        );
    ref.read(srsVersionProvider.notifier).state++;

    setState(() => _hearts = max(0, _hearts - 1));
    if (_hearts <= 0) {
      await _finishMission(won: false);
    } else {
      // Respawn wave so child gets another chance
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (mounted && !_missionEnded) _launchCurrentWave();
    }
  }

  Future<void> _finishMission({required bool won}) async {
    setState(() {
      _missionEnded = true;
      _missionWon = won;
    });
    final coins = won ? 35 + (_score ~/ 20) : 10;
    final xp = won ? 40 : 12;
    await ref.read(profilesProvider.notifier).awardRewards(coins: coins, xp: xp);
    if (won) {
      _confetti.play();
      AudioService.instance.playVictory();
    }
  }

  @override
  Widget build(BuildContext context) {
    final target = _currentTarget;

    return Scaffold(
      backgroundColor: const Color(0xFF070B1E),
      body: Stack(
        children: [
          // Strict non-overlapping layout: Top HUD + Word Banner, then Expanded Flame playfield
          SafeArea(
            child: Column(
              children: [
                // Top Bar: Back, Hearts, Combo, Speed Toggle
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
                  child: Row(
                    children: [
                      Tactile3DButton(
                        color: AppColors.sunny,
                        borderRadius: 14,
                        depth: 4,
                        padding: const EdgeInsets.all(8),
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Icon(
                          Icons.arrow_back_rounded,
                          color: AppColors.woodDark,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 8),
                      // 5 Hearts using real heart_energy.webp sprite
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < _maxHearts; i++)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 1),
                                child: Opacity(
                                  opacity: i < _hearts ? 1.0 : 0.22,
                                  child: Image.asset(
                                    AppAssets.heartEnergy,
                                    width: 19,
                                    height: 19,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      // Combo & Score Pill with gold_coin.webp
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _combo >= 2
                              ? AppColors.royal.withValues(alpha: 0.85)
                              : Colors.black54,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white30),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(
                              AppAssets.goldCoin,
                              width: 18,
                              height: 18,
                              fit: BoxFit.contain,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '$_score${_combo >= 2 ? " ×$_combo" : ""}',
                              style: AppTheme.englishText(
                                fontSize: 13.5,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      // Speed Toggle Pill (🐢 هادئ / 🚀 سريع)
                      GestureDetector(
                        onTap: () {
                          AudioService.instance.playPop();
                          setState(() {
                            _isFastMode = !_isFastMode;
                            _game.isFastMode = _isFastMode;
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: _isFastMode
                                ? AppColors.orange
                                : AppColors.teal,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.white54),
                          ),
                          child: Text(
                            _isFastMode ? '🚀 سريع' : '🐢 هادئ',
                            style: AppTheme.arabicText(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Target Word Banner (NO emoji giveaway in early_kids mode!)
                if (target != null && !_missionEnded)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: _isBossWave
                              ? const [Color(0xFFD97706), Color(0xFFDC2626)]
                              : const [Color(0xFF1D4ED8), Color(0xFF7C3AED)],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white54, width: 1.8),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.4),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _isBossWave
                                      ? '👑 موجة زعيم النيازك (${_waveIndex + 1}/${_missionWords.length})'
                                      : 'الموجة ${_waveIndex + 1} من ${_missionWords.length}',
                                  style: AppTheme.arabicText(
                                    fontSize: 11.5,
                                    color: const Color(0xFFFEF08A),
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                EnText(
                                  target.en,
                                  style: AppTheme.englishText(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Tactile3DButton(
                            color: AppColors.skyTop,
                            borderRadius: 14,
                            depth: 3,
                            playSfx: false,
                            padding: const EdgeInsets.all(8),
                            onPressed: () =>
                                AudioService.instance.speakWord(target),
                            child: const Icon(
                              Icons.volume_up_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // Dedicated Interactive Flame Playfield BELOW the HUD (0% overlap!)
                Expanded(
                  child: ClipRect(
                    child: GameWidget(game: _game),
                  ),
                ),
              ],
            ),
          ),

          // Mission Over / Victory Modal
          if (_missionEnded)
            Container(
              color: Colors.black.withValues(alpha: 0.65),
              alignment: Alignment.center,
              padding: const EdgeInsets.all(24),
              child: Tactile3DCard(
                color: AppColors.cream,
                rimColor: _missionWon ? AppColors.sunnyDark : AppColors.coral,
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Image.asset(
                          _missionWon
                              ? AppAssets.rewardStar
                              : AppAssets.spaceship,
                          width: 56,
                          height: 56,
                        ),
                        if (_missionWon) ...[
                          const SizedBox(width: 8),
                          Image.asset(AppAssets.goldCoin, width: 52, height: 52),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _missionWon ? 'أنقذت المجرة!' : 'انتهت المحاولة!',
                      style: AppTheme.arabicText(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'النقاط: $_score • تمت إضافة العملات ونقاط الخبرة لملفك!',
                      textAlign: TextAlign.center,
                      style: AppTheme.arabicText(color: AppColors.textMuted),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: Tactile3DButton(
                            color: AppColors.emerald,
                            onPressed: _startMission,
                            child: Text(
                              'مهمة جديدة',
                              style: AppTheme.arabicText(color: Colors.white),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Tactile3DButton(
                            color: AppColors.ocean,
                            onPressed: () => Navigator.of(context).pop(),
                            child: Text(
                              'رجوع',
                              style: AppTheme.arabicText(color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

          Align(
            alignment: Alignment.topCenter,
            child: ConfettiWidget(
              confettiController: _confetti,
              blastDirectionality: BlastDirectionality.explosive,
              shouldLoop: false,
            ),
          ),
        ],
      ),
    );
  }
}
