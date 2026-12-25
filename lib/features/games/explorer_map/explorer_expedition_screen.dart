import 'dart:math';

import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/mascot_companion.dart';
import '../../../core/widgets/sky_parallax_background.dart';
import '../../../core/widgets/tactile_3d_button.dart';
import '../../../core/widgets/wood_plaque_header.dart';
import '../../../core/widgets/word_visual_badge.dart';
import '../../../data/models/vocab_models.dart';
import '../../../data/providers/app_providers.dart';
import '../../../services/audio_service.dart';

enum _QuestionType {
  multipleChoice,
  listening,
  spellingScramble,
  visualMatch,
}

class _ExpeditionQuestion {
  const _ExpeditionQuestion({
    required this.word,
    required this.type,
    required this.options,
  });

  final VocabWord word;
  final _QuestionType type;
  final List<VocabWord> options;
}

/// Varied 8–10 question Explorer Map expedition mixing:
/// - Multiple Choice (auto-audio)
/// - Listening Challenge (tap speaker & pick meaning)
/// - Spelling / Letter-Tiles Scramble (automatically replaced with Visual Match
///   in `early_kids` mode!)
class ExplorerExpeditionScreen extends ConsumerStatefulWidget {
  const ExplorerExpeditionScreen({
    super.key,
    required this.unit,
    required this.pack,
    this.isMistakesReview = false,
  });

  final VocabUnit unit;
  final VocabPack pack;
  final bool isMistakesReview;

  @override
  ConsumerState<ExplorerExpeditionScreen> createState() =>
      _ExplorerExpeditionScreenState();
}

