import 'dart:math' as math;

import 'package:confetti/confetti.dart';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/car_sprite_image.dart';
import '../../../core/widgets/tactile_3d_button.dart';
import '../../../data/car_models.dart';
import '../../../data/models/vocab_models.dart';
import '../../../data/providers/app_providers.dart';
import '../../../providers/garage_providers.dart';
import '../../../services/audio_service.dart';
import 'perspective_highway_component.dart';

typedef HighwayGateCallback = void Function(
  VocabWord crossedWord,
  int chosenLane,
  int correctLane,
  bool isCorrect,
);

/// 60–120 FPS Traffic-Racer Pseudo-3D Rear-Chase Highway Engine (Mode A).
/// Renders authentic `*_rear.webp` player & Iraqi NPC cars, 3D overhead steel
/// gantries scaling from the horizon, steel guardrails, nitro speed lines,
/// brake-light flares, and freezes smoothly during the 2.2s wrong-answer study pause.
class WordHighwayGame extends FlameGame with TapCallbacks {
  WordHighwayGame({
    required this.car,
    required this.npcCatalog,
    required this.theme,
    required this.isEarlyKids,
    required this.onGateCrossed,
    required this.onSpeedChanged,
  });

  final CarModel car;
  final List<NpcTrafficCar> npcCatalog;
  final DrivingTheme theme;
  final bool isEarlyKids;
  final HighwayGateCallback onGateCrossed;
  final void Function(int kmh) onSpeedChanged;

  int get laneCount => isEarlyKids ? 2 : 3;

  int currentLane = 0;
  int shieldsLeft = 0;
  double speedMultiplier = 1.0;
  bool isBraking = false;
  bool studyPaused = false;
  double _turboTimer = 0.0;
  double _npcSpawnTimer = 1.4;
  int _lastReportedKmh = 0;

  late PerspectiveHighwayComponent _highway;
  Sprite? _playerRearSprite;
  final Map<String, Sprite> _npcSprites = {};
  final List<_NpcTrafficEntity> _npcs = [];
  final math.Random _rng = math.Random();

  _OverheadGantryEntity? _activeGantry;
  _RearChasePlayerEntity? _playerEntity;

  bool get isTurboActive => _turboTimer > 0;

  @override
  Color backgroundColor() => const Color(0xFF0F172A);

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    images.prefix = '';
    currentLane = isEarlyKids ? 0 : 1;
    shieldsLeft = car.shieldHits;

    // Load player's authentic rear-chase sprite
    try {
      _playerRearSprite = await Sprite.load(car.rearAssetPath, images: images);
    } catch (_) {
      try {
        _playerRearSprite = await Sprite.load(car.assetPath, images: images);
      } catch (_) {}
    }

    // Load all 4 Iraqi NPC traffic rear sprites
    for (final npc in npcCatalog) {
      try {
        _npcSprites[npc.id] =
            await Sprite.load(npc.rearAssetPath, images: images);
      } catch (_) {}
    }

