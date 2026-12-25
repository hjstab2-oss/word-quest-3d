import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../car_models.dart';
import '../models/profile_models.dart';
import '../models/vocab_models.dart';
import '../speaking_models.dart';

/// Offline-first Hive storage service.
/// Seeds built-in curriculum packs from `assets/data/` on first run without
/// duplicating them on subsequent restarts.
class LocalStorageService {
  LocalStorageService._();
  static final LocalStorageService instance = LocalStorageService._();

  static const _packsBoxName = 'wq_packs';
  static const _profilesBoxName = 'wq_profiles';
  static const _srsBoxName = 'wq_srs';
  static const _mapBoxName = 'wq_map_progress';
  static const _islandBoxName = 'wq_island';
  static const _speakingProgressBoxName = 'wq_speaking_progress';
  static const _speakingFieldsBoxName = 'wq_speaking_fields';
  static const _speakingCustomBoxName = 'wq_speaking_custom';
  static const _garageBoxName = 'wq_garage';
  static const _metaBoxName = 'wq_meta';

  static const _builtinPackAssets = [
    'assets/data/grade4_curriculum.json',
    'assets/data/a2_speaking_pack.json',
    'assets/data/grade1_curriculum.json',
  ];

  /// Legacy starter/duplicate packs permanently purged from Hive on startup.
  static const _purgedPackIds = {
    'kg_grade1_starter',
    'kg_sample',
    'speaking_book_g4',
  };

  VocabPack? _speakingBookG4ExtraSource;

  late Box<String> _packsBox;
  late Box<String> _profilesBox;
  late Box<String> _srsBox;
  late Box<String> _mapBox;
  late Box<String> _islandBox;
  late Box<String> _speakingProgressBox;
  late Box<String> _speakingFieldsBox;
  late Box<String> _speakingCustomBox;
  late Box<String> _garageBox;
  late Box<dynamic> _metaBox;

  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;
    await Hive.initFlutter();
    _packsBox = await Hive.openBox<String>(_packsBoxName);
    _profilesBox = await Hive.openBox<String>(_profilesBoxName);
    _srsBox = await Hive.openBox<String>(_srsBoxName);
    _mapBox = await Hive.openBox<String>(_mapBoxName);
    _islandBox = await Hive.openBox<String>(_islandBoxName);
    _speakingProgressBox = await Hive.openBox<String>(_speakingProgressBoxName);
    _speakingFieldsBox = await Hive.openBox<String>(_speakingFieldsBoxName);
    _speakingCustomBox = await Hive.openBox<String>(_speakingCustomBoxName);
    _garageBox = await Hive.openBox<String>(_garageBoxName);
    _metaBox = await Hive.openBox<dynamic>(_metaBoxName);

