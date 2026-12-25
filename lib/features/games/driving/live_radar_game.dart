import 'dart:async' as async;
import 'dart:math' as math;

import 'package:confetti/confetti.dart';
import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/car_sprite_image.dart';
import '../../../core/widgets/tactile_3d_button.dart';
import '../../../data/car_models.dart';
import '../../../data/providers/app_providers.dart';
import '../../../providers/garage_providers.dart';
import '../../../services/audio_service.dart';
import 'perspective_highway_component.dart';

/// Mode C — 📡 رادار الإنجليزية الحية (Pseudo-3D Traffic-Racer Voice Radar):
/// Uses the same Pseudo-3D perspective highway + real `*_rear.webp` player &
/// Iraqi NPC cars, overhead 3D traffic signal gantries, and 2.2s study pause.
class LiveRadarGame extends FlameGame {
  LiveRadarGame({
    required this.car,
    required this.theme,
    this.npcCatalog = const [],
  });

  final CarModel car;
  final DrivingTheme theme;
  final List<NpcTrafficCar> npcCatalog;

  String currentCommandAction = 'straight';
  bool studyPaused = false;
  double _worldSpeed = 3.2;
  double _carLanePos = 1.0; // 0..2 continuous lane coordinate
  double _targetLanePos = 1.0;
  double _bankAngle = 0;
  double _brakeGlow = 0;
  double _turboGlow = 0;
  double _gantryZ = 10.0;

  late PerspectiveHighwayComponent _highway;
  Sprite? _playerRearSprite;

  @override
  Color backgroundColor() => const Color(0xFF0F172A);

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    images.prefix = '';
    try {
      _playerRearSprite = await Sprite.load(car.rearAssetPath, images: images);
    } catch (_) {
      try {
        _playerRearSprite = await Sprite.load(car.assetPath, images: images);
      } catch (_) {}
    }

    _highway = PerspectiveHighwayComponent(
      theme: theme,
      laneCount: 3,
      getViewportSize: () => size,
    );
    await add(_highway);
    await add(_RadarOverlayLayer());
  }

  void setIncomingCommand(String action) {
    studyPaused = false;
    currentCommandAction = action;
    _gantryZ = 10.5;
    _targetLanePos = 1.0;
    _worldSpeed = action == 'stop' ? 2.4 : 3.2;
    _brakeGlow = 0;
  }

  void performReaction(String action) {
    switch (action) {
      case 'left':
        _targetLanePos = 0.0;
        _bankAngle = -0.18;
        _worldSpeed = 3.6;
        break;
      case 'right':
        _targetLanePos = 2.0;
        _bankAngle = 0.18;
        _worldSpeed = 3.6;
        break;
      case 'straight':
        _targetLanePos = 1.0;
        _bankAngle = 0;
        _worldSpeed = 3.8;
        break;
      case 'stop':
        _worldSpeed = 0;
        _brakeGlow = 1.0;
        break;
      case 'slow':
        _worldSpeed = 1.3;
        _brakeGlow = 0.6;
        break;
      case 'go':
        _worldSpeed = 4.4;
        _turboGlow = 0.7;
        break;
      case 'turbo':
        _worldSpeed = 6.0;
        _turboGlow = 1.0;
        break;
    }
  }

  void enterStudyPause() {
    studyPaused = true;
    _brakeGlow = 1.0;
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (studyPaused) return;
    _highway.advance(dt, _worldSpeed, turbo: _turboGlow);
    _gantryZ = math.max(2.3, _gantryZ - _worldSpeed * 0.55 * dt);
    _carLanePos += (_targetLanePos - _carLanePos) * math.min(1.0, dt * 8.0);
    _bankAngle *= math.pow(0.08, dt).toDouble();
    _brakeGlow = math.max(0, _brakeGlow - dt * 0.7);
    _turboGlow = math.max(0, _turboGlow - dt * 0.7);
  }
}

