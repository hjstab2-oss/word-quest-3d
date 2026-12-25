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

class _MemoryTile {
  _MemoryTile({
    required this.tileId,
    required this.word,
    required this.isArabicSide,
  });

  final String tileId;
  final VocabWord word;
  final bool isArabicSide;
  bool isFaceUp = false;
  bool isMatched = false;
}

/// Game 5A: 3D Flip Match with true Matrix4 perspective 3D card flip & specular
/// shine sweep. Automatically adapts grid to `early_kids` (2x2 / 3x2) or
/// `standard` (4x3 / 4x4).
class FlipMatchGameScreen extends ConsumerStatefulWidget {
  const FlipMatchGameScreen({
    super.key,
    required this.pack,
    required this.wordPool,
  });

  final VocabPack pack;
  final List<VocabWord> wordPool;

  @override
  ConsumerState<FlipMatchGameScreen> createState() =>
      _FlipMatchGameScreenState();
}

class _FlipMatchGameScreenState extends ConsumerState<FlipMatchGameScreen> {
  late final ConfettiController _confetti;
  bool _largerGrid = false;
  List<String> _recentWordIds = [];
  List<_MemoryTile> _tiles = [];
  _MemoryTile? _firstPicked;
  bool _busy = false;
  int _moves = 0;
  int _matches = 0;
  int _streak = 0;
  bool _completed = false;

  bool get _isEarlyKids => widget.pack.ageMode == AgeMode.earlyKids;

  int get _columns {
    if (_isEarlyKids) return _largerGrid ? 3 : 2;
    return 4;
  }

  int get _pairCount {
    if (_isEarlyKids) return _largerGrid ? 3 : 2; // 3x2 = 6 or 2x2 = 4
    return _largerGrid ? 8 : 6; // 4x4 = 16 or 4x3 = 12
  }

  @override
  void initState() {
    super.initState();
    _confetti = ConfettiController(duration: const Duration(seconds: 2));
    WidgetsBinding.instance.addPostFrameCallback((_) => _startRound());
  }

  @override
  void dispose() {
    _confetti.dispose();
    super.dispose();
  }

  void _startRound() {
    final profile = ref.read(activeProfileProvider);
    final srs = ref.read(srsServiceProvider);
    final desiredPairs = math.min(_pairCount, widget.wordPool.length);
    final chosen = srs.selectWordsForRound(
      profileId: profile.id,
      pool: widget.wordPool,
      count: desiredPairs,
      excludeWordIds: _recentWordIds,
    );
    _recentWordIds = chosen.map((w) => w.id).toList();

    final deck = <_MemoryTile>[];
    for (final w in chosen) {
      deck.add(_MemoryTile(tileId: '${w.id}_en', word: w, isArabicSide: false));
      deck.add(_MemoryTile(tileId: '${w.id}_ar', word: w, isArabicSide: true));
    }
    deck.shuffle();

    setState(() {
      _tiles = deck;
      _firstPicked = null;
      _busy = false;
      _moves = 0;
      _matches = 0;
      _streak = 0;
      _completed = false;
    });
  }

  Future<void> _onTileTap(_MemoryTile tile) async {
    if (_busy || tile.isFaceUp || tile.isMatched) return;

    AudioService.instance.playCardFlip();
    setState(() => tile.isFaceUp = true);

    if (!tile.isArabicSide) {
      AudioService.instance.speakWord(tile.word);
    }

    if (_firstPicked == null) {
      _firstPicked = tile;
      return;
    }

    final first = _firstPicked!;
    _firstPicked = null;
    _moves++;
    _busy = true;

    final profile = ref.read(activeProfileProvider);
    final srs = ref.read(srsServiceProvider);

    if (first.word.id == tile.word.id && first.isArabicSide != tile.isArabicSide) {
      // Match!
      _streak++;
      AudioService.instance.playCombo(_streak);
      await srs.recordAnswer(profileId: profile.id, word: tile.word, isCorrect: true);
      ref.read(srsVersionProvider.notifier).state++;

      await Future<void>.delayed(const Duration(milliseconds: 280));
      if (!mounted) return;
      setState(() {
        first.isMatched = true;
        tile.isMatched = true;
        _matches++;
        _busy = false;
      });

      if (_matches == _tiles.length ~/ 2) {
        _handleVictory();
      }
    } else {
      // Mismatch
      _streak = 0;
      AudioService.instance.playWrong();
      await srs.recordAnswer(profileId: profile.id, word: first.word, isCorrect: false);
      ref.read(srsVersionProvider.notifier).state++;

      await Future<void>.delayed(const Duration(milliseconds: 850));
      if (!mounted) return;
      setState(() {
        first.isFaceUp = false;
        tile.isFaceUp = false;
        _busy = false;
      });
    }
  }

