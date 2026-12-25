enum SrsStatus {
  newWord,
  learning,
  mastered;

  String get wire => name;

  static SrsStatus fromWire(String? value) {
    for (final s in SrsStatus.values) {
      if (s.name == value) return s;
    }
    return SrsStatus.newWord;
  }

  String get arabicLabel {
    switch (this) {
      case SrsStatus.newWord:
        return 'جديدة';
      case SrsStatus.learning:
        return 'قيد التعلم';
      case SrsStatus.mastered:
        return 'متقنة';
    }
  }
}

class ChildProfile {
  const ChildProfile({
    required this.id,
    required this.name,
    this.avatar = 'avatar_boy',
    this.activePackId = 'grade4_merged',
    this.coins = 50,
    this.xp = 0,
    this.streak = 1,
    this.lastPlayedDate = '',
    this.unlockedCarPaints = const <String, List<String>>{},
    this.selectedCarPaintHex = const <String, String>{},
  });

  final String id;
  final String name;
  final String avatar;
  final String activePackId;
  final int coins;
  final int xp;
  final int streak;
  final String lastPlayedDate;
  /// Non-destructive per-car unlocked paint IDs (`carId -> ['racing_red', ...]`).
  final Map<String, List<String>> unlockedCarPaints;
  /// Non-destructive per-car equipped custom paint hex (`carId -> '#D62828'`).
  final Map<String, String> selectedCarPaintHex;

  int get level => (xp ~/ 100) + 1;
  int get xpInCurrentLevel => xp % 100;
  double get levelProgress => xpInCurrentLevel / 100.0;

  bool isCarPaintUnlocked(String carId, String paintId) {
    if (paintId == 'factory') return true;
    final list = unlockedCarPaints[carId];
    return list != null && list.contains(paintId);
  }

  String? activePaintHexForCar(String carId) {
    final hex = selectedCarPaintHex[carId];
    if (hex == null || hex.trim().isEmpty) return null;
    return hex.trim();
  }

  ChildProfile copyWith({
    String? id,
    String? name,
    String? avatar,
    String? activePackId,
    int? coins,
    int? xp,
    int? streak,
    String? lastPlayedDate,
    Map<String, List<String>>? unlockedCarPaints,
    Map<String, String>? selectedCarPaintHex,
  }) {
    return ChildProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      avatar: avatar ?? this.avatar,
      activePackId: activePackId ?? this.activePackId,
      coins: coins ?? this.coins,
      xp: xp ?? this.xp,
      streak: streak ?? this.streak,
      lastPlayedDate: lastPlayedDate ?? this.lastPlayedDate,
      unlockedCarPaints: unlockedCarPaints ?? this.unlockedCarPaints,
      selectedCarPaintHex: selectedCarPaintHex ?? this.selectedCarPaintHex,
    );
  }

  factory ChildProfile.fromJson(Map<String, dynamic> json) {
    final parsedUnlocked = <String, List<String>>{};
    final rawUnlocked = json['unlocked_car_paints'];
    if (rawUnlocked is Map) {
      for (final entry in rawUnlocked.entries) {
        final key = entry.key.toString();
        final val = entry.value;
        if (val is List) {
          parsedUnlocked[key] = val.map((e) => e.toString()).toList();
        }
      }
    }

    final parsedSelected = <String, String>{};
    final rawSelected = json['selected_car_paint_hex'];
    if (rawSelected is Map) {
      for (final entry in rawSelected.entries) {
        final v = entry.value?.toString().trim() ?? '';
        if (v.isNotEmpty) {
          parsedSelected[entry.key.toString()] = v;
        }
      }
    }

    return ChildProfile(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'بطل صغير').toString(),
      avatar: (json['avatar'] ?? 'avatar_boy').toString(),
      activePackId: (json['active_pack_id'] ?? 'grade4_merged').toString(),
      coins: (json['coins'] as num?)?.toInt() ?? 50,
      xp: (json['xp'] as num?)?.toInt() ?? 0,
      streak: (json['streak'] as num?)?.toInt() ?? 1,
      lastPlayedDate: (json['last_played_date'] ?? '').toString(),
      unlockedCarPaints: parsedUnlocked,
      selectedCarPaintHex: parsedSelected,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'avatar': avatar,
        'active_pack_id': activePackId,
        'coins': coins,
        'xp': xp,
        'streak': streak,
        'last_played_date': lastPlayedDate,
        'unlocked_car_paints': unlockedCarPaints,
        'selected_car_paint_hex': selectedCarPaintHex,
      };
}