class _RadarOverlayLayer extends Component
    with HasGameReference<LiveRadarGame> {
  @override
  void render(Canvas canvas) {
    final highway = game._highway;
    final w = game.size.x;
    final cx = w * 0.5;

    // 1. Perspective 3D Overhead Traffic Signal Gantry
    final gz = game._gantryZ;
    final p = highway.projectP(gz);
    final gy = highway.projectY(gz);
    final s = highway.projectScale(gz);
    final hw = highway.roadHalfWidthAtP(p);
    final pillarH = 118.0 * s;
    final beamY = gy - pillarH;
    final leftX = cx - hw - 10 * s;
    final rightX = cx + hw + 10 * s;

    final steel = Paint()..color = const Color(0xFF475569);
    canvas.drawRect(Rect.fromLTWH(leftX - 4 * s, beamY, 8 * s, pillarH), steel);
    canvas.drawRect(Rect.fromLTWH(rightX - 4 * s, beamY, 8 * s, pillarH), steel);
    canvas.drawRect(
      Rect.fromLTRB(leftX, beamY - 5 * s, rightX, beamY + 5 * s),
      steel,
    );

    final boxRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, beamY + 12 * s), width: 128 * s, height: 40 * s),
      Radius.circular(12 * s),
    );
    canvas.drawRRect(boxRect, Paint()..color = const Color(0xFF0F172A));
    canvas.drawRRect(
      boxRect,
      Paint()
        ..color = Colors.white70
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.2, 2.2 * s),
    );

    final action = game.currentCommandAction;
    final isRed = action == 'stop';
    final isYellow = action == 'slow';
    final isGreen = action == 'go' || action == 'turbo' || action == 'straight';

    _drawBulb(canvas, Offset(cx - 34 * s, beamY + 12 * s), const Color(0xFFEF4444), isRed, s);
    _drawBulb(canvas, Offset(cx, beamY + 12 * s), const Color(0xFFFACC15), isYellow, s);
    _drawBulb(canvas, Offset(cx + 34 * s, beamY + 12 * s), const Color(0xFF22C55E), isGreen, s);

    // 2. Authentic Rear-Chase Player Car at lower third
    const playerZ = 1.26;
    final pCar = highway.projectP(playerZ);
    final hwCar = highway.roadHalfWidthAtP(pCar);
    final laneW = (hwCar * 2.0) / 3.0;
    final carX = (cx - hwCar) + laneW * (game._carLanePos + 0.5);
    final carY = highway.projectY(playerZ) - 10;
    const carW = 132.0;
    const carH = 92.0;

    canvas.save();
    canvas.translate(carX, carY);
    canvas.rotate(game._bankAngle);

    // Contact Shadow
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 26), width: carW * 0.9, height: 22),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.52)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );

    // Nitro Flames
    if (game._turboGlow > 0.08) {
      final fl = 22 + math.sin(highway.clock * 36) * 7;
      canvas.drawOval(
        Rect.fromCenter(center: Offset(-22, 32 + fl * 0.3), width: 14, height: fl),
        Paint()..color = const Color(0xFF38BDF8).withValues(alpha: game._turboGlow),
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset(22, 32 + fl * 0.3), width: 14, height: fl),
        Paint()..color = const Color(0xFFF97316).withValues(alpha: game._turboGlow),
      );
    }

    if (game._playerRearSprite != null) {
      game._playerRearSprite!.render(
        canvas,
        position: Vector2(-carW * 0.5, -carH * 0.65),
        size: Vector2(carW, carH),
      );
    }

    // Brake-Light Flares
    if (game._brakeGlow > 0.08) {
      final flare = Paint()
        ..color = const Color(0xFFFF1E1E).withValues(alpha: game._brakeGlow)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);
      canvas.drawCircle(const Offset(-38, -2), 11, flare);
      canvas.drawCircle(const Offset(38, -2), 11, flare);
    }

    canvas.restore();
  }

  void _drawBulb(Canvas canvas, Offset center, Color color, bool lit, double s) {
    if (lit) {
      canvas.drawCircle(
        center,
        15 * s,
        Paint()
          ..color = color.withValues(alpha: 0.45)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 6 * s),
      );
    }
    canvas.drawCircle(
      center,
      math.max(3.0, 9.5 * s),
      Paint()..color = lit ? color : color.withValues(alpha: 0.2),
    );
  }
}