  Future<void> _handleVictory() async {
    setState(() => _completed = true);
    _confetti.play();
    AudioService.instance.playVictory();
    final coinsEarned = 15 + (_matches * 3);
    final xpEarned = 20 + (_matches * 4);
    await ref
        .read(profilesProvider.notifier)
        .awardRewards(coins: coinsEarned, xp: xpEarned);
  }

  @override
  Widget build(BuildContext context) {
    final totalPairs = _tiles.length ~/ 2;
    return Scaffold(
      body: CozyWoodTableBackground(
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  WoodPlaqueHeader(
                    title: 'قلب البطاقات 3D',
                    subtitle: 'المحاولات: $_moves • الأزواج: $_matches/$totalPairs',
                    compact: true,
                    onBack: () => Navigator.of(context).pop(),
                  ),
                  // Grid size toggle
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _GridPill(
                          label: _isEarlyKids ? '2×2 سهل' : '4×3 متوازن',
                          selected: !_largerGrid,
                          onTap: () {
                            if (_largerGrid) {
                              setState(() => _largerGrid = false);
                              _startRound();
                            }
                          },
                        ),
                        const SizedBox(width: 10),
                        _GridPill(
                          label: _isEarlyKids ? '3×2 تحدي' : '4×4 تحدي',
                          selected: _largerGrid,
                          onTap: () {
                            if (!_largerGrid && widget.wordPool.length >= (_isEarlyKids ? 3 : 8)) {
                              setState(() => _largerGrid = true);
                              _startRound();
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: _completed
                        ? _VictoryPanel(
                            moves: _moves,
                            pairs: totalPairs,
                            onReplay: _startRound,
                            onExit: () => Navigator.of(context).pop(),
                          )
                        : Center(
                            child: GridView.builder(
                              padding: const EdgeInsets.all(14),
                              shrinkWrap: true,
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: _columns,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 10,
                                childAspectRatio: _isEarlyKids ? 0.92 : 0.78,
                              ),
                              itemCount: _tiles.length,
                              itemBuilder: (context, index) {
                                final tile = _tiles[index];
                                return _Flip3DCard(
                                  tile: tile,
                                  isEarlyKids: _isEarlyKids,
                                  onTap: () => _onTileTap(tile),
                                );
                              },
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

/// True Matrix4 perspective 3D card flip with specular shine sweep!
class _Flip3DCard extends StatelessWidget {
  const _Flip3DCard({
    required this.tile,
    required this.isEarlyKids,
    required this.onTap,
  });

  final _MemoryTile tile;
  final bool isEarlyKids;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final showFront = tile.isFaceUp || tile.isMatched;

    return GestureDetector(
      onTap: onTap,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: showFront ? math.pi : 0),
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeInOutBack,
        builder: (context, angle, _) {
          final isShowingFront = angle >= math.pi / 2;
          // Specular shine intensity peaks mid-flip
          final shineIntensity = math.sin(angle).clamp(0.0, 1.0);

          final matrix = Matrix4.identity()
            ..setEntry(3, 2, 0.0016)
            ..rotateY(angle);

          return Transform(
            alignment: Alignment.center,
            transform: matrix,
            child: isShowingFront
                ? Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()..rotateY(math.pi),
                    child: _buildFrontFace(shineIntensity),
                  )
                : _buildBackFace(shineIntensity),
          );
        },
      ),
    );
  }

  Widget _buildBackFace(double shine) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.royalDark,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.only(bottom: 5),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFC084FC), AppColors.royal, AppColors.royalDark],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.55),
            width: 2,
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            const Icon(
              Icons.auto_awesome_rounded,
              color: Colors.white70,
              size: 34,
            ),
            if (shine > 0.05)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: LinearGradient(
                      begin: Alignment(-1.0 + shine * 2, -1),
                      end: Alignment(shine * 2, 1),
                      colors: [
                        Colors.white.withValues(alpha: 0.0),
                        Colors.white.withValues(alpha: shine * 0.45),
                        Colors.white.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFrontFace(double shine) {
    final matched = tile.isMatched;
    final bgColor = matched
        ? const Color(0xFFDCFCE7)
        : (tile.isArabicSide ? AppColors.cream : Colors.white);
    final rimColor = matched
        ? AppColors.emerald
        : (tile.isArabicSide ? AppColors.sunnyDark : AppColors.ocean);

    return Container(
      decoration: BoxDecoration(
        color: rimColor,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: (matched ? AppColors.emerald : Colors.black)
                .withValues(alpha: matched ? 0.35 : 0.16),
            blurRadius: matched ? 12 : 6,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.only(bottom: 5),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white, width: 1.5),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (tile.isArabicSide)
              (isEarlyKids && WordVisualBadge.hasVisual(tile.word)
                  // early_kids Card B: BIG Picture/Icon ONLY (no Arabic text!)
                  ? WordVisualBadge(
                      word: tile.word,
                      size: 68,
                      showContainer: false,
                    )
                  : Text(
                      tile.word.shortAr,
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.arabicText(
                        fontSize: isEarlyKids ? 18 : 14.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ))
            else if (isEarlyKids)
              // early_kids Card A: Speaker + English Word (NO emoji giveaway!)
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.volume_up_rounded,
                    color: AppColors.ocean,
                    size: 26,
                  ),
                  const SizedBox(height: 4),
                  EnText(
                    tile.word.cleanEn,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.englishText(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: AppColors.oceanDark,
                    ),
                  ),
                ],
              )
            else
              EnText(
                tile.word.cleanEn,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.englishText(
                  fontSize: 15,
                  color: AppColors.oceanDark,
                ),
              ),
            // Specular shine sweep overlay
            if (shine > 0.05)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: LinearGradient(
                      begin: Alignment(-1.0 + shine * 2, -1),
                      end: Alignment(shine * 2, 1),
                      colors: [
                        Colors.white.withValues(alpha: 0.0),
                        Colors.white.withValues(alpha: shine * 0.50),
                        Colors.white.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _GridPill extends StatelessWidget {
  const _GridPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.woodBase : Colors.white.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? AppColors.creamDark : AppColors.woodBase,
            width: 1.8,
          ),
        ),
        child: Text(
          label,
          style: AppTheme.arabicText(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: selected ? Colors.white : AppColors.woodDark,
          ),
        ),
      ),
    );
  }
}

class _VictoryPanel extends StatelessWidget {
  const _VictoryPanel({
    required this.moves,
    required this.pairs,
    required this.onReplay,
    required this.onExit,
  });

  final int moves;
  final int pairs;
  final VoidCallback onReplay;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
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
                  Image.asset(AppAssets.rewardStar, width: 46, height: 46),
                  const SizedBox(width: 8),
                  Image.asset(AppAssets.treasureChest, width: 58, height: 58),
                  const SizedBox(width: 8),
                  Image.asset(AppAssets.goldCoin, width: 46, height: 46),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'ذاكرة خارقة!',
                style: AppTheme.arabicText(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'أتممت $pairs أزواج في $moves محاولة!',
                style: AppTheme.arabicText(
                  fontSize: 15,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Tactile3DButton(
                      color: AppColors.emerald,
                      onPressed: onReplay,
                      child: Text(
                        'جولة جديدة',
                        style: AppTheme.arabicText(
                          fontSize: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Tactile3DButton(
                      color: AppColors.ocean,
                      onPressed: onExit,
                      child: Text(
                        'رجوع',
                        style: AppTheme.arabicText(
                          fontSize: 16,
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
    );
  }
}