class _ExplorerExpeditionScreenState
    extends ConsumerState<ExplorerExpeditionScreen> {
  late final ConfettiController _confetti;
  final Random _rng = Random();

  List<_ExpeditionQuestion> _questions = [];
  List<String> _recentWordIds = [];
  int _qIndex = 0;
  int _correctCount = 0;
  int _streak = 0;
  bool _answered = false;
  bool _lastCorrect = false;
  String? _selectedOptionId;
  MascotMood _mood = MascotMood.idle;
  String? _mascotSpeech;
  bool _finished = false;

  // Spelling Scramble state
  List<({int idx, String char})> _scrambledLetters = [];
  List<({int idx, String char})> _pickedLetters = [];

  bool get _isEarlyKids => widget.pack.ageMode == AgeMode.earlyKids;

  @override
  void initState() {
    super.initState();
    _confetti = ConfettiController(duration: const Duration(seconds: 2));
    WidgetsBinding.instance.addPostFrameCallback((_) => _buildExpedition());
  }

  @override
  void dispose() {
    _confetti.dispose();
    super.dispose();
  }

  void _buildExpedition() {
    final profile = ref.read(activeProfileProvider);
    final srs = ref.read(srsServiceProvider);

    final desiredCount = min(10, max(1, widget.unit.words.length));
    final chosen = srs.selectWordsForRound(
      profileId: profile.id,
      pool: widget.unit.words,
      count: desiredCount,
      excludeWordIds: _recentWordIds,
    );
    _recentWordIds = chosen.map((w) => w.id).toList();

    final distractorPool = widget.pack.allWords.length >= 4
        ? widget.pack.allWords
        : widget.unit.words;

    final questions = <_ExpeditionQuestion>[];
    for (var i = 0; i < chosen.length; i++) {
      final word = chosen[i];
      _QuestionType type;
      if (_isEarlyKids) {
        // Early kids skips spelling scramble in favor of visual & audio matching
        type = i % 3 == 0
            ? _QuestionType.visualMatch
            : (i % 3 == 1
                ? _QuestionType.listening
                : _QuestionType.multipleChoice);
      } else {
        final cleanLetters = word.cleanEn.replaceAll(RegExp(r'[^a-zA-Z]'), '');
        final canSpell = cleanLetters.length >= 3 && cleanLetters.length <= 8;
        if (i % 3 == 2 && canSpell) {
          type = _QuestionType.spellingScramble;
        } else if (i % 3 == 1) {
          type = _QuestionType.listening;
        } else {
          type = _QuestionType.multipleChoice;
        }
      }

      final others = distractorPool.where((w) => w.id != word.id).toList()
        ..shuffle(_rng);
      final optCount = _isEarlyKids ? 3 : 4;
      final opts = <VocabWord>[word, ...others.take(optCount - 1)]..shuffle(_rng);

      questions.add(_ExpeditionQuestion(word: word, type: type, options: opts));
    }

    setState(() {
      _questions = questions;
      _qIndex = 0;
      _correctCount = 0;
      _streak = 0;
      _answered = false;
      _finished = false;
      _mood = MascotMood.idle;
      _mascotSpeech = null;
    });

    _prepareCurrentQuestion();
  }

  void _prepareCurrentQuestion() {
    if (_questions.isEmpty || _qIndex >= _questions.length) return;
    final q = _questions[_qIndex];
    AudioService.instance.speakWord(q.word);

    if (q.type == _QuestionType.spellingScramble) {
      final letters = q.word.cleanEn
          .replaceAll(RegExp(r'[^a-zA-Z]'), '')
          .toUpperCase()
          .split('');
      final indexed = [
        for (var i = 0; i < letters.length; i++) (idx: i, char: letters[i]),
      ]..shuffle(_rng);
      setState(() {
        _scrambledLetters = indexed;
        _pickedLetters = [];
      });
    }
  }

  Future<void> _submitChoice(VocabWord picked) async {
    if (_answered) return;
    final q = _questions[_qIndex];
    final isCorrect = picked.id == q.word.id;
    await _recordResult(isCorrect, selectedId: picked.id);
  }

  void _tapScrambledLetter(({int idx, String char}) item) {
    if (_answered) return;
    AudioService.instance.playPop();
    setState(() {
      _scrambledLetters.removeWhere((e) => e.idx == item.idx);
      _pickedLetters.add(item);
    });

    if (_scrambledLetters.isEmpty) {
      final q = _questions[_qIndex];
      final target =
          q.word.cleanEn.replaceAll(RegExp(r'[^a-zA-Z]'), '').toUpperCase();
      final attempt = _pickedLetters.map((e) => e.char).join();
      _recordResult(attempt == target);
    }
  }

  void _tapPickedLetter(({int idx, String char}) item) {
    if (_answered) return;
    AudioService.instance.playPop();
    setState(() {
      _pickedLetters.removeWhere((e) => e.idx == item.idx);
      _scrambledLetters.add(item);
    });
  }

  Future<void> _recordResult(bool isCorrect, {String? selectedId}) async {
    final q = _questions[_qIndex];
    final profile = ref.read(activeProfileProvider);
    final srs = ref.read(srsServiceProvider);

    await srs.recordAnswer(
      profileId: profile.id,
      word: q.word,
      isCorrect: isCorrect,
    );
    ref.read(srsVersionProvider.notifier).state++;

    if (isCorrect) {
      _correctCount++;
      _streak++;
      AudioService.instance.playCombo(_streak);
    } else {
      _streak = 0;
      AudioService.instance.playWrong();
      Future<void>.delayed(const Duration(milliseconds: 260), () {
        if (mounted) AudioService.instance.speakWord(q.word);
      });
    }

    setState(() {
      _answered = true;
      _lastCorrect = isCorrect;
      _selectedOptionId = selectedId;
      _mood = isCorrect ? MascotMood.happy : MascotMood.encouraging;
      _mascotSpeech = isCorrect
          ? '✅ ممتاز يا بطل! استمر هكذا! 🌟'
          : (_isEarlyKids && WordVisualBadge.hasVisual(q.word)
              ? '❌ لا بأس! ✅ ${q.word.cleanEn} = ${q.word.visual}'
              : '❌ لا بأس! ✅ الإجابة الصحيحة: ${q.word.cleanEn} = ${q.word.shortAr}');
    });

    await Future<void>.delayed(Duration(milliseconds: isCorrect ? 850 : 2200));
    if (!mounted) return;

    if (_qIndex + 1 < _questions.length) {
      setState(() {
        _qIndex++;
        _answered = false;
        _selectedOptionId = null;
        _mood = MascotMood.idle;
        _mascotSpeech = null;
      });
      _prepareCurrentQuestion();
    } else {
      await _finishExpedition();
    }
  }

  Future<void> _finishExpedition() async {
    final total = _questions.length;
    final ratio = total == 0 ? 0.0 : _correctCount / total;
    final stars = ratio >= 0.90
        ? 3
        : (ratio >= 0.70 ? 2 : (ratio >= 0.45 ? 1 : 0));
    final coins = 10 + _correctCount * 3 + stars * 10;
    final xp = 15 + _correctCount * 5;

    if (!widget.isMistakesReview) {
      await ref.read(mapProgressProvider.notifier).saveUnitResult(
            unitId: widget.unit.unitId,
            stars: stars,
            score: _correctCount,
          );
    }
    await ref.read(profilesProvider.notifier).awardRewards(coins: coins, xp: xp);

    setState(() {
      _finished = true;
      _mood = MascotMood.celebrating;
    });
    if (stars >= 1 || widget.isMistakesReview) {
      _confetti.play();
      AudioService.instance.playVictory();
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _questions.length;
    final current = total > 0 && _qIndex < total ? _questions[_qIndex] : null;

    return Scaffold(
      body: SkyParallaxBackground(
        showHills: false,
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  WoodPlaqueHeader(
                    title: widget.unit.title,
                    subtitle: total == 0
                        ? ''
                        : 'السؤال ${_qIndex + 1} من $total • سلسلة $_streak 🔥',
                    compact: true,
                    onBack: () => Navigator.of(context).pop(),
                  ),
                  if (total > 0 && !_finished)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: LinearProgressIndicator(
                          minHeight: 10,
                          value: (_qIndex + (_answered ? 1 : 0)) / total,
                          backgroundColor: Colors.white.withValues(alpha: 0.7),
                          valueColor:
                              const AlwaysStoppedAnimation(AppColors.emerald),
                        ),
                      ),
                    ),
                  Expanded(
                    child: _finished
                        ? _buildVictoryScreen()
                        : current == null
                            ? const SizedBox.shrink()
                            : ListView(
                                padding: const EdgeInsets.all(16),
                                children: [
                                  MascotCompanion(
                                    size: 80,
                                    mood: _mood,
                                    speechBubble: _mascotSpeech ??
                                        _promptFor(current.type),
                                  ),
                                  const SizedBox(height: 14),
                                  _buildQuestionBody(current),
                                ],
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

  String _promptFor(_QuestionType type) {
    switch (type) {
      case _QuestionType.multipleChoice:
        return 'اقرأ واستمع للكلمة، ثم اختر معناها الصحيح!';
      case _QuestionType.listening:
        return 'تحدي الاستماع! اضغط السماعة واختر المعنى 🎧';
      case _QuestionType.spellingScramble:
        return 'رتّب الحروف لتكوين الكلمة الإنجليزية الصحيحة! 🔤';
      case _QuestionType.visualMatch:
        return 'انظر للصورة واستمع، ثم اختر المعنى الصحيح! 🎨';
    }
  }

  Widget _buildQuestionBody(_ExpeditionQuestion q) {
    if (q.type == _QuestionType.spellingScramble) {
      return _buildSpellingBody(q);
    }

    final visualChoices = _isEarlyKids && WordVisualBadge.hasVisual(q.word);

    return Column(
      children: [
        // Prompt Card (NO emoji giveaway when choices are pictures!)
        Tactile3DCard(
          color: Colors.white,
          rimColor: AppColors.ocean,
          borderRadius: 26,
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              if (q.type == _QuestionType.listening) ...[
                Tactile3DButton(
                  width: 94,
                  height: 94,
                  borderRadius: 48,
                  color: AppColors.ocean,
                  playSfx: false,
                  onPressed: () => AudioService.instance.speakWord(q.word),
                  child: const Icon(
                    Icons.volume_up_rounded,
                    color: Colors.white,
                    size: 46,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'اضغط لإعادة الاستماع',
                  style: AppTheme.arabicText(
                    fontSize: 14,
                    color: AppColors.textMuted,
                  ),
                ),
              ] else ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Tactile3DButton(
                      color: AppColors.ocean,
                      borderRadius: 16,
                      depth: 4,
                      playSfx: false,
                      padding: const EdgeInsets.all(10),
                      onPressed: () => AudioService.instance.speakWord(q.word),
                      child: const Icon(
                        Icons.volume_up_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: EnText(
                        q.word.en,
                        textAlign: TextAlign.center,
                        style: AppTheme.englishText(
                          fontSize: visualChoices ? 34 : 30,
                          fontWeight: FontWeight.w900,
                          color: AppColors.oceanDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (visualChoices)
          Row(
            children: [
              for (final opt in q.options)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: _buildVisualOptionButton(q, opt),
                  ),
                ),
            ],
          )
        else
          for (final opt in q.options) ...[
            _buildOptionButton(q, opt),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Widget _buildVisualOptionButton(_ExpeditionQuestion q, VocabWord opt) {
    Color color = Colors.white;
    if (_answered) {
      if (opt.id == q.word.id) {
        color = AppColors.emerald;
      } else if (opt.id == _selectedOptionId) {
        color = AppColors.coral;
      }
    }

    return Tactile3DButton(
      color: color,
      shadowColor: color == Colors.white ? const Color(0xFFCBD5E1) : null,
      depth: 6,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 18),
      onPressed: _answered ? null : () => _submitChoice(opt),
      child: WordVisualBadge(
        word: opt,
        size: 72,
        showContainer: false,
      ),
    );
  }

  Widget _buildOptionButton(_ExpeditionQuestion q, VocabWord opt) {
    Color color = Colors.white;
    Color textColor = AppColors.textDark;
    if (_answered) {
      if (opt.id == q.word.id) {
        color = AppColors.emerald;
        textColor = Colors.white;
      } else if (opt.id == _selectedOptionId) {
        color = AppColors.coral;
        textColor = Colors.white;
      }
    }

    return Tactile3DButton(
      color: color,
      shadowColor: color == Colors.white ? const Color(0xFFCBD5E1) : null,
      depth: 5,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      onPressed: _answered ? null : () => _submitChoice(opt),
      child: Text(
        opt.ar,
        textAlign: TextAlign.center,
        style: AppTheme.arabicText(
          fontSize: 18,
          fontWeight: FontWeight.w900,
          color: textColor,
        ),
      ),
    );
  }

  Widget _buildSpellingBody(_ExpeditionQuestion q) {
    final targetLen =
        q.word.cleanEn.replaceAll(RegExp(r'[^a-zA-Z]'), '').length;
    return Column(
      children: [
        Tactile3DCard(
          color: Colors.white,
          rimColor: AppColors.royal,
          padding: const EdgeInsets.all(18),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      q.word.ar,
                      textAlign: TextAlign.center,
                      style: AppTheme.arabicText(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => AudioService.instance.speakWord(q.word),
                    icon: const Icon(
                      Icons.volume_up_rounded,
                      color: AppColors.royal,
                      size: 30,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Answer slots (always LTR!)
              Directionality(
                textDirection: TextDirection.ltr,
                child: Wrap(
                  spacing: 6,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (var i = 0; i < targetLen; i++)
                      if (i < _pickedLetters.length)
                        Tactile3DButton(
                          width: 44,
                          height: 48,
                          borderRadius: 12,
                          depth: 4,
                          padding: EdgeInsets.zero,
                          color: _answered
                              ? (_lastCorrect
                                  ? AppColors.emerald
                                  : AppColors.coral)
                              : AppColors.royal,
                          onPressed: () => _tapPickedLetter(_pickedLetters[i]),
                          child: Text(
                            _pickedLetters[i].char,
                            style: AppTheme.englishText(
                              fontSize: 22,
                              color: Colors.white,
                            ),
                          ),
                        )
                      else
                        Container(
                          width: 44,
                          height: 52,
                          decoration: BoxDecoration(
                            color: AppColors.cream,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppColors.royal.withValues(alpha: 0.4),
                              width: 2,
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        // Scrambled Letter Tiles (always LTR!)
        Directionality(
          textDirection: TextDirection.ltr,
          child: Wrap(
            spacing: 8,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: [
              for (final item in _scrambledLetters)
                Tactile3DButton(
                  width: 50,
                  height: 52,
                  borderRadius: 14,
                  depth: 5,
                  padding: EdgeInsets.zero,
                  color: AppColors.sunny,
                  onPressed: () => _tapScrambledLetter(item),
                  child: Text(
                    item.char,
                    style: AppTheme.englishText(
                      fontSize: 23,
                      color: AppColors.woodDark,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildVictoryScreen() {
    final total = _questions.length;
    final ratio = total == 0 ? 0.0 : _correctCount / total;
    final stars = ratio >= 0.90
        ? 3
        : (ratio >= 0.70 ? 2 : (ratio >= 0.45 ? 1 : 0));

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Tactile3DCard(
          color: AppColors.cream,
          rimColor: AppColors.sunnyDark,
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var s = 1; s <= 3; s++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Opacity(
                        opacity: s <= stars ? 1.0 : 0.22,
                        child: Image.asset(
                          AppAssets.rewardStar,
                          width: s == 2 ? 58 : 44,
                          height: s == 2 ? 58 : 44,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                stars >= 2 ? 'رحلة استكشافية مذهلة!' : 'أحسنت المحاولة!',
                style: AppTheme.arabicText(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'أجبت $_correctCount من $total بشكل صحيح',
                style: AppTheme.arabicText(
                  fontSize: 16,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Tactile3DButton(
                      color: AppColors.emerald,
                      onPressed: _buildExpedition,
                      child: Text(
                        'إعادة الرحلة',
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
                        'للخريطة',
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
