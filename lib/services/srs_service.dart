import 'dart:math';

import '../data/models/profile_models.dart';
import '../data/models/vocab_models.dart';
import '../data/repositories/local_storage_service.dart';

class UnitAnalytics {
  const UnitAnalytics({
    required this.unit,
    required this.masteredCount,
    required this.learningCount,
    required this.newCount,
    required this.accuracy,
    required this.attempts,
  });

  final VocabUnit unit;
  final int masteredCount;
  final int learningCount;
  final int newCount;
  final double accuracy;
  final int attempts;
}

class PackAnalytics {
  const PackAnalytics({
    required this.totalWords,
    required this.masteredCount,
    required this.learningCount,
    required this.newCount,
    required this.overallAccuracy,
    required this.toughestWords,
    required this.unitStats,
  });

  final int totalWords;
  final int masteredCount;
  final int learningCount;
  final int newCount;
  final double overallAccuracy;
  final List<({VocabWord word, WordSrsRecord record})> toughestWords;
  final List<UnitAnalytics> unitStats;
}

/// Smart Spaced-Repetition System (SRS) Engine shared across all 5 games.
/// Tracks per-profile mastery (`newWord`, `learning`, `mastered`), enforces
/// cooldown intervals & per-session exclusion windows so the same word never
/// repeats back-to-back, and powers the "مراجعة الأخطاء" deck.
class SrsService {
  SrsService(this._storage, {Random? random}) : _rng = random ?? Random();

  final LocalStorageService _storage;
  final Random _rng;

  WordSrsRecord getRecord(String profileId, VocabWord word) {
    return _storage.getSrsRecord(profileId, word.id) ??
        WordSrsRecord(
          wordId: word.id,
          packId: word.packId,
          unitId: word.unitId,
        );
  }

  /// Updates SRS mastery for [word] under [profileId].
  /// Learning-First Leitner Boxes:
  /// - Wrong answer -> resets `box = 0`, increments `wrongCount`, sets
  ///   `nextReviewMs = now + 20s` so it re-enters after 2–3 other words.
  /// - Correct answer -> advances `box` with wide intervals:
  ///   Box 1: +4h, Box 2: +24h, Box 3: +3d, Box 4: +7d, Box 5+: +21d.
  Future<WordSrsRecord> recordAnswer({
    required String profileId,
    required VocabWord word,
    required bool isCorrect,
    int? nowMs,
  }) async {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final current = getRecord(profileId, word);

    late WordSrsRecord updated;
    if (isCorrect) {
      final newConsecutive = current.consecutiveCorrect + 1;
      final newCorrect = current.correctCount + 1;
      final newBox = current.box + 1;
      final bool isMastered = newBox >= 3;

      final Duration cooldown = switch (newBox) {
        1 => const Duration(hours: 4),
        2 => const Duration(hours: 24),
        3 => const Duration(days: 3),
        4 => const Duration(days: 7),
        _ => const Duration(days: 21),
      };

      updated = current.copyWith(
        box: newBox,
        correctCount: newCorrect,
        consecutiveCorrect: newConsecutive,
        lastSeenMs: now,
        nextReviewMs: now + cooldown.inMilliseconds,
        status: isMastered ? SrsStatus.mastered : SrsStatus.learning,
      );
    } else {
      // Missed word -> reset box to 0, due in +20 seconds (after 2-word cooldown)
      updated = current.copyWith(
        box: 0,
        wrongCount: current.wrongCount + 1,
        consecutiveCorrect: 0,
        lastSeenMs: now,
        nextReviewMs: now + const Duration(seconds: 20).inMilliseconds,
        status: SrsStatus.learning,
      );
    }

    await _storage.saveSrsRecord(profileId, updated);
    return updated;
  }

  /// Returns a dedicated "مراجعة الأخطاء" (Mistakes Review) smart deck
  /// sorted by highest mistake pressure.
  List<VocabWord> getMistakesDeck(String profileId, List<VocabWord> pool) {
    final records = _storage.getSrsForProfile(profileId);
    final missed = <(VocabWord, WordSrsRecord)>[];
    for (final w in pool) {
      final r = records[w.id];
      if (r != null && r.wrongCount > 0 && r.status != SrsStatus.mastered) {
        missed.add((w, r));
      }
    }
    missed.sort((a, b) {
      final diffWrong = b.$2.wrongCount.compareTo(a.$2.wrongCount);
      if (diffWrong != 0) return diffWrong;
      return a.$2.consecutiveCorrect.compareTo(b.$2.consecutiveCorrect);
    });
    return missed.map((e) => e.$1).toList();
  }