    await _seedBuiltinPacksIfNeeded();
    await _loadSpeakingBookExtraWords();
    await runPhaseHCurriculumMigration();
    await _ensureDefaultProfile();
    _initialized = true;
  }

  /// Initializes Hive inside a temporary directory for headless unit tests.
  Future<void> initForTest(String tempDirPath) async {
    Hive.init(tempDirPath);
    _packsBox = await Hive.openBox<String>('${_packsBoxName}_test');
    _profilesBox = await Hive.openBox<String>('${_profilesBoxName}_test');
    _srsBox = await Hive.openBox<String>('${_srsBoxName}_test');
    _mapBox = await Hive.openBox<String>('${_mapBoxName}_test');
    _islandBox = await Hive.openBox<String>('${_islandBoxName}_test');
    _speakingProgressBox =
        await Hive.openBox<String>('${_speakingProgressBoxName}_test');
    _speakingFieldsBox =
        await Hive.openBox<String>('${_speakingFieldsBoxName}_test');
    _speakingCustomBox =
        await Hive.openBox<String>('${_speakingCustomBoxName}_test');
    _garageBox = await Hive.openBox<String>('${_garageBoxName}_test');
    _metaBox = await Hive.openBox<dynamic>('${_metaBoxName}_test');
    _initialized = true;
  }

  Future<void> _seedBuiltinPacksIfNeeded() async {
    for (final assetPath in _builtinPackAssets) {
      try {
        final rawJson = await rootBundle.loadString(assetPath);
        final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
        final bundled = VocabPack.fromJson(decoded);
        await seedOrUpgradeBuiltinPack(bundled);
      } catch (_) {
        // Ignore missing optional packs gracefully
      }
    }
  }

  /// Inserts a missing built-in pack or non-destructively upgrades an existing
  /// stored built-in pack when `bundled` has a newer `schemaVersion` or more words.
  Future<void> seedOrUpgradeBuiltinPack(VocabPack bundled) async {
    final existingRaw = _packsBox.get(bundled.packId);
    if (existingRaw == null) {
      await _packsBox.put(bundled.packId, jsonEncode(bundled.toJson()));
      return;
    }
    try {
      final stored =
          VocabPack.fromJson(jsonDecode(existingRaw) as Map<String, dynamic>);
      if (bundled.schemaVersion > stored.schemaVersion ||
          bundled.totalWords > stored.totalWords) {
        final upgraded =
            VocabPack.mergeUpgrade(stored: stored, bundled: bundled);
        await _packsBox.put(upgraded.packId, jsonEncode(upgraded.toJson()));
      }
    } catch (_) {
      await _packsBox.put(bundled.packId, jsonEncode(bundled.toJson()));
    }
  }

  Future<void> _loadSpeakingBookExtraWords() async {
    try {
      final raw = await rootBundle.loadString('assets/data/speaking_book_g4.json');
      _speakingBookG4ExtraSource =
          VocabPack.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      _speakingBookG4ExtraSource = null;
    }
  }

  /// Non-destructive Phase H curriculum migration:
  /// - Purges legacy sample/duplicate vocab packs (`kg_grade1_starter`, `kg_sample`,
  ///   `speaking_book_g4`) from Hive while keeping Speaking Stage intact.
  /// - Migrates profiles pointing to deleted packs (`kg_*` -> `grade1_curriculum`,
  ///   `speaking_book_g4` -> `grade4_merged`, and one-time upgrade of legacy
  ///   `grade4_curriculum` default -> `grade4_merged`), preserving ALL coins, XP,
  ///   buildings, cars, and SRS records.
  Future<void> runPhaseHCurriculumMigration({
    VocabPack? speakingBookG4Extra,
  }) async {
    if (speakingBookG4Extra != null) {
      _speakingBookG4ExtraSource = speakingBookG4Extra;
    }

    for (final purgedId in _purgedPackIds) {
      if (_packsBox.containsKey(purgedId)) {
        await _packsBox.delete(purgedId);
      }
    }

    final alreadyUpgradedDefault = _metaBox.get('phase_h_g4_default_migrated') == true;
    final profiles = getAllProfiles();
    for (final p in profiles) {
      String? newPackId;
      if (p.activePackId == 'kg_grade1_starter' || p.activePackId == 'kg_sample') {
        newPackId = 'grade1_curriculum';
      } else if (p.activePackId == 'speaking_book_g4' ||
          p.activePackId == 'speaking_a2') {
        newPackId = p.activePackId == 'speaking_a2'
            ? 'a2_speaking_pack'
            : 'grade4_merged';
      } else if (!alreadyUpgradedDefault &&
          p.activePackId == 'grade4_curriculum') {
        newPackId = 'grade4_merged';
      }

      if (newPackId != null && newPackId != p.activePackId) {
        await saveProfile(p.copyWith(activePackId: newPackId));
      }
    }

    if (!alreadyUpgradedDefault) {
      await _metaBox.put('phase_h_g4_default_migrated', true);
    }
  }

  Future<void> _ensureDefaultProfile() async {
    if (_profilesBox.isEmpty) {
      final defaultProfile = ChildProfile(
        id: 'child_default',
        name: 'المستكشف الصغير',
        avatar: 'avatar_boy',
        activePackId: 'grade4_merged',
        coins: 50,
        xp: 0,
        streak: 1,
        lastPlayedDate: _todayIso(),
      );
      await saveProfile(defaultProfile);
      await setActiveProfileId(defaultProfile.id);
    }
  }

  String _todayIso() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  // -------------------- PACKS --------------------

  List<VocabPack> getAllPacks() {
    final list = <VocabPack>[];
    VocabPack? g4Pack;
    VocabPack? a2Pack;

    for (final raw in _packsBox.values) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        final pack = VocabPack.fromJson(map);
        if (_purgedPackIds.contains(pack.packId)) continue;
        if (pack.packId == 'grade4_merged') continue; // Built dynamically below
        list.add(pack);
        if (pack.packId == 'grade4_curriculum') g4Pack = pack;
        if (pack.packId == 'a2_speaking_pack') a2Pack = pack;
      } catch (_) {}
    }

    // Compose default composite Grade 4 Merged pack dynamically so unit toggles stay synced
    if (g4Pack != null && a2Pack != null) {
      final rawOverrides = _metaBox.get('grade4_merged_unit_overrides');
      final overrides = <String, bool>{};
      if (rawOverrides is String) {
        try {
          final decoded = jsonDecode(rawOverrides) as Map<String, dynamic>;
          decoded.forEach((k, v) {
            if (v is bool) overrides[k] = v;
          });
        } catch (_) {}
      }
      list.add(
        VocabPack.buildGrade4Merged(
          grade4: g4Pack,
          speakingA2: a2Pack,
          speakingBookG4: _speakingBookG4ExtraSource,
          unitOverrides: overrides,
        ),
      );
    }

    // Keep built-in packs ordered consistently first, then custom packs
    const order = [
      'grade4_merged',
      'grade4_curriculum',
      'a2_speaking_pack',
      'grade1_curriculum',
    ];
    list.sort((a, b) {
      final ia = order.indexOf(a.packId);
      final ib = order.indexOf(b.packId);
      if (ia != -1 && ib != -1) return ia.compareTo(ib);
      if (ia != -1) return -1;
      if (ib != -1) return 1;
      return a.title.compareTo(b.title);
    });
    return list;
  }

  Future<void> savePack(VocabPack pack) async {
    if (pack.packId == 'grade4_merged') {
      final overrides = {
        for (final u in pack.units) u.unitId: u.enabled,
      };
      await _metaBox.put('grade4_merged_unit_overrides', jsonEncode(overrides));
      return;
    }
    await _packsBox.put(pack.packId, jsonEncode(pack.toJson()));
  }

  Future<void> deletePack(String packId) async {
    await _packsBox.delete(packId);
  }

  // -------------------- PROFILES --------------------

  List<ChildProfile> getAllProfiles() {
    final list = <ChildProfile>[];
    for (final raw in _profilesBox.values) {
      try {
        list.add(ChildProfile.fromJson(jsonDecode(raw) as Map<String, dynamic>));
      } catch (_) {}
    }
    return list;
  }

  String? getActiveProfileId() => _metaBox.get('active_profile_id')?.toString();

  Future<void> setActiveProfileId(String profileId) async {
    await _metaBox.put('active_profile_id', profileId);
  }

  Future<void> saveProfile(ChildProfile profile) async {
    await _profilesBox.put(profile.id, jsonEncode(profile.toJson()));
  }

  Future<void> deleteProfile(String profileId) async {
    await _profilesBox.delete(profileId);
  }

  // -------------------- SRS --------------------

  String _srsKey(String profileId, String wordId) => '${profileId}__$wordId';

  Map<String, WordSrsRecord> getSrsForProfile(String profileId) {
    final prefix = '${profileId}__';
    final result = <String, WordSrsRecord>{};
    for (final key in _srsBox.keys) {
      final k = key.toString();
      if (!k.startsWith(prefix)) continue;
      final raw = _srsBox.get(k);
      if (raw == null) continue;
      try {
        final record =
            WordSrsRecord.fromJson(jsonDecode(raw) as Map<String, dynamic>);
        result[record.wordId] = record;
      } catch (_) {}
    }
    return result;
  }

  WordSrsRecord? getSrsRecord(String profileId, String wordId) {
    final raw = _srsBox.get(_srsKey(profileId, wordId));
    if (raw == null) return null;
    try {
      return WordSrsRecord.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSrsRecord(String profileId, WordSrsRecord record) async {
    await _srsBox.put(
      _srsKey(profileId, record.wordId),
      jsonEncode(record.toJson()),
    );
  }

  // -------------------- EXPLORER MAP PROGRESS --------------------

  String _mapKey(String profileId, String unitId) => '${profileId}__$unitId';

  Map<String, UnitMapProgress> getMapProgressForProfile(String profileId) {
    final prefix = '${profileId}__';
    final result = <String, UnitMapProgress>{};
    for (final key in _mapBox.keys) {
      final k = key.toString();
      if (!k.startsWith(prefix)) continue;
      final raw = _mapBox.get(k);
      if (raw == null) continue;
      try {
        final prog =
            UnitMapProgress.fromJson(jsonDecode(raw) as Map<String, dynamic>);
        result[prog.unitId] = prog;
      } catch (_) {}
    }
    return result;
  }

  Future<void> saveMapProgress(String profileId, UnitMapProgress progress) async {
    await _mapBox.put(
      _mapKey(profileId, progress.unitId),
      jsonEncode(progress.toJson()),
    );
  }

  // -------------------- ISLAND BUILDER STATE --------------------

  IslandState getIslandState(String profileId) {
    final raw = _islandBox.get(profileId);
    if (raw == null) return const IslandState();
    try {
      return IslandState.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const IslandState();
    }
  }

  Future<void> saveIslandState(String profileId, IslandState state) async {
    await _islandBox.put(profileId, jsonEncode(state.toJson()));
  }

  // -------------------- PARENT SETTINGS --------------------

  ParentSettings getParentSettings() {
    final raw = _metaBox.get('parent_settings');
    if (raw is String) {
      try {
        return ParentSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {}
    }
    return const ParentSettings();
  }

  Future<void> saveParentSettings(ParentSettings settings) async {
    await _metaBox.put('parent_settings', jsonEncode(settings.toJson()));
  }

  // -------------------- SPEAKING STAGE PROGRESS & IMPORTS --------------------

  String _speakingProgressKey(String profileId, String lessonId) =>
      '${profileId}__$lessonId';

  Map<String, SpeakingLessonProgress> getSpeakingProgressForProfile(
    String profileId,
  ) {
    final prefix = '${profileId}__';
    final result = <String, SpeakingLessonProgress>{};
    for (final key in _speakingProgressBox.keys) {
      final k = key.toString();
      if (!k.startsWith(prefix)) continue;
      final raw = _speakingProgressBox.get(k);
      if (raw == null) continue;
      try {
        final prog = SpeakingLessonProgress.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
        result[prog.lessonId] = prog;
      } catch (_) {}
    }
    return result;
  }

  Future<void> saveSpeakingProgress(
    String profileId,
    SpeakingLessonProgress progress,
  ) async {
    await _speakingProgressBox.put(
      _speakingProgressKey(profileId, progress.lessonId),
      jsonEncode(progress.toJson()),
    );
  }

  Map<String, String> getSpeakingTopicFields(String profileId) {
    final raw = _speakingFieldsBox.get(profileId);
    if (raw == null) return const {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, v.toString()));
    } catch (_) {
      return const {};
    }
  }

  Future<void> saveSpeakingTopicFields(
    String profileId,
    Map<String, String> fields,
  ) async {
    await _speakingFieldsBox.put(profileId, jsonEncode(fields));
  }

  List<SpeakingChapter> getImportedSpeakingChapters() {
    final result = <SpeakingChapter>[];
    for (final raw in _speakingCustomBox.values) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        result.add(SpeakingChapter.fromJson(map));
      } catch (_) {}
    }
    result.sort((a, b) => a.order.compareTo(b.order));
    return result;
  }

  Future<void> saveImportedSpeakingChapters(
    List<SpeakingChapter> chapters,
  ) async {
    for (final ch in chapters) {
      await _speakingCustomBox.put(ch.chapterId, jsonEncode(ch.toJson()));
    }
  }

  Future<void> clearImportedSpeakingChapters() async {
    await _speakingCustomBox.clear();
  }

  // -------------------- IRAQI CARS GARAGE & FUEL --------------------

  GarageState getGarageState(String profileId, {String? overrideTodayIso}) {
    final today = overrideTodayIso ?? _todayIso();
    final raw = _garageBox.get(profileId);
    if (raw == null) {
      return GarageState(lastFuelDate: today);
    }
    try {
      final parsed =
          GarageState.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      return parsed.normalizedForDate(today);
    } catch (_) {
      return GarageState(lastFuelDate: today);
    }
  }

  Future<void> saveGarageState(String profileId, GarageState state) async {
    await _garageBox.put(profileId, jsonEncode(state.toJson()));
  }

  Future<GarageState> refillDrivingFuel(
    String profileId, {
    int amount = 1,
    String? overrideTodayIso,
  }) async {
    final current = getGarageState(profileId, overrideTodayIso: overrideTodayIso);
    final updated = current.copyWith(
      dailyFuel: (current.dailyFuel + amount).clamp(0, GarageState.maxFuel),
      lastFuelDate: overrideTodayIso ?? _todayIso(),
    );
    await saveGarageState(profileId, updated);
    return updated;
  }

  // -------------------- CAR PAINT SHOP (PER CHILD PROFILE) --------------------

  ChildProfile? _findProfileById(String profileId) {
    for (final p in getAllProfiles()) {
      if (p.id == profileId) return p;
    }
    return null;
  }

  /// Returns the child's equipped custom paint hex for [carId], or `null` for factory paint.
  String? getActiveCarPaintHex(String profileId, String carId) {
    final profile = _findProfileById(profileId);
    return profile?.activePaintHexForCar(carId);
  }

  /// Returns `true` if [paintId] is unlocked for [carId] on [profileId].
  bool isPaintUnlocked(String profileId, String carId, String paintId) {
    if (paintId == 'factory') return true;
    final profile = _findProfileById(profileId);
    return profile?.isCarPaintUnlocked(carId, paintId) ?? false;
  }

  /// Validates coin balance, deducts coins, unlocks [paintOption] for [carId], and equips it.
  /// Returns `true` on success, or `false` if the child lacks enough coins.
  Future<bool> purchaseCarPaint(
    String profileId,
    String carId,
    CarPaintOption paintOption,
  ) async {
    final profile = _findProfileById(profileId);
    if (profile == null) return false;

    if (paintOption.isFactory || profile.isCarPaintUnlocked(carId, paintOption.id)) {
      return equipCarPaint(profileId, carId, paintOption);
    }

    if (profile.coins < paintOption.price) {
      return false;
    }

    final nextUnlocked = <String, List<String>>{
      for (final e in profile.unlockedCarPaints.entries)
        e.key: List<String>.from(e.value),
    };
    final carList = nextUnlocked.putIfAbsent(carId, () => <String>[]);
    if (!carList.contains(paintOption.id)) {
      carList.add(paintOption.id);
    }

    final nextSelected = Map<String, String>.from(profile.selectedCarPaintHex);
    if (paintOption.hex != null) {
      nextSelected[carId] = paintOption.hex!;
    } else {
      nextSelected.remove(carId);
    }

    final updated = profile.copyWith(
      coins: profile.coins - paintOption.price,
      unlockedCarPaints: nextUnlocked,
      selectedCarPaintHex: nextSelected,
    );
    await saveProfile(updated);
    return true;
  }

  /// Equips an already-unlocked [paintOption] (or `factory`) on [carId].
  Future<bool> equipCarPaint(
    String profileId,
    String carId,
    CarPaintOption paintOption,
  ) async {
    final profile = _findProfileById(profileId);
    if (profile == null) return false;
    if (!paintOption.isFactory &&
        !profile.isCarPaintUnlocked(carId, paintOption.id)) {
      return false;
    }

    final nextSelected = Map<String, String>.from(profile.selectedCarPaintHex);
    if (paintOption.hex != null) {
      nextSelected[carId] = paintOption.hex!;
    } else {
      nextSelected.remove(carId);
    }

    final updated = profile.copyWith(selectedCarPaintHex: nextSelected);
    await saveProfile(updated);
    return true;
  }
}