    _highway = PerspectiveHighwayComponent(
      theme: theme,
      laneCount: laneCount,
      getViewportSize: () => size,
    );
    await add(_highway);
    await add(_Pseudo3DWorldLayer());
    _playerEntity = _RearChasePlayerEntity(sprite: _playerRearSprite);
    await add(_playerEntity!);
  }

  void steerLeft() {
    if (studyPaused) return;
    if (currentLane > 0) selectLane(currentLane - 1);
  }

  void steerRight() {
    if (studyPaused) return;
    if (currentLane < laneCount - 1) selectLane(currentLane + 1);
  }

  void selectLane(int lane) {
    if (studyPaused) return;
    final clamped = lane.clamp(0, laneCount - 1);
    if (clamped == currentLane) return;
    final dir = clamped > currentLane ? 1.0 : -1.0;
    currentLane = clamped;
    _playerEntity?.triggerBank(dir);
    if (globalHapticsEnabled) HapticFeedback.selectionClick();
  }

  void setBraking(bool braking) {
    isBraking = braking;
  }

  void activateTurbo() {
    if (studyPaused) return;
    _turboTimer = 2.8;
    _playerEntity?.triggerNitroPulse();
  }

  void spawnGateRow({
    required VocabWord target,
    required List<VocabWord> laneOptions,
  }) {
    if (!isLoaded) return;
    clearGates();
    final correctLane = laneOptions.indexWhere((w) => w.id == target.id);
    _activeGantry = _OverheadGantryEntity(
      target: target,
      options: laneOptions,
      correctLane: correctLane < 0 ? 0 : correctLane,
      z: 11.5,
    );
  }

  void clearGates() {
    _activeGantry = null;
  }

  /// Freezes highway scroll & highlights the wrong lane Red (❌) + correct lane
  /// Green (✅) during the 2.2s study pause.
  void enterWrongStudyPause({
    required int wrongLane,
    required int correctLane,
  }) {
    studyPaused = true;
    isBraking = true;
    _turboTimer = 0;
    if (_activeGantry != null) {
      _activeGantry!.highlightWrongLane = wrongLane;
      _activeGantry!.highlightCorrectLane = correctLane;
      _activeGantry!.z = 2.25; // Keep signboard crystal clear right in front of car!
    }
  }

  void exitStudyPause() {
    studyPaused = false;
    isBraking = false;
    _activeGantry = null;
  }

  void triggerSuccessFx() {
    final p = _playerEntity;
    if (p == null) return;
    add(
      _NitroParticles(
        origin: Vector2(p.renderX, p.renderY - 24),
        color: const Color(0xFF4ADE80),
        count: 22,
      ),
    );
    p.triggerNitroPulse();
  }

  void triggerCrashFx({required bool shielded}) {
    final p = _playerEntity;
    if (p == null) return;
    add(
      _NitroParticles(
        origin: Vector2(p.renderX, p.renderY - 12),
        color: shielded ? const Color(0xFF38BDF8) : const Color(0xFFF43F5E),
        count: 18,
      ),
    );
  }

  @override
  void onTapDown(TapDownEvent event) {
    super.onTapDown(event);
    if (studyPaused || size.x <= 0) return;
    final lane =
        ((event.localPosition.x / size.x) * laneCount).floor().clamp(0, laneCount - 1);
    selectLane(lane);
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (studyPaused) {
      _reportSpeed(0);
      return;
    }

    if (_turboTimer > 0) {
      _turboTimer = math.max(0, _turboTimer - dt);
    }

    final baseWorldSpeed = isEarlyKids ? 2.8 : 3.6;
    final effectiveSpeed = baseWorldSpeed *
        speedMultiplier *
        (isBraking ? 0.42 : 1.0) *
        (isTurboActive ? 1.55 : 1.0);

    _highway.advance(
      dt,
      effectiveSpeed,
      turbo: isTurboActive ? 1.0 : 0.0,
    );

    final kmh = (effectiveSpeed * 28.0).round().clamp(0, 220);
    _reportSpeed(kmh);

    // Spawn & advance authentic Iraqi NPC traffic cars in open lanes
    _npcSpawnTimer -= dt;
    if (_npcSpawnTimer <= 0 && _npcSprites.isNotEmpty && _npcs.length < 3) {
      _trySpawnNpcCar();
      _npcSpawnTimer = 1.6 + _rng.nextDouble() * 1.4;
    }

    for (final npc in List<_NpcTrafficEntity>.from(_npcs)) {
      final relSpeed = effectiveSpeed * (1.0 - npc.spec.speedFactor * 0.42);
      npc.z -= relSpeed * dt;
      if (npc.z <= 1.02) {
        _npcs.remove(npc);
      }
    }

    // Advance overhead 3D word gantry toward the player
    final gantry = _activeGantry;
    if (gantry != null && !gantry.resolved) {
      final gantryApproachSpeed = (isEarlyKids ? 1.65 : 2.15) *
          speedMultiplier *
          (isBraking ? 0.55 : 1.0) *
          (isTurboActive ? 1.35 : 1.0);
      gantry.z -= gantryApproachSpeed * dt;

      if (gantry.z <= 1.52) {
        gantry.resolved = true;
        final chosenLane = currentLane.clamp(0, gantry.options.length - 1);
        final crossed = gantry.options[chosenLane];
        final isCorrect = chosenLane == gantry.correctLane;
        if (isCorrect) {
          _activeGantry = null;
        }
        onGateCrossed(crossed, chosenLane, gantry.correctLane, isCorrect);
      }
    }
  }

  void _trySpawnNpcCar() {
    if (npcCatalog.isEmpty) return;
    // Never block the correct word lane when a gantry is approaching!
    final blockedLane = _activeGantry?.correctLane;
    final candidateLanes = <int>[
      for (var l = 0; l < laneCount; l++)
        if (l != blockedLane) l,
    ];
    if (candidateLanes.isEmpty) return;
    candidateLanes.shuffle(_rng);
    final chosenLane = candidateLanes.first;

    // Avoid spawning on top of another NPC in the same lane near horizon
    if (_npcs.any((n) => n.lane == chosenLane && n.z > 8.5)) return;

    final spec = npcCatalog[_rng.nextInt(npcCatalog.length)];
    final sprite = _npcSprites[spec.id];
    if (sprite == null) return;
    _npcs.add(_NpcTrafficEntity(spec: spec, sprite: sprite, lane: chosenLane, z: 13.4));
  }

  void _reportSpeed(int kmh) {
    if ((kmh - _lastReportedKmh).abs() >= 2 || (kmh == 0 && _lastReportedKmh != 0)) {
      _lastReportedKmh = kmh;
      onSpeedChanged(kmh);
    }
  }
}

