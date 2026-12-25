import 'dart:math';

import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/mascot_companion.dart';
import '../../../core/widgets/tactile_3d_button.dart';
import '../../../core/widgets/wood_plaque_header.dart';
import '../../../core/widgets/word_visual_badge.dart';
import '../../../data/models/vocab_models.dart';
import '../../../data/providers/app_providers.dart';
import '../../../services/audio_service.dart';
import 'memory_hub_screen.dart';

class _FlashItem {
  const _FlashItem({
    required this.word,
    required this.shownWord,
    required this.isTrue,
  });

  final VocabWord word;
  final VocabWord shownWord;
  final bool isTrue;
}

/// Game 5C: Quick Flash (وميض الصح والخطأ) — Calm swipe/tap cards showing a word
/// + meaning; child decides ✅ صح or ❌ خطأ with rising combo audio & streak bonus.
class QuickFlashGameScreen extends ConsumerStatefulWidget {
  const QuickFlashGameScreen({
    super.key,
    required this.pack,
    required this.wordPool,
  });

  final VocabPack pack;
  final List<VocabWord> wordPool;

  @override
  ConsumerState<QuickFlashGameScreen> createState() =>
      _QuickFlashGameScreenState();
}

class _QuickFlashGameScreenState extends ConsumerState<QuickFlashGameScreen> {
  late final ConfettiController _confetti;
  final Random _rng = Random();

