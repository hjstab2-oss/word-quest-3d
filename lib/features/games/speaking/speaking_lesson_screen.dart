import 'dart:async';
import 'dart:math' as math;

import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/sky_parallax_background.dart';
import '../../../core/widgets/tactile_3d_button.dart';
import '../../../core/widgets/wood_plaque_header.dart';
import '../../../data/providers/app_providers.dart';
import '../../../data/speaking_models.dart';
import '../../../providers/speaking_providers.dart';
import '../../../services/audio_service.dart';

class SpeakingLessonScreen extends ConsumerStatefulWidget {
  const SpeakingLessonScreen({
    super.key,
    required this.lesson,
  });

  final SpeakingLesson lesson;

  @override
  ConsumerState<SpeakingLessonScreen> createState() =>
      _SpeakingLessonScreenState();
}

class _SpeakingLessonScreenState extends ConsumerState<SpeakingLessonScreen> {
  int _activeTab = 0;
  late final ConfettiController _confetti;

  @override
  void initState() {
    super.initState();
    _confetti = ConfettiController(duration: const Duration(seconds: 2));
  }

  @override
  void dispose() {
    AudioService.instance.stopSpeaking();
    _confetti.dispose();
    super.dispose();
  }

  void _switchTab(int index) {
    if (_activeTab == index) return;
    AudioService.instance.stopSpeaking();
    setState(() => _activeTab = index);
  }

