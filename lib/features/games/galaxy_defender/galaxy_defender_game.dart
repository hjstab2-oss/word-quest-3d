import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/app_assets.dart';
import '../../../data/models/vocab_models.dart';

typedef MeteorHitCallback = void Function(VocabWord tappedWord, bool isCorrect);
typedef MeteorMissedCallback = void Function();

/// High-FPS Flame scene for Game 3 — مدافع المجرة (Galaxy Defender)
/// powered by production 3D WebP sprites (`spaceship.webp`, `meteor_*.webp`).
class GalaxyDefenderGame extends FlameGame {
  GalaxyDefenderGame({
    required this.onMeteorTapped,
    required this.onWaveMissed,
    required this.isEarlyKids,
  });

  final MeteorHitCallback onMeteorTapped;
  final MeteorMissedCallback onWaveMissed;
  final bool isEarlyKids;

  bool isFastMode = false;
  bool studyPaused = false;
  bool _waveActive = false;
  String? _targetWordId;

  late _StarfieldComponent _starfield;
  late _SpaceshipComponent _ship;

  late Sprite _spaceshipSprite;
  late List<Sprite> _meteorSprites;
  late Sprite _bossMeteorSprite;
  late Sprite _explodeSprite;

  final List<_MeteorComponent> _activeMeteors = [];
  final math.Random _rng = math.Random();

  @override
  Color backgroundColor() => const Color(0xFF070B1E);

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    // Allow loading full `assets/images/3d/*.webp` paths directly
    images.prefix = '';

    _spaceshipSprite = await Sprite.load(AppAssets.spaceship, images: images);
    _meteorSprites = [
      await Sprite.load(AppAssets.meteorRock, images: images),
      await Sprite.load(AppAssets.meteorFire, images: images),
      await Sprite.load(AppAssets.meteorIce, images: images),
    ];
    _bossMeteorSprite = await Sprite.load(AppAssets.meteorGold, images: images);
    _explodeSprite = await Sprite.load(AppAssets.meteorExplode, images: images);

