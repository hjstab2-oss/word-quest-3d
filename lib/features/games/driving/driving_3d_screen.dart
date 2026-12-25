import 'dart:async' as async;
import 'dart:convert';
import 'dart:math' as math;

import 'package:confetti/confetti.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/tactile_3d_button.dart';
import '../../../data/car_models.dart';
import '../../../data/models/vocab_models.dart';
import '../../../data/providers/app_providers.dart';
import '../../../providers/garage_providers.dart';
import '../../../services/audio_service.dart';
import '../../../services/local_asset_server.dart';
import '../../../services/srs_service.dart';
import 'live_radar_game.dart';
import 'word_highway_game.dart';

enum Driving3DMode {
  highway,
  radar,
}

/// Phase I-2: True Offline 3D Traffic-Racer Driving Screen (Three.js + Draco
/// inside Flutter WebView served from [LocalAssetServer]).
///
/// Supports BOTH:
///   - Mode A ([Driving3DMode.highway]): طريق الكلمات السريع
///   - Mode C ([Driving3DMode.radar]): رادار الإنجليزية الحية
///
/// Keeps ALL educational systems authoritative in Flutter: SRS rebalancing,
/// 2.2s wrong-answer study pause, Coins × `coin_multiplier`, Car `shield_hits`,
/// `early_kids` picture-only rules, and instant fallback to 2.5D Flame if
/// WebGL is unavailable.
class Driving3DScreen extends ConsumerStatefulWidget {
  const Driving3DScreen({
    super.key,
    required this.car,
    required this.theme,
    required this.mode,
    this.npcTraffic = const [],
    this.commands = const [],
    this.consumeFuelOnReady = false,
  });

  final CarModel car;
  final DrivingTheme theme;
  final Driving3DMode mode;
  final List<NpcTrafficCar> npcTraffic;
  final List<DrivingCommand> commands;
  /// When true, 1 fuel unit is deducted ONLY after the 3D WebView signals ready
  /// so a load error never wastes the child's fuel.
  final bool consumeFuelOnReady;

  @override
  ConsumerState<Driving3DScreen> createState() => _Driving3DScreenState();
}

class _Driving3DScreenState extends ConsumerState<Driving3DScreen> {
  static const int _totalHighwayRounds = 10;
  static const int _totalRadarRounds = 8;
  static const int _studyPauseMs = 2200;

  late final ConfettiController _confetti;
  WebViewController? _webCtrl;
  bool _engineReady = false;
  bool _engineLoaded = false;
  bool _webFailed = false;
  String? _webErrorMessage;
  bool _fuelConsumed = false;
  int _liveKmh = 80;

  // Shared game telemetry
  int _round = 0;
  int _correctCount = 0;
  int _combo = 0;
  int _earnedCoins = 0;
  int _earnedXp = 0;
  int _hearts = 3;
  late int _shieldsLeft;
  bool _finished = false;
  bool _inStudyPause = false;
  bool _braking = false;

  // Mode A (Highway) state
  List<VocabWord> _allWords = const [];
  List<String> _recentWordIds = const [];
  VocabWord? _currentTarget;
  int _currentCorrectLane = 0;
  VocabWord? _studyCorrectWord;
  String? _studyBannerText;
  bool _isEarlyKids = false;

  // Mode C (Radar) state
  final math.Random _rng = math.Random();
  List<DrivingCommand> _radarDeck = const [];
  DrivingCommand? _activeCommand;
  bool _showArabicHint = false;
  double _radarCountdown = 1.0;
  async.Timer? _radarTimer;
  String? _radarWrongAction;
  String? _radarCorrectAction;

  @override
  void initState() {
    super.initState();
    _shieldsLeft = widget.car.shieldHits;
    _confetti = ConfettiController(duration: const Duration(seconds: 2));
    _prepareEducationalData();
    _initWebView();
  }

  void _prepareEducationalData() {
    final pack = ref.read(activePackProvider);
    _isEarlyKids = pack.ageMode == AgeMode.earlyKids;
    _allWords = pack.activeWords;

    if (widget.mode == Driving3DMode.radar) {
      final cmds = List<DrivingCommand>.from(widget.commands);
      if (cmds.isNotEmpty) {
        cmds.shuffle(_rng);
        _radarDeck = List<DrivingCommand>.generate(
          _totalRadarRounds,
          (i) => cmds[i % cmds.length],
        );
      }
    }
  }