  Future<void> _celebrateActivity({
    required SpeakingActivityType activity,
    required int coins,
    required int xp,
    String? toast,
  }) async {
    final firstTime = await ref
        .read(speakingProgressProvider.notifier)
        .markActivityDone(widget.lesson.lessonId, activity);
    await ref.read(profilesProvider.notifier).awardRewards(
          coins: firstTime ? coins : (coins ~/ 2).clamp(5, coins),
          xp: firstTime ? xp : (xp ~/ 2).clamp(5, xp),
        );
    AudioService.instance.playVictory();
    _confetti.play();
    if (toast != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(toast)),
      );
    }
  }

  Future<void> _awardStepCoins({int coins = 5, int xp = 8}) async {
    await ref.read(profilesProvider.notifier).awardRewards(
          coins: coins,
          xp: xp,
        );
  }

  @override
  Widget build(BuildContext context) {
    final progressMap = ref.watch(speakingProgressProvider);
    final progress = progressMap[widget.lesson.lessonId] ??
        SpeakingLessonProgress(lessonId: widget.lesson.lessonId);
    final accent = AppColors.fromHex(
      widget.lesson.accentColor,
      fallback: AppColors.ocean,
    );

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
                    title: widget.lesson.titleAr,
                    subtitle: widget.lesson.titleEn,
                    onBack: () {
                      AudioService.instance.stopSpeaking();
                      Navigator.of(context).pop();
                    },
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
                            '${progress.stars}/4',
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

                  // 4-Tab Tactile Selector
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                    child: Row(
                      children: [
                        _StudioTabPill(
                          label: 'المحادثة',
                          emoji: '🎭',
                          selected: _activeTab == 0,
                          done: progress.rolePlayDone,
                          accent: accent,
                          onTap: () => _switchTab(0),
                        ),
                        const SizedBox(width: 6),
                        _StudioTabPill(
                          label: 'العبارات',
                          emoji: '🧩',
                          selected: _activeTab == 1,
                          done: progress.expressionsDone,
                          accent: accent,
                          onTap: () => _switchTab(1),
                        ),
                        const SizedBox(width: 6),
                        _StudioTabPill(
                          label: 'بطاقتي',
                          emoji: '🪪',
                          selected: _activeTab == 2,
                          done: progress.topicDone,
                          accent: accent,
                          onTap: () => _switchTab(2),
                        ),
                        const SizedBox(width: 6),
                        _StudioTabPill(
                          label: 'المقابلة',
                          emoji: '🎤',
                          selected: _activeTab == 3,
                          done: progress.interviewDone,
                          accent: accent,
                          onTap: () => _switchTab(3),
                        ),
                      ],
                    ),
                  ),

                  // Active Activity Body
                  Expanded(
                    child: switch (_activeTab) {
                      0 => _RolePlayTab(
                          lesson: widget.lesson,
                          accent: accent,
                          onAwardStep: _awardStepCoins,
                          onCompleteActivity: () => _celebrateActivity(
                            activity: SpeakingActivityType.rolePlay,
                            coins: 25,
                            xp: 35,
                            toast: 'أحسنت! ربحت نجمة تمثيل المحادثة ⭐',
                          ),
                          onNextTab: () => _switchTab(1),
                        ),
                      1 => _SentenceBuilderTab(
                          lesson: widget.lesson,
                          accent: accent,
                          onAwardStep: _awardStepCoins,
                          onTriggerSparkle: () => _confetti.play(),
                          onCompleteActivity: () => _celebrateActivity(
                            activity: SpeakingActivityType.expressions,
                            coins: 25,
                            xp: 35,
                            toast: 'رائع! ربحت نجمة مركّب العبارات ⭐',
                          ),
                          onNextTab: () => _switchTab(2),
                        ),
                      2 => _SpeakingCardTab(
                          lesson: widget.lesson,
                          accent: accent,
                          isDone: progress.topicDone,
                          onCompleteActivity: () => _celebrateActivity(
                            activity: SpeakingActivityType.topic,
                            coins: 30,
                            xp: 40,
                            toast: 'بطل الإلقاء! ربحت نجمة بطاقة البطل ⭐',
                          ),
                          onNextTab: () => _switchTab(3),
                        ),
                      _ => _RobotInterviewTab(
                          lesson: widget.lesson,
                          accent: accent,
                          onAwardStep: _awardStepCoins,
                          onCompleteActivity: () => _celebrateActivity(
                            activity: SpeakingActivityType.interview,
                            coins: 35,
                            xp: 50,
                            toast: 'مقابلة رائعة! فتحت صندوق الكنز وربحت النجمة ⭐',
                          ),
                          onExit: () => Navigator.of(context).pop(),
                        ),
                    },
                  ),
                ],
              ),
            ),
            // Celebratory Confetti Overlay
            Align(
              alignment: Alignment.topCenter,
              child: ConfettiWidget(
                confettiController: _confetti,
                blastDirectionality: BlastDirectionality.explosive,
                shouldLoop: false,
                numberOfParticles: 24,
                maxBlastForce: 22,
                minBlastForce: 8,
                colors: const [
                  AppColors.sunny,
                  AppColors.emerald,
                  AppColors.royal,
                  AppColors.coral,
                  AppColors.ocean,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StudioTabPill extends StatelessWidget {
  const _StudioTabPill({
    required this.label,
    required this.emoji,
    required this.selected,
    required this.done,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final String emoji;
  final bool selected;
  final bool done;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: () {
          globalButtonSfxCallback?.call();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: selected ? accent : Colors.white.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected
                  ? Colors.white
                  : done
                      ? AppColors.emerald
                      : Colors.white,
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                color: (selected ? accent : Colors.black)
                    .withValues(alpha: selected ? 0.3 : 0.1),
                blurRadius: 6,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(emoji, style: const TextStyle(fontSize: 15)),
                  if (done) ...[
                    const SizedBox(width: 2),
                    Icon(
                      Icons.check_circle_rounded,
                      size: 13,
                      color: selected ? AppColors.sunny : AppColors.emerald,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.arabicText(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  color: selected ? Colors.white : AppColors.textDark,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// TAB 1 — INTERACTIVE ROLE-PLAY (LISTEN / PLAY A ROLE / REPLY QUIZ)
// =============================================================================

enum _RolePlaySubMode { listen, playRole, replyQuiz }

class _RolePlayTab extends StatefulWidget {
  const _RolePlayTab({
    required this.lesson,
    required this.accent,
    required this.onAwardStep,
    required this.onCompleteActivity,
    required this.onNextTab,
  });

  final SpeakingLesson lesson;
  final Color accent;
  final Future<void> Function({int coins, int xp}) onAwardStep;
  final Future<void> Function() onCompleteActivity;
  final VoidCallback onNextTab;

  @override
  State<_RolePlayTab> createState() => _RolePlayTabState();
}

class _RolePlayTabState extends State<_RolePlayTab> {
  _RolePlaySubMode _subMode = _RolePlaySubMode.listen;
  bool _showTranslation = true;

  // Listen mode state
  bool _isAutoPlaying = false;
  int _activeLineIndex = -1;
  int _listenRunId = 0;
  final ScrollController _chatScrollCtrl = ScrollController();

  // Play-a-Role state
  late String _chosenCharacterId;
  int _roleIndex = 0;
  bool _partnerSpeaking = false;
  bool _roleCompleted = false;
  int _roleRunId = 0;

  // Reply Quiz state
  int _quizTurnIndex = 0;
  List<String> _quizOptions = const [];
  String? _wrongTappedOption;
  bool _quizCorrectLocked = false;
  bool _quizCompleted = false;
  int _quizScore = 0;
  final math.Random _rng = math.Random();

  List<DialogueLine> get _lines => widget.lesson.conversation;

  SpeakingCharacter get _leftChar {
    if (widget.lesson.characters.isNotEmpty) {
      return widget.lesson.characters.firstWhere(
        (c) => c.side == 'left',
        orElse: () => widget.lesson.characters.first,
      );
    }
    return const SpeakingCharacter(
      id: 'left',
      nameEn: 'Ali',
      nameAr: 'علي',
      side: 'left',
      avatar: 'explorer_boy',
    );
  }

  SpeakingCharacter get _rightChar {
    if (widget.lesson.characters.length >= 2) {
      return widget.lesson.characters.firstWhere(
        (c) => c.side == 'right',
        orElse: () => widget.lesson.characters[1],
      );
    }
    return const SpeakingCharacter(
      id: 'right',
      nameEn: 'Ahmad',
      nameAr: 'أحمد',
      side: 'right',
      avatar: 'helper_robot',
    );
  }

  int get _totalQuizTurns => _lines.length ~/ 2;

  String? get _currentActiveSpeakerId {
    if (_subMode == _RolePlaySubMode.listen) {
      if (_activeLineIndex >= 0 && _activeLineIndex < _lines.length) {
        return _lines[_activeLineIndex].speaker;
      }
      return null;
    }
    if (_subMode == _RolePlaySubMode.playRole) {
      if (!_roleCompleted && _roleIndex >= 0 && _roleIndex < _lines.length) {
        return _lines[_roleIndex].speaker;
      }
      return null;
    }
    // Reply quiz
    if (!_quizCompleted && _quizTurnIndex < _totalQuizTurns) {
      final promptIdx = _quizTurnIndex * 2;
      final replyIdx = promptIdx + 1;
      return _quizCorrectLocked
          ? _lines[replyIdx].speaker
          : _lines[promptIdx].speaker;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _chosenCharacterId = _rightChar.id;
    _prepareQuizTurn(0, autoSpeak: false);
  }

  @override
  void dispose() {
    _listenRunId++;
    _roleRunId++;
    AudioService.instance.stopSpeaking();
    _chatScrollCtrl.dispose();
    super.dispose();
  }

  void _switchSubMode(_RolePlaySubMode mode) {
    if (_subMode == mode) return;
    _stopAllPlayback();
    setState(() {
      _subMode = mode;
      _activeLineIndex = -1;
      if (mode == _RolePlaySubMode.playRole) {
        _roleIndex = 0;
        _roleCompleted = false;
        _partnerSpeaking = false;
      } else if (mode == _RolePlaySubMode.replyQuiz) {
        _quizTurnIndex = 0;
        _quizCompleted = false;
        _quizScore = 0;
        _prepareQuizTurn(0, autoSpeak: false);
      }
    });

    if (mode == _RolePlaySubMode.playRole) {
      _processRoleTurn();
    } else if (mode == _RolePlaySubMode.replyQuiz) {
      _speakQuizPrompt();
    }
  }

  void _stopAllPlayback() {
    _listenRunId++;
    _roleRunId++;
    _isAutoPlaying = false;
    _partnerSpeaking = false;
    AudioService.instance.stopSpeaking();
  }

  // -------------------- LISTEN SUB-MODE --------------------

  Future<void> _toggleListenAutoPlay() async {
    if (_isAutoPlaying) {
      _listenRunId++;
      await AudioService.instance.stopSpeaking();
      if (mounted) setState(() => _isAutoPlaying = false);
      return;
    }

    final runId = ++_listenRunId;
    final startIdx =
        (_activeLineIndex >= 0 && _activeLineIndex < _lines.length - 1)
            ? _activeLineIndex
            : 0;
    setState(() => _isAutoPlaying = true);

    for (var i = startIdx; i < _lines.length; i++) {
      if (!mounted || runId != _listenRunId) return;
      setState(() => _activeLineIndex = i);
      _scrollChatToIndex(i);
      final line = _lines[i];
      await AudioService.instance.playSpeakingTrackAndWait(line.audio, line.en);
      if (!mounted || runId != _listenRunId) return;
      await Future<void>.delayed(const Duration(milliseconds: 280));
    }

    if (mounted && runId == _listenRunId) {
      setState(() => _isAutoPlaying = false);
      AudioService.instance.playCombo(3);
      await widget.onAwardStep(coins: 10, xp: 10);
    }
  }

  Future<void> _playSingleListenLine(int index) async {
    _listenRunId++;
    setState(() {
      _isAutoPlaying = false;
      _activeLineIndex = index;
    });
    final line = _lines[index];
    await AudioService.instance.playSpeakingTrack(line.audio, line.en);
  }

  void _scrollChatToIndex(int index) {
    if (!_chatScrollCtrl.hasClients) return;
    final target = (index * 92.0).clamp(
      0.0,
      _chatScrollCtrl.position.maxScrollExtent,
    );
    _chatScrollCtrl.animateTo(
      target,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  // -------------------- PLAY-A-ROLE SUB-MODE --------------------

  void _selectCharacter(String charId) {
    _stopAllPlayback();
    setState(() {
      _chosenCharacterId = charId;
      _roleIndex = 0;
      _roleCompleted = false;
      _partnerSpeaking = false;
    });
    _processRoleTurn();
  }

  Future<void> _processRoleTurn() async {
    final runId = ++_roleRunId;
    while (mounted &&
        runId == _roleRunId &&
        _subMode == _RolePlaySubMode.playRole &&
        _roleIndex < _lines.length) {
      final line = _lines[_roleIndex];
      if (line.speaker == _chosenCharacterId) {
        // Child's turn! Stop and wait for child to speak & tap Next
        setState(() => _partnerSpeaking = false);
        return;
      }

      // Partner's turn: speak automatically and advance
      setState(() => _partnerSpeaking = true);
      await AudioService.instance.playSpeakingTrackAndWait(line.audio, line.en);
      if (!mounted || runId != _roleRunId) return;
      await Future<void>.delayed(const Duration(milliseconds: 420));
      if (!mounted || runId != _roleRunId) return;

      if (_roleIndex + 1 >= _lines.length) {
        setState(() {
          _partnerSpeaking = false;
          _roleCompleted = true;
        });
        await widget.onCompleteActivity();
        return;
      }
      setState(() => _roleIndex++);
    }
  }

  Future<void> _childSpokeLine() async {
    AudioService.instance.stopSpeaking();
    AudioService.instance.playCombo((_roleIndex % 6) + 1);
    await widget.onAwardStep(coins: 5, xp: 8);
    if (!mounted) return;
    if (_roleIndex + 1 >= _lines.length) {
      setState(() => _roleCompleted = true);
      await widget.onCompleteActivity();
    } else {
      setState(() => _roleIndex++);
      _processRoleTurn();
    }
  }

  // -------------------- REPLY QUIZ SUB-MODE --------------------

  void _prepareQuizTurn(int turnIdx, {bool autoSpeak = true}) {
    if (turnIdx >= _totalQuizTurns) {
      _quizCompleted = true;
      return;
    }
    final replyLine = _lines[turnIdx * 2 + 1];
    final options = <String>[replyLine.en];
    for (final d in replyLine.distractors) {
      if (!options.contains(d) && options.length < 3) {
        options.add(d);
      }
    }
    // Fallback distractors from other lines if needed
    if (options.length < 3) {
      for (final other in _lines) {
        if (other.id != replyLine.id && !options.contains(other.en)) {
          options.add(other.en);
          if (options.length == 3) break;
        }
      }
    }
    options.shuffle(_rng);
    _quizOptions = options;
    _wrongTappedOption = null;
    _quizCorrectLocked = false;

    if (autoSpeak) {
      _speakQuizPrompt();
    }
  }

  Future<void> _speakQuizPrompt() async {
    if (_quizCompleted || _quizTurnIndex >= _totalQuizTurns) return;
    final prompt = _lines[_quizTurnIndex * 2];
    await AudioService.instance.playSpeakingTrack(prompt.audio, prompt.en);
  }

  Future<void> _handleQuizOptionTap(String option) async {
    if (_quizCorrectLocked || _quizCompleted) return;
    final replyLine = _lines[_quizTurnIndex * 2 + 1];

    if (option == replyLine.en) {
      setState(() {
        _quizCorrectLocked = true;
        _wrongTappedOption = null;
        _quizScore++;
      });
      AudioService.instance.playCombo((_quizTurnIndex % 6) + 1);
      await widget.onAwardStep(coins: 10, xp: 12);
      await AudioService.instance.playSpeakingTrackAndWait(
        replyLine.audio,
        replyLine.en,
      );
      if (!mounted || _subMode != _RolePlaySubMode.replyQuiz) return;
      await Future<void>.delayed(const Duration(milliseconds: 450));
      if (!mounted || _subMode != _RolePlaySubMode.replyQuiz) return;

      if (_quizTurnIndex + 1 >= _totalQuizTurns) {
        setState(() => _quizCompleted = true);
        await widget.onCompleteActivity();
      } else {
        setState(() {
          _quizTurnIndex++;
          _prepareQuizTurn(_quizTurnIndex, autoSpeak: false);
        });
        _speakQuizPrompt();
      }
    } else {
      AudioService.instance.playWrong();
      setState(() => _wrongTappedOption = option);
    }
  }

  String _spriteForAvatar(String avatar) {
    if (avatar == 'helper_robot' || avatar == 'avatar_robot') {
      return AppAssets.helperRobot;
    }
    return AppAssets.explorerBoy;
  }

  @override
  Widget build(BuildContext context) {
    final activeSpeaker = _currentActiveSpeakerId;

    return Column(
      children: [
        // Top Visual Stage (Characters + Context Banner)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.lighten(widget.accent, 0.24),
                  Colors.white.withValues(alpha: 0.94),
                ],
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: Colors.white, width: 2.2),
              boxShadow: [
                BoxShadow(
                  color: widget.accent.withValues(alpha: 0.18),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    _StageCharacterAvatar(
                      character: _leftChar,
                      spriteAsset: _spriteForAvatar(_leftChar.avatar),
                      isSpeaking: activeSpeaker == _leftChar.id,
                      glowColor: AppColors.ocean,
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: widget.accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                widget.lesson.contextAr,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.arabicText(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textDark,
                                ),
                              ),
                            ),
                            if (widget.lesson.contextEn.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              EnText(
                                widget.lesson.contextEn,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.englishText(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    _StageCharacterAvatar(
                      character: _rightChar,
                      spriteAsset: _spriteForAvatar(_rightChar.avatar),
                      isSpeaking: activeSpeaker == _rightChar.id,
                      glowColor: AppColors.royal,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 8),

        // Tactile Segmented Sub-Mode Bar
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white, width: 1.8),
            ),
            child: Row(
              children: [
                _SegmentChip(
                  label: '🎧 استمع',
                  selected: _subMode == _RolePlaySubMode.listen,
                  color: AppColors.ocean,
                  onTap: () => _switchSubMode(_RolePlaySubMode.listen),
                ),
                const SizedBox(width: 4),
                _SegmentChip(
                  label: '🎭 تقمّص الدور',
                  selected: _subMode == _RolePlaySubMode.playRole,
                  color: AppColors.royal,
                  onTap: () => _switchSubMode(_RolePlaySubMode.playRole),
                ),
                const SizedBox(width: 4),
                _SegmentChip(
                  label: '💬 اختر الرد',
                  selected: _subMode == _RolePlaySubMode.replyQuiz,
                  color: AppColors.teal,
                  onTap: () => _switchSubMode(_RolePlaySubMode.replyQuiz),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 8),

        // Sub-Mode Body
        Expanded(
          child: switch (_subMode) {
            _RolePlaySubMode.listen => _buildListenMode(),
            _RolePlaySubMode.playRole => _buildPlayRoleMode(),
            _RolePlaySubMode.replyQuiz => _buildReplyQuizMode(),
          },
        ),
      ],
    );
  }

  Widget _buildListenMode() {
    return Column(
      children: [
        // Controls: Auto-Play + Translation toggle
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Expanded(
                child: Tactile3DButton(
                  color: _isAutoPlaying ? AppColors.coral : AppColors.emerald,
                  borderRadius: 16,
                  depth: 4,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  onPressed: _toggleListenAutoPlay,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _isAutoPlaying
                            ? Icons.pause_circle_filled_rounded
                            : Icons.play_circle_filled_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _isAutoPlaying ? 'إيقاف التشغيل' : 'تشغيل المحادثة',
                        style: AppTheme.arabicText(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Tactile3DButton(
                color: _showTranslation ? AppColors.ocean : AppColors.slate,
                borderRadius: 16,
                depth: 4,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                onPressed: () =>
                    setState(() => _showTranslation = !_showTranslation),
                child: Text(
                  _showTranslation ? 'إخفاء الترجمة' : 'إظهار الترجمة',
                  style: AppTheme.arabicText(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView.separated(
            controller: _chatScrollCtrl,
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 20),
            itemCount: _lines.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final line = _lines[index];
              final char = widget.lesson.characterFor(line.speaker);
              final isLeft = char.id == _leftChar.id;
              final isActive = index == _activeLineIndex;

              return Align(
                alignment:
                    isLeft ? Alignment.centerRight : Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: 0.88,
                  child: GestureDetector(
                    onTap: () => _playSingleListenLine(index),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: isActive
                            ? (isLeft
                                ? const Color(0xFFE0F2FE)
                                : const Color(0xFFF3E8FF))
                            : Colors.white.withValues(alpha: 0.95),
                        borderRadius: BorderRadius.only(
                          topLeft: const Radius.circular(18),
                          topRight: const Radius.circular(18),
                          bottomLeft: Radius.circular(isLeft ? 18 : 4),
                          bottomRight: Radius.circular(isLeft ? 4 : 18),
                        ),
                        border: Border.all(
                          color: isActive
                              ? (isLeft ? AppColors.ocean : AppColors.royal)
                              : Colors.black.withValues(alpha: 0.08),
                          width: isActive ? 2.4 : 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: (isActive
                                    ? (isLeft
                                        ? AppColors.ocean
                                        : AppColors.royal)
                                    : Colors.black)
                                .withValues(alpha: isActive ? 0.22 : 0.07),
                            blurRadius: isActive ? 10 : 5,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: (isLeft
                                          ? AppColors.ocean
                                          : AppColors.royal)
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${char.nameAr} (${char.nameEn})',
                                  style: AppTheme.arabicText(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: isLeft
                                        ? AppColors.oceanDark
                                        : AppColors.royalDark,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              Icon(
                                isActive
                                    ? Icons.graphic_eq_rounded
                                    : Icons.volume_up_rounded,
                                size: 20,
                                color: isLeft
                                    ? AppColors.ocean
                                    : AppColors.royal,
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          EnText(
                            line.en,
                            style: AppTheme.englishText(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textDark,
                            ),
                          ),
                          if (_showTranslation) ...[
                            const SizedBox(height: 4),
                            Text(
                              line.ar,
                              style: AppTheme.arabicText(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPlayRoleMode() {
    if (_roleCompleted) {
      return _ActivitySuccessCard(
        title: 'أداء تمثيلي رائع! 🎭',
        subtitle:
            'لقد أتممت جميع أدوار المحادثة بثقة وشجاعة وحصلت على نجمة المحادثة!',
        primaryLabel: 'انتقل إلى مركّب العبارات 🧩',
        onPrimary: widget.onNextTab,
        secondaryLabel: 'العب بدور الشخصية الأخرى 🔄',
        onSecondary: () {
          final other = _chosenCharacterId == _leftChar.id
              ? _rightChar.id
              : _leftChar.id;
          _selectCharacter(other);
        },
      );
    }

    final currentLine = _lines[_roleIndex];
    final isMyTurn = currentLine.speaker == _chosenCharacterId;
    final currentChar = widget.lesson.characterFor(currentLine.speaker);

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
      children: [
        // Role Selector + Translation toggle
        Row(
          children: [
            Expanded(
              child: Tactile3DButton(
                color: _chosenCharacterId == _leftChar.id
                    ? AppColors.ocean
                    : AppColors.slate,
                borderRadius: 14,
                depth: 3,
                padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
                onPressed: () => _selectCharacter(_leftChar.id),
                child: Text(
                  'دور ${_leftChar.nameAr} (${_leftChar.nameEn})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.arabicText(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Tactile3DButton(
                color: _chosenCharacterId == _rightChar.id
                    ? AppColors.royal
                    : AppColors.slate,
                borderRadius: 14,
                depth: 3,
                padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
                onPressed: () => _selectCharacter(_rightChar.id),
                child: Text(
                  'دور ${_rightChar.nameAr} (${_rightChar.nameEn})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.arabicText(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton(
              tooltip: 'إظهار/إخفاء الترجمة',
              style: IconButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor:
                    _showTranslation ? AppColors.ocean : AppColors.slate,
              ),
              onPressed: () =>
                  setState(() => _showTranslation = !_showTranslation),
              icon: const Icon(Icons.translate_rounded, size: 20),
            ),
          ],
        ),

        const SizedBox(height: 10),

        // Progress Indicator
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'الجملة ${_roleIndex + 1} من ${_lines.length}',
              style: AppTheme.arabicText(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: AppColors.textDark,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: isMyTurn ? AppColors.sunny : AppColors.ocean,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                isMyTurn ? 'تحدث الآن 🎤' : 'دور ${currentChar.nameAr} 🔊',
                style: AppTheme.arabicText(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: isMyTurn ? AppColors.woodDark : Colors.white,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: (_roleIndex + 1) / _lines.length,
            minHeight: 8,
            backgroundColor: Colors.white.withValues(alpha: 0.7),
            valueColor: AlwaysStoppedAnimation<Color>(
              isMyTurn ? AppColors.sunnyDark : AppColors.ocean,
            ),
          ),
        ),

        const SizedBox(height: 12),

        // Previous line context (if any)
        if (_roleIndex > 0) ...[
          Opacity(
            opacity: 0.72,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'قال ${widget.lesson.characterFor(_lines[_roleIndex - 1].speaker).nameAr}:',
                    style: AppTheme.arabicText(
                      fontSize: 11,
                      color: AppColors.textMuted,
                    ),
                  ),
                  EnText(
                    _lines[_roleIndex - 1].en,
                    style: AppTheme.englishText(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],

        // Active Role-Play Speech Bubble
        Tactile3DCard(
          color: isMyTurn ? const Color(0xFFFFFBEB) : Colors.white,
          rimColor: isMyTurn ? AppColors.sunnyDark : AppColors.ocean,
          borderRadius: 24,
          depth: 6,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isMyTurn
                          ? AppColors.sunny.withValues(alpha: 0.35)
                          : AppColors.ocean.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      isMyTurn
                          ? '🎤 دورك (${currentChar.nameAr}) — تحدث الآن!'
                          : '🔊 ${currentChar.nameAr} يتحدث...',
                      style: AppTheme.arabicText(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: isMyTurn
                            ? AppColors.woodDark
                            : AppColors.oceanDark,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'استمع للنطق كتلميح',
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.ocean.withValues(alpha: 0.12),
                      foregroundColor: AppColors.oceanDark,
                    ),
                    onPressed: () => AudioService.instance.playSpeakingTrack(
                      currentLine.audio,
                      currentLine.en,
                    ),
                    icon: const Icon(Icons.volume_up_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              EnText(
                currentLine.en,
                textAlign: TextAlign.center,
                style: AppTheme.englishText(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
              if (_showTranslation) ...[
                const SizedBox(height: 8),
                Text(
                  currentLine.ar,
                  textAlign: TextAlign.center,
                  style: AppTheme.arabicText(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ],
          ),
        )
            .animate(key: ValueKey('role_bubble_$_roleIndex'))
            .fadeIn(duration: 220.ms)
            .scale(begin: const Offset(0.95, 0.95), end: const Offset(1, 1)),

        const SizedBox(height: 14),

        if (isMyTurn)
          Tactile3DButton(
            color: AppColors.emerald,
            borderRadius: 20,
            depth: 6,
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
            onPressed: _childSpokeLine,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'نطقتُها! التالي ✅',
                  style: AppTheme.arabicText(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '+5 🪙',
                    style: AppTheme.arabicText(
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _partnerSpeaking
                        ? 'استمع لـ ${currentChar.nameAr}...'
                        : 'استعد لدورك...',
                    style: AppTheme.arabicText(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.oceanDark,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildReplyQuizMode() {
    if (_quizCompleted) {
      return _ActivitySuccessCard(
        title: 'بطل الردود الذكية! 💬',
        subtitle:
            'أجبت بشكل صحيح على جميع مواقف المحادثة ($_quizScore / $_totalQuizTurns) وربحت نجمة المحادثة!',
        primaryLabel: 'انتقل إلى مركّب العبارات 🧩',
        onPrimary: widget.onNextTab,
        secondaryLabel: 'إعادة الاختبار 🔄',
        onSecondary: () {
          setState(() {
            _quizTurnIndex = 0;
            _quizCompleted = false;
            _quizScore = 0;
            _prepareQuizTurn(0, autoSpeak: false);
          });
          _speakQuizPrompt();
        },
      );
    }

    final promptLine = _lines[_quizTurnIndex * 2];
    final replyLine = _lines[_quizTurnIndex * 2 + 1];
    final promptChar = widget.lesson.characterFor(promptLine.speaker);

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'الموقف ${_quizTurnIndex + 1} من $_totalQuizTurns',
              style: AppTheme.arabicText(
                fontSize: 13.5,
                fontWeight: FontWeight.w900,
              ),
            ),
            TextButton.icon(
              onPressed: () =>
                  setState(() => _showTranslation = !_showTranslation),
              icon: const Icon(Icons.translate_rounded, size: 18),
              label: Text(
                _showTranslation ? 'إخفاء الترجمة' : 'إظهار الترجمة',
                style: AppTheme.arabicText(fontSize: 12),
              ),
            ),
          ],
        ),

        // Partner Prompt Bubble
        Tactile3DCard(
          color: Colors.white,
          rimColor: AppColors.ocean,
          borderRadius: 22,
          depth: 5,
          padding: const EdgeInsets.all(14),
          onTap: _speakQuizPrompt,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    '🗣️ يقول ${promptChar.nameAr} (${promptChar.nameEn}):',
                    style: AppTheme.arabicText(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w900,
                      color: AppColors.oceanDark,
                    ),
                  ),
                  const Spacer(),
                  const Icon(
                    Icons.volume_up_rounded,
                    color: AppColors.ocean,
                    size: 22,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              EnText(
                promptLine.en,
                style: AppTheme.englishText(
                  fontSize: 18.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (_showTranslation) ...[
                const SizedBox(height: 4),
                Text(
                  promptLine.ar,
                  style: AppTheme.arabicText(
                    fontSize: 13,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 12),

        Text(
          'اختر الرد الإنجليزي المناسب:',
          style: AppTheme.arabicText(
            fontSize: 14.5,
            fontWeight: FontWeight.w900,
            color: AppColors.textDark,
          ),
        ),
        const SizedBox(height: 8),

        for (final opt in _quizOptions) ...[
          Builder(
            builder: (context) {
              final isCorrect = opt == replyLine.en;
              final isPickedCorrect = _quizCorrectLocked && isCorrect;
              final isPickedWrong = _wrongTappedOption == opt;

              Color btnColor = Colors.white;
              Color textColor = AppColors.textDark;
              Color rimColor = AppColors.teal;

              if (isPickedCorrect) {
                btnColor = AppColors.emerald;
                textColor = Colors.white;
                rimColor = AppColors.emeraldDark;
              } else if (isPickedWrong) {
                btnColor = AppColors.coral;
                textColor = Colors.white;
                rimColor = AppColors.coralDark;
              }

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Tactile3DButton(
                  color: btnColor,
                  shadowColor: rimColor,
                  borderRadius: 18,
                  depth: 5,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  onPressed: () => _handleQuizOptionTap(opt),
                  child: Row(
                    children: [
                      Icon(
                        isPickedCorrect
                            ? Icons.check_circle_rounded
                            : isPickedWrong
                                ? Icons.cancel_rounded
                                : Icons.chat_bubble_rounded,
                        color: isPickedCorrect || isPickedWrong
                            ? Colors.white
                            : AppColors.teal,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            EnText(
                              opt,
                              style: AppTheme.englishText(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: textColor,
                              ),
                            ),
                            if (isPickedCorrect && _showTranslation) ...[
                              const SizedBox(height: 2),
                              Text(
                                replyLine.ar,
                                style: AppTheme.arabicText(
                                  fontSize: 12,
                                  color: Colors.white.withValues(alpha: 0.92),
                                ),
                              ),
                            ],
                          ],
                        ),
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
}

class _StageCharacterAvatar extends StatelessWidget {
  const _StageCharacterAvatar({
    required this.character,
    required this.spriteAsset,
    required this.isSpeaking,
    required this.glowColor,
  });

  final SpeakingCharacter character;
  final String spriteAsset;
  final bool isSpeaking;
  final Color glowColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedScale(
          scale: isSpeaking ? 1.12 : 0.96,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutBack,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isSpeaking
                  ? glowColor.withValues(alpha: 0.22)
                  : Colors.transparent,
              border: Border.all(
                color: isSpeaking ? glowColor : Colors.transparent,
                width: 2.5,
              ),
              boxShadow: isSpeaking
                  ? [
                      BoxShadow(
                        color: glowColor.withValues(alpha: 0.35),
                        blurRadius: 12,
                        spreadRadius: 1,
                      ),
                    ]
                  : const [],
            ),
            child: Image.asset(
              spriteAsset,
              width: 58,
              height: 58,
              fit: BoxFit.contain,
            ),
          ),
        ),
        const SizedBox(height: 3),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: isSpeaking ? glowColor : Colors.white.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            character.nameAr,
            style: AppTheme.arabicText(
              fontSize: 11,
              fontWeight: FontWeight.w900,
              color: isSpeaking ? Colors.white : AppColors.textDark,
            ),
          ),
        ),
      ],
    );
  }
}

class _SegmentChip extends StatelessWidget {
  const _SegmentChip({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: () {
          globalButtonSfxCallback?.call();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
          decoration: BoxDecoration(
            color: selected ? color : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.arabicText(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: selected ? Colors.white : AppColors.textDark,
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// TAB 2 — SENTENCE BUILDER (USEFUL EXPRESSIONS — SECTION C)
// =============================================================================

class _WordTileToken {
  const _WordTileToken({required this.id, required this.word});
  final int id;
  final String word;
}

class _SentenceBuilderTab extends StatefulWidget {
  const _SentenceBuilderTab({
    required this.lesson,
    required this.accent,
    required this.onAwardStep,
    required this.onTriggerSparkle,
    required this.onCompleteActivity,
    required this.onNextTab,
  });

  final SpeakingLesson lesson;
  final Color accent;
  final Future<void> Function({int coins, int xp}) onAwardStep;
  final VoidCallback onTriggerSparkle;
  final Future<void> Function() onCompleteActivity;
  final VoidCallback onNextTab;

  @override
  State<_SentenceBuilderTab> createState() => _SentenceBuilderTabState();
}

class _SentenceBuilderTabState extends State<_SentenceBuilderTab> {
  final math.Random _rng = math.Random();
  int _exprIndex = 0;
  List<_WordTileToken> _bank = [];
  List<_WordTileToken> _placed = [];
  int? _wrongTileId;
  bool _solvedCurrent = false;
  bool _allCompleted = false;

  List<UsefulExpression> get _expressions => widget.lesson.usefulExpressions;

  @override
  void initState() {
    super.initState();
    _loadExpression(0);
  }

  void _loadExpression(int idx) {
    if (_expressions.isEmpty || idx >= _expressions.length) {
      _allCompleted = true;
      return;
    }
    final tiles = _expressions[idx].tiles;
    final tokens = [
      for (var i = 0; i < tiles.length; i++)
        _WordTileToken(id: i, word: tiles[i]),
    ];
    // Shuffle so it's not trivially already in order (when length > 1)
    if (tokens.length > 1) {
      var attempts = 0;
      do {
        tokens.shuffle(_rng);
        attempts++;
      } while (attempts < 8 &&
          _isInOrder(tokens.map((t) => t.word).toList(), tiles));
    }
    _exprIndex = idx;
    _bank = tokens;
    _placed = [];
    _wrongTileId = null;
    _solvedCurrent = false;
  }

  bool _isInOrder(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<void> _tapBankTile(_WordTileToken token) async {
    if (_solvedCurrent || _allCompleted) return;
    final expr = _expressions[_exprIndex];
    final expectedWord = expr.tiles[_placed.length];

    if (token.word == expectedWord) {
      AudioService.instance.playPop();
      setState(() {
        _wrongTileId = null;
        _placed = [..._placed, token];
        _bank = _bank.where((t) => t.id != token.id).toList();
      });

      if (_placed.length == expr.tiles.length) {
        setState(() => _solvedCurrent = true);
        AudioService.instance.playCombo((_exprIndex % 6) + 1);
        widget.onTriggerSparkle();
        await widget.onAwardStep(coins: 10, xp: 15);
        await AudioService.instance.playSpeakingTrack(
          expr.audio,
          expr.exampleEn,
        );
      }
    } else {
      AudioService.instance.playWrong();
      setState(() => _wrongTileId = token.id);
    }
  }

  void _useHint() {
    if (_solvedCurrent || _allCompleted) return;
    final expr = _expressions[_exprIndex];
    final expectedWord = expr.tiles[_placed.length];
    final matching = _bank.firstWhere(
      (t) => t.word == expectedWord,
      orElse: () => _bank.first,
    );
    _tapBankTile(matching);
  }

  Future<void> _goNextExpression() async {
    if (_exprIndex + 1 >= _expressions.length) {
      setState(() => _allCompleted = true);
      await widget.onCompleteActivity();
    } else {
      setState(() => _loadExpression(_exprIndex + 1));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_expressions.isEmpty) {
      return const Center(child: Text('لا توجد عبارات في هذا الدرس.'));
    }

    if (_allCompleted) {
      return _ActivitySuccessCard(
        title: 'مهندس الجمل البطل! 🧩',
        subtitle:
            'ركّبت جميع العبارات المفيدة (${_expressions.length} عبارات) بشكل متقن وربحت النجمة!',
        primaryLabel: 'انتقل إلى بطاقة البطل 🪪',
        onPrimary: widget.onNextTab,
        secondaryLabel: 'إعادة تركيب العبارات 🔄',
        onSecondary: () => setState(() {
          _allCompleted = false;
          _loadExpression(0);
        }),
      );
    }

    final expr = _expressions[_exprIndex];

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
      children: [
        // Progress Dots & Counter
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'العبارة ${_exprIndex + 1} من ${_expressions.length}',
              style: AppTheme.arabicText(
                fontSize: 14,
                fontWeight: FontWeight.w900,
              ),
            ),
            Row(
              children: [
                for (var i = 0; i < _expressions.length; i++)
                  Container(
                    width: i == _exprIndex ? 22 : 10,
                    height: 10,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: i < _exprIndex
                          ? AppColors.emerald
                          : i == _exprIndex
                              ? widget.accent
                              : Colors.white.withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
              ],
            ),
          ],
        ),

        const SizedBox(height: 10),

        // Arabic Meaning + Pattern Card
        Tactile3DCard(
          color: Colors.white,
          rimColor: widget.accent,
          borderRadius: 24,
          depth: 5,
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: widget.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'رتّب الكلمات لتكوين العبارة:',
                      style: AppTheme.arabicText(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: widget.accent,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'استمع للعبارة',
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.ocean.withValues(alpha: 0.14),
                      foregroundColor: AppColors.oceanDark,
                    ),
                    onPressed: () => AudioService.instance.playSpeakingTrack(
                      expr.audio,
                      expr.exampleEn,
                    ),
                    icon: const Icon(Icons.volume_up_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                expr.ar,
                textAlign: TextAlign.center,
                style: AppTheme.arabicText(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.cream,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.sunny.withValues(alpha: 0.6),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'النمط: ',
                      style: AppTheme.arabicText(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.woodDark,
                      ),
                    ),
                    EnText(
                      expr.patternEn,
                      style: AppTheme.englishText(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.oceanDark,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // Answer Construction Tray (LTR)
        Container(
          constraints: const BoxConstraints(minHeight: 84),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _solvedCurrent
                ? const Color(0xFFECFDF5)
                : Colors.white.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: _solvedCurrent
                  ? AppColors.emerald
                  : widget.accent.withValues(alpha: 0.45),
              width: 2.2,
            ),
          ),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final tile in _placed)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.emerald,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.emeraldDark.withValues(alpha: 0.35),
                          offset: const Offset(0, 3),
                          blurRadius: 0,
                        ),
                      ],
                    ),
                    child: Text(
                      tile.word,
                      style: AppTheme.englishText(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ).animate().scale(
                        begin: const Offset(0.8, 0.8),
                        end: const Offset(1, 1),
                        duration: 180.ms,
                      ),
                for (var s = _placed.length; s < expr.tiles.length; s++)
                  Container(
                    width: 60,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.skyBottom.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: widget.accent.withValues(alpha: 0.4),
                        width: 1.5,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '${s + 1}',
                      style: AppTheme.englishText(
                        fontSize: 13,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 16),

        // Word Bank OR Solved CTA
        if (_solvedCurrent) ...[
          Tactile3DCard(
            color: const Color(0xFFECFDF5),
            rimColor: AppColors.emerald,
            borderRadius: 20,
            depth: 4,
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Text(
                  'ممتاز! جملة صحيحة 100% 🎉',
                  style: AppTheme.arabicText(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: AppColors.emeraldDark,
                  ),
                ),
                const SizedBox(height: 4),
                EnText(
                  expr.exampleEn,
                  textAlign: TextAlign.center,
                  style: AppTheme.englishText(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Tactile3DButton(
                      color: AppColors.ocean,
                      borderRadius: 16,
                      depth: 4,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      onPressed: () => AudioService.instance.playSpeakingTrack(
                        expr.audio,
                        expr.exampleEn,
                      ),
                      child: const Icon(
                        Icons.volume_up_rounded,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Tactile3DButton(
                        color: AppColors.emerald,
                        borderRadius: 16,
                        depth: 4,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        onPressed: _goNextExpression,
                        child: Text(
                          _exprIndex + 1 >= _expressions.length
                              ? 'إكمال العبارات 🏆'
                              : 'العبارة التالية ➡',
                          style: AppTheme.arabicText(
                            fontSize: 16,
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
          ).animate().fadeIn().scale(
                begin: const Offset(0.95, 0.95),
                end: const Offset(1, 1),
              ),
        ] else ...[
          Directionality(
            textDirection: TextDirection.ltr,
            child: Wrap(
              spacing: 10,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                for (final tile in _bank)
                  Tactile3DButton(
                    color: _wrongTileId == tile.id
                        ? AppColors.coral
                        : AppColors.ocean,
                    borderRadius: 16,
                    depth: 5,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 11,
                    ),
                    playSfx: false,
                    onPressed: () => _tapBankTile(tile),
                    child: Text(
                      tile.word,
                      style: AppTheme.englishText(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Center(
            child: Tactile3DButton(
              color: AppColors.sunny,
              borderRadius: 16,
              depth: 4,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
              onPressed: _useHint,
              child: Text(
                '💡 تلميح الكلمة التالية',
                style: AppTheme.arabicText(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w900,
                  color: AppColors.woodDark,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// =============================================================================
// TAB 3 — MY SPEAKING CARD (HERO CARD — SECTION D)
// =============================================================================

class _SpeakingCardTab extends ConsumerStatefulWidget {
  const _SpeakingCardTab({
    required this.lesson,
    required this.accent,
    required this.isDone,
    required this.onCompleteActivity,
    required this.onNextTab,
  });

  final SpeakingLesson lesson;
  final Color accent;
  final bool isDone;
  final Future<void> Function() onCompleteActivity;
  final VoidCallback onNextTab;

  @override
  ConsumerState<_SpeakingCardTab> createState() => _SpeakingCardTabState();
}

class _SpeakingCardTabState extends ConsumerState<_SpeakingCardTab> {
  final Map<String, TextEditingController> _controllers = {};
  bool _showTranslation = true;

  /// 0 = 0% hidden (full text), 1 = 50% hidden, 2 = 100% hidden (hero mode!)
  int _hideLevel = 0;

  SpeakingTopic get _topic => widget.lesson.speakingTopic;

  @override
  void initState() {
    super.initState();
    final savedFields = ref.read(speakingFieldsProvider);
    for (final field in _topic.fields) {
      final initial = (savedFields[field.key] ?? '').trim().isNotEmpty
          ? savedFields[field.key]!
          : field.defaultValue;
      _controllers[field.key] = TextEditingController(text: initial);
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, String> _currentFieldValues() {
    final map = <String, String>{};
    for (final field in _topic.fields) {
      final val = _controllers[field.key]?.text.trim() ?? '';
      map[field.key] = val.isNotEmpty ? val : field.defaultValue;
    }
    return map;
  }

  void _cycleHideLevel() {
    setState(() => _hideLevel = (_hideLevel + 1) % 3);
  }

  Future<void> _playCardAudio() async {
    final values = _currentFieldValues();
    final renderedEn = _topic.renderEnglish(values);
    final useBundledSample =
        _topic.sampleAudio.isNotEmpty && _topic.matchesDefaults(values);
    await AudioService.instance.playSpeakingTrack(
      useBundledSample ? _topic.sampleAudio : '',
      renderedEn,
      forceTts: !useBundledSample,
    );
  }

  List<InlineSpan> _buildStyledParagraphSpans(Map<String, String> values) {
    // Tokenize template preserving `{key}` tokens so personalized fields get highlighted!
    final pattern = RegExp(r'\{[a-zA-Z0-9_]+\}|[^\s]+|\s+');
    final matches = pattern.allMatches(_topic.templateEn);
    final fieldKeys = {for (final f in _topic.fields) f.key};

    final spans = <InlineSpan>[];
    var wordIndex = 0;

    for (final m in matches) {
      final raw = m.group(0)!;
      if (raw.trim().isEmpty) {
        spans.add(TextSpan(text: raw));
        continue;
      }

      // Check if raw contains `{key}` (possibly with trailing punctuation like `{name}.`)
      final placeholderMatch = RegExp(r'^\{([a-zA-Z0-9_]+)\}(.*)$').firstMatch(raw);
      String displayWord;
      bool isPersonalized = false;
      String trailingPunct = '';

      if (placeholderMatch != null && fieldKeys.contains(placeholderMatch.group(1))) {
        final key = placeholderMatch.group(1)!;
        trailingPunct = placeholderMatch.group(2) ?? '';
        displayWord = values[key] ?? '';
        isPersonalized = true;
      } else {
        displayWord = raw;
      }

      final shouldHide = (_hideLevel == 2) ||
          (_hideLevel == 1 && !isPersonalized && wordIndex.isOdd);
      wordIndex++;

      if (shouldHide) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: _hideLevel == 2
                    ? AppColors.royal.withValues(alpha: 0.16)
                    : AppColors.sunny.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _hideLevel == 2
                      ? AppColors.royal.withValues(alpha: 0.35)
                      : AppColors.sunnyDark.withValues(alpha: 0.4),
                ),
              ),
              child: Text(
                '••••',
                style: AppTheme.englishText(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _hideLevel == 2
                      ? AppColors.royalDark
                      : AppColors.woodDark,
                ),
              ),
            ),
          ),
        );
      } else if (isPersonalized) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: widget.accent.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: widget.accent, width: 1.5),
              ),
              child: Text(
                displayWord,
                style: AppTheme.englishText(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.darken(widget.accent, 0.18),
                ),
              ),
            ),
          ),
        );
        if (trailingPunct.isNotEmpty) {
          spans.add(
            TextSpan(
              text: trailingPunct,
              style: AppTheme.englishText(
                fontSize: 18.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
                height: 1.65,
              ),
            ),
          );
        }
      } else {
        spans.add(
          TextSpan(
            text: displayWord,
            style: AppTheme.englishText(
              fontSize: 18.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textDark,
              height: 1.65,
            ),
          ),
        );
      }
    }

    return spans;
  }

  String get _heroToggleLabel {
    return switch (_hideLevel) {
      0 => '🏆 وضع البطل (إخفاء 50%)',
      1 => '🏆 وضع البطل (إخفاء 100%)',
      _ => '👀 إظهار النص كاملاً',
    };
  }

  @override
  Widget build(BuildContext context) {
    final values = _currentFieldValues();

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
      children: [
        // Topic Title & Instruction
        Tactile3DCard(
          color: AppColors.cream,
          rimColor: AppColors.sunnyDark,
          borderRadius: 20,
          depth: 4,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              const Text('🪪', style: TextStyle(fontSize: 28)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          _topic.titleAr,
                          style: AppTheme.arabicText(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w900,
                            color: AppColors.woodDark,
                          ),
                        ),
                        const SizedBox(width: 6),
                        EnText(
                          '(${_topic.titleEn})',
                          style: AppTheme.englishText(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: widget.accent,
                          ),
                        ),
                      ],
                    ),
                    if (_topic.instructionAr.isNotEmpty)
                      Text(
                        _topic.instructionAr,
                        style: AppTheme.arabicText(
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Personalization Input Chips (e.g. Lesson 1: name, age, school, city)
        if (_topic.fields.isNotEmpty) ...[
          const SizedBox(height: 12),
          Tactile3DCard(
            color: Colors.white,
            rimColor: widget.accent,
            borderRadius: 20,
            depth: 4,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '✏️ خصّص معلوماتك لتظهر في خطابك:',
                  style: AppTheme.arabicText(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    color: widget.accent,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final field in _topic.fields)
                      SizedBox(
                        width: (MediaQuery.of(context).size.width - 74) / 2,
                        child: TextField(
                          controller: _controllers[field.key],
                          textDirection: TextDirection.ltr,
                          style: AppTheme.englishText(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                          decoration: InputDecoration(
                            labelText: field.labelAr,
                            labelStyle: AppTheme.arabicText(
                              fontSize: 12.5,
                              color: AppColors.textMuted,
                            ),
                            hintText: field.placeholder,
                            isDense: true,
                            filled: true,
                            fillColor: AppColors.cream,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(
                                color: widget.accent.withValues(alpha: 0.4),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide:
                                  BorderSide(color: widget.accent, width: 2),
                            ),
                          ),
                          onChanged: (val) {
                            ref
                                .read(speakingFieldsProvider.notifier)
                                .setField(field.key, val);
                            setState(() {});
                          },
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 12),

        // Main Hero Speech Card
        Tactile3DCard(
          color: Colors.white,
          rimColor: _hideLevel == 2 ? AppColors.royal : widget.accent,
          borderRadius: 24,
          depth: 6,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: (_hideLevel == 2
                              ? AppColors.royal
                              : widget.accent)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      switch (_hideLevel) {
                        0 => '📖 نصّك بالإنجليزية',
                        1 => '🧩 تحدي الذاكرة (50% مخفي)',
                        _ => '🏆 وضع البطل (ألقِ من ذاكرتك!)',
                      },
                      style: AppTheme.arabicText(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        color: _hideLevel == 2
                            ? AppColors.royalDark
                            : widget.accent,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (widget.isDone)
                    const Icon(
                      Icons.verified_rounded,
                      color: AppColors.emerald,
                      size: 22,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text.rich(
                  TextSpan(children: _buildStyledParagraphSpans(values)),
                  textAlign: TextAlign.left,
                ),
              ),
              if (_showTranslation && _topic.templateAr.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.cream,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    _topic.renderArabic(values),
                    style: AppTheme.arabicText(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textMuted,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Audio + Translation + Hero Mode Controls
        Row(
          children: [
            Expanded(
              child: Tactile3DButton(
                color: AppColors.ocean,
                borderRadius: 16,
                depth: 4,
                padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
                onPressed: _playCardAudio,
                child: Text(
                  '🔊 استمع لنصّك',
                  style: AppTheme.arabicText(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Tactile3DButton(
                color: _showTranslation ? AppColors.teal : AppColors.slate,
                borderRadius: 16,
                depth: 4,
                padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
                onPressed: () =>
                    setState(() => _showTranslation = !_showTranslation),
                child: Text(
                  _showTranslation ? 'إخفاء الترجمة' : 'إظهار الترجمة',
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

        const SizedBox(height: 10),

        Tactile3DButton(
          color: _hideLevel == 2 ? AppColors.royal : AppColors.sunny,
          borderRadius: 16,
          depth: 4,
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
          onPressed: _cycleHideLevel,
          child: Text(
            _heroToggleLabel,
            style: AppTheme.arabicText(
              fontSize: 14.5,
              fontWeight: FontWeight.w900,
              color: _hideLevel == 2 ? Colors.white : AppColors.woodDark,
            ),
          ),
        ),

        const SizedBox(height: 14),

        // Completion Reward Button
        Tactile3DButton(
          color: AppColors.emerald,
          gradientColors: const [Color(0xFF10B981), Color(0xFF059669)],
          borderRadius: 20,
          depth: 6,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          onPressed: () async {
            await widget.onCompleteActivity();
          },
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'ألقيتُها بثقة! ⭐',
                style: AppTheme.arabicText(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.24),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '+30 🪙',
                  style: AppTheme.arabicText(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),

        if (widget.isDone) ...[
          const SizedBox(height: 10),
          Center(
            child: TextButton.icon(
              onPressed: widget.onNextTab,
              icon: const Icon(Icons.mic_rounded),
              label: Text(
                'انتقل إلى مقابلة الروبوت 🎤',
                style: AppTheme.arabicText(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: AppColors.royalDark,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// =============================================================================
// TAB 4 — ROBOT INTERVIEW (SECTION E)
// =============================================================================

class _RobotInterviewTab extends StatefulWidget {
  const _RobotInterviewTab({
    required this.lesson,
    required this.accent,
    required this.onAwardStep,
    required this.onCompleteActivity,
    required this.onExit,
  });

  final SpeakingLesson lesson;
  final Color accent;
  final Future<void> Function({int coins, int xp}) onAwardStep;
  final Future<void> Function() onCompleteActivity;
  final VoidCallback onExit;

  @override
  State<_RobotInterviewTab> createState() => _RobotInterviewTabState();
}

class _RobotInterviewTabState extends State<_RobotInterviewTab> {
  int _qIndex = 0;
  bool _showTranslation = false;
  bool _showStarter = false;
  bool _showSample = false;
  bool _completed = false;

  List<InterviewQuestion> get _questions => widget.lesson.interviewQuestions;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _playCurrentQuestion();
    });
  }

  Future<void> _playCurrentQuestion() async {
    if (!mounted || _completed || _questions.isEmpty) return;
    final q = _questions[_qIndex];
    await AudioService.instance.playSpeakingTrack(q.audio, q.qEn);
  }

  Future<void> _answerAndNext() async {
    AudioService.instance.stopSpeaking();
    AudioService.instance.playCombo((_qIndex % 6) + 1);
    await widget.onAwardStep(coins: 10, xp: 15);
    if (!mounted) return;

    if (_qIndex + 1 >= _questions.length) {
      setState(() => _completed = true);
      await widget.onCompleteActivity();
    } else {
      setState(() {
        _qIndex++;
        _showStarter = false;
        _showSample = false;
      });
      _playCurrentQuestion();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_questions.isEmpty) {
      return const Center(child: Text('لا توجد أسئلة مقابلة في هذا الدرس.'));
    }

    if (_completed) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
        children: [
          Tactile3DCard(
            color: AppColors.cream,
            rimColor: AppColors.sunnyDark,
            borderRadius: 28,
            depth: 7,
            padding: const EdgeInsets.all(22),
            child: Column(
              children: [
                Image.asset(
                  AppAssets.treasureChest,
                  height: 132,
                  fit: BoxFit.contain,
                )
                    .animate()
                    .scale(
                      begin: const Offset(0.7, 0.7),
                      end: const Offset(1.0, 1.0),
                      duration: 420.ms,
                      curve: Curves.elasticOut,
                    )
                    .shimmer(delay: 300.ms, duration: 900.ms),
                const SizedBox(height: 12),
                Text(
                  'فتحت صندوق كنز المقابلة! 🏆',
                  textAlign: TextAlign.center,
                  style: AppTheme.arabicText(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: AppColors.woodDark,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'أجبت على جميع أسئلة الروبوت الخمسة بصوتك الرائع وربحت النجمة الذهبية!',
                  textAlign: TextAlign.center,
                  style: AppTheme.arabicText(
                    fontSize: 14.5,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image.asset(AppAssets.goldCoin, width: 28, height: 28),
                    const SizedBox(width: 6),
                    Text(
                      '+35 عملة ذهبية',
                      style: AppTheme.arabicText(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: AppColors.sunnyDark,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Image.asset(AppAssets.rewardStar, width: 28, height: 28),
                    const SizedBox(width: 6),
                    Text(
                      '+50 XP',
                      style: AppTheme.arabicText(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: AppColors.royalDark,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Tactile3DButton(
                  color: AppColors.emerald,
                  borderRadius: 18,
                  depth: 5,
                  onPressed: widget.onExit,
                  child: Text(
                    'العودة إلى مسرح المحادثة 🎭',
                    style: AppTheme.arabicText(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _qIndex = 0;
                      _completed = false;
                      _showStarter = false;
                      _showSample = false;
                    });
                    _playCurrentQuestion();
                  },
                  icon: const Icon(Icons.replay_rounded),
                  label: Text(
                    'إعادة المقابلة من جديد',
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

    final question = _questions[_qIndex];

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
      children: [
        // Progress Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                'السؤال ${_qIndex + 1} من ${_questions.length}',
                style: AppTheme.arabicText(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w900,
                  color: AppColors.royalDark,
                ),
              ),
            ),
            Tactile3DButton(
              color: _showTranslation ? AppColors.ocean : AppColors.slate,
              borderRadius: 14,
              depth: 3,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              onPressed: () =>
                  setState(() => _showTranslation = !_showTranslation),
              child: Text(
                _showTranslation ? 'إخفاء الترجمة' : 'إظهار الترجمة',
                style: AppTheme.arabicText(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 8),

        // Animated Helper Robot Stage
        Center(
          child: GestureDetector(
            onTap: _playCurrentQuestion,
            child: Stack(
              alignment: Alignment.bottomCenter,
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 118,
                  height: 118,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        AppColors.royal.withValues(alpha: 0.28),
                        Colors.white.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
                Image.asset(
                  AppAssets.helperRobot,
                  height: 110,
                  fit: BoxFit.contain,
                )
                    .animate(key: ValueKey('robot_q_$_qIndex'))
                    .scale(
                      begin: const Offset(0.9, 0.9),
                      end: const Offset(1.0, 1.0),
                      duration: 320.ms,
                      curve: Curves.easeOutBack,
                    )
                    .then()
                    .moveY(
                      begin: 0,
                      end: -5,
                      duration: 900.ms,
                      curve: Curves.easeInOut,
                    ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 8),

        // Robot's Question Bubble
        Tactile3DCard(
          color: Colors.white,
          rimColor: AppColors.royal,
          borderRadius: 24,
          depth: 6,
          padding: const EdgeInsets.all(16),
          onTap: _playCurrentQuestion,
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEDE9FE),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '🤖 يسألك الروبوت المذيع:',
                      style: AppTheme.arabicText(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        color: AppColors.royalDark,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.volume_up_rounded,
                    color: AppColors.royal,
                    size: 22,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              EnText(
                question.qEn,
                textAlign: TextAlign.center,
                style: AppTheme.englishText(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
              if (_showTranslation) ...[
                const SizedBox(height: 6),
                Text(
                  question.qAr,
                  textAlign: TextAlign.center,
                  style: AppTheme.arabicText(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Expandable Starter Hint Card
        if (question.starterEn.isNotEmpty) ...[
          Tactile3DCard(
            color: AppColors.cream,
            rimColor: AppColors.sunnyDark,
            borderRadius: 18,
            depth: 4,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            onTap: () => setState(() => _showStarter = !_showStarter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      '💡 تلميح البداية',
                      style: AppTheme.arabicText(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w900,
                        color: AppColors.woodDark,
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      _showStarter
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: AppColors.woodDark,
                    ),
                  ],
                ),
                if (_showStarter) ...[
                  const SizedBox(height: 6),
                  EnText(
                    question.starterEn,
                    style: AppTheme.englishText(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppColors.oceanDark,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],

        // Expandable Sample Answer Card with TTS playback
        if (question.sampleAnswerEn.isNotEmpty) ...[
          Tactile3DCard(
            color: Colors.white,
            rimColor: AppColors.teal,
            borderRadius: 18,
            depth: 4,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            onTap: () => setState(() => _showSample = !_showSample),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      '👀 مثال للإجابة',
                      style: AppTheme.arabicText(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w900,
                        color: AppColors.tealDark,
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      _showSample
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: AppColors.tealDark,
                    ),
                  ],
                ),
                if (_showSample) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: EnText(
                          question.sampleAnswerEn,
                          style: AppTheme.englishText(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textDark,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'استمع للمثال',
                        style: IconButton.styleFrom(
                          backgroundColor:
                              AppColors.teal.withValues(alpha: 0.14),
                          foregroundColor: AppColors.tealDark,
                        ),
                        onPressed: () =>
                            AudioService.instance.playSpeakingTrack(
                          '',
                          question.sampleAnswerEn,
                          forceTts: true,
                        ),
                        icon: const Icon(Icons.volume_up_rounded),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Speak Aloud & Advance CTA
        Tactile3DButton(
          color: AppColors.emerald,
          gradientColors: const [Color(0xFF8B5CF6), Color(0xFF14B8A6)],
          borderRadius: 20,
          depth: 6,
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 16),
          onPressed: _answerAndNext,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                _qIndex + 1 >= _questions.length
                    ? 'أجبتُ! افتح صندوق الكنز 🎁'
                    : 'أجبتُ! السؤال التالي 🎤',
                style: AppTheme.arabicText(
                  fontSize: 17.5,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.24),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '+10 🪙',
                  style: AppTheme.arabicText(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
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

// =============================================================================
// SHARED ACTIVITY SUCCESS CARD
// =============================================================================

class _ActivitySuccessCard extends StatelessWidget {
  const _ActivitySuccessCard({
    required this.title,
    required this.subtitle,
    required this.primaryLabel,
    required this.onPrimary,
    required this.secondaryLabel,
    required this.onSecondary,
  });

  final String title;
  final String subtitle;
  final String primaryLabel;
  final VoidCallback onPrimary;
  final String secondaryLabel;
  final VoidCallback onSecondary;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
      children: [
        Tactile3DCard(
          color: AppColors.cream,
          rimColor: AppColors.emerald,
          borderRadius: 26,
          depth: 6,
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              Image.asset(
                AppAssets.rewardStar,
                height: 86,
                fit: BoxFit.contain,
              ).animate().scale(
                    begin: const Offset(0.7, 0.7),
                    end: const Offset(1, 1),
                    duration: 380.ms,
                    curve: Curves.elasticOut,
                  ),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: AppTheme.arabicText(
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                  color: AppColors.emeraldDark,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: AppTheme.arabicText(
                  fontSize: 14.5,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 20),
              Tactile3DButton(
                color: AppColors.emerald,
                borderRadius: 18,
                depth: 5,
                onPressed: onPrimary,
                child: Text(
                  primaryLabel,
                  style: AppTheme.arabicText(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: onSecondary,
                child: Text(
                  secondaryLabel,
                  style: AppTheme.arabicText(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.oceanDark,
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