    _starfield = _StarfieldComponent();
    _ship = _SpaceshipComponent(sprite: _spaceshipSprite);
    await add(_starfield);
    await add(_ship);
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    if (isLoaded) {
      _ship.position = Vector2(size.x * 0.5, size.y - 82);
    }
  }

  /// Spawns a new descending wave of 3D meteors in distinct non-overlapping
  /// horizontal lanes with >= 54px edge margins.
  void spawnWave({
    required VocabWord target,
    required List<VocabWord> options,
    bool isBossWave = false,
  }) {
    if (!isLoaded) return;
    clearMeteors();
    _targetWordId = target.id;
    _waveActive = true;

    final count = options.length;
    if (count == 0 || size.x <= 0) return;

    const double edgeMargin = 56.0;
    final usableWidth = math.max(120.0, size.x - edgeMargin * 2);
    final laneStep = count > 1 ? usableWidth / (count - 1) : 0.0;
    final baseSpeed = isEarlyKids
        ? (isFastMode ? 58.0 : 38.0)
        : (isFastMode ? 90.0 : 58.0);

    for (var i = 0; i < count; i++) {
      final word = options[i];
      final x = count == 1 ? size.x * 0.5 : edgeMargin + laneStep * i;
      // Spawn cleanly inside the top of the dedicated playfield (0% HUD overlap)
      final startY = 46.0 + (i.isEven ? 0.0 : 34.0) + _rng.nextDouble() * 14.0;
      final isCorrect = word.id == target.id;
      final isBoss = isBossWave && isCorrect;
      final sprite = isBoss
          ? _bossMeteorSprite
          : _meteorSprites[(i + _rng.nextInt(_meteorSprites.length)) %
              _meteorSprites.length];

      final meteor = _MeteorComponent(
        word: word,
        sprite: sprite,
        isCorrect: isCorrect,
        isBoss: isBoss,
        isEarlyKids: isEarlyKids,
        speed: baseSpeed * (0.92 + _rng.nextDouble() * 0.16),
        onTapped: _handleMeteorTap,
        position: Vector2(x, startY),
      );
      _activeMeteors.add(meteor);
      add(meteor);
    }
  }

  void clearMeteors() {
    _waveActive = false;
    for (final m in _activeMeteors) {
      if (m.isMounted) m.removeFromParent();
    }
    _activeMeteors.clear();
  }

  void _handleMeteorTap(_MeteorComponent meteor) {
    if (!_waveActive || studyPaused) return;

    // Aim spaceship nose smoothly toward the tapped meteor
    final dx = meteor.position.x - _ship.position.x;
    final dy = meteor.position.y - _ship.position.y;
    final aimAngle = math.atan2(dx, -dy).clamp(-0.68, 0.68);
    _ship.aimAt(aimAngle);

    if (meteor.isCorrect) {
      _waveActive = false;
      add(
        _LaserBeamComponent(
          start: _ship.position + Vector2(math.sin(aimAngle) * 34, -36),
          end: meteor.position.clone(),
          isBossHit: meteor.isBoss,
        ),
      );
      // Brief 3D explosion sprite flash + glowing particle shards
      add(
        _ExplosionFlashComponent(
          sprite: _explodeSprite,
          position: meteor.position.clone(),
          isBoss: meteor.isBoss,
        ),
      );
      add(
        _ExplosionParticles(
          origin: meteor.position.clone(),
          color: meteor.isBoss
              ? const Color(0xFFFACC15)
              : const Color(0xFF22D3EE),
          count: meteor.isBoss ? 28 : 18,
        ),
      );
      meteor.removeFromParent();
      _activeMeteors.remove(meteor);
      for (final other in List<_MeteorComponent>.from(_activeMeteors)) {
        if (other.isMounted) other.removeFromParent();
      }
      _activeMeteors.clear();
      onMeteorTapped(meteor.word, true);
    } else {
      studyPaused = true;
      add(_ShieldRippleComponent(origin: meteor.position.clone()));
      meteor.markWrong();
      for (final m in _activeMeteors) {
        if (m.word.id == _targetWordId) {
          m.highlightAsHint();
        }
      }
      onMeteorTapped(meteor.word, false);
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (!_waveActive || studyPaused) return;

    final dangerY = size.y - 112;
    for (final m in List<_MeteorComponent>.from(_activeMeteors)) {
      if (m.isCorrect && m.position.y >= dangerY) {
        _waveActive = false;
        clearMeteors();
        onWaveMissed();
        break;
      }
    }
  }
}

class _StarfieldComponent extends Component
    with HasGameReference<GalaxyDefenderGame> {
  final math.Random _rng = math.Random(42);
  final List<({double x, double y, double r, double speed, double phase})>
      _stars = [];
  double _time = 0;

  @override
  Future<void> onLoad() async {
    for (var i = 0; i < 75; i++) {
      final layer = i % 3;
      _stars.add((
        x: _rng.nextDouble(),
        y: _rng.nextDouble(),
        r: 1.0 + layer * 0.85,
        speed: 0.015 + layer * 0.022,
        phase: _rng.nextDouble() * math.pi * 2,
      ));
    }
  }

  @override
  void update(double dt) {
    _time += dt;
  }

  @override
  void render(Canvas canvas) {
    final s = game.size;
    // Soft nebula glows
    canvas.drawCircle(
      Offset(s.x * 0.22, s.y * 0.26),
      s.x * 0.42,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF7C3AED).withValues(alpha: 0.24),
            Colors.transparent,
          ],
        ).createShader(
          Rect.fromCircle(
            center: Offset(s.x * 0.22, s.y * 0.26),
            radius: s.x * 0.42,
          ),
        ),
    );
    canvas.drawCircle(
      Offset(s.x * 0.80, s.y * 0.56),
      s.x * 0.45,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF0EA5E9).withValues(alpha: 0.22),
            Colors.transparent,
          ],
        ).createShader(
          Rect.fromCircle(
            center: Offset(s.x * 0.80, s.y * 0.56),
            radius: s.x * 0.45,
          ),
        ),
    );

    // Parallax twinkling stars
    for (final st in _stars) {
      final yFrac = (st.y + _time * st.speed) % 1.0;
      final twinkle = 0.45 + 0.55 * math.sin(_time * 2.8 + st.phase);
      canvas.drawCircle(
        Offset(st.x * s.x, yFrac * s.y),
        st.r,
        Paint()..color = Colors.white.withValues(alpha: twinkle),
      );
    }
  }
}