// =============================================================================
// LIVE ENGLISH RADAR SCREEN (WITH 2.2s WRONG-ANSWER STUDY PAUSE)
// =============================================================================

class LiveRadarScreen extends ConsumerStatefulWidget {
  const LiveRadarScreen({
    super.key,
    required this.car,
    required this.commands,
    this.theme = DrivingTheme.nightCity,
    this.npcTraffic = const [],
  });

  final CarModel car;
  final List<DrivingCommand> commands;
  final DrivingTheme theme;
  final List<NpcTrafficCar> npcTraffic;

  @override
  ConsumerState<LiveRadarScreen> createState() => _LiveRadarScreenState();
}

class _LiveRadarScreenState extends ConsumerState<LiveRadarScreen> {
  static const int _totalRounds = 10;
  static const double _commandSeconds = 6.5;

  late final LiveRadarGame _game;
  late final ConfettiController _confetti;
  final math.Random _rng = math.Random();

  async.Timer? _tickTimer;
  double _timeLeft = _commandSeconds;
  int _roundIndex = 0;
  int _correctCount = 0;
  int _coinsEarned = 0;
  bool _showArabicHint = false;
  bool _locked = false;
  bool _ended = false;
  String? _feedback;
  String? _wrongTappedAction;
  String? _highlightCorrectAction;
  late List<DrivingCommand> _sequence;

  DrivingCommand get _currentCmd => _sequence[_roundIndex];

