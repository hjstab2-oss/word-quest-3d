import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../core/widgets/tactile_3d_button.dart';
import '../data/models/vocab_models.dart';

enum SpeechPlaybackSource {
  mp3,
  tts,
  muted,
  failed,
}

class SpeechPlaybackReport {
  const SpeechPlaybackReport({
    required this.source,
    required this.detail,
  });

  final SpeechPlaybackSource source;
  final String detail;
}

/// Bulletproof Hybrid Audio & Procedural SFX Service:
/// 1. Uses TWO completely independent AudioPlayers with non-colliding Android
///    AudioContext focus (`_sfxPlayer` uses `AndroidAudioFocus.none` so UI pops
///    NEVER steal focus from English speech!).
/// 2. Caches `AssetManifest` once on init and strips leading `assets/` before
///    passing relative paths to `AssetSource(...)`.
/// 3. Falls back seamlessly to offline `flutter_tts` (`en-GB` -> `en-US`).
/// 4. Synthesizes crisp PCM WAV UI sound effects in-memory.
class AudioService {
  AudioService._();
  static final AudioService instance = AudioService._();

  final AudioPlayer _speechPlayer = AudioPlayer(playerId: 'wq_speech');
  final AudioPlayer _sfxPlayer = AudioPlayer(playerId: 'wq_sfx');
  final FlutterTts _tts = FlutterTts();

  bool _initialized = false;
  bool soundEnabled = true;
  int _playbackToken = 0;
  Completer<void>? _activeSpeechCompleter;

  /// Cached set of all bundled asset paths (e.g. `assets/audio/apple.mp3`).
  Set<String> _bundledAssets = const {};

  // Cached synthesized WAV buffers for zero-latency playback
  Uint8List? _popWav;
  Uint8List? _flipWav;
  Uint8List? _wrongWav;
  Uint8List? _fanfareWav;
  Uint8List? _laserWav;
  Uint8List? _impactWav;
  Uint8List? _shieldWav;
  Uint8List? _buildWav;
  final Map<int, Uint8List> _comboWavs = {};
  final Map<int, Uint8List> _hornWavs = {};
  final Map<int, Uint8List> _engineWavs = {};

  /// Strips any leading `assets/` prefix so `audioplayers`'s `AssetSource`
  /// never double-prefixes `assets/assets/...`.
  static String toAssetSourcePath(String assetPath) {
    final trimmed = assetPath.trim();
    if (trimmed.isEmpty) return '';
    final normalized = trimmed.replaceAll('\\', '/');
    if (normalized.startsWith('assets/')) {
      return normalized.replaceFirst(RegExp(r'^assets/'), '');
    }
    if (normalized.startsWith('audio/')) {
      return normalized;
    }
    return 'audio/$normalized';
  }

  /// Normalizes any audio reference to its full manifest key (`assets/audio/...`).
  static String toFullAssetKey(String assetPath) {
    final rel = toAssetSourcePath(assetPath);
    if (rel.isEmpty) return '';
    return 'assets/$rel';
  }

  Future<void> init({bool enabled = true}) async {
    soundEnabled = enabled;
    if (_initialized) return;

    // Hook into Tactile3DButton so regular 3D buttons pop automatically
    globalButtonSfxCallback = playPop;

    // Cache AssetManifest once on startup for instant O(1) MP3 existence checks
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      _bundledAssets = manifest.listAssets().toSet();
    } catch (_) {
      _bundledAssets = const {};
    }