/// Renders `spaceship.webp` calibrated so its nose cleanly faces UP toward
/// incoming meteors (`_baseNoseUpRotation` corrects the 3/4 bottom-left source
/// orientation) and smoothly tilts toward tapped meteors.
class _SpaceshipComponent extends PositionComponent {
  _SpaceshipComponent({required this.sprite})
      : super(anchor: Anchor.center, size: Vector2(96, 96));

  final Sprite sprite;

  /// `spaceship.webp` nose points diagonally bottom-left (~145 deg CW from +X).
  /// Rotating +2.15 rad (~123 deg CW) aligns the nose straight UP (270 deg)
  /// with thrusters firing straight DOWN!
  static const double _baseNoseUpRotation = 2.15;

  double _currentAim = 0;
  double _targetAim = 0;
  double _flameTimer = 0;

  void aimAt(double rad) {
    _targetAim = rad;
  }

  @override
  void update(double dt) {
    super.update(dt);
    _flameTimer += dt;
    _currentAim += (_targetAim - _currentAim) * math.min(1.0, dt * 14);
    _targetAim *= math.pow(0.20, dt).toDouble();
  }

  @override
  void render(Canvas canvas) {
    final cx = size.x * 0.5;
    final cy = size.y * 0.5;

    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(_currentAim);

    // Subtle animated thruster glow behind the calibrated ship tail (downward)
    final flameLen = 14 + math.sin(_flameTimer * 28) * 5;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(0, 34 + flameLen * 0.4),
        width: 24,
        height: 18 + flameLen,
      ),
      Paint()
        ..color = const Color(0xFF38BDF8).withValues(alpha: 0.42)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    // Rotate sprite by calibrated base angle so nose faces straight UP
    canvas.rotate(_baseNoseUpRotation);
    sprite.render(
      canvas,
      position: Vector2(-size.x * 0.5, -size.y * 0.5),
      size: size,
    );
    canvas.restore();
  }
}