  /// Helper to maintain a bounded recent-word ring buffer for sequential games.
  static List<String> pushRecentWordId(
    List<String> recentIds,
    String wordId, {
    required int poolSize,
    int maxWindow = 7,
  }) {
    final cap = max(0, min(maxWindow, poolSize - 1));
    if (cap == 0) return const [];
    final next = [
      for (final id in recentIds)
        if (id != wordId) id,
      wordId,
    ];
    if (next.length > cap) {
      return next.sublist(next.length - cap);
    }
    return next;
  }

  /// Selects a single fresh next word while strictly honoring [excludeWordIds].
  VocabWord? selectNextWord({
    required String profileId,
    required List<VocabWord> pool,
    Iterable<String> excludeWordIds = const [],
  }) {
    final list = selectWordsForRound(
      profileId: profileId,
      pool: pool,
      count: 1,
      excludeWordIds: excludeWordIds,
    );
    return list.isEmpty ? null : list.first;
  }

  /// Selects [count] varied words from [pool] using Learning-First weighted tiers:
  /// - Cooldown: 2 words for mistakes, 6–8 words (7) for correct/new words.
  /// - Tier 1 (Mistakes: `wrongCount > 0 && (box == 0 || consecutiveCorrect < 2)`)
  ///   served at ~45–50% frequency until answered correctly twice.
  /// - Tier 2 (Due Reviews: `nextReviewMs <= now`).
  /// - Tier 3 (Unseen / New words).
  /// - Tier 4 (Not-yet-due Correct words) — lowest priority, only used if Tiers 1–3 are exhausted.
  List<VocabWord> selectWordsForRound({
    required String profileId,
    required List<VocabWord> pool,
    required int count,
    Iterable<String> excludeWordIds = const [],
    int? nowMs,
  }) {
    if (pool.isEmpty || count <= 0) return [];

    // Deduplicate pool by word ID first
    final uniquePool = <VocabWord>[];
    final poolSeen = <String>{};
    for (final w in pool) {
      if (poolSeen.add(w.id)) uniquePool.add(w);
    }

    final rawExcludes = excludeWordIds.toList();
    // Separate cooldown windows: 2 recent words for mistakes, 7 for normal/correct
    final mistakeCooldownCount = min(2, max(0, uniquePool.length - 1));
    final normalCooldownCount = min(7, max(0, uniquePool.length - 1));

    final mistakeExcludes = rawExcludes.length > mistakeCooldownCount
        ? rawExcludes.sublist(rawExcludes.length - mistakeCooldownCount).toSet()
        : rawExcludes.toSet();
    final normalExcludes = rawExcludes.length > normalCooldownCount
        ? rawExcludes.sublist(rawExcludes.length - normalCooldownCount).toSet()
        : rawExcludes.toSet();

    final records = _storage.getSrsForProfile(profileId);
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;

    final tier1Mistakes = <VocabWord>[];
    final tier2Due = <VocabWord>[];
    final tier3Unseen = <VocabWord>[];
    final tier4NotDue = <VocabWord>[];
    final fallbackPool = <VocabWord>[];

    for (final word in uniquePool) {
      final rec = records[word.id];
      final isActiveMistake = rec != null &&
          rec.wrongCount > 0 &&
          (rec.box == 0 || rec.consecutiveCorrect < 2);

      if (isActiveMistake) {
        if (!mistakeExcludes.contains(word.id)) {
          tier1Mistakes.add(word);
        } else {
          fallbackPool.add(word);
        }
        continue;
      }

      if (normalExcludes.contains(word.id)) {
        fallbackPool.add(word);
        continue;
      }

      if (rec == null || rec.status == SrsStatus.newWord) {
        tier3Unseen.add(word);
      } else if (rec.nextReviewMs <= now) {
        tier2Due.add(word);
      } else {
        tier4NotDue.add(word);
      }
    }

    // Prioritize higher wrongCount within Tier 1, with shuffle for variety
    tier1Mistakes.shuffle(_rng);
    tier1Mistakes.sort((a, b) {
      final ra = records[a.id]!;
      final rb = records[b.id]!;
      return rb.wrongCount.compareTo(ra.wrongCount);
    });
    tier2Due.shuffle(_rng);
    tier3Unseen.shuffle(_rng);
    tier4NotDue.shuffle(_rng);
    fallbackPool.shuffle(_rng);

    // Single-word selection (sequential games): ~48% probability of serving
    // an eligible Tier 1 mistake when other fresh tiers also exist!
    if (count == 1) {
      final hasNonMistakeFresh = tier2Due.isNotEmpty || tier3Unseen.isNotEmpty;
      if (tier1Mistakes.isNotEmpty) {
        if (!hasNonMistakeFresh || _rng.nextDouble() < 0.48) {
          return [tier1Mistakes.first];
        }
      }
      if (tier2Due.isNotEmpty) return [tier2Due.first];
      if (tier3Unseen.isNotEmpty) return [tier3Unseen.first];
      if (tier1Mistakes.isNotEmpty) return [tier1Mistakes.first];
      if (tier4NotDue.isNotEmpty) return [tier4NotDue.first];
      return fallbackPool.isNotEmpty ? [fallbackPool.first] : [uniquePool.first];
    }

    // Multi-word round selection: up to 50% Tier 1 mistakes, then Tier 2 due,
    // Tier 3 unseen, and Tier 4 not-yet-due only when Tiers 1-3 are exhausted.
    final picked = <VocabWord>[];
    final pickedIds = <String>{};

    void takeFrom(List<VocabWord> source, int limit) {
      for (final w in source) {
        if (picked.length >= count || limit <= 0) break;
        if (pickedIds.add(w.id)) {
          picked.add(w);
          limit--;
        }
      }
    }

    final maxMistakes = max(1, (count * 0.5).round());
    takeFrom(tier1Mistakes, maxMistakes);
    takeFrom(tier2Due, count - picked.length);
    takeFrom(tier3Unseen, count - picked.length);
    takeFrom(tier1Mistakes, count - picked.length);
    takeFrom(tier4NotDue, count - picked.length);
    takeFrom(fallbackPool, count - picked.length);

    picked.shuffle(_rng);
    return picked;
  }

