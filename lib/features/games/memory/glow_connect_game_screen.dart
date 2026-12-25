import 'dart:math' as math;

import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/tactile_3d_button.dart';
import '../../../core/widgets/wood_plaque_header.dart';
import '../../../core/widgets/word_visual_badge.dart';
import '../../../data/models/vocab_models.dart';
import '../../../data/providers/app_providers.dart';
import '../../../services/audio_service.dart';
import 'memory_hub_screen.dart';

/// Game 5B: Glow Connect — Two columns of tactile 3D tiles connected with
/// glowing animated Bezier lines on tap.
class GlowConnectGameScreen extends ConsumerStatefulWidget {
  const GlowConnectGameScreen({
    super.key,
    required this.pack,
    required this.wordPool,
  });

  final VocabPack pack;
  final List<VocabWord> wordPool;

  @override
  ConsumerState<GlowConnectGameScreen> createState() =>
      _GlowConnectGameScreenState();
}

class _GlowConnectGameScreenState extends ConsumerState<GlowConnectGameScreen>
    with SingleTickerProviderStateMixin {
  late final ConfettiController _confetti;
  late final AnimationController _pulseCtrl;

  List<VocabWord> _leftWords = [];
  List<VocabWord> _rightWords = [];
  List<String> _recentWordIds = [];
  int? _selectedLeftIdx;
  int? _selectedRightIdx;

  // Map of leftIndex -> rightIndex for matched pairs
  final Map<int, int> _matchedPairs = {};
  int? _wrongLeftIdx;
  int? _wrongRightIdx;

  int _round = 1;
  static const int _totalRounds = 3;
  int _streak = 0;
  bool _finished = false;

  bool get _isEarlyKids => widget.pack.ageMode == AgeMode.earlyKids;

  @override
  void initState() {
    super.initState();
    _confetti = ConfettiController(duration: const Duration(seconds: 2));
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadRound());
  }

  @override
  void dispose() {
    _confetti.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  void _loadRound() {
    final profile = ref.read(activeProfileProvider);
    final srs = ref.read(srsServiceProvider);
    final pairCount = math.min(_isEarlyKids ? 4 : 5, widget.wordPool.length);

    final chosen = srs.selectWordsForRound(
      profileId: profile.id,
      pool: widget.wordPool,
      count: pairCount,
      excludeWordIds: _recentWordIds,
    );
    _recentWordIds = [..._recentWordIds, ...chosen.map((w) => w.id)];
    if (_recentWordIds.length > 10) {
      _recentWordIds = _recentWordIds.sublist(_recentWordIds.length - 10);
    }
    final right = [...chosen]..shuffle();

    setState(() {
      _leftWords = chosen;
      _rightWords = right;
      _selectedLeftIdx = null;
      _selectedRightIdx = null;
      _matchedPairs.clear();
      _wrongLeftIdx = null;
      _wrongRightIdx = null;
    });
  }

  void _onTapLeft(int idx) {
    if (_matchedPairs.containsKey(idx)) return;
    AudioService.instance.speakWord(_leftWords[idx]);
    setState(() {
      _selectedLeftIdx = idx;
      _wrongLeftIdx = null;
      _wrongRightIdx = null;
    });
    if (_selectedRightIdx != null) {
      _checkConnection(idx, _selectedRightIdx!);
    }
  }

  void _onTapRight(int idx) {
    if (_matchedPairs.values.contains(idx)) return;
    AudioService.instance.playPop();
    setState(() {
      _selectedRightIdx = idx;
      _wrongLeftIdx = null;
      _wrongRightIdx = null;
    });
    if (_selectedLeftIdx != null) {
      _checkConnection(_selectedLeftIdx!, idx);
    }
  }

  Future<void> _checkConnection(int leftIdx, int rightIdx) async {
    final leftWord = _leftWords[leftIdx];
    final rightWord = _rightWords[rightIdx];
    final profile = ref.read(activeProfileProvider);
    final srs = ref.read(srsServiceProvider);

    if (leftWord.id == rightWord.id) {
      _streak++;
      AudioService.instance.playCombo(_streak);
      await srs.recordAnswer(
        profileId: profile.id,
        word: leftWord,
        isCorrect: true,
      );
      ref.read(srsVersionProvider.notifier).state++;

      setState(() {
        _matchedPairs[leftIdx] = rightIdx;
        _selectedLeftIdx = null;
        _selectedRightIdx = null;
      });

      if (_matchedPairs.length == _leftWords.length) {
        await Future<void>.delayed(const Duration(milliseconds: 550));
        if (!mounted) return;
        if (_round < _totalRounds) {
          setState(() => _round++);
          _loadRound();
        } else {
          _handleFinish();
        }
      }
    } else {
      _streak = 0;
      AudioService.instance.playWrong();
      await srs.recordAnswer(
        profileId: profile.id,
        word: leftWord,
        isCorrect: false,
      );
      ref.read(srsVersionProvider.notifier).state++;

      setState(() {
        _wrongLeftIdx = leftIdx;
        _wrongRightIdx = rightIdx;
        _selectedLeftIdx = null;
        _selectedRightIdx = null;
      });
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (!mounted) return;
      setState(() {
        _wrongLeftIdx = null;
        _wrongRightIdx = null;
      });
    }
  }

  Future<void> _handleFinish() async {
    setState(() => _finished = true);
    _confetti.play();
    AudioService.instance.playVictory();
    await ref
        .read(profilesProvider.notifier)
        .awardRewards(coins: 25, xp: 35);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: CozyWoodTableBackground(
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  WoodPlaqueHeader(
                    title: 'توصيل الأزواج المضيء',
                    subtitle: 'الجولة $_round من $_totalRounds • سلسلة $_streak 🔥',
                    compact: true,
                    onBack: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: _finished
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Tactile3DCard(
                                color: AppColors.cream,
                                rimColor: AppColors.tealDark,
                                padding: const EdgeInsets.all(22),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Image.asset(AppAssets.rewardStar,
                                            width: 46, height: 46),
                                        const SizedBox(width: 8),
                                        Image.asset(AppAssets.goldCoin,
                                            width: 52, height: 52),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'توصيل مضيء رائع!',
                                      style: AppTheme.arabicText(
                                        fontSize: 24,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'حصلت على 25 عملة و 35 نقطة خبرة!',
                                      style: AppTheme.arabicText(
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                    const SizedBox(height: 18),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Tactile3DButton(
                                            color: AppColors.emerald,
                                            onPressed: () {
                                              setState(() {
                                                _round = 1;
                                                _finished = false;
                                              });
                                              _loadRound();
                                            },
                                            child: Text(
                                              'العب مجدداً',
                                              style: AppTheme.arabicText(
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Tactile3DButton(
                                            color: AppColors.ocean,
                                            onPressed: () =>
                                                Navigator.of(context).pop(),
                                            child: Text(
                                              'رجوع',
                                              style: AppTheme.arabicText(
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
                          )
                        : Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
                            child: Directionality(
                              // Keep left column = English/Visual, right column = Arabic consistently
                              textDirection: TextDirection.ltr,
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final count = _leftWords.length;
                                  if (count == 0) return const SizedBox.shrink();
                                  return Stack(
                                    children: [
                                      // Glowing Animated Bezier Lines Layer
                                      Positioned.fill(
                                        child: AnimatedBuilder(
                                          animation: _pulseCtrl,
                                          builder: (context, _) {
                                            return CustomPaint(
                                              painter: _GlowLinesPainter(
                                                count: count,
                                                matchedPairs: _matchedPairs,
                                                pulse: _pulseCtrl.value,
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                      // Two Columns of Tactile 3D Tiles
                                      Row(
                                        children: [
                                          // Left column (English / Visual)
                                          Expanded(
                                            flex: 4,
                                            child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.spaceEvenly,
                                              children: [
                                                for (var i = 0; i < count; i++)
                                                  _ConnectTile(
                                                    isMatched: _matchedPairs
                                                        .containsKey(i),
                                                    isSelected:
                                                        _selectedLeftIdx == i,
                                                    isWrong: _wrongLeftIdx == i,
                                                    onTap: () => _onTapLeft(i),
                                                    child: Row(
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .center,
                                                      children: [
                                                        const Icon(
                                                          Icons.volume_up_rounded,
                                                          size: 18,
                                                          color: AppColors.ocean,
                                                        ),
                                                        const SizedBox(width: 5),
                                                        Flexible(
                                                          child: EnText(
                                                            _leftWords[i].cleanEn,
                                                            maxLines: 2,
                                                            textAlign:
                                                                TextAlign.center,
                                                            overflow: TextOverflow
                                                                .ellipsis,
                                                            style: AppTheme
                                                                .englishText(
                                                              fontSize:
                                                                  _isEarlyKids
                                                                      ? 17
                                                                      : 15.5,
                                                              color: AppColors
                                                                  .oceanDark,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          const Spacer(flex: 2),
                                          // Right column (Arabic)
                                          Expanded(
                                            flex: 4,
                                            child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.spaceEvenly,
                                              children: [
                                                for (var i = 0; i < count; i++)
                                                  _ConnectTile(
                                                    isMatched: _matchedPairs
                                                        .values
                                                        .contains(i),
                                                    isSelected:
                                                        _selectedRightIdx == i,
                                                    isWrong:
                                                        _wrongRightIdx == i,
                                                    onTap: () => _onTapRight(i),
                                                    child: (_isEarlyKids &&
                                                            WordVisualBadge
                                                                .hasVisual(
                                                                    _rightWords[
                                                                        i]))
                                                        ? WordVisualBadge(
                                                            word:
                                                                _rightWords[i],
                                                            size: 46,
                                                            showContainer:
                                                                false,
                                                          )
                                                        : Directionality(
                                                            textDirection:
                                                                TextDirection
                                                                    .rtl,
                                                            child: Text(
                                                              _rightWords[i]
                                                                  .shortAr,
                                                              textAlign:
                                                                  TextAlign
                                                                      .center,
                                                              maxLines: 2,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: AppTheme
                                                                  .arabicText(
                                                                fontSize: 15.5,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w900,
                                                              ),
                                                            ),
                                                          ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  );
                                },
                              ),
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
}

class _ConnectTile extends StatelessWidget {
  const _ConnectTile({
    required this.child,
    required this.isMatched,
    required this.isSelected,
    required this.isWrong,
    required this.onTap,
  });

  final Widget child;
  final bool isMatched;
  final bool isSelected;
  final bool isWrong;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    Color bg = Colors.white;
    Color rim = AppColors.woodBase;

    if (isWrong) {
      bg = const Color(0xFFFFE4E6);
      rim = AppColors.coral;
    } else if (isMatched) {
      bg = const Color(0xFFDCFCE7);
      rim = AppColors.emerald;
    } else if (isSelected) {
      bg = const Color(0xFFFEF3C7);
      rim = AppColors.sunnyDark;
    }

    return Tactile3DCard(
      color: bg,
      rimColor: rim,
      borderRadius: 18,
      depth: 5,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      onTap: onTap,
      child: child,
    );
  }
}

class _GlowLinesPainter extends CustomPainter {
  _GlowLinesPainter({
    required this.count,
    required this.matchedPairs,
    required this.pulse,
  });

  final int count;
  final Map<int, int> matchedPairs;
  final double pulse;

  static const _lineColors = [
    Color(0xFF22C55E),
    Color(0xFF38BDF8),
    Color(0xFFF59E0B),
    Color(0xFFA855F7),
    Color(0xFFF43F5E),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (count == 0) return;

    final startX = size.width * 0.40;
    final endX = size.width * 0.60;
    final slotHeight = size.height / count;

    for (final entry in matchedPairs.entries) {
      final leftIdx = entry.key;
      final rightIdx = entry.value;
      final y1 = (leftIdx + 0.5) * slotHeight;
      final y2 = (rightIdx + 0.5) * slotHeight;

      final color = _lineColors[leftIdx % _lineColors.length];
      final path = Path()
        ..moveTo(startX, y1)
        ..cubicTo(
          startX + (endX - startX) * 0.55,
          y1,
          endX - (endX - startX) * 0.55,
          y2,
          endX,
          y2,
        );

      // Outer neon glow
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: 0.38 + pulse * 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10 + pulse * 3
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );

      // Crisp bright inner core
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.2
          ..strokeCap = StrokeCap.round,
      );

      // Anchor dots
      final dotPaint = Paint()..color = color;
      canvas.drawCircle(Offset(startX, y1), 5, dotPaint);
      canvas.drawCircle(Offset(endX, y2), 5, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _GlowLinesPainter oldDelegate) =>
      oldDelegate.pulse != pulse ||
      oldDelegate.matchedPairs.length != matchedPairs.length;
}