    // Configure independent AudioContexts so SFX NEVER steals focus from speech
    try {
      await _sfxPlayer.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            isSpeakerphoneOn: false,
            stayAwake: false,
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.game,
            audioFocus: AndroidAudioFocus.none,
          ),
        ),
      );
      await _speechPlayer.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            isSpeakerphoneOn: false,
            stayAwake: false,
            contentType: AndroidContentType.speech,
            usageType: AndroidUsageType.media,
            audioFocus: AndroidAudioFocus.gainTransientMayDuck,
          ),
        ),
      );
      await _speechPlayer.setReleaseMode(ReleaseMode.stop);
      await _sfxPlayer.setReleaseMode(ReleaseMode.stop);
      await _speechPlayer.setVolume(1.0);
      await _sfxPlayer.setVolume(0.72);
    } catch (_) {
      // Safe fallback on headless desktop test runners
    }

    // Robust flutter_tts initialization (en-GB with en-US fallback)
    try {
      await _tts.awaitSpeakCompletion(false);
      final gbResult = await _tts.setLanguage('en-GB');
      if (gbResult == 0 || gbResult == false) {
        await _tts.setLanguage('en-US');
      }
      await _tts.setSpeechRate(0.45);
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
    } catch (_) {}

    _prebuildSfx();
    _initialized = true;
  }

  void _prebuildSfx() {
    _popWav = _synthesizeTone(
      startFreq: 520,
      endFreq: 780,
      durationMs: 75,
      volume: 0.32,
    );
    _flipWav = _synthesizeTone(
      startFreq: 340,
      endFreq: 620,
      durationMs: 90,
      volume: 0.28,
    );
    _wrongWav = _synthesizeTone(
      startFreq: 260,
      endFreq: 190,
      durationMs: 180,
      volume: 0.30,
    );
    _fanfareWav = _synthesizeChordSequence([
      (523.25, 110), // C5
      (659.25, 110), // E5
      (783.99, 130), // G5
      (1046.50, 280), // C6
    ]);
    _laserWav = _synthesizeTone(
      startFreq: 1320,
      endFreq: 420,
      durationMs: 120,
      volume: 0.28,
    );
    _impactWav = _synthesizeTone(
      startFreq: 180,
      endFreq: 70,
      durationMs: 170,
      volume: 0.36,
    );
    _shieldWav = _synthesizeTone(
      startFreq: 310,
      endFreq: 480,
      durationMs: 140,
      volume: 0.28,
    );
    _buildWav = _synthesizeChordSequence([
      (587.33, 85),
      (880.00, 95),
      (1174.66, 160),
    ]);

    const notes = [
      523.25,
      587.33,
      659.25,
      783.99,
      880.00,
      1046.50,
      1174.66,
      1318.51,
    ];
    for (var i = 0; i < notes.length; i++) {
      _comboWavs[i] = _synthesizeChordSequence([
        (notes[i], 95),
        (notes[i] * 1.25, 130),
      ]);
    }
  }

  /// Plays a bundled Car Showroom / Driving Arena audio track
  /// (`assets/audio/cars/*.mp3`) via `_speechPlayer` (stripping leading `assets/`)
  /// and falls back cleanly to `flutter_tts`.
  Future<SpeechPlaybackReport> playCarAudio(
    String assetPath,
    String fallbackText, {
    bool forceTts = false,
  }) async {
    return speakText(
      fallbackText,
      audioAsset: assetPath,
      forceTts: forceTts,
    );
  }

  /// Synthesizes & plays a dual-tone car horn ("beep-beep!") pitched to [pitchHz].
  Future<void> playCarHorn(int pitchHz) async {
    if (!soundEnabled) return;
    final key = pitchHz.clamp(220, 720);
    final wav = _hornWavs.putIfAbsent(key, () => _synthesizeCarHorn(key));
    await _playSfxBytes(wav);
  }

  /// Synthesizes & plays a per-car engine rev (or futuristic EV hum for high pitch).
  Future<void> playCarEngine(int pitchHz) async {
    if (!soundEnabled) return;
    final key = pitchHz.clamp(65, 320);
    final wav = _engineWavs.putIfAbsent(key, () => _synthesizeCarEngine(key));
    await _playSfxBytes(wav);
  }

  /// Plays a bundled Speaking Stage track (e.g. `assets/audio/speaking/ch1_l1_c01.mp3`)
  /// via `_speechPlayer` (stripping any leading `assets/` prefix) and falls back
  /// smoothly to `flutter_tts` when the file is missing or when [forceTts] is true
  /// (such as personalized Speaking Cards with the child's real name/school/city).
  Future<SpeechPlaybackReport> playSpeakingTrack(
    String assetPath,
    String fallbackText, {
    bool forceTts = false,
  }) async {
    return speakText(
      fallbackText,
      audioAsset: assetPath,
      forceTts: forceTts,
    );
  }

  /// Plays a Speaking Stage track and waits until playback completes or
  /// [stopSpeaking] is called. Useful for sequential Listen / Role-Play turns.
  Future<SpeechPlaybackReport> playSpeakingTrackAndWait(
    String assetPath,
    String fallbackText, {
    bool forceTts = false,
  }) async {
    final token = ++_playbackToken;
    _completePendingWait();

    if (!soundEnabled) {
      return const SpeechPlaybackReport(
        source: SpeechPlaybackSource.muted,
        detail: 'الصوت مكتوم حالياً من الإعدادات',
      );
    }

    final cleanAsset = assetPath.trim();
    if (!forceTts && cleanAsset.isNotEmpty) {
      final fullKey = toFullAssetKey(cleanAsset);
      final relPath = toAssetSourcePath(cleanAsset);
      final exists = await _assetExists(fullKey);
      if (exists && relPath.isNotEmpty) {
        try {
          final completer = Completer<void>();
          _activeSpeechCompleter = completer;
          late final StreamSubscription<void> sub;
          sub = _speechPlayer.onPlayerComplete.listen((_) {
            if (!completer.isCompleted) {
              completer.complete();
            }
          });
          await _tts.stop();
          await _speechPlayer.stop();
          if (token != _playbackToken) {
            await sub.cancel();
            return SpeechPlaybackReport(
              source: SpeechPlaybackSource.mp3,
              detail: 'تم الإيقاف ($relPath)',
            );
          }
          await _speechPlayer.play(AssetSource(relPath), volume: 1.0);
          await completer.future.timeout(
            const Duration(seconds: 20),
            onTimeout: () {},
          );
          await sub.cancel();
          return SpeechPlaybackReport(
            source: SpeechPlaybackSource.mp3,
            detail: 'MP3 المدمج ($relPath)',
          );
        } catch (_) {
          // Fall through cleanly to TTS
        }
      }
    }

    // Fallback: flutter_tts
    final report = await speakText(
      fallbackText,
      audioAsset: '',
      forceTts: true,
    );
    if (report.source == SpeechPlaybackSource.tts && token == _playbackToken) {
      final wordCount =
          fallbackText.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
      final estimatedMs = (wordCount * 420 + 700).clamp(1100, 12000);
      final completer = Completer<void>();
      _activeSpeechCompleter = completer;
      final timer = Timer(Duration(milliseconds: estimatedMs), () {
        if (!completer.isCompleted) completer.complete();
      });
      await completer.future;
      timer.cancel();
    }
    return report;
  }

  /// Stops any active speech playback (MP3 or TTS) and releases any waiter.
  Future<void> stopSpeaking() async {
    _playbackToken++;
    _completePendingWait();
    try {
      await _speechPlayer.stop();
    } catch (_) {}
    try {
      await _tts.stop();
    } catch (_) {}
  }

  void _completePendingWait() {
    final c = _activeSpeechCompleter;
    _activeSpeechCompleter = null;
    if (c != null && !c.isCompleted) {
      c.complete();
    }
  }

  /// Pronounces a [VocabWord] using bundled MP3 first, falling back to TTS.
  Future<SpeechPlaybackReport> speakWord(VocabWord word) async {
    return speakText(
      word.ttsText.isNotEmpty ? word.ttsText : word.cleanEn,
      audioAsset: word.audio,
    );
  }

  /// Plays [audioAsset] (e.g. `assets/audio/apple.mp3`) if present in the
  /// cached AssetManifest, stripping leading `assets/` for `AssetSource`,
  /// otherwise falls back cleanly to `flutter_tts`.
  Future<SpeechPlaybackReport> speakText(
    String text, {
    String? audioAsset,
    bool forceTts = false,
  }) async {
    if (!soundEnabled) {
      return const SpeechPlaybackReport(
        source: SpeechPlaybackSource.muted,
        detail: 'الصوت مكتوم حالياً من الإعدادات',
      );
    }

    final cleanAsset = (audioAsset ?? '').trim();
    if (!forceTts && cleanAsset.isNotEmpty) {
      final fullKey = toFullAssetKey(cleanAsset);
      final relPath = toAssetSourcePath(cleanAsset);
      final exists = await _assetExists(fullKey);
      if (exists && relPath.isNotEmpty) {
        try {
          await _tts.stop();
          await _speechPlayer.stop();
          await _speechPlayer.play(AssetSource(relPath), volume: 1.0);
          return SpeechPlaybackReport(
            source: SpeechPlaybackSource.mp3,
            detail: 'MP3 المدمج ($relPath)',
          );
        } catch (_) {
          // Fall through cleanly to TTS
        }
      }
    }

    // Fallback: flutter_tts for newly added custom words or missing MP3
    try {
      await _speechPlayer.stop();
      await _tts.stop();
      await _tts.speak(text);
      return SpeechPlaybackReport(
        source: SpeechPlaybackSource.tts,
        detail: 'محرك النطق النظامي TTS ("$text")',
      );
    } catch (e) {
      return SpeechPlaybackReport(
        source: SpeechPlaybackSource.failed,
        detail: 'تعذر تشغيل النطق: $e',
      );
    }
  }

  Future<bool> _assetExists(String fullAssetPath) async {
    if (_bundledAssets.isNotEmpty) {
      return _bundledAssets.contains(fullAssetPath);
    }
    try {
      await rootBundle.load(fullAssetPath);
      return true;
    } catch (_) {
      return false;
    }
  }

  // -------------------- UI & GAME SFX --------------------

  Future<void> playPop() async {
    if (!soundEnabled || _popWav == null) return;
    await _playSfxBytes(_popWav!);
  }

  Future<void> playCardFlip() async {
    if (!soundEnabled || _flipWav == null) return;
    await _playSfxBytes(_flipWav!);
  }

  Future<void> playWrong() async {
    if (!soundEnabled || _wrongWav == null) return;
    await _playSfxBytes(_wrongWav!);
  }

  Future<void> playCombo(int streak) async {
    if (!soundEnabled) return;
    final idx = (streak - 1).clamp(0, _comboWavs.length - 1);
    final wav = _comboWavs[idx];
    if (wav != null) {
      await _playSfxBytes(wav);
    }
  }

  Future<void> playVictory() async {
    if (!soundEnabled || _fanfareWav == null) return;
    await _playSfxBytes(_fanfareWav!);
  }

  Future<void> playLaser() async {
    if (!soundEnabled || _laserWav == null) return;
    await _playSfxBytes(_laserWav!);
  }

  Future<void> playImpact() async {
    if (!soundEnabled || _impactWav == null) return;
    await _playSfxBytes(_impactWav!);
  }

  Future<void> playShield() async {
    if (!soundEnabled || _shieldWav == null) return;
    await _playSfxBytes(_shieldWav!);
  }

  Future<void> playBuild() async {
    if (!soundEnabled || _buildWav == null) return;
    await _playSfxBytes(_buildWav!);
  }

  Future<void> _playSfxBytes(Uint8List bytes) async {
    try {
      await _sfxPlayer.stop();
      await _sfxPlayer.play(BytesSource(bytes), volume: 0.72);
    } catch (_) {}
  }

  // -------------------- PURE DART WAV SYNTHESIZER --------------------

  static Uint8List _synthesizeTone({
    required double startFreq,
    required double endFreq,
    required int durationMs,
    double volume = 0.35,
  }) {
    const sampleRate = 22050;
    final sampleCount = (sampleRate * durationMs / 1000).round();
    final samples = Int16List(sampleCount);

    double phase = 0;
    for (var i = 0; i < sampleCount; i++) {
      final t = i / sampleCount;
      final freq = startFreq + (endFreq - startFreq) * t;
      phase += 2 * math.pi * freq / sampleRate;

      final attack = t < 0.08 ? t / 0.08 : 1.0;
      final decay = math.pow(1.0 - t, 1.4).toDouble();
      final env = attack * decay;
      final val = math.sin(phase) * volume * env;
      samples[i] = (val * 32767).round().clamp(-32768, 32767);
    }
    return _encodePcm16Wav(samples, sampleRate);
  }

  static Uint8List _synthesizeChordSequence(List<(double freq, int ms)> notes) {
    const sampleRate = 22050;
    final totalSamples = notes.fold<int>(
      0,
      (sum, n) => sum + (sampleRate * n.$2 / 1000).round(),
    );
    final samples = Int16List(totalSamples);

    int offset = 0;
    for (final note in notes) {
      final count = (sampleRate * note.$2 / 1000).round();
      for (var i = 0; i < count; i++) {
        final t = i / count;
        final attack = t < 0.06 ? t / 0.06 : 1.0;
        final decay = math.pow(1.0 - t, 1.15).toDouble();
        final env = attack * decay;
        final phase = 2 * math.pi * note.$1 * i / sampleRate;
        final wave = (0.78 * math.sin(phase) + 0.22 * math.sin(phase * 2));
        samples[offset + i] =
            (wave * 0.36 * env * 32767).round().clamp(-32768, 32767);
      }
      offset += count;
    }
    return _encodePcm16Wav(samples, sampleRate);
  }

  /// Dual-tone brassy double-honk ("beep-beep!") customized by [pitchHz].
  static Uint8List _synthesizeCarHorn(int pitchHz) {
    const sampleRate = 22050;
    const totalMs = 340;
    final sampleCount = (sampleRate * totalMs / 1000).round();
    final samples = Int16List(sampleCount);
    final f1 = pitchHz.toDouble();
    final f2 = pitchHz * 1.25; // classic dual-tone major third horn

    for (var i = 0; i < sampleCount; i++) {
      final tMs = (i * 1000.0) / sampleRate;
      double env = 0.0;
      if (tMs < 130) {
        final local = tMs / 130.0;
        env = (local < 0.12 ? local / 0.12 : 1.0) *
            (local > 0.82 ? (1.0 - local) / 0.18 : 1.0);
      } else if (tMs >= 175 && tMs <= 330) {
        final local = (tMs - 175.0) / 155.0;
        env = (local < 0.12 ? local / 0.12 : 1.0) *
            (local > 0.80 ? (1.0 - local) / 0.20 : 1.0);
      }

      if (env > 0) {
        final t = i / sampleRate;
        final w1 = math.sin(2 * math.pi * f1 * t) +
            0.42 * math.sin(2 * math.pi * f1 * 2 * t) +
            0.18 * math.sin(2 * math.pi * f1 * 3 * t);
        final w2 = math.sin(2 * math.pi * f2 * t) +
            0.35 * math.sin(2 * math.pi * f2 * 2 * t);
        final val = ((w1 * 0.6 + w2 * 0.4) * 0.28 * env).clamp(-0.95, 0.95);
        samples[i] = (val * 32767).round().clamp(-32768, 32767);
      }
    }
    return _encodePcm16Wav(samples, sampleRate);
  }

  /// Engine rev rumble (or smooth electric sci-fi whoosh for EVs >= 220 Hz).
  static Uint8List _synthesizeCarEngine(int pitchHz) {
    const sampleRate = 22050;
    const totalMs = 520;
    final sampleCount = (sampleRate * totalMs / 1000).round();
    final samples = Int16List(sampleCount);
    final isElectric = pitchHz >= 220;
    double phase = 0;

    for (var i = 0; i < sampleCount; i++) {
      final u = i / sampleCount;
      // Rise smoothly to peak rev at 45%, then settle back toward idle
      final revFactor = u < 0.45
          ? 1.0 + (u / 0.45) * 0.55
          : 1.55 - ((u - 0.45) / 0.55) * 0.42;
      final freq = pitchHz * revFactor;
      phase += 2 * math.pi * freq / sampleRate;

      final attack = u < 0.08 ? u / 0.08 : 1.0;
      final release = u > 0.78 ? (1.0 - u) / 0.22 : 1.0;
      final env = attack * release;

      final double wave;
      if (isElectric) {
        wave = 0.65 * math.sin(phase) +
            0.25 * math.sin(phase * 1.5) +
            0.10 * math.sin(phase * 3.0);
      } else {
        // Warm combustion rumble using fundamental + sub-harmonic + overtones
        wave = 0.52 * math.sin(phase) +
            0.28 * math.sin(phase * 2.0) +
            0.15 * math.sin(phase * 3.0) +
            0.12 * math.sin(phase * 0.5);
      }

      final val = (wave * 0.34 * env).clamp(-0.95, 0.95);
      samples[i] = (val * 32767).round().clamp(-32768, 32767);
    }
    return _encodePcm16Wav(samples, sampleRate);
  }

  static Uint8List _encodePcm16Wav(Int16List samples, int sampleRate) {
    final dataLength = samples.length * 2;
    final byteData = ByteData(44 + dataLength);

    void writeAscii(int offset, String s) {
      for (var i = 0; i < s.length; i++) {
        byteData.setUint8(offset + i, s.codeUnitAt(i));
      }
    }

    writeAscii(0, 'RIFF');
    byteData.setUint32(4, 36 + dataLength, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    byteData.setUint32(16, 16, Endian.little);
    byteData.setUint16(20, 1, Endian.little);
    byteData.setUint16(22, 1, Endian.little);
    byteData.setUint32(24, sampleRate, Endian.little);
    byteData.setUint32(28, sampleRate * 2, Endian.little);
    byteData.setUint16(32, 2, Endian.little);
    byteData.setUint16(34, 16, Endian.little);
    writeAscii(36, 'data');
    byteData.setUint32(40, dataLength, Endian.little);

    for (var i = 0; i < samples.length; i++) {
      byteData.setInt16(44 + i * 2, samples[i], Endian.little);
    }

    return byteData.buffer.asUint8List();
  }
}