class _MeteorComponent extends PositionComponent
    with TapCallbacks, HasGameReference<GalaxyDefenderGame> {
  _MeteorComponent({
    required this.word,
    required this.sprite,
    required this.isCorrect,
    required this.isBoss,
    required this.isEarlyKids,
    required this.speed,
    required this.onTapped,
    required super.position,
  }) : super(
          anchor: Anchor.center,
          size: isBoss ? Vector2(124, 118) : Vector2(104, 100),
        );

  final VocabWord word;
  final Sprite sprite;
  final bool isCorrect;
  final bool isBoss;
  final bool isEarlyKids;
  final double speed;
  final void Function(_MeteorComponent) onTapped;

  bool _highlighted = false;
  bool _wrongHit = false;
  double _wobble = 0;

  void highlightAsHint() => _highlighted = true;
  void markWrong() => _wrongHit = true;

  /// Enlarge tap hitbox by +12px in every direction for small fingers.
  @override
  bool containsLocalPoint(Vector2 point) {
    return point.x >= -12 &&
        point.x <= size.x + 12 &&
        point.y >= -12 &&
        point.y <= size.y + 12;
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (game.studyPaused) return;
    _wobble += dt;
    position.y += speed * (game.isFastMode ? 1.25 : 1.0) * dt;
    // Gentle wobble that stays safely inside its horizontal lane
    position.x += math.sin(_wobble * 2.0) * 5 * dt;
  }

  @override
  void onTapDown(TapDownEvent event) {
    onTapped(this);
  }

  @override
  void render(Canvas canvas) {
    final cx = size.x * 0.5;
    final cy = size.y * 0.46;

    if (_highlighted || isBoss) {
      canvas.drawCircle(
        Offset(cx, cy),
        size.x * 0.46,
        Paint()
          ..color = (isBoss ? const Color(0xFFFACC15) : const Color(0xFF4ADE80))
              .withValues(alpha: 0.55)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      );
    }

    canvas.save();
    if (_wrongHit) {
      canvas.saveLayer(
        Rect.fromLTWH(0, 0, size.x, size.y),
        Paint()..color = Colors.white.withValues(alpha: 0.45),
      );
    }
    sprite.render(
      canvas,
      position: Vector2(6, 0),
      size: Vector2(size.x - 12, size.y - 12),
    );
    if (_wrongHit) {
      canvas.restore();
    }
    canvas.restore();

    final visualSymbol = word.visual.trim();
    final bool useVisualBadge =
        isEarlyKids && visualSymbol.isNotEmpty && !visualSymbol.contains('/');

    if (useVisualBadge) {
      // Visual-First early_kids glossy circular badge (42px emoji, NO Arabic text!)
      final badgeCenter = Offset(cx, cy + 4);
      const badgeRadius = 31.0;
      canvas.drawCircle(
        badgeCenter,
        badgeRadius,
        Paint()
          ..color = _highlighted
              ? const Color(0xFFDCFCE7)
              : const Color(0xFFFFFBEB).withValues(alpha: 0.94),
      );
      canvas.drawCircle(
        badgeCenter,
        badgeRadius,
        Paint()
          ..color = _highlighted
              ? const Color(0xFF22C55E)
              : (isBoss ? const Color(0xFFFACC15) : Colors.white)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6,
      );

      final tp = TextPainter(
        text: TextSpan(
          text: visualSymbol,
          style: const TextStyle(fontSize: 40, height: 1.05),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout();
      tp.paint(
        canvas,
        Offset(badgeCenter.dx - tp.width / 2, badgeCenter.dy - tp.height / 2),
      );
      return;
    }

    // Standard mode: High-contrast Arabic Meaning Pill
    final labelText = _highlighted
        ? '✅ ${word.shortAr}'
        : (_wrongHit
            ? '❌ ${word.shortAr}'
            : (isBoss ? '👑 ${word.shortAr}' : word.shortAr));
    final tp = TextPainter(
      text: TextSpan(
        text: labelText,
        style: TextStyle(
          color: Colors.white,
          fontSize: isBoss ? 15.5 : 14,
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.center,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: size.x - 10);

    final pillW = math.max(tp.width + 16, 62.0);
    final pillH = tp.height + 8;
    final pillRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx, size.y - pillH * 0.5 - 2),
        width: pillW,
        height: pillH,
      ),
      const Radius.circular(14),
    );

    canvas.drawRRect(
      pillRect,
      Paint()
        ..color = _highlighted
            ? const Color(0xFF15803D).withValues(alpha: 0.96)
            : (_wrongHit
                ? const Color(0xFFDC2626).withValues(alpha: 0.95)
                : (isBoss
                    ? const Color(0xFF9A3412).withValues(alpha: 0.94)
                    : const Color(0xFF0F172A).withValues(alpha: 0.90))),
    );
    canvas.drawRRect(
      pillRect,
      Paint()
        ..color = _highlighted
            ? const Color(0xFF4ADE80)
            : (isBoss ? const Color(0xFFFACC15) : Colors.white70)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    tp.paint(
      canvas,
      Offset(
        cx - tp.width / 2,
        size.y - pillH - 2 + (pillH - tp.height) / 2,
      ),
    );
  }
}

class _ExplosionFlashComponent extends PositionComponent {
  _ExplosionFlashComponent({
    required this.sprite,
    required super.position,
    this.isBoss = false,
  }) : super(
          anchor: Anchor.center,
          size: isBoss ? Vector2(148, 148) : Vector2(114, 114),
        );

  final Sprite sprite;
  final bool isBoss;
  double _life = 0.28;

  @override
  void update(double dt) {
    _life -= dt;
    if (_life <= 0) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final t = (_life / 0.28).clamp(0.0, 1.0);
    final scale = 0.85 + (1.0 - t) * 0.55;
    canvas.save();
    canvas.translate(size.x * 0.5, size.y * 0.5);
    canvas.scale(scale);
    sprite.render(
      canvas,
      position: Vector2(-size.x * 0.5, -size.y * 0.5),
      size: size,
      overridePaint: Paint()..color = Colors.white.withValues(alpha: t),
    );
    canvas.restore();
  }
}

class _LaserBeamComponent extends Component {
  _LaserBeamComponent({
    required this.start,
    required this.end,
    this.isBossHit = false,
  });

  final Vector2 start;
  final Vector2 end;
  final bool isBossHit;
  double _life = 0.22;

  @override
  void update(double dt) {
    _life -= dt;
    if (_life <= 0) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final alpha = (_life / 0.22).clamp(0.0, 1.0);
    final color = isBossHit ? const Color(0xFFFACC15) : const Color(0xFF22D3EE);
    canvas.drawLine(
      Offset(start.x, start.y),
      Offset(end.x, end.y),
      Paint()
        ..color = color.withValues(alpha: alpha * 0.7)
        ..strokeWidth = isBossHit ? 14 : 9
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawLine(
      Offset(start.x, start.y),
      Offset(end.x, end.y),
      Paint()
        ..color = Colors.white.withValues(alpha: alpha)
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      Offset(start.x, start.y),
      12 * alpha,
      Paint()..color = Colors.white.withValues(alpha: alpha * 0.85),
    );
  }
}

class _ExplosionParticles extends Component {
  _ExplosionParticles({
    required Vector2 origin,
    required this.color,
    this.count = 18,
  }) {
    final rng = math.Random();
    for (var i = 0; i < count; i++) {
      final a = rng.nextDouble() * math.pi * 2;
      final spd = 65 + rng.nextDouble() * 140;
      _particles.add(
        _Shard(
          pos: origin.clone(),
          vel: Vector2(math.cos(a) * spd, math.sin(a) * spd),
          radius: 3 + rng.nextDouble() * 4.5,
        ),
      );
    }
  }

  final Color color;
  final int count;
  final List<_Shard> _particles = [];
  double _life = 0.55;

  @override
  void update(double dt) {
    _life -= dt;
    if (_life <= 0) {
      removeFromParent();
      return;
    }
    for (final p in _particles) {
      p.pos.add(p.vel * dt);
      p.vel.scale(0.94);
    }
  }

  @override
  void render(Canvas canvas) {
    final alpha = (_life / 0.55).clamp(0.0, 1.0);
    final paint = Paint()..color = color.withValues(alpha: alpha);
    for (final p in _particles) {
      canvas.drawCircle(Offset(p.pos.x, p.pos.y), p.radius * alpha, paint);
    }
  }
}

class _Shard {
  _Shard({required this.pos, required this.vel, required this.radius});
  final Vector2 pos;
  Vector2 vel;
  final double radius;
}

class _ShieldRippleComponent extends Component {
  _ShieldRippleComponent({required this.origin});
  final Vector2 origin;
  double _life = 0.35;

  @override
  void update(double dt) {
    _life -= dt;
    if (_life <= 0) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final t = 1.0 - (_life / 0.35).clamp(0.0, 1.0);
    canvas.drawCircle(
      Offset(origin.x, origin.y),
      20 + t * 44,
      Paint()
        ..color = const Color(0xFFF43F5E).withValues(alpha: (1 - t) * 0.8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
  }
}