class WordSrsRecord {
  const WordSrsRecord({
    required this.wordId,
    required this.packId,
    required this.unitId,
    this.box = 0,
    this.correctCount = 0,
    this.wrongCount = 0,
    this.consecutiveCorrect = 0,
    this.lastSeenMs = 0,
    this.nextReviewMs = 0,
    this.status = SrsStatus.newWord,
  });

  final String wordId;
  final String packId;
  final String unitId;
  final int box;
  final int correctCount;
  final int wrongCount;
  final int consecutiveCorrect;
  final int lastSeenMs;
  final int nextReviewMs;
  final SrsStatus status;

  int get totalAttempts => correctCount + wrongCount;
  double get accuracy =>
      totalAttempts == 0 ? 0.0 : correctCount / totalAttempts;

  WordSrsRecord copyWith({
    String? wordId,
    String? packId,
    String? unitId,
    int? box,
    int? correctCount,
    int? wrongCount,
    int? consecutiveCorrect,
    int? lastSeenMs,
    int? nextReviewMs,
    SrsStatus? status,
  }) {
    return WordSrsRecord(
      wordId: wordId ?? this.wordId,
      packId: packId ?? this.packId,
      unitId: unitId ?? this.unitId,
      box: box ?? this.box,
      correctCount: correctCount ?? this.correctCount,
      wrongCount: wrongCount ?? this.wrongCount,
      consecutiveCorrect: consecutiveCorrect ?? this.consecutiveCorrect,
      lastSeenMs: lastSeenMs ?? this.lastSeenMs,
      nextReviewMs: nextReviewMs ?? this.nextReviewMs,
      status: status ?? this.status,
    );
  }

  factory WordSrsRecord.fromJson(Map<String, dynamic> json) {
    final consecutive = (json['consecutive_correct'] as num?)?.toInt() ?? 0;
    final boxVal = json['box'] != null
        ? (json['box'] as num).toInt()
        : consecutive;
    return WordSrsRecord(
      wordId: (json['word_id'] ?? '').toString(),
      packId: (json['pack_id'] ?? '').toString(),
      unitId: (json['unit_id'] ?? '').toString(),
      box: boxVal,
      correctCount: (json['correct_count'] as num?)?.toInt() ?? 0,
      wrongCount: (json['wrong_count'] as num?)?.toInt() ?? 0,
      consecutiveCorrect: consecutive,
      lastSeenMs: (json['last_seen_ms'] as num?)?.toInt() ?? 0,
      nextReviewMs: (json['next_review_ms'] as num?)?.toInt() ?? 0,
      status: SrsStatus.fromWire(json['status']?.toString()),
    );
  }

  Map<String, dynamic> toJson() => {
        'word_id': wordId,
        'pack_id': packId,
        'unit_id': unitId,
        'box': box,
        'correct_count': correctCount,
        'wrong_count': wrongCount,
        'consecutive_correct': consecutiveCorrect,
        'last_seen_ms': lastSeenMs,
        'next_review_ms': nextReviewMs,
        'status': status.wire,
      };
}

class UnitMapProgress {
  const UnitMapProgress({
    required this.unitId,
    this.stars = 0,
    this.bestScore = 0,
    this.completed = false,
    this.chestClaimed = false,
  });

  final String unitId;
  final int stars;
  final int bestScore;
  final bool completed;
  final bool chestClaimed;

  UnitMapProgress copyWith({
    int? stars,
    int? bestScore,
    bool? completed,
    bool? chestClaimed,
  }) {
    return UnitMapProgress(
      unitId: unitId,
      stars: stars ?? this.stars,
      bestScore: bestScore ?? this.bestScore,
      completed: completed ?? this.completed,
      chestClaimed: chestClaimed ?? this.chestClaimed,
    );
  }

