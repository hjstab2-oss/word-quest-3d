import 'dart:async';
import 'dart:math' as math;

import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/tactile_3d_button.dart';
import '../../../core/widgets/wood_plaque_header.dart';
import '../../../core/widgets/word_visual_badge.dart';
import '../../../data/models/vocab_models.dart';
import '../../../data/providers/app_providers.dart';
import '../../../services/audio_service.dart';
import '../../../services/srs_service.dart';

/// Game 2 — مبارزة الأبطال 3D:
/// Guaranteed-visible 3D coliseum arena with Explorer Hero (left) vs Unit Boss
/// Robot (right), energy projectiles, 100ms impact screen shake, Super Strike
/// (2x damage), 3 coin power-ups with crisp disabled contrast, SRS cooldown,
/// and Visual-First `early_kids` mode (Audio+English -> Big Pictures).
class HeroDuelScreen extends ConsumerStatefulWidget {
  const HeroDuelScreen({super.key});

  @override
  ConsumerState<HeroDuelScreen> createState() => _HeroDuelScreenState();
}

class _HeroDuelScreenState extends ConsumerState<HeroDuelScreen>
    with TickerProviderStateMixin {
  late final ConfettiController _confetti;
  late final AnimationController _idleCtrl;
  late final AnimationController _projectileCtrl;
  late final AnimationController _shakeCtrl;

  final math.Random _rng = math.Random();
  Timer? _questionTimer;

  static const int _maxHeroHp = 100;
  static const int _maxBossHp = 120;
  static const int _baseQuestionSeconds = 15;

  int _heroHp = _maxHeroHp;
  int _bossHp = _maxBossHp;
  int _combo = 0;
  int _timeLeft = _baseQuestionSeconds;
  bool _timerFrozen = false;
  bool _heroShieldActive = false;

  List<String> _recentWordIds = [];
  VocabWord? _currentWord;
  List<VocabWord> _options = [];
  Set<String> _eliminatedOptionIds = {};
  bool _answered = false;
  String? _selectedOptId;
  String? _bannerMessage;
  bool _heroAttacking = true;
  bool _isSuperStrikeShot = false;
  bool _showImpactBurst = false;

  bool _battleOver = false;
  bool _heroWon = false;
  bool _chestOpened = false;

  bool get _isEarlyKids =>
      ref.read(activePackProvider).ageMode == AgeMode.earlyKids;

  bool get _superStrikeReady => _combo >= 3;

  @override
  void initState() {
    super.initState();
    _confetti = ConfettiController(duration: const Duration(seconds: 2));
    _idleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
    _projectileCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    );
    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _startDuel());
  }

  @override
  void dispose() {
    _questionTimer?.cancel();
    _confetti.dispose();
    _idleCtrl.dispose();
    _projectileCtrl.dispose();
    _shakeCtrl.dispose();
    super.dispose();
  }

  void _startDuel() {
    _questionTimer?.cancel();
    setState(() {
      _heroHp = _maxHeroHp;
      _bossHp = _maxBossHp;
      _combo = 0;
      _recentWordIds = [];
      _timerFrozen = false;
      _heroShieldActive = false;
      _battleOver = false;
      _heroWon = false;
      _chestOpened = false;
      _bannerMessage = null;
    });
    _loadNextQuestion();
  }

  void _loadNextQuestion() {
    _questionTimer?.cancel();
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

    // 3 big picture choices in early_kids mode, 4 Arabic choices in standard mode
    final optCount = pack.ageMode == AgeMode.earlyKids ? 3 : 4;
    final others = pool.where((w) => w.id != target.id).toList()..shuffle(_rng);
    final opts = [target, ...others.take(optCount - 1)]..shuffle(_rng);

    setState(() {
      _currentWord = target;
      _options = opts;
      _eliminatedOptionIds = {};
      _answered = false;
      _selectedOptId = null;
      _timeLeft = _baseQuestionSeconds;
      _timerFrozen = false;
      _showImpactBurst = false;
    });

    AudioService.instance.speakWord(target);
    _startQuestionTimer();
  }

  void _startQuestionTimer() {
    _questionTimer?.cancel();
    _questionTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _answered || _battleOver) {
        timer.cancel();
        return;
      }
      if (_timerFrozen) return;
      if (_timeLeft <= 1) {
        timer.cancel();
        _handleWrongOrTimeout(timedOut: true);
      } else {
        setState(() => _timeLeft--);
      }
    });
  }

  Future<void> _onOptionTap(VocabWord opt) async {
    if (_answered || _battleOver || _currentWord == null) return;
    _questionTimer?.cancel();

    final target = _currentWord!;
    final isCorrect = opt.id == target.id;
    setState(() {
      _answered = true;
      _selectedOptId = opt.id;
    });

    final profile = ref.read(activeProfileProvider);
    final srs = ref.read(srsServiceProvider);
    await srs.recordAnswer(
      profileId: profile.id,
      word: target,
      isCorrect: isCorrect,
    );
    ref.read(srsVersionProvider.notifier).state++;

    if (isCorrect) {
      await _handleHeroAttack();
    } else {
      await _handleWrongOrTimeout(timedOut: false);
    }
  }

  Future<void> _handleHeroAttack() async {
    final bool superStrike = _superStrikeReady;
    final int damage = superStrike ? 36 : 18;
    _combo++;

    setState(() {
      _heroAttacking = true;
      _isSuperStrikeShot = superStrike;
      _bannerMessage = superStrike
          ? '⚡ الضربة الخارقة! ضرر مضاعف (-$damage HP)!'
          : '💥 ضربة مباشرة! (-$damage HP)';
    });

    AudioService.instance.playLaser();
    await _projectileCtrl.forward(from: 0);
    if (!mounted) return;

    AudioService.instance.playImpact();
    AudioService.instance.playCombo(_combo);
    if (globalHapticsEnabled) {
      HapticFeedback.mediumImpact();
    }

    setState(() {
      _showImpactBurst = true;
      _bossHp = math.max(0, _bossHp - damage);
      if (superStrike) _combo = 0;
    });
    await _shakeCtrl.forward(from: 0);

    await ref.read(profilesProvider.notifier).awardRewards(coins: 5, xp: 8);

    await Future<void>.delayed(const Duration(milliseconds: 520));
    if (!mounted) return;

    if (_bossHp <= 0) {
      _endBattle(won: true);
    } else {
      _loadNextQuestion();
    }
  }

  Future<void> _handleWrongOrTimeout({required bool timedOut}) async {
    final target = _currentWord!;
    _combo = 0;
    final int damage = _heroShieldActive ? 10 : 20;

    setState(() {
      _answered = true;
      _heroAttacking = false;
      _isSuperStrikeShot = false;
      _bannerMessage = _isEarlyKids && WordVisualBadge.hasVisual(target)
          ? '❌ خطأ! ✅ ${target.cleanEn} = ${target.visual}'
          : (timedOut
              ? '⏱️ انتهى الوقت! ✅ الإجابة الصحيحة: ${target.shortAr}'
              : '❌ خطأ! ✅ الإجابة الصحيحة: ${target.cleanEn} = ${target.shortAr}');
    });

    AudioService.instance.playWrong();
    await _projectileCtrl.forward(from: 0);
    if (!mounted) return;

    AudioService.instance.playImpact();
    AudioService.instance.speakWord(target);
    setState(() {
      _showImpactBurst = true;
      _heroHp = math.max(0, _heroHp - damage);
      _heroShieldActive = false;
    });
    await _shakeCtrl.forward(from: 0);

    await Future<void>.delayed(const Duration(milliseconds: 2200));
    if (!mounted) return;

    if (_heroHp <= 0) {
      _endBattle(won: false);
    } else {
      _loadNextQuestion();
    }
  }

  void _endBattle({required bool won}) {
    _questionTimer?.cancel();
    setState(() {
      _battleOver = true;
      _heroWon = won;
    });
    if (won) {
      _confetti.play();
      AudioService.instance.playVictory();
    }
  }

  Future<void> _useFreezePowerUp() async {
    if (_timerFrozen || _answered || _battleOver) return;
    final ok = await ref.read(profilesProvider.notifier).spendCoins(15);
    if (!ok) {
      _showNotEnoughCoins();
      return;
    }
    AudioService.instance.playShield();
    setState(() {
      _timerFrozen = true;
      _bannerMessage = '❄️ تم تجميد الوقت لهذه الجولة!';
    });
  }

  Future<void> _useFiftyFiftyPowerUp() async {
    if (_isEarlyKids || _answered || _battleOver || _currentWord == null) return;
    if (_eliminatedOptionIds.isNotEmpty) return;
    final ok = await ref.read(profilesProvider.notifier).spendCoins(20);
    if (!ok) {
      _showNotEnoughCoins();
      return;
    }
    final wrongs = _options
        .where((o) => o.id != _currentWord!.id)
        .toList()
      ..shuffle(_rng);
    AudioService.instance.playPop();
    setState(() {
      _eliminatedOptionIds = wrongs.take(2).map((w) => w.id).toSet();
      _bannerMessage = '✂️ تم حذف إجابتين خاطئتين!';
    });
  }

  Future<void> _useHealPowerUp() async {
    if (_heroHp >= _maxHeroHp || _battleOver) return;
    final ok = await ref.read(profilesProvider.notifier).spendCoins(15);
    if (!ok) {
      _showNotEnoughCoins();
      return;
    }
    AudioService.instance.playBuild();
    setState(() {
      _heroHp = math.min(_maxHeroHp, _heroHp + 30);
      _heroShieldActive = true;
      _bannerMessage = '❤️ شفاء +30 HP ودرع حماية!';
    });
  }

  void _showNotEnoughCoins() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تحتاج إلى المزيد من العملات 🪙 لهذه القوة!')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(activeProfileProvider);
    final pack = ref.watch(activePackProvider);

    return Scaffold(
      body: AnimatedBuilder(
        animation: _shakeCtrl,
        builder: (context, child) {
          final shakeOffset = _shakeCtrl.isAnimating
              ? math.sin(_shakeCtrl.value * math.pi * 6) * 7.0
              : 0.0;
          return Transform.translate(
            offset: Offset(shakeOffset, 0),
            child: child,
          );
        },
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFF312E81),
                Color(0xFF4C1D95),
                Color(0xFF7C2D12),
                Color(0xFFD97706),
              ],
              stops: [0.0, 0.35, 0.72, 1.0],
            ),
          ),
          child: SafeArea(
            child: Stack(
              children: [
                Column(
                  children: [
                    WoodPlaqueHeader(
                      title: 'مبارزة الأبطال 3D',
                      subtitle: '${pack.title} • 🪙 ${profile.coins}',
                      compact: true,
                      onBack: () => Navigator.of(context).pop(),
                    ),
                    // Guaranteed-visible Coliseum Arena Stage (Hero left vs Boss right)
                    _buildColiseumStage(),
                    Expanded(
                      child: _battleOver
                          ? _buildBattleResultCard()
                          : _buildQuizAndPowerUps(pack),
                    ),
                  ],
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
          ),
        ),
      ),
    );
  }

  Widget _buildColiseumStage() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.30),
                const Color(0xFFB45309).withValues(alpha: 0.55),
              ],
            ),
            border: Border.all(
              color: const Color(0xFFFDE68A).withValues(alpha: 0.65),
              width: 2,
            ),
          ),
          child: Column(
            children: [
              // Glossy HP Bars + Timer Center
              Row(
                children: [
                  Expanded(
                    child: _GlossyHpBar(
                      label: 'البطل',
                      hp: _heroHp,
                      maxHp: _maxHeroHp,
                      color: AppColors.emerald,
                      hasShield: _heroShieldActive,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: _timerFrozen
                          ? const Color(0xFF0EA5E9)
                          : (_superStrikeReady
                              ? AppColors.sunny
                              : Colors.black45),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white54),
                    ),
                    child: Text(
                      _timerFrozen ? '❄️ ∞' : '⏱ $_timeLeft',
                      style: AppTheme.englishText(
                        fontSize: 15,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _GlossyHpBar(
                      label: 'زعيم الآليين',
                      hp: _bossHp,
                      maxHp: _maxBossHp,
                      color: AppColors.coral,
                      hasShield: false,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Explicit-height Coliseum Stage where BOTH fighters are ALWAYS opacity=1.0
              SizedBox(
                height: 126,
                child: LayoutBuilder(
                  builder: (context, c) {
                    return Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        // Arena Floor Shadow
                        Positioned(
                          bottom: 2,
                          left: 16,
                          right: 16,
                          height: 26,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.28),
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                        ),
                        // Persistent Row: Explorer Hero (left) vs Boss Robot (right)
                        AnimatedBuilder(
                          animation: Listenable.merge([
                            _idleCtrl,
                            _projectileCtrl,
                            _shakeCtrl,
                          ]),
                          builder: (context, _) {
                            final bob =
                                math.sin(_idleCtrl.value * math.pi) * 5.0;
                            final heroLunge =
                                (_projectileCtrl.isAnimating && _heroAttacking)
                                    ? math.sin(_projectileCtrl.value * math.pi) *
                                        16.0
                                    : 0.0;
                            final bossLunge =
                                (_projectileCtrl.isAnimating && !_heroAttacking)
                                    ? -math.sin(_projectileCtrl.value * math.pi) *
                                        16.0
                                    : 0.0;
                            final bossRecoil =
                                (_shakeCtrl.isAnimating && _heroAttacking)
                                    ? 10.0
                                    : 0.0;
                            final heroRecoil =
                                (_shakeCtrl.isAnimating && !_heroAttacking)
                                    ? -10.0
                                    : 0.0;

                            return Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                // Explorer Boy (ALWAYS visible, opacity 1.0)
                                Transform.translate(
                                  offset: Offset(
                                    heroLunge + heroRecoil,
                                    -bob,
                                  ),
                                  child: Transform.scale(
                                    scale: _superStrikeReady ? 1.06 : 1.0,
                                    child: Container(
                                      width: 108,
                                      height: 112,
                                      decoration: _superStrikeReady
                                          ? BoxDecoration(
                                              shape: BoxShape.circle,
                                              boxShadow: [
                                                BoxShadow(
                                                  color: AppColors.sunny
                                                      .withValues(alpha: 0.55),
                                                  blurRadius: 18,
                                                ),
                                              ],
                                            )
                                          : null,
                                      child: Image.asset(
                                        AppAssets.explorerBoy,
                                        width: 108,
                                        height: 112,
                                        fit: BoxFit.contain,
                                        filterQuality: FilterQuality.medium,
                                      ),
                                    ),
                                  ),
                                ),
                                // Boss Robot (ALWAYS visible, opacity 1.0)
                                Transform.translate(
                                  offset: Offset(
                                    bossLunge + bossRecoil,
                                    bob - 4,
                                  ),
                                  child: _ArmoredBossSprite(
                                    damaged: _showImpactBurst && _heroAttacking,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                        // Super Strike Ready Pill
                        if (_superStrikeReady && !_battleOver)
                          Positioned(
                            top: 0,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.sunny,
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.sunny.withValues(alpha: 0.7),
                                    blurRadius: 10,
                                  ),
                                ],
                              ),
                              child: Directionality(
                                textDirection: TextDirection.rtl,
                                child: Text(
                                  '⚡ الضربة الخارقة جاهزة (×2)!',
                                  style: AppTheme.arabicText(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.woodDark,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        // Animated Energy Projectile
                        AnimatedBuilder(
                          animation: _projectileCtrl,
                          builder: (context, _) {
                            if (!_projectileCtrl.isAnimating) {
                              return const SizedBox.shrink();
                            }
                            final t = _projectileCtrl.value;
                            final startX =
                                _heroAttacking ? 95.0 : c.maxWidth - 95.0;
                            final endX =
                                _heroAttacking ? c.maxWidth - 95.0 : 95.0;
                            final x = startX + (endX - startX) * t;
                            final orbColor = _heroAttacking
                                ? (_isSuperStrikeShot
                                    ? const Color(0xFFFACC15)
                                    : const Color(0xFF22D3EE))
                                : const Color(0xFFF43F5E);
                            final orbSize = _isSuperStrikeShot ? 34.0 : 22.0;

                            return Positioned(
                              left: x - orbSize / 2,
                              top: 46,
                              child: Container(
                                width: orbSize,
                                height: orbSize,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white,
                                  boxShadow: [
                                    BoxShadow(
                                      color: orbColor,
                                      blurRadius: 16,
                                      spreadRadius: 6,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                        // Impact Spark Burst
                        if (_showImpactBurst)
                          Positioned(
                            right: _heroAttacking ? 26 : null,
                            left: _heroAttacking ? null : 26,
                            top: 24,
                            child: Text(
                              _isSuperStrikeShot ? '⚡💥⚡' : '💥',
                              style: TextStyle(
                                fontSize: _isSuperStrikeShot ? 34 : 28,
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              if (_bannerMessage != null)
                Directionality(
                  textDirection: TextDirection.rtl,
                  child: Text(
                    _bannerMessage!,
                    textAlign: TextAlign.center,
                    style: AppTheme.arabicText(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w900,
                      color: const Color(0xFFFEF08A),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuizAndPowerUps(VocabPack pack) {
    final word = _currentWord;
    if (word == null) return const SizedBox.shrink();
    final visualMode =
        pack.ageMode == AgeMode.earlyKids && WordVisualBadge.hasVisual(word);

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 18),
      children: [
        // 3 Power-Up Buttons (high-contrast disabled slate text!)
        Row(
          children: [
            Expanded(
              child: _PowerUpButton(
                spriteAsset: AppAssets.powerupFreeze,
                label: 'تجميد (15)',
                color: const Color(0xFF0EA5E9),
                enabled: !_timerFrozen,
                onTap: _useFreezePowerUp,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _PowerUpButton(
                spriteAsset: AppAssets.powerup5050,
                label: '50/50 (20)',
                color: AppColors.royal,
                enabled: !_isEarlyKids && _eliminatedOptionIds.isEmpty,
                onTap: _useFiftyFiftyPowerUp,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _PowerUpButton(
                spriteAsset: AppAssets.heartEnergy,
                label: 'شفاء (15)',
                color: AppColors.emerald,
                enabled: _heroHp < _maxHeroHp,
                onTap: _useHealPowerUp,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // Target Word Card (NO visual giveaway in early_kids mode!)
        Tactile3DCard(
          color: Colors.white,
          rimColor: AppColors.sunnyDark,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Column(
            children: [
              Row(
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
                        fontSize: visualMode ? 34 : 28,
                        fontWeight: FontWeight.w900,
                        color: AppColors.oceanDark,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'سلسلة الضربات: $_combo/3 🔥',
                style: AppTheme.arabicText(
                  fontSize: 12,
                  color: AppColors.orangeDark,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (visualMode)
          Row(
            children: [
              for (final opt in _options)
                if (!_eliminatedOptionIds.contains(opt.id))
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
                        shadowColor:
                            !_answered ? const Color(0xFFCBD5E1) : null,
                        depth: 6,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 16,
                        ),
                        onPressed: _answered ? null : () => _onOptionTap(opt),
                        child: WordVisualBadge(
                          word: opt,
                          size: 70,
                          showContainer: false,
                        ),
                      ),
                    ),
                  ),
            ],
          )
        else
          for (final opt in _options)
            if (!_eliminatedOptionIds.contains(opt.id)) ...[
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
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                onPressed: _answered ? null : () => _onOptionTap(opt),
                child: Text(
                  opt.ar,
                  textAlign: TextAlign.center,
                  style: AppTheme.arabicText(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w900,
                    color: _answered &&
                            (opt.id == word.id || opt.id == _selectedOptId)
                        ? Colors.white
                        : AppColors.textDark,
                  ),
                ),
              ),
              const SizedBox(height: 9),
            ],
      ],
    );
  }

  Widget _buildBattleResultCard() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Tactile3DCard(
          color: AppColors.cream,
          rimColor: _heroWon ? AppColors.sunnyDark : AppColors.coral,
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_heroWon && !_chestOpened) ...[
                GestureDetector(
                  onTap: () async {
                    AudioService.instance.playVictory();
                    _confetti.play();
                    await ref
                        .read(profilesProvider.notifier)
                        .awardRewards(coins: 50, xp: 40);
                    setState(() => _chestOpened = true);
                  },
                  child: Column(
                    children: [
                      Image.asset(
                        AppAssets.treasureChest,
                        width: 108,
                        height: 108,
                        fit: BoxFit.contain,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'انتصرت على الزعيم! اضغط لفتح صندوق الكنز 🎁',
                        textAlign: TextAlign.center,
                        style: AppTheme.arabicText(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: AppColors.woodDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image.asset(
                      _heroWon ? AppAssets.rewardStar : AppAssets.heartEnergy,
                      width: 52,
                      height: 52,
                    ),
                    if (_heroWon) ...[
                      const SizedBox(width: 8),
                      Image.asset(AppAssets.goldCoin, width: 52, height: 52),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  _heroWon ? 'بطل الحلبة!' : 'أحسنت المحاولة!',
                  style: AppTheme.arabicText(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _heroWon
                      ? 'حصلت على 50 عملة 🪙 و 40 خبرة ⭐ من صندوق الكنز!'
                      : 'تدرب أكثر وهزمه في الجولة القادمة!',
                  textAlign: TextAlign.center,
                  style: AppTheme.arabicText(color: AppColors.textMuted),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Tactile3DButton(
                        color: AppColors.emerald,
                        onPressed: _startDuel,
                        child: Text(
                          'مبارزة جديدة',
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
            ],
          ),
        ),
      ),
    );
  }
}

class _GlossyHpBar extends StatelessWidget {
  const _GlossyHpBar({
    required this.label,
    required this.hp,
    required this.maxHp,
    required this.color,
    required this.hasShield,
  });

  final String label;
  final int hp;
  final int maxHp;
  final Color color;
  final bool hasShield;

  @override
  Widget build(BuildContext context) {
    final frac = (hp / maxHp).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  AppAssets.heartEnergy,
                  width: 16,
                  height: 16,
                  fit: BoxFit.contain,
                ),
                const SizedBox(width: 4),
                Text(
                  hasShield ? '🛡️ $label' : label,
                  style: AppTheme.arabicText(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
            Text(
              '$hp/$maxHp',
              style: AppTheme.englishText(
                fontSize: 11.5,
                color: Colors.white70,
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Container(
          height: 14,
          decoration: BoxDecoration(
            color: Colors.black45,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.white54, width: 1.4),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: frac,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [AppColors.lighten(color, 0.2), color],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PowerUpButton extends StatelessWidget {
  const _PowerUpButton({
    required this.spriteAsset,
    required this.label,
    required this.color,
    required this.enabled,
    required this.onTap,
  });

  final String spriteAsset;
  final String label;
  final Color color;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tactile3DButton(
      color: color,
      enabled: enabled,
      depth: 4,
      borderRadius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
      onPressed: enabled ? onTap : null,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Opacity(
              opacity: enabled ? 1.0 : 0.65,
              child: Image.asset(
                spriteAsset,
                width: 24,
                height: 24,
                fit: BoxFit.contain,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: AppTheme.arabicText(
                fontSize: 12.5,
                fontWeight: FontWeight.w900,
                color: enabled ? Colors.white : const Color(0xFF475569),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArmoredBossSprite extends StatelessWidget {
  const _ArmoredBossSprite({required this.damaged});
  final bool damaged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 108,
      height: 112,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 82,
            height: 82,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: (damaged
                          ? const Color(0xFFFACC15)
                          : const Color(0xFFF43F5E))
                      .withValues(alpha: 0.55),
                  blurRadius: 18,
                  spreadRadius: 2,
                ),
              ],
            ),
          ),
          Transform(
            alignment: Alignment.center,
            transform: Matrix4.diagonal3Values(-1, 1, 1),
            child: ColorFiltered(
              colorFilter: ColorFilter.mode(
                damaged ? const Color(0x88EF4444) : const Color(0x447C3AED),
                BlendMode.srcATop,
              ),
              child: Image.asset(
                AppAssets.helperRobot,
                width: 102,
                height: 102,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