  @override
  void initState() {
    super.initState();
    _confetti = ConfettiController(duration: const Duration(seconds: 2));
    _game = LiveRadarGame(
      car: widget.car,
      theme: widget.theme,
      npcCatalog: widget.npcTraffic,
    );
    _buildSequence();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future<void>.delayed(const Duration(milliseconds: 220), () {
        if (mounted) _startCurrentCommand();
      });
    });
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    AudioService.instance.stopSpeaking();
    _confetti.dispose();
    super.dispose();
  }

  void _buildSequence() {
    final base = List<DrivingCommand>.from(widget.commands);
    final list = <DrivingCommand>[];
    DrivingCommand? last;
    for (var i = 0; i < _totalRounds; i++) {
      base.shuffle(_rng);
      final pick = base.firstWhere(
        (c) => last == null || c.id != last.id,
        orElse: () => base.first,
      );
      list.add(pick);
      last = pick;
    }
    _sequence = list;
  }

  void _startCurrentCommand() {
    _tickTimer?.cancel();
    setState(() {
      _timeLeft = _commandSeconds;
      _locked = false;
      _feedback = null;
      _wrongTappedAction = null;
      _highlightCorrectAction = null;
    });

    final cmd = _currentCmd;
    _game.setIncomingCommand(cmd.action);
    AudioService.instance.playCarAudio(cmd.audio, cmd.en);

    _tickTimer = async.Timer.periodic(const Duration(milliseconds: 50), (timer) {
      if (!mounted || _locked || _ended) {
        timer.cancel();
        return;
      }
      setState(() {
        _timeLeft = math.max(0.0, _timeLeft - 0.05);
      });
      if (_timeLeft <= 0) {
        timer.cancel();
        _handleWrongOrTimeout(tappedAction: null);
      }
    });
  }

  Future<void> _handleWrongOrTimeout({required String? tappedAction}) async {
    _locked = true;
    _game.enterStudyPause();
    AudioService.instance.playWrong();
    setState(() {
      _wrongTappedAction = tappedAction;
      _highlightCorrectAction = _currentCmd.action;
      _feedback = tappedAction == null
          ? '⏱️ انتهى الوقت! ✅ الإجابة الصحيحة: ${_currentCmd.ar}'
          : '❌ خطأ! ✅ الإجابة الصحيحة: ${_currentCmd.ar}';
    });
    // Replay English command during the 2.2s study pause
    Future<void>.delayed(const Duration(milliseconds: 260), () {
      if (mounted) {
        AudioService.instance.playCarAudio(_currentCmd.audio, _currentCmd.en);
      }
    });
    await Future<void>.delayed(const Duration(milliseconds: 2200));
    if (mounted) _advanceOrFinish();
  }

  Future<void> _handleDashboardTap(String action) async {
    if (_locked || _ended) return;
    _tickTimer?.cancel();
    _locked = true;
    if (globalHapticsEnabled) HapticFeedback.lightImpact();

    final isCorrect = action == _currentCmd.action;
    if (isCorrect) {
      _correctCount++;
      final gain = (10 * widget.car.coinMultiplier).round();
      _coinsEarned += gain;
      _game.performReaction(action);
      AudioService.instance.playCombo((_correctCount % 6) + 1);
      if (action == 'turbo' || action == 'go') {
        AudioService.instance.playCarEngine(widget.car.enginePitchHz);
      }
      setState(() {
        _highlightCorrectAction = action;
        _feedback = '✅ استجابة سريعة ممتازة! +$gain 🪙';
      });
      await Future<void>.delayed(const Duration(milliseconds: 850));
      if (mounted) _advanceOrFinish();
    } else {
      await _handleWrongOrTimeout(tappedAction: action);
    }
  }

  Future<void> _advanceOrFinish() async {
    if (_roundIndex + 1 >= _sequence.length) {
      final bonus = (_correctCount >= 7 ? 25 : 10);
      final totalCoins =
          _coinsEarned + (bonus * widget.car.coinMultiplier).round();
      await ref.read(profilesProvider.notifier).awardRewards(
            coins: totalCoins,
            xp: _correctCount * 6 + 20,
            refillFuelOnRound: false,
          );
      await ref.read(garageProvider.notifier).addDriverStar();
      AudioService.instance.playVictory();
      _confetti.play();
      if (!mounted) return;
      setState(() {
        _coinsEarned = totalCoins;
        _ended = true;
      });
    } else {
      setState(() => _roundIndex++);
      _startCurrentCommand();
    }
  }

  Color _btnColor(String action, Color normal) {
    if (_highlightCorrectAction == action) return AppColors.emerald;
    if (_wrongTappedAction == action) return AppColors.coral;
    return normal;
  }

  String _btnLabel(String action, String base) {
    if (_highlightCorrectAction == action) return '✅ $base';
    if (_wrongTappedAction == action) return '❌ $base';
    return base;
  }

  @override
  Widget build(BuildContext context) {
    final cmd = _currentCmd;
    final progress = (_timeLeft / _commandSeconds).clamp(0.0, 1.0);

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                // Top Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
                  child: Row(
                    children: [
                      Tactile3DButton(
                        color: AppColors.sunny,
                        borderRadius: 12,
                        depth: 3,
                        padding: const EdgeInsets.all(7),
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Icon(
                          Icons.arrow_back_rounded,
                          size: 20,
                          color: AppColors.woodDark,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '📡 رادار الإنجليزية الحية (${_roundIndex + 1}/$_totalRounds)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.arabicText(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () =>
                            setState(() => _showArabicHint = !_showArabicHint),
                        child: Text(
                          _showArabicHint ? 'إخفاء التلميح' : 'تلميح عربي',
                          style: AppTheme.arabicText(
                            fontSize: 12,
                            color: AppColors.sunny,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Co-Pilot Helper Robot Radar Panel
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: _wrongTappedAction != null
                            ? AppColors.emerald
                            : (progress < 0.3
                                ? AppColors.coral
                                : AppColors.skyTop),
                        width: 2.2,
                      ),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 56,
                          height: 56,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              SizedBox(
                                width: 54,
                                height: 54,
                                child: CircularProgressIndicator(
                                  value: progress,
                                  strokeWidth: 4.5,
                                  backgroundColor: Colors.white12,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    progress < 0.3
                                        ? AppColors.coral
                                        : AppColors.emerald,
                                  ),
                                ),
                              ),
                              Image.asset(
                                AppAssets.helperRobot,
                                width: 40,
                                height: 40,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              EnText(
                                cmd.en,
                                style: AppTheme.englishText(
                                  fontSize: 21,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                              if (_showArabicHint)
                                Text(
                                  cmd.ar,
                                  style: AppTheme.arabicText(
                                    fontSize: 13,
                                    color: AppColors.sunny,
                                  ),
                                ),
                              if (_feedback != null)
                                Text(
                                  _feedback!,
                                  style: AppTheme.arabicText(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w900,
                                    color: _wrongTappedAction != null
                                        ? AppColors.sunny
                                        : AppColors.emerald,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Tactile3DButton(
                          color: AppColors.ocean,
                          borderRadius: 14,
                          depth: 3,
                          playSfx: false,
                          padding: const EdgeInsets.all(9),
                          onPressed: () => AudioService.instance
                              .playCarAudio(cmd.audio, cmd.en),
                          child: const Icon(
                            Icons.volume_up_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Pseudo-3D Live Radar Flame Highway
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: GameWidget(game: _game),
                  ),
                ),

                // 3D Driving Dashboard
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  child: Column(
                    children: [
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Row(
                          children: [
                            Expanded(
                              child: _DashboardBtn(
                                label: _btnLabel('left', '⬅️ يسار'),
                                color: _btnColor('left', AppColors.ocean),
                                onTap: () => _handleDashboardTap('left'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _DashboardBtn(
                                label: _btnLabel('straight', '⬆️ للأمام'),
                                color: _btnColor('straight', AppColors.teal),
                                onTap: () => _handleDashboardTap('straight'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _DashboardBtn(
                                label: _btnLabel('right', '➡️ يمين'),
                                color: _btnColor('right', AppColors.ocean),
                                onTap: () => _handleDashboardTap('right'),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _DashboardBtn(
                              label: _btnLabel('stop', '🛑 فرامل'),
                              color: _btnColor('stop', AppColors.coral),
                              onTap: () => _handleDashboardTap('stop'),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _DashboardBtn(
                              label: _btnLabel('slow', '🐢 خفّف'),
                              color: _btnColor('slow', AppColors.sunnyDark),
                              onTap: () => _handleDashboardTap('slow'),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _DashboardBtn(
                              label: _btnLabel('go', '🟢 انطلق'),
                              color: _btnColor('go', AppColors.emerald),
                              onTap: () => _handleDashboardTap('go'),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _DashboardBtn(
                              label: _btnLabel('turbo', '🚀 تيربو'),
                              color: _btnColor('turbo', AppColors.orange),
                              onTap: () => _handleDashboardTap('turbo'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // Driver's License Star Victory Overlay
            if (_ended)
              Positioned.fill(
                child: Container(
                  color: Colors.black.withValues(alpha: 0.75),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(24),
                  child: Tactile3DCard(
                    color: AppColors.cream,
                    rimColor: AppColors.sunnyDark,
                    borderRadius: 28,
                    depth: 6,
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Image.asset(AppAssets.rewardStar, width: 42, height: 42),
                            const SizedBox(width: 8),
                            CarSpriteImage(car: widget.car, height: 74),
                            const SizedBox(width: 8),
                            Image.asset(AppAssets.rewardStar, width: 42, height: 42),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '🏅 وسام رخصة القيادة الإنجليزية!',
                          textAlign: TextAlign.center,
                          style: AppTheme.arabicText(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: AppColors.woodDark,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'نفّذت $_correctCount / $_totalRounds أوامر صوتية بنجاح!\nربحت $_coinsEarned عملة ذهبية 🪙 ونجمة قيادة ⭐',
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
                          onPressed: () => Navigator.of(context).pop(),
                          child: Text(
                            'العودة إلى ساحة القيادة 🏁',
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
}

class _DashboardBtn extends StatelessWidget {
  const _DashboardBtn({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tactile3DButton(
      color: color,
      borderRadius: 16,
      depth: 4,
      playSfx: false,
      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
      onPressed: onTap,
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTheme.arabicText(
          fontSize: 13.5,
          fontWeight: FontWeight.w900,
          color: Colors.white,
        ),
      ),
    );
  }
}