class _NpcTrafficEntity {
  _NpcTrafficEntity({
    required this.spec,
    required this.sprite,
    required this.lane,
    required this.z,
  });

  final NpcTrafficCar spec;
  final Sprite sprite;
  final int lane;
  double z;
}

class _OverheadGantryEntity {
  _OverheadGantryEntity({
    required this.target,
    required this.options,
    required this.correctLane,
    required this.z,
  });

  final VocabWord target;
  final List<VocabWord> options;
  final int correctLane;
  double z;
  bool resolved = false;
  int? highlightWrongLane;
  int? highlightCorrectLane;
}

/// Depth-sorted renderer for Iraqi NPC traffic cars + 3D steel overhead highway gantries.
class _Pseudo3DWorldLayer extends Component
    with HasGameReference<WordHighwayGame> {
  @override
  void render(Canvas canvas) {
    final highway = game._highway;
    final cx = game.size.x * 0.5;

    // Build painter's-algorithm list sorted farthest -> nearest
    final drawItems = <({double z, VoidCallback draw})>[];

    for (final npc in game._npcs) {
      drawItems.add((
        z: npc.z,
        draw: () => _drawNpcCar(canvas, highway, npc),
      ));
    }

    final gantry = game._activeGantry;
    if (gantry != null) {
      drawItems.add((
        z: gantry.z,
        draw: () => _drawOverheadGantry(canvas, highway, cx, gantry),
      ));
    }

    drawItems.sort((a, b) => b.z.compareTo(a.z));
    for (final item in drawItems) {
      item.draw();
    }
  }

  void _drawNpcCar(
    Canvas canvas,
    PerspectiveHighwayComponent highway,
    _NpcTrafficEntity npc,
  ) {
    final x = highway.laneCenterX(npc.lane, npc.z);
    final y = highway.projectY(npc.z);
    final s = highway.projectScale(npc.z);

    final carW = 112.0 * s * npc.spec.widthFactor;
    final carH = 80.0 * s * npc.spec.widthFactor;
    if (carW < 10) return;

    // Ground contact shadow
    canvas.drawOval(
      Rect.fromCenter(center: Offset(x, y - carH * 0.08), width: carW * 0.88, height: carH * 0.24),
      Paint()..color = Colors.black.withValues(alpha: 0.42),
    );

    npc.sprite.render(
      canvas,
      position: Vector2(x - carW * 0.5, y - carH * 0.92),
      size: Vector2(carW, carH),
    );

    // Subtle red tail-light glow on Iraqi NPC cars
    final tailPaint = Paint()
      ..color = const Color(0xFFEF4444).withValues(alpha: 0.65)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, math.max(2, 5 * s));
    canvas.drawCircle(Offset(x - carW * 0.30, y - carH * 0.34), 3.8 * s, tailPaint);
    canvas.drawCircle(Offset(x + carW * 0.30, y - carH * 0.34), 3.8 * s, tailPaint);
  }

  void _drawOverheadGantry(
    Canvas canvas,
    PerspectiveHighwayComponent highway,
    double cx,
    _OverheadGantryEntity gantry,
  ) {
    final p = highway.projectP(gantry.z);
    final y = highway.projectY(gantry.z);
    final s = highway.projectScale(gantry.z);
    final hw = highway.roadHalfWidthAtP(p);

    final pillarH = 128.0 * s;
    final beamY = y - pillarH;
    final pillarW = math.max(3.0, 11.0 * s);

    // Steel left & right highway truss pillars
    final steelDark = Paint()..color = const Color(0xFF475569);
    final steelLight = Paint()..color = const Color(0xFFCBD5E1);

    final leftPillarX = cx - hw - 10 * s;
    final rightPillarX = cx + hw + 10 * s;

    canvas.drawRect(
      Rect.fromLTWH(leftPillarX - pillarW * 0.5, beamY, pillarW, pillarH),
      steelDark,
    );
    canvas.drawRect(
      Rect.fromLTWH(leftPillarX - pillarW * 0.22, beamY, pillarW * 0.44, pillarH),
      steelLight,
    );
    canvas.drawRect(
      Rect.fromLTWH(rightPillarX - pillarW * 0.5, beamY, pillarW, pillarH),
      steelDark,
    );
    canvas.drawRect(
      Rect.fromLTWH(rightPillarX - pillarW * 0.22, beamY, pillarW * 0.44, pillarH),
      steelLight,
    );

    // Horizontal steel overhead gantry truss arch beam
    final beamH = math.max(4.0, 12.0 * s);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(leftPillarX - 4 * s, beamY - beamH * 0.5, rightPillarX + 4 * s, beamY + beamH * 0.5),
        Radius.circular(3 * s),
      ),
      steelDark,
    );
    canvas.drawLine(
      Offset(leftPillarX, beamY - beamH * 0.15),
      Offset(rightPillarX, beamY - beamH * 0.15),
      Paint()
        ..color = Colors.white70
        ..strokeWidth = math.max(1.0, 2.0 * s),
    );

    // Signboards mounted on the overhead steel gantry (1 per lane)
    final laneW = (hw * 2.0) / game.laneCount;
    final boardH = math.max(24.0, 62.0 * s);
    final boardW = math.max(28.0, laneW - 10 * s);

    for (var i = 0; i < gantry.options.length; i++) {
      final word = gantry.options[i];
      final bx = highway.laneCenterX(i, gantry.z);
      final isHighlightedCorrect = gantry.highlightCorrectLane == i;
      final isHighlightedWrong = gantry.highlightWrongLane == i;

      final scaleBoost = isHighlightedCorrect ? 1.12 : 1.0;
      final rect = Rect.fromCenter(
        center: Offset(bx, beamY + 12 * s),
        width: boardW * scaleBoost,
        height: boardH * scaleBoost,
      );
      final rrect = RRect.fromRectAndRadius(rect, Radius.circular(10 * s));

      // Glow aura during 2.2s study highlight
      if (isHighlightedCorrect) {
        canvas.drawRRect(
          rrect.inflate(5),
          Paint()
            ..color = const Color(0xFF22C55E).withValues(alpha: 0.72)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
        );
      }

      // Signboard background: Green highway gantry or Red/Green study feedback
      final Color bgTop;
      final Color bgBot;
      final Color borderCol;
      if (isHighlightedWrong) {
        bgTop = const Color(0xFFEF4444);
        bgBot = const Color(0xFFB91C1C);
        borderCol = Colors.white;
      } else if (isHighlightedCorrect) {
        bgTop = const Color(0xFF22C55E);
        bgBot = const Color(0xFF15803D);
        borderCol = const Color(0xFFFEF08A);
      } else {
        bgTop = const Color(0xFF059669);
        bgBot = const Color(0xFF065F46);
        borderCol = Colors.white;
      }

      canvas.drawRRect(
        rrect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [bgTop, bgBot],
          ).createShader(rect),
      );
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = borderCol
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.4, (isHighlightedCorrect ? 3.5 : 2.2) * s),
      );

      final visual = word.visual.trim();
      final showPictureOnly =
          game.isEarlyKids && visual.isNotEmpty && !visual.contains('/');

      if (showPictureOnly) {
        final fontSize = (36.0 * s * scaleBoost).clamp(12.0, 44.0);
        final prefix = isHighlightedCorrect
            ? '✅ '
            : (isHighlightedWrong ? '❌ ' : '');
        final tp = TextPainter(
          text: TextSpan(
            text: '$prefix$visual',
            style: TextStyle(fontSize: fontSize, height: 1.05),
          ),
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.center,
        )..layout();
        tp.paint(
          canvas,
          Offset(rect.center.dx - tp.width / 2, rect.center.dy - tp.height / 2),
        );
      } else {
        final fontSize = (16.5 * s * scaleBoost).clamp(8.5, 20.0);
        final prefix = isHighlightedCorrect
            ? '✅ '
            : (isHighlightedWrong ? '❌ ' : '');
        final tp = TextPainter(
          text: TextSpan(
            text: '$prefix${word.shortAr}',
            style: TextStyle(
              color: Colors.white,
              fontSize: fontSize,
              fontWeight: FontWeight.w900,
            ),
          ),
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.center,
          maxLines: 2,
          ellipsis: '…',
        )..layout(maxWidth: rect.width - 8);
        tp.paint(
          canvas,
          Offset(rect.center.dx - tp.width / 2, rect.center.dy - tp.height / 2),
        );
      }
    }
  }
}