  List<_FlashItem> _items = [];
  List<String> _recentWordIds = [];
  int _index = 0;
  int _correct = 0;
  int _streak = 0;
  int _bestStreak = 0;
  MascotMood _mood = MascotMood.idle;
  String? _feedback;
  bool _locked = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _confetti = ConfettiController(duration: const Duration(seconds: 2));
    WidgetsBinding.instance.addPostFrameCallback((_) => _startSession());
  }

  @override
  void dispose() {
    _confetti.dispose();
    super.dispose();
  }

  void _startSession() {
    final profile = ref.read(activeProfileProvider);
    final srs = ref.read(srsServiceProvider);
    final count = min(10, widget.wordPool.length);
    final selected = srs.selectWordsForRound(
      profileId: profile.id,
      pool: widget.wordPool,
      count: count,
      excludeWordIds: _recentWordIds,
    );
    _recentWordIds = selected.map((w) => w.id).toList();

    final items = <_FlashItem>[];
    for (final w in selected) {
      final showTrue = _rng.nextBool() || widget.wordPool.length < 2;
      if (showTrue) {
        items.add(_FlashItem(word: w, shownWord: w, isTrue: true));
      } else {
        final others = widget.wordPool.where((o) => o.id != w.id).toList();
        final distractor = others[_rng.nextInt(others.length)];
        items.add(
          _FlashItem(word: w, shownWord: distractor, isTrue: false),
        );
      }
    }

    setState(() {
      _items = items;
      _index = 0;
      _correct = 0;
      _streak = 0;
      _bestStreak = 0;
      _mood = MascotMood.idle;
      _feedback = null;
      _locked = false;
      _finished = false;
    });

    if (items.isNotEmpty) {
      AudioService.instance.speakWord(items.first.word);
    }
  }

  Future<void> _answer(bool userSaysTrue) async {
    if (_locked || _finished || _items.isEmpty) return;
    _locked = true;

    final item = _items[_index];
    final isRight = userSaysTrue == item.isTrue;
    final profile = ref.read(activeProfileProvider);
    final srs = ref.read(srsServiceProvider);

    await srs.recordAnswer(
      profileId: profile.id,
      word: item.word,
      isCorrect: isRight,
    );
    ref.read(srsVersionProvider.notifier).state++;

    if (isRight) {
      _correct++;
      _streak++;
      _bestStreak = max(_bestStreak, _streak);
      AudioService.instance.playCombo(_streak);
      setState(() {
        _mood = MascotMood.happy;
        _feedback = 'أحسنت! سلسلة $_streak 🔥';
      });
    } else {
      _streak = 0;
      AudioService.instance.playWrong();
      final isEarlyVisual = widget.pack.ageMode == AgeMode.earlyKids &&
          WordVisualBadge.hasVisual(item.word);
      setState(() {
        _mood = MascotMood.encouraging;
        _feedback = isEarlyVisual
            ? '❌ خطأ! ✅ الإجابة الصحيحة: ${item.word.cleanEn} = ${item.word.visual}'
            : '❌ خطأ! ✅ الإجابة الصحيحة: ${item.word.shortAr}';
      });
      Future<void>.delayed(const Duration(milliseconds: 260), () {
        if (mounted) AudioService.instance.speakWord(item.word);
      });
    }

    await Future<void>.delayed(Duration(milliseconds: isRight ? 900 : 2200));
    if (!mounted) return;

    if (_index + 1 < _items.length) {
      setState(() {
        _index++;
        _mood = MascotMood.idle;
        _feedback = null;
        _locked = false;
      });
      AudioService.instance.speakWord(_items[_index].word);
    } else {
      _finishSession();
    }
  }

  Future<void> _finishSession() async {
    setState(() {
      _finished = true;
      _mood = MascotMood.celebrating;
    });
    _confetti.play();
    AudioService.instance.playVictory();
    final coins = 10 + _correct * 2 + _bestStreak * 2;
    final xp = 15 + _correct * 3;
    await ref.read(profilesProvider.notifier).awardRewards(coins: coins, xp: xp);
  }

  @override
  Widget build(BuildContext context) {
    final current = _items.isNotEmpty && _index < _items.length
        ? _items[_index]
        : null;

    return Scaffold(
      body: CozyWoodTableBackground(
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  WoodPlaqueHeader(
                    title: 'وميض الصح والخطأ',
                    subtitle:
                        'البطاقة ${_items.isEmpty ? 0 : _index + 1}/${_items.length} • سلسلة $_streak 🔥',
                    compact: true,
                    onBack: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: _finished
                        ? _buildFinishedCard()
                        : current == null
                            ? const SizedBox.shrink()
                            : Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  children: [
                                    MascotCompanion(
                                      size: 82,
                                      mood: _mood,
                                      speechBubble: _feedback ??
                                          'هل الترجمة صحيحة أم خاطئة؟ اسحب أو اضغط!',
                                    ),
                                    const SizedBox(height: 14),
                                    Expanded(
                                      child: GestureDetector(
                                        onHorizontalDragEnd: (details) {
                                          final v = details.primaryVelocity ?? 0;
                                          if (v > 250) {
                                            _answer(true);
                                          } else if (v < -250) {
                                            _answer(false);
                                          }
                                        },
                                        child: Center(
                                          child: Tactile3DCard(
                                            color: Colors.white,
                                            rimColor: AppColors.orange,
                                            borderRadius: 28,
                                            depth: 7,
                                            padding: const EdgeInsets.all(22),
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                // Top: Audio + English Word (NO emoji giveaway!)
                                                Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: [
                                                    Tactile3DButton(
                                                      color: AppColors.ocean,
                                                      borderRadius: 16,
                                                      depth: 4,
                                                      playSfx: false,
                                                      padding:
                                                          const EdgeInsets.all(
                                                              10),
                                                      onPressed: () =>
                                                          AudioService.instance
                                                              .speakWord(
                                                                  current.word),
                                                      child: const Icon(
                                                        Icons.volume_up_rounded,
                                                        color: Colors.white,
                                                        size: 28,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 12),
                                                    Flexible(
                                                      child: EnText(
                                                        current.word.en,
                                                        textAlign:
                                                            TextAlign.center,
                                                        style: AppTheme
                                                            .englishText(
                                                          fontSize: 32,
                                                          fontWeight:
                                                              FontWeight.w900,
                                                          color: AppColors
                                                              .oceanDark,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                const Padding(
                                                  padding: EdgeInsets.symmetric(
                                                    vertical: 14,
                                                  ),
                                                  child: Divider(),
                                                ),
                                                // Bottom: Big Visual Picture in early_kids, Arabic in standard
                                                if (widget.pack.ageMode ==
                                                        AgeMode.earlyKids &&
                                                    WordVisualBadge.hasVisual(
                                                        current.shownWord))
                                                  WordVisualBadge(
                                                    word: current.shownWord,
                                                    size: 96,
                                                  )
                                                else
                                                  Text(
                                                    current.shownWord.shortAr,
                                                    textAlign: TextAlign.center,
                                                    style: AppTheme.arabicText(
                                                      fontSize: 28,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      color: AppColors.woodDark,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Tactile3DButton(
                                            color: AppColors.emerald,
                                            depth: 6,
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 16,
                                            ),
                                            onPressed: () => _answer(true),
                                            child: Text(
                                              '✅ صح',
                                              style: AppTheme.arabicText(
                                                fontSize: 20,
                                                fontWeight: FontWeight.w900,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Tactile3DButton(
                                            color: AppColors.coral,
                                            depth: 6,
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 16,
                                            ),
                                            onPressed: () => _answer(false),
                                            child: Text(
                                              '❌ خطأ',
                                              style: AppTheme.arabicText(
                                                fontSize: 20,
                                                fontWeight: FontWeight.w900,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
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
    );
  }

  Widget _buildFinishedCard() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Tactile3DCard(
          color: AppColors.cream,
          rimColor: AppColors.orange,
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.asset(AppAssets.rewardStar, width: 48, height: 48),
                  const SizedBox(width: 8),
                  Image.asset(AppAssets.goldCoin, width: 48, height: 48),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'أداء رائع!',
                style: AppTheme.arabicText(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'أجبت $_correct من ${_items.length} بشكل صحيح • أطول سلسلة: $_bestStreak',
                textAlign: TextAlign.center,
                style: AppTheme.arabicText(color: AppColors.textMuted),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Tactile3DButton(
                      color: AppColors.emerald,
                      onPressed: _startSession,
                      child: Text(
                        'جولة جديدة',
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
    );
  }
}