  /// Backward-compatible wrapper around [selectWordsForRound].
  List<VocabWord> selectWeightedWords({
    required String profileId,
    required List<VocabWord> pool,
    required int count,
    Iterable<String> excludeWordIds = const [],
  }) {
    return selectWordsForRound(
      profileId: profileId,
      pool: pool,
      count: count,
      excludeWordIds: excludeWordIds,
    );
  }

  /// Computes rich analytics for Parent Studio's Child Progress Dashboard.
  PackAnalytics computePackAnalytics(String profileId, VocabPack pack) {
    final records = _storage.getSrsForProfile(profileId);
    int mastered = 0;
    int learning = 0;
    int newCount = 0;
    int totalCorrect = 0;
    int totalAttempts = 0;

    final toughList = <({VocabWord word, WordSrsRecord record})>[];
    final unitStats = <UnitAnalytics>[];

    for (final unit in pack.units) {
      int uMastered = 0;
      int uLearning = 0;
      int uNew = 0;
      int uCorrect = 0;
      int uAttempts = 0;

      for (final word in unit.words) {
        final rec = records[word.id];
        if (rec == null || rec.status == SrsStatus.newWord) {
          newCount++;
          uNew++;
        } else {
          if (rec.status == SrsStatus.mastered) {
            mastered++;
            uMastered++;
          } else {
            learning++;
            uLearning++;
          }
          totalCorrect += rec.correctCount;
          totalAttempts += rec.totalAttempts;
          uCorrect += rec.correctCount;
          uAttempts += rec.totalAttempts;

          if (rec.wrongCount > 0) {
            toughList.add((word: word, record: rec));
          }
        }
      }

      unitStats.add(
        UnitAnalytics(
          unit: unit,
          masteredCount: uMastered,
          learningCount: uLearning,
          newCount: uNew,
          accuracy: uAttempts == 0 ? 0.0 : uCorrect / uAttempts,
          attempts: uAttempts,
        ),
      );
    }

    toughList.sort((a, b) {
      final w = b.record.wrongCount.compareTo(a.record.wrongCount);
      if (w != 0) return w;
      return a.record.accuracy.compareTo(b.record.accuracy);
    });

    return PackAnalytics(
      totalWords: pack.totalWords,
      masteredCount: mastered,
      learningCount: learning,
      newCount: newCount,
      overallAccuracy: totalAttempts == 0 ? 0.0 : totalCorrect / totalAttempts,
      toughestWords: toughList.take(10).toList(),
      unitStats: unitStats,
    );
  }
}