class _RearChasePlayerEntity extends Component
    with HasGameReference<WordHighwayGame> {
  _RearChasePlayerEntity({required this.sprite});

  final Sprite? sprite;
  double renderX = 0;
  double renderY = 0;
  double _bankAngle = 0;
  double _nitroPulse = 0;

  void triggerBank(double dir) {
    _bankAngle = dir * 0.16;
  }

  void triggerNitroPulse() {
    _nitroPulse = 1.0;
  }

  @override
  void update(double dt) {
    super.update(dt);
    final highway = game._highway;
    const playerZ = 1.26;
    final targetX = highway.laneCenterX(game.currentLane, playerZ);
    renderY = highway.projectY(playerZ) - 10;
    if (renderX == 0) {
      renderX = targetX;
    } else {
      renderX += (targetX - renderX) * math.min(1.0, dt * 13.0);
    }
    _bankAngle *= math.pow(0.05, dt).toDouble();
    _nitroPulse = math.max(0, _nitroPulse - dt * 1.4);
  }

  @override
  void render(Canvas canvas) {
    const carW = 132.0;
    const carH = 92.0;

    canvas.save();
    canvas.translate(renderX, renderY);
    canvas.rotate(_bankAngle);

    // Night City forward headlight cones projecting onto asphalt
    if (game.theme == DrivingTheme.nightCity) {
      final cone = Path()
        ..moveTo(-36, -24)
        ..lineTo(-68, -135)
        ..lineTo(68, -135)
        ..lineTo(36, -24)
        ..close();
      canvas.drawPath(
        cone,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              const Color(0xFFFEF08A).withValues(alpha: 0.42),
              const Color(0xFFFEF08A).withValues(alpha: 0.0),
            ],
          ).createShader(const Rect.fromLTWH(-68, -135, 136, 115)),
      );
    }

    // Shield Energy Ring
    if (game.shieldsLeft > 0) {
      final pulse = 0.45 + 0.35 * math.sin(game._highway.clock * 6);
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(0, -14), width: carW + 22, height: carH + 16),
        Paint()
          ..color = const Color(0xFF38BDF8).withValues(alpha: pulse * 0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5,
      );
    }

    // Soft Realistic Ground Contact Shadow
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 26), width: carW * 0.92, height: 24),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.52)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );

    // Blue & Orange Nitro Exhaust Flames during Turbo
    if (game.isTurboActive || _nitroPulse > 0.06) {
      final flicker = 24 + math.sin(game._highway.clock * 40) * 8;
      canvas.drawOval(
        Rect.fromCenter(center: Offset(-22, 32 + flicker * 0.3), width: 15, height: flicker),
        Paint()..color = const Color(0xFF38BDF8).withValues(alpha: 0.9),
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset(22, 32 + flicker * 0.3), width: 15, height: flicker),
        Paint()..color = const Color(0xFFF97316).withValues(alpha: 0.9),
      );
    }

    // Authentic Rear-Chase Player Car Sprite
    if (sprite != null) {
      sprite!.render(
        canvas,
        position: Vector2(-carW * 0.5, -carH * 0.65),
        size: Vector2(carW, carH),
      );
    }

    // Bright Glowing Red Brake-Light Flares when Braking or Study-Paused
    if (game.isBraking || game.studyPaused) {
      final flarePaint = Paint()
        ..color = const Color(0xFFFF1E1E).withValues(alpha: 0.92)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);
      canvas.drawCircle(const Offset(-38, -2), 11, flarePaint);
      canvas.drawCircle(const Offset(38, -2), 11, flarePaint);
      canvas.drawCircle(const Offset(-38, -2), 4.5, Paint()..color = Colors.white);
      canvas.drawCircle(const Offset(38, -2), 4.5, Paint()..color = Colors.white);
    }

    canvas.restore();
  }
}