  factory UnitMapProgress.fromJson(Map<String, dynamic> json) {
    return UnitMapProgress(
      unitId: (json['unit_id'] ?? '').toString(),
      stars: (json['stars'] as num?)?.toInt() ?? 0,
      bestScore: (json['best_score'] as num?)?.toInt() ?? 0,
      completed: json['completed'] == true,
      chestClaimed: json['chest_claimed'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'unit_id': unitId,
        'stars': stars,
        'best_score': bestScore,
        'completed': completed,
        'chest_claimed': chestClaimed,
      };
}

class ParentSettings {
  const ParentSettings({
    this.pin,
    this.unlockAllUnits = false,
    this.soundEnabled = true,
    this.hapticsEnabled = true,
  });

  final String? pin;
  final bool unlockAllUnits;
  final bool soundEnabled;
  final bool hapticsEnabled;

  ParentSettings copyWith({
    String? pin,
    bool clearPin = false,
    bool? unlockAllUnits,
    bool? soundEnabled,
    bool? hapticsEnabled,
  }) {
    return ParentSettings(
      pin: clearPin ? null : (pin ?? this.pin),
      unlockAllUnits: unlockAllUnits ?? this.unlockAllUnits,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
    );
  }

  factory ParentSettings.fromJson(Map<String, dynamic> json) {
    final rawPin = json['pin']?.toString();
    return ParentSettings(
      pin: (rawPin != null && rawPin.length == 4) ? rawPin : null,
      unlockAllUnits: json['unlock_all_units'] == true,
      soundEnabled: json['sound_enabled'] != false,
      hapticsEnabled: json['haptics_enabled'] != false,
    );
  }

  Map<String, dynamic> toJson() => {
        'pin': pin,
        'unlock_all_units': unlockAllUnits,
        'sound_enabled': soundEnabled,
        'haptics_enabled': hapticsEnabled,
      };
}

class IslandBuildingPlacement {
  const IslandBuildingPlacement({
    required this.buildingId,
    this.level = 1,
  });

  final String buildingId;
  final int level;

  IslandBuildingPlacement copyWith({String? buildingId, int? level}) {
    return IslandBuildingPlacement(
      buildingId: buildingId ?? this.buildingId,
      level: level ?? this.level,
    );
  }

  factory IslandBuildingPlacement.fromJson(Map<String, dynamic> json) {
    return IslandBuildingPlacement(
      buildingId: (json['building_id'] ?? '').toString(),
      level: (json['level'] as num?)?.toInt() ?? 1,
    );
  }

  Map<String, dynamic> toJson() => {
        'building_id': buildingId,
        'level': level,
      };
}

class IslandState {
  const IslandState({
    this.wood = 30,
    this.stars = 0,
    this.plots = const {},
  });

  final int wood;
  final int stars;

  /// Key = plot index (0..6), Value = placed building + upgrade level (1..3)
  final Map<int, IslandBuildingPlacement> plots;

  int get totalBuildings => plots.length;
  int get totalLevels =>
      plots.values.fold(0, (sum, item) => sum + item.level);

  IslandState copyWith({
    int? wood,
    int? stars,
    Map<int, IslandBuildingPlacement>? plots,
  }) {
    return IslandState(
      wood: wood ?? this.wood,
      stars: stars ?? this.stars,
      plots: plots ?? this.plots,
    );
  }

  factory IslandState.fromJson(Map<String, dynamic> json) {
    final rawPlots = json['plots'];
    final parsed = <int, IslandBuildingPlacement>{};
    if (rawPlots is Map) {
      rawPlots.forEach((k, v) {
        final idx = int.tryParse(k.toString());
        if (idx != null && v is Map) {
          parsed[idx] = IslandBuildingPlacement.fromJson(
            Map<String, dynamic>.from(v),
          );
        }
      });
    }
    return IslandState(
      wood: (json['wood'] as num?)?.toInt() ?? 30,
      stars: (json['stars'] as num?)?.toInt() ?? 0,
      plots: parsed,
    );
  }

  Map<String, dynamic> toJson() => {
        'wood': wood,
        'stars': stars,
        'plots': {
          for (final entry in plots.entries)
            entry.key.toString(): entry.value.toJson(),
        },
      };
}