  Future<void> _initWebView() async {
    if (mounted) {
      setState(() {
        _webFailed = false;
        _webErrorMessage = null;
        _engineReady = false;
        _engineLoaded = false;
      });
    }
    try {
      await LocalAssetServer.instance.ensureStarted();
      final url = await LocalAssetServer.instance.urlForAsset(
        'assets/web/driving3d/index.html',
      );
      if (!mounted) return;
      final ctrl = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0xFF0F172A))
        ..setOnConsoleMessage((JavaScriptConsoleMessage msg) {
          debugPrint('[Driving3D ${msg.level.name}] ${msg.message}');
        })
        ..setNavigationDelegate(
          NavigationDelegate(
            onWebResourceError: (WebResourceError err) {
              debugPrint(
                '[Driving3D WebError] code=${err.errorCode} main=${err.isForMainFrame} desc=${err.description}',
              );
              if (err.isForMainFrame == true && mounted) {
                setState(() {
                  _webFailed = true;
                  _webErrorMessage = err.description;
                });
              }
            },
          ),
        )
        ..addJavaScriptChannel(
          'GameBridge',
          onMessageReceived: _handleBridgeMessage,
        )
        ..loadRequest(Uri.parse(url));
      if (mounted) {
        setState(() => _webCtrl = ctrl);
      }
    } catch (e) {
      debugPrint('[Driving3D Init Error] $e');
      if (mounted) {
        setState(() {
          _webFailed = true;
          _webErrorMessage = e.toString();
        });
      }
    }
  }

  Future<void> _consumeFuelOnceIfNeeded() async {
    if (!widget.consumeFuelOnReady || _fuelConsumed) return;
    _fuelConsumed = true;
    await ref.read(garageProvider.notifier).consumeFuel();
  }

  void _handleBridgeMessage(JavaScriptMessage msg) {
    if (!mounted) return;
    try {
      final data = jsonDecode(msg.message) as Map<String, dynamic>;
      final type = data['type']?.toString() ?? '';
      switch (type) {
        case 'ready':
          _engineReady = true;
          _consumeFuelOnceIfNeeded();
          _boot3DEngine();
          break;
        case 'loaded':
          setState(() {
            _engineLoaded = true;
            _webFailed = false;
            _webErrorMessage = null;
          });
          if (widget.mode == Driving3DMode.highway) {
            _spawnNextHighwayWord();
          } else {
            _startNextRadarCommand();
          }
          break;
        case 'speed':
          final kmh = (data['kmh'] as num?)?.toInt() ?? 0;
          if (kmh != _liveKmh) {
            setState(() => _liveKmh = kmh);
          }
          break;
        case 'gateCrossed':
          if (widget.mode == Driving3DMode.highway) {
            final chosen = (data['chosenLane'] as num?)?.toInt() ?? 0;
            final correct = (data['correctLane'] as num?)?.toInt() ?? 0;
            final ok = data['isCorrect'] == true;
            _onHighwayGateCrossed(chosen, correct, ok);
          }
          break;
        case 'nearMiss':
          if (!_finished && !_inStudyPause) {
            setState(() => _earnedCoins += 2);
            AudioService.instance.playPop();
          }
          break;
        case 'error':
          debugPrint('[Driving3D JS Error] ${data['message']}');
          if (mounted) {
            setState(() {
              _webFailed = true;
              _webErrorMessage = data['message']?.toString();
            });
          }
          break;
      }
    } catch (_) {}
  }

  void _boot3DEngine() {
    if (!_engineReady || _webCtrl == null) return;
    final profile = ref.read(activeProfileProvider);
    final paintHex =
        profile.activePaintHexForCar(widget.car.id) ?? widget.car.accentHex;
    final cfg = <String, dynamic>{
      'carModelPath': widget.car.model3dPath,
      'paintHex': paintHex,
      'theme': widget.theme.webThemeId,
      'ageMode': _isEarlyKids ? 'early_kids' : 'standard',
      'gameMode': widget.mode == Driving3DMode.highway ? 'highway' : 'radar',
    };
    _webCtrl!.runJavaScript('window.initDriving3D(${jsonEncode(cfg)});');
  }

  void _fallbackTo2DFlame() {
    if (!mounted) return;
    _consumeFuelOnceIfNeeded();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => widget.mode == Driving3DMode.highway
              ? WordHighwayScreen(
                  car: widget.car,
                  theme: widget.theme,
                  npcTraffic: widget.npcTraffic,
                )
              : LiveRadarScreen(
                  car: widget.car,
                  commands: widget.commands,
                  theme: widget.theme,
                  npcTraffic: widget.npcTraffic,
                ),
        ),
      );
    });
  }

  // -------------------- MODE A: WORD HIGHWAY LOGIC --------------------

  Future<void> _spawnNextHighwayWord() async {
    if (_finished || !mounted || !_engineLoaded) return;
    if (_round >= _totalHighwayRounds || _hearts <= 0) {
      await _finishRun();
      return;
    }
    if (_allWords.isEmpty) {
      await _finishRun();
      return;
    }

    final profile = ref.read(activeProfileProvider);
    final srs = ref.read(srsServiceProvider);

    final target = srs.selectNextWord(
      profileId: profile.id,
      pool: _allWords,
      excludeWordIds: _recentWordIds,
    );
    if (target == null) {
      await _finishRun();
      return;
    }
    _recentWordIds = SrsService.pushRecentWordId(
      _recentWordIds,
      target.id,
      poolSize: _allWords.length,
    );

    final laneCount = _isEarlyKids ? 2 : 3;
    final distractors = <VocabWord>[];
    final poolCopy = List<VocabWord>.from(_allWords)..shuffle(_rng);
    for (final w in poolCopy) {
      if (w.id != target.id &&
          w.shortAr.toLowerCase() != target.shortAr.toLowerCase()) {
        distractors.add(w);
        if (distractors.length >= laneCount - 1) break;
      }
    }
    final options = <VocabWord>[target, ...distractors]..shuffle(_rng);
    final correctLane = options.indexWhere((w) => w.id == target.id);

    setState(() {
      _currentTarget = target;
      _currentCorrectLane = correctLane < 0 ? 0 : correctLane;
      _inStudyPause = false;
      _studyCorrectWord = null;
      _studyBannerText = null;
    });

    final payload = {
      'correctLane': _currentCorrectLane,
      'options': options
          .map(
            (w) => {
              'id': w.id,
              'labelAr': w.shortAr,
              'emoji': w.visual.trim().isNotEmpty ? w.visual.trim() : '⭐',
            },
          )
          .toList(),
    };
    _webCtrl?.runJavaScript(
      'window.spawnWordGantry(${jsonEncode(payload)});',
    );
    await AudioService.instance.speakWord(target);
  }

  Future<void> _onHighwayGateCrossed(
    int chosenLane,
    int correctLane,
    bool isCorrect,
  ) async {
    final target = _currentTarget;
    if (target == null || _finished || _inStudyPause) return;

    final profile = ref.read(activeProfileProvider);
    await ref.read(srsServiceProvider).recordAnswer(
          profileId: profile.id,
          word: target,
          isCorrect: isCorrect,
        );

    if (isCorrect) {
      _combo++;
      _correctCount++;
      final baseCoins = 10 + (_combo >= 3 ? 4 : 0);
      final gainedCoins = (baseCoins * widget.car.coinMultiplier).round();
      _earnedCoins += gainedCoins;
      _earnedXp += 12;
      _round++;
      AudioService.instance.playCombo(_combo);
      if (globalHapticsEnabled) HapticFeedback.lightImpact();
      _webCtrl?.runJavaScript('window.triggerSuccessFx();');
      final speedMul = (1.0 + _combo * 0.05).clamp(1.0, 1.45);
      _webCtrl?.runJavaScript('window.setSpeedMultiplier($speedMul);');
      setState(() {});
      await Future<void>.delayed(const Duration(milliseconds: 520));
      if (mounted) _spawnNextHighwayWord();
    } else {
      _combo = 0;
      _round++;
      var shielded = false;
      if (_shieldsLeft > 0) {
        _shieldsLeft--;
        shielded = true;
      } else {
        _hearts = math.max(0, _hearts - 1);
      }
      AudioService.instance.playWrong();
      if (globalHapticsEnabled) HapticFeedback.heavyImpact();
      _webCtrl?.runJavaScript('window.triggerCrashFx($shielded);');
      _webCtrl?.runJavaScript('window.setSpeedMultiplier(1.0);');

      // Mandatory 2.2s Wrong-Answer Study Pause with glowing green gantry + audio replay!
      _webCtrl?.runJavaScript(
        'window.pauseForStudy($correctLane, $chosenLane, $_studyPauseMs);',
      );
      setState(() {
        _inStudyPause = true;
        _studyCorrectWord = target;
        final badge = target.visual.trim().isNotEmpty ? target.visual.trim() : '⭐';
        _studyBannerText = _isEarlyKids
            ? '$badge  ${target.cleanEn}'
            : 'الإجابة الصحيحة: ${target.shortAr}  (${target.cleanEn})';
      });
      await AudioService.instance.speakWord(target);
      await Future<void>.delayed(const Duration(milliseconds: _studyPauseMs));
      if (!mounted || _finished) return;
      _webCtrl?.runJavaScript('window.resumeAfterStudy();');
      setState(() {
        _inStudyPause = false;
        _studyCorrectWord = null;
        _studyBannerText = null;
      });
      _spawnNextHighwayWord();
    }
  }

  // -------------------- MODE C: LIVE ENGLISH RADAR LOGIC --------------------

  Future<void> _startNextRadarCommand() async {
    _radarTimer?.cancel();
    if (_finished || !mounted || !_engineLoaded) return;
    if (_round >= _radarDeck.length || _hearts <= 0) {
      await _finishRun();
      return;
    }

    final cmd = _radarDeck[_round];
    setState(() {
      _activeCommand = cmd;
      _radarCountdown = 1.0;
      _inStudyPause = false;
      _radarWrongAction = null;
      _radarCorrectAction = null;
    });

    _webCtrl?.runJavaScript(
      'window.setRadarCommand(${jsonEncode(cmd.action)});',
    );
    await AudioService.instance.playCarAudio(cmd.audio, cmd.en);

    const totalMs = 6000;
    const stepMs = 100;
    var elapsed = 0;
    _radarTimer = async.Timer.periodic(const Duration(milliseconds: stepMs), (t) {
      if (!mounted || _finished || _inStudyPause) {
        t.cancel();
        return;
      }
      elapsed += stepMs;
      final rem = (1.0 - elapsed / totalMs).clamp(0.0, 1.0);
      setState(() => _radarCountdown = rem);
      if (elapsed >= totalMs) {
        t.cancel();
        _handleRadarReaction('timeout');
      }
    });
  }

  Future<void> _handleRadarReaction(String action) async {
    final cmd = _activeCommand;
    if (cmd == null || _finished || _inStudyPause) return;
    _radarTimer?.cancel();

    final isCorrect = action == cmd.action;
    if (isCorrect) {
      _combo++;
      _correctCount++;
      _round++;
      _earnedCoins += (12 * widget.car.coinMultiplier).round();
      _earnedXp += 14;
      AudioService.instance.playCombo(_combo);
      if (globalHapticsEnabled) HapticFeedback.lightImpact();
      _webCtrl?.runJavaScript(
        'window.triggerRadarReaction(${jsonEncode(action)});',
      );
      _webCtrl?.runJavaScript('window.triggerSuccessFx();');
      setState(() {});
      await Future<void>.delayed(const Duration(milliseconds: 780));
      if (mounted) _startNextRadarCommand();
    } else {
      _combo = 0;
      _round++;
      var shielded = false;
      if (_shieldsLeft > 0) {
        _shieldsLeft--;
        shielded = true;
      } else {
        _hearts = math.max(0, _hearts - 1);
      }
      AudioService.instance.playWrong();
      if (globalHapticsEnabled) HapticFeedback.heavyImpact();
      _webCtrl?.runJavaScript('window.triggerCrashFx($shielded);');
      _webCtrl?.runJavaScript('window.pauseForStudy(1, 0, $_studyPauseMs);');

      setState(() {
        _inStudyPause = true;
        _radarWrongAction = action;
        _radarCorrectAction = cmd.action;
      });
      await AudioService.instance.playCarAudio(cmd.audio, cmd.en);
      await Future<void>.delayed(const Duration(milliseconds: _studyPauseMs));
      if (!mounted || _finished) return;
      _webCtrl?.runJavaScript('window.resumeAfterStudy();');
      _startNextRadarCommand();
    }
  }

  // -------------------- RUN COMPLETION & REWARDS --------------------

  Future<void> _finishRun() async {
    if (_finished) return;
    _radarTimer?.cancel();
    setState(() => _finished = true);

    final totalRounds = widget.mode == Driving3DMode.highway
        ? _totalHighwayRounds
        : _radarDeck.length;
    final won = _hearts > 0 && _correctCount >= (totalRounds * 0.5).ceil();

    if (_earnedCoins > 0 || _earnedXp > 0) {
      await ref.read(profilesProvider.notifier).awardRewards(
            coins: _earnedCoins,
            xp: _earnedXp,
            refillFuelOnRound: false,
          );
    }
    if (won) {
      await ref.read(garageProvider.notifier).addDriverStar();
      _confetti.play();
      AudioService.instance.playVictory();
    }
  }

  @override
  void dispose() {
    _radarTimer?.cancel();
    _confetti.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final totalRounds = widget.mode == Driving3DMode.highway
        ? _totalHighwayRounds
        : math.max(1, _radarDeck.length);
    final canTurbo = _combo >= 2 && !_inStudyPause && !_finished;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                // 1. Clean Top HUD Header (zero overlap with 3D viewport!)
                _buildTopHud(totalRounds),

                // 2. Mode A Highway Target Signboard OR Mode C Robot Co-Pilot Bar
                if (widget.mode == Driving3DMode.highway)
                  _buildHighwayTargetBar()
                else
                  _buildRadarPromptBar(),

                // 3. Full-bleed 60 FPS Three.js 3D Viewport (with clean Arabic Retry Card on error)
                Expanded(
                  child: Stack(
                    children: [
                      if (_webFailed)
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Tactile3DCard(
                              color: const Color(0xFF1E293B),
                              rimColor: AppColors.coral,
                              borderRadius: 24,
                              depth: 5,
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text('🚧', style: TextStyle(fontSize: 40)),
                                  const SizedBox(height: 10),
                                  Text(
                                    'تعذر تحميل محرك القيادة ثلاثي الأبعاد 3D',
                                    textAlign: TextAlign.center,
                                    style: AppTheme.arabicText(
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                  if (_webErrorMessage != null &&
                                      _webErrorMessage!.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      _webErrorMessage!,
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTheme.englishText(
                                        fontSize: 11.5,
                                        color: Colors.white60,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 14),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Tactile3DButton(
                                        color: AppColors.ocean,
                                        borderRadius: 14,
                                        depth: 4,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 10,
                                        ),
                                        onPressed: _initWebView,
                                        child: Text(
                                          'إعادة المحاولة 🔄',
                                          style: AppTheme.arabicText(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w900,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Tactile3DButton(
                                        color: AppColors.emerald,
                                        borderRadius: 14,
                                        depth: 4,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 10,
                                        ),
                                        onPressed: _fallbackTo2DFlame,
                                        child: Text(
                                          'المحرك الخفيف 2.5D',
                                          style: AppTheme.arabicText(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w900,
                                            color: Colors.white,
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
                      else if (_webCtrl != null)
                        WebViewWidget(
                          controller: _webCtrl!,
                          gestureRecognizers: <
                              Factory<OneSequenceGestureRecognizer>>{
                            Factory<EagerGestureRecognizer>(
                              () => EagerGestureRecognizer(),
                            ),
                          },
                        )
                      else
                        const Center(
                          child: CircularProgressIndicator(
                            color: AppColors.sunny,
                          ),
                        ),

                      // Translucent Traffic-Racer KM/H Speedometer + Combo Badge
                      // Positioned cleanly below the top prompt/score bar with clear spacing
                      if (!_webFailed)
                        Positioned(
                          top: 14,
                          left: 12,
                          right: 12,
                          child: IgnorePointer(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.68),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: AppColors.sunny
                                          .withValues(alpha: 0.78),
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '$_liveKmh',
                                        style: AppTheme.englishText(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w900,
                                          color: AppColors.sunny,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'KM/H',
                                        style: AppTheme.englishText(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white70,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (_combo >= 2)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.emerald
                                          .withValues(alpha: 0.92),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: Colors.white54,
                                        width: 1.2,
                                      ),
                                    ),
                                    child: Text(
                                      '🔥 كومبو ×$_combo',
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
                        ),

                      // 2.2s Wrong-Answer Study Pause Overlay Banner
                      if (_inStudyPause && _studyBannerText != null)
                        Positioned(
                          bottom: 12,
                          left: 12,
                          right: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.emerald.withValues(alpha: 0.95),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: AppColors.sunny,
                                width: 2.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.45),
                                  blurRadius: 12,
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                const Text('✅', style: TextStyle(fontSize: 22)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _studyBannerText!,
                                    textAlign: TextAlign.center,
                                    style: AppTheme.arabicText(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                if (_studyCorrectWord != null)
                                  IconButton(
                                    icon: const Icon(
                                      Icons.volume_up_rounded,
                                      color: AppColors.sunny,
                                    ),
                                    onPressed: () => AudioService.instance
                                        .speakWord(_studyCorrectWord!),
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // 4. Bottom Tactile 3D Driving Controls
                if (widget.mode == Driving3DMode.highway)
                  _buildHighwayControls(canTurbo)
                else
                  _buildRadarDashboard(),
              ],
            ),

            // Victory / Run Complete Overlay
            if (_finished) _buildResultOverlay(totalRounds),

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

  Widget _buildTopHud(int totalRounds) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      color: const Color(0xFF0F172A),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          ),
          // Hearts & Car Shields
          Row(
            children: [
              for (var i = 0; i < 3; i++)
                Icon(
                  Icons.favorite_rounded,
                  size: 18,
                  color: i < _hearts ? AppColors.coral : Colors.white24,
                ),
              if (_shieldsLeft > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.ocean,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '🛡️ $_shieldsLeft',
                    style: AppTheme.arabicText(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const Spacer(),
          Text(
            '${math.min(_round + 1, totalRounds)} / $totalRounds',
            style: AppTheme.arabicText(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: Colors.white70,
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.sunny,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '🪙 $_earnedCoins',
              style: AppTheme.arabicText(
                fontSize: 12.5,
                fontWeight: FontWeight.w900,
                color: AppColors.woodDark,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHighwayTargetBar() {
    final target = _currentTarget;
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF047857), Color(0xFF065F46)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: target == null
                ? null
                : () => AudioService.instance.speakWord(target),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.sunny,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.volume_up_rounded,
                color: AppColors.woodDark,
                size: 22,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              children: [
                Text(
                  _isEarlyKids
                      ? 'استمع واختر الصورة الصحيحة 🚗'
                      : 'انعطف نحو البوابة الصحيحة:',
                  style: AppTheme.arabicText(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFFA7F3D0),
                  ),
                ),
                EnText(
                  target?.cleanEn ?? '...',
                  style: AppTheme.englishText(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'تبديل للمحرك الخفيف 2.5D',
            onPressed: _fallbackTo2DFlame,
            icon: const Icon(Icons.layers_rounded, color: Colors.white70),
          ),
        ],
      ),
    );
  }

  Widget _buildRadarPromptBar() {
    final cmd = _activeCommand;
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.ocean, width: 2),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Image.asset(AppAssets.helperRobot, width: 42, height: 42),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    EnText(
                      cmd?.en ?? 'Get ready...',
                      style: AppTheme.englishText(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    if (_showArabicHint && cmd != null)
                      Text(
                        cmd.ar,
                        style: AppTheme.arabicText(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.sunny,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                onPressed: cmd == null
                    ? null
                    : () => AudioService.instance.playCarAudio(cmd.audio, cmd.en),
                icon: const Icon(
                  Icons.volume_up_rounded,
                  color: AppColors.sunny,
                ),
              ),
              IconButton(
                onPressed: () =>
                    setState(() => _showArabicHint = !_showArabicHint),
                icon: Icon(
                  _showArabicHint
                      ? Icons.visibility_rounded
                      : Icons.visibility_off_rounded,
                  color: Colors.white70,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: _radarCountdown,
              minHeight: 7,
              backgroundColor: Colors.white12,
              valueColor: AlwaysStoppedAnimation<Color>(
                _radarCountdown > 0.35 ? AppColors.emerald : AppColors.coral,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHighwayControls(bool canTurbo) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      color: const Color(0xFF0F172A),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Tactile3DButton(
                color: AppColors.ocean,
                borderRadius: 16,
                depth: 4,
                padding: const EdgeInsets.symmetric(vertical: 12),
                onPressed: () => _webCtrl?.runJavaScript('window.steerLeft();'),
                child: const Icon(
                  Icons.arrow_back_rounded,
                  color: Colors.white,
                  size: 28,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: GestureDetector(
                onTapDown: (_) {
                  setState(() => _braking = true);
                  _webCtrl?.runJavaScript('window.setBraking(true);');
                },
                onTapUp: (_) {
                  setState(() => _braking = false);
                  _webCtrl?.runJavaScript('window.setBraking(false);');
                },
                onTapCancel: () {
                  setState(() => _braking = false);
                  _webCtrl?.runJavaScript('window.setBraking(false);');
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: _braking ? const Color(0xFFB91C1C) : AppColors.coral,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white30, width: 1.5),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '🛑 فرامل',
                    style: AppTheme.arabicText(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: GestureDetector(
                onTap: canTurbo
                    ? () {
                        AudioService.instance
                            .playCarEngine(widget.car.enginePitchHz + 45);
                        if (globalHapticsEnabled) {
                          HapticFeedback.mediumImpact();
                        }
                        _webCtrl?.runJavaScript('window.activateTurbo();');
                      }
                    : null,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    gradient: canTurbo
                        ? const LinearGradient(
                            colors: [Color(0xFFFF6B00), Color(0xFFE63946)],
                          )
                        : null,
                    color: canTurbo ? null : const Color(0xFF334155),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: canTurbo
                          ? const Color(0xFFFDE047)
                          : const Color(0xFF475569),
                      width: canTurbo ? 2.0 : 1.5,
                    ),
                    boxShadow: canTurbo
                        ? [
                            BoxShadow(
                              color: const Color(0xFFFF6B00)
                                  .withValues(alpha: 0.48),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ]
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'تيربو 🔥',
                    style: AppTheme.arabicText(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w900,
                      color:
                          canTurbo ? Colors.white : const Color(0xFF94A3B8),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: Tactile3DButton(
                color: AppColors.ocean,
                borderRadius: 16,
                depth: 4,
                padding: const EdgeInsets.symmetric(vertical: 12),
                onPressed: () =>
                    _webCtrl?.runJavaScript('window.steerRight();'),
                child: const Icon(
                  Icons.arrow_forward_rounded,
                  color: Colors.white,
                  size: 28,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRadarDashboard() {
    Widget btn(String action, String label, Color color) {
      final isRight = _inStudyPause && _radarCorrectAction == action;
      final isWrong = _inStudyPause && _radarWrongAction == action;
      return Expanded(
        child: AnimatedScale(
          duration: const Duration(milliseconds: 220),
          scale: isRight ? 1.07 : 1.0,
          child: Tactile3DButton(
            color: isRight
                ? AppColors.emerald
                : (isWrong ? AppColors.coral : color),
            borderRadius: 14,
            depth: 4,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            onPressed: _inStudyPause || _finished
                ? null
                : () => _handleRadarReaction(action),
            child: Text(
              isRight ? '✅ $label' : (isWrong ? '❌ $label' : label),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.arabicText(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      color: const Color(0xFF0F172A),
      child: Column(
        children: [
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              children: [
                btn('left', '⬅️ يسار', AppColors.ocean),
                const SizedBox(width: 6),
                btn('straight', '⬆️ للأمام', const Color(0xFF0EA5E9)),
                const SizedBox(width: 6),
                btn('right', '➡️ يمين', AppColors.ocean),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              btn('stop', '🛑 توقف', AppColors.coral),
              const SizedBox(width: 6),
              btn('slow', '🐢 خفّف', AppColors.sunnyDark),
              const SizedBox(width: 6),
              btn('go', '🟢 انطلق', AppColors.emerald),
              const SizedBox(width: 6),
              btn('turbo', '🔥 تيربو', AppColors.orange),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildResultOverlay(int totalRounds) {
    final won = _hearts > 0 && _correctCount >= (totalRounds * 0.5).ceil();
    return Container(
      color: Colors.black.withValues(alpha: 0.72),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: Tactile3DCard(
        color: AppColors.cream,
        rimColor: won ? AppColors.emerald : AppColors.orange,
        borderRadius: 28,
        depth: 6,
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              won ? '🏆 قيادة ثلاثية الأبعاد رائعة!' : '🏁 انتهت الجولة!',
              textAlign: TextAlign.center,
              style: AppTheme.arabicText(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: AppColors.woodDark,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'أجبت $_correctCount من $totalRounds بشكل صحيح بسيارة ${widget.car.iraqiNickname}',
              textAlign: TextAlign.center,
              style: AppTheme.arabicText(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Text(
                  '🪙 +$_earnedCoins',
                  style: AppTheme.arabicText(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: AppColors.sunnyDark,
                  ),
                ),
                Text(
                  '⚡ +$_earnedXp XP',
                  style: AppTheme.arabicText(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: AppColors.oceanDark,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Tactile3DButton(
              color: AppColors.emerald,
              borderRadius: 18,
              depth: 5,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 28),
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'العودة لساحة القيادة ✅',
                style: AppTheme.arabicText(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