class _NitroParticles extends Component {
  _NitroParticles({
    required Vector2 origin,
    required this.color,
    this.count = 16,
  }) {
    final rng = math.Random();
    for (var i = 0; i < count; i++) {
      final a = rng.nextDouble() * math.pi * 2;
      final spd = 60 + rng.nextDouble() * 140;
      _items.add((
        pos: origin.clone(),
        vel: Vector2(math.cos(a) * spd, math.sin(a) * spd),
        r: 3 + rng.nextDouble() * 4,
      ));
    }
  }

  final Color color;
  final int count;
  final List<({Vector2 pos, Vector2 vel, double r})> _items = [];
  double _life = 0.5;

  @override
  void update(double dt) {
    _life -= dt;
    if (_life <= 0) {
      removeFromParent();
      return;
    }
    for (final p in _items) {
      p.pos.add(p.vel * dt);
      p.vel.scale(0.93);
    }
  }

  @override
  void render(Canvas canvas) {
    final alpha = (_life / 0.5).clamp(0.0, 1.0);
    final paint = Paint()..color = color.withValues(alpha: alpha);
    for (final p in _items) {
      canvas.drawCircle(Offset(p.pos.x, p.pos.y), p.r * alpha, paint);
    }
  }
}

// =============================================================================
// FLUTTER SCREEN HOSTING TRAFFIC-RACER WORD HIGHWAY
// =============================================================================

class WordHighwayScreen extends ConsumerStatefulWidget {
  const WordHighwayScreen({
    super.key,
    required this.car,
    this.theme = DrivingTheme.desertDay,
    this.npcTraffic = const [],
  });

  final CarModel car;
  final DrivingTheme theme;
  final List<NpcTrafficCar> npcTraffic;

  @override
  ConsumerState<WordHighwayScreen> createState() => _WordHighwayScreenState();
}

class _WordHighwayScreenState extends ConsumerState<WordHighwayScreen> {
  static const int _totalGates = 10;
  static const int _maxHearts = 4;

  late final WordHighwayGame _game;
  late final ConfettiController _confetti;
  final math.Random _rng = math.Random();

  List<VocabWord> _roundWords = [];
  int _gateIndex = 0;
  int _hearts = _maxHearts;
  late int _shields;
  int _combo = 0;
  int _correctCount = 0;
  int _coinsEarned = 0;
  int _speedKmh = 90;
  bool _ended = false;
  bool _won = false;
  bool _isStudyPause = false;
  String? _statusBanner;
  bool _turboReady = false;

  VocabWord? get _currentTarget =>
      _roundWords.isNotEmpty && _gateIndex < _roundWords.length
          ? _roundWords[_gateIndex]
          : null;

  @override
  void initState() {
    super.initState();
    _confetti = ConfettiController(duration: const Duration(seconds: 2));
    _shields = widget.car.shieldHits;
    final isEarlyKids =
        ref.read(activePackProvider).ageMode == AgeMode.earlyKids;

    _game = WordHighwayGame(
      car: widget.car,
      npcCatalog: widget.npcTraffic,
      theme: widget.theme,
      isEarlyKids: isEarlyKids,
      onGateCrossed: _handleGateCrossed,
      onSpeedChanged: (kmh) {
        if (mounted && _speedKmh != kmh) {
          setState(() => _speedKmh = kmh);
        }
      },
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future<void>.delayed(const Duration(milliseconds: 240), () {
        if (mounted) _startRun();
      });
    });
  }

  @override
  void dispose() {
    _game.clearGates();
    _confetti.dispose();
    super.dispose();
  }

  void _startRun() {
    final pack = ref.read(activePackProvider);
    final profile = ref.read(activeProfileProvider);
    final srs = ref.read(srsServiceProvider);
    final pool = pack.activeWords.isNotEmpty ? pack.activeWords : pack.allWords;
    if (pool.isEmpty) return;

    final selected = srs.selectWordsForRound(
      profileId: profile.id,
      pool: pool,
      count: math.min(_totalGates, pool.length),
    );

    setState(() {
      _roundWords = selected;
      _gateIndex = 0;
      _hearts = _maxHearts;
      _shields = widget.car.shieldHits;
      _combo = 0;
      _correctCount = 0;
      _coinsEarned = 0;
      _ended = false;
      _won = false;
      _turboReady = false;
      _isStudyPause = false;
      _statusBanner = null;
    });

    _game.shieldsLeft = _shields;
    _game.speedMultiplier = 1.0;
    AudioService.instance.playCarEngine(widget.car.enginePitchHz);
    _spawnNextGate();
  }

  void _spawnNextGate() {
    final target = _currentTarget;
    if (target == null) return;
    final pack = ref.read(activePackProvider);
    final pool = pack.activeWords.isNotEmpty ? pack.activeWords : pack.allWords;
    final lanes = _game.laneCount;
    final distractors = pool.where((w) => w.id != target.id).toList()
      ..shuffle(_rng);
    final options = [target, ...distractors.take(lanes - 1)]..shuffle(_rng);

    _game.spawnGateRow(target: target, laneOptions: options);
    AudioService.instance.speakWord(target);
  }

  Future<void> _handleGateCrossed(
    VocabWord crossed,
    int chosenLane,
    int correctLane,
    bool isCorrect,
  ) async {
    if (_ended || _currentTarget == null) return;
    final target = _currentTarget!;
    final profile = ref.read(activeProfileProvider);
    final srs = ref.read(srsServiceProvider);
    final pack = ref.read(activePackProvider);

    await srs.recordAnswer(
      profileId: profile.id,
      word: target,
      isCorrect: isCorrect,
    );
    ref.read(srsVersionProvider.notifier).state++;

    if (isCorrect) {
      _combo++;
      _correctCount++;
      final baseCoins = _game.isTurboActive ? 12 : 8;
      final multiplied = (baseCoins * widget.car.coinMultiplier).round();
      _coinsEarned += multiplied;
      _game.speedMultiplier = (1.0 + (_combo * 0.05))
          .clamp(1.0, pack.ageMode == AgeMode.earlyKids ? 1.2 : 1.45);
      _game.triggerSuccessFx();
      AudioService.instance.playCombo(_combo);

      setState(() {
        _turboReady = _combo >= 2;
        _isStudyPause = false;
        _statusBanner = '✅ +$multiplied 🪙 ممتاز! سلسلة $_combo 🔥';
      });
    } else {
      _combo = 0;
      _turboReady = false;
      _game.speedMultiplier = 1.0;

      // Freeze highway for 2.2s study pause + highlight wrong Red & correct Green + replay audio!
      _game.enterWrongStudyPause(
        wrongLane: chosenLane,
        correctLane: correctLane,
      );

      final correctDisplay =
          pack.ageMode == AgeMode.earlyKids && target.visual.isNotEmpty
              ? target.visual
              : target.shortAr;

      if (_shields > 0) {
        _shields--;
        _game.shieldsLeft = _shields;
        _game.triggerCrashFx(shielded: true);
        AudioService.instance.playShield();
        setState(() {
          _isStudyPause = true;
          _statusBanner = '🛡️ درع السيارة حماك! ✅ الإجابة الصحيحة: $correctDisplay';
        });
      } else {
        _hearts--;
        _game.triggerCrashFx(shielded: false);
        AudioService.instance.playWrong();
        setState(() {
          _isStudyPause = true;
          _statusBanner = '❌ خطأ! ✅ الإجابة الصحيحة: $correctDisplay';
        });
      }

      // Replay English pronunciation during the 2.2s study highlight
      Future<void>.delayed(const Duration(milliseconds: 260), () {
        if (mounted) AudioService.instance.speakWord(target);
      });

      await Future<void>.delayed(const Duration(milliseconds: 2200));
      if (!mounted || _ended) return;
      _game.exitStudyPause();
      setState(() => _isStudyPause = false);
    }

    if (_hearts <= 0) {
      await _finishRun(won: false);
      return;
    }

    if (_gateIndex + 1 >= _roundWords.length) {
      await _finishRun(won: true);
      return;
    }

    if (isCorrect) {
      await Future<void>.delayed(const Duration(milliseconds: 650));
      if (!mounted || _ended) return;
    }
    setState(() => _gateIndex++);
    _spawnNextGate();
  }

  Future<void> _finishRun({required bool won}) async {
    _game.exitStudyPause();
    _game.clearGates();
    final bonus = won ? (20 * widget.car.coinMultiplier).round() : 5;
    final totalCoins = _coinsEarned + bonus;
    final totalXp = _correctCount * 6 + (won ? 20 : 5);

    await ref.read(profilesProvider.notifier).awardRewards(
          coins: totalCoins,
          xp: totalXp,
          refillFuelOnRound: false,
        );
    if (won) {
      await ref.read(garageProvider.notifier).addDriverStar();
      AudioService.instance.playVictory();
      _confetti.play();
    }

    if (!mounted) return;
    setState(() {
      _coinsEarned = totalCoins;
      _ended = true;
      _won = won;
    });
  }

  @override
  Widget build(BuildContext context) {
    final target = _currentTarget;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                // 1. Compact Top Telemetry Bar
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
                      Row(
                        children: [
                          for (var i = 0; i < _maxHearts; i++)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 1),
                              child: Icon(
                                i < _hearts
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                size: 20,
                                color: i < _hearts
                                    ? AppColors.coral
                                    : Colors.white30,
                              ),
                            ),
                        ],
                      ),
                      if (_shields > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.ocean,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '🛡️ $_shields',
                            style: AppTheme.arabicText(
                              fontSize: 11.5,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${math.min(_gateIndex + 1, _roundWords.length)}/${_roundWords.length} • $_coinsEarned 🪙',
                          style: AppTheme.arabicText(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: AppColors.sunny,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // 2. Green Highway Overhead Target Sign (Cleanly ABOVE Flame Canvas!)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: _isStudyPause
                            ? const [Color(0xFF15803D), Color(0xFF166534)]
                            : const [Color(0xFF047857), Color(0xFF065F46)],
                      ),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: _isStudyPause ? AppColors.sunny : Colors.white,
                        width: 2.5,
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Expanded(
                              child: EnText(
                                target?.cleanEn ?? 'Ready...',
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.englishText(
                                  fontSize: 25,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Tactile3DButton(
                              color: AppColors.sunny,
                              borderRadius: 12,
                              depth: 3,
                              playSfx: false,
                              padding: const EdgeInsets.all(7),
                              onPressed: target != null
                                  ? () => AudioService.instance.speakWord(target)
                                  : null,
                              child: const Icon(
                                Icons.volume_up_rounded,
                                color: AppColors.woodDark,
                                size: 22,
                              ),
                            ),
                          ],
                        ),
                        if (_statusBanner != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            _statusBanner!,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.arabicText(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w900,
                              color: AppColors.cream,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                // 3. Pseudo-3D Traffic-Racer Flame Canvas + Translucent KM/H HUD + Swipe
                Expanded(
                  child: GestureDetector(
                    onHorizontalDragEnd: (details) {
                      final v = details.primaryVelocity ?? 0;
                      if (v < -140) _game.steerLeft();
                      if (v > 140) _game.steerRight();
                    },
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Stack(
                        children: [
                          GameWidget(game: _game),
                          // Translucent Traffic-Racer KM/H Speedometer + Combo HUD
                          Positioned(
                            top: 8,
                            left: 10,
                            right: 10,
                            child: IgnorePointer(
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.48),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: Colors.white.withValues(alpha: 0.25),
                                      ),
                                    ),
                                    child: Directionality(
                                      textDirection: TextDirection.ltr,
                                      child: Text(
                                        '$_speedKmh KM/H',
                                        style: AppTheme.englishText(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w900,
                                          color: _game.isTurboActive
                                              ? AppColors.sunny
                                              : Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (_combo >= 2)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.orange
                                            .withValues(alpha: 0.88),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        '🔥 x$_combo',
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
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // 4. Tactile 3D Steering, Brake & Turbo Dashboard
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Tactile3DButton(
                            color: AppColors.ocean,
                            borderRadius: 16,
                            depth: 5,
                            playSfx: false,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            onPressed: _game.steerLeft,
                            child: const Icon(
                              Icons.arrow_back_rounded,
                              color: Colors.white,
                              size: 26,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          flex: 3,
                          child: GestureDetector(
                            onTapDown: (_) => _game.setBraking(true),
                            onTapUp: (_) => _game.setBraking(false),
                            onTapCancel: () => _game.setBraking(false),
                            child: Tactile3DButton(
                              color: AppColors.coral,
                              borderRadius: 16,
                              depth: 5,
                              playSfx: false,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              onPressed: () {},
                              child: Text(
                                '🛑 فرامل',
                                style: AppTheme.arabicText(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          flex: 3,
                          child: Tactile3DButton(
                            color: _turboReady
                                ? AppColors.orange
                                : AppColors.slate,
                            gradientColors: _turboReady
                                ? const [Color(0xFFF97316), Color(0xFFDC2626)]
                                : null,
                            borderRadius: 16,
                            depth: 5,
                            playSfx: false,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            onPressed: _turboReady
                                ? () {
                                    _game.activateTurbo();
                                    AudioService.instance
                                        .playCarEngine(widget.car.enginePitchHz);
                                    setState(() => _turboReady = false);
                                  }
                                : () => AudioService.instance
                                    .playCarHorn(widget.car.hornPitchHz),
                            child: Text(
                              _turboReady ? '🔥 تيربو!' : '🎺 بوق',
                              style: AppTheme.arabicText(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          flex: 3,
                          child: Tactile3DButton(
                            color: AppColors.ocean,
                            borderRadius: 16,
                            depth: 5,
                            playSfx: false,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            onPressed: _game.steerRight,
                            child: const Icon(
                              Icons.arrow_forward_rounded,
                              color: Colors.white,
                              size: 26,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            // End-of-Run Celebration Overlay
            if (_ended)
              Positioned.fill(
                child: Container(
                  color: Colors.black.withValues(alpha: 0.72),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(24),
                  child: Tactile3DCard(
                    color: AppColors.cream,
                    rimColor: _won ? AppColors.emerald : AppColors.sunnyDark,
                    borderRadius: 28,
                    depth: 6,
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CarSpriteImage(car: widget.car, height: 92),
                        const SizedBox(height: 10),
                        Text(
                          _won
                              ? 'وصلت لخط النهاية! 🏁'
                              : 'انتهت الجولة — محاولة رائعة!',
                          textAlign: TextAlign.center,
                          style: AppTheme.arabicText(
                            fontSize: 21,
                            fontWeight: FontWeight.w900,
                            color:
                                _won ? AppColors.emeraldDark : AppColors.woodDark,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'البوابات الصحيحة: $_correctCount / ${_roundWords.length}\nربحت $_coinsEarned عملة ذهبية 🪙 (مضاعف ×${widget.car.coinMultiplier})',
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
