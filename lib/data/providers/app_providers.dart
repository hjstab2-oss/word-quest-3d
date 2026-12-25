import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/tactile_3d_button.dart';
import '../../services/audio_service.dart';
import '../../services/srs_service.dart';
import '../car_models.dart';
import '../models/profile_models.dart';
import '../models/vocab_models.dart';
import '../repositories/local_storage_service.dart';

final storageProvider = Provider<LocalStorageService>(
  (ref) => LocalStorageService.instance,
);

final srsServiceProvider = Provider<SrsService>(
  (ref) => SrsService(ref.watch(storageProvider)),
);

final audioServiceProvider = Provider<AudioService>(
  (ref) => AudioService.instance,
);

// -------------------- PACKS STATE --------------------

class PacksNotifier extends StateNotifier<List<VocabPack>> {
  PacksNotifier(this._storage) : super(_storage.getAllPacks());

  final LocalStorageService _storage;

  void reload() {
    state = _storage.getAllPacks();
  }

  Future<void> savePack(VocabPack pack) async {
    await _storage.savePack(pack);
    reload();
  }

  Future<void> deletePack(String packId) async {
    await _storage.deletePack(packId);
    reload();
  }

  Future<void> toggleUnit(String packId, String unitId, bool enabled) async {
    final pack = state.firstWhere((p) => p.packId == packId);
    final updatedUnits = [
      for (final u in pack.units)
        if (u.unitId == unitId) u.copyWith(enabled: enabled) else u,
    ];
    await savePack(pack.copyWith(units: updatedUnits));
  }

  Future<void> setAgeMode(String packId, AgeMode mode) async {
    final pack = state.firstWhere((p) => p.packId == packId);
    await savePack(pack.copyWith(ageMode: mode));
  }
}

final packsProvider = StateNotifierProvider<PacksNotifier, List<VocabPack>>(
  (ref) => PacksNotifier(ref.watch(storageProvider)),
);

// -------------------- PROFILES STATE --------------------

class ProfilesState {
  const ProfilesState({
    required this.profiles,
    required this.activeProfileId,
  });

  final List<ChildProfile> profiles;
  final String activeProfileId;

  ChildProfile get activeProfile {
    return profiles.firstWhere(
      (p) => p.id == activeProfileId,
      orElse: () => profiles.first,
    );
  }
}

class ProfilesNotifier extends StateNotifier<ProfilesState> {
  ProfilesNotifier(this._storage, {this.onFuelRefilled})
      : super(_initial(_storage));

  final LocalStorageService _storage;
  final void Function()? onFuelRefilled;

  static ProfilesState _initial(LocalStorageService storage) {
    final profiles = storage.getAllProfiles();
    final activeId = storage.getActiveProfileId() ?? profiles.first.id;
    return ProfilesState(profiles: profiles, activeProfileId: activeId);
  }

  void _reload([String? overrideActiveId]) {
    final profiles = _storage.getAllProfiles();
    final activeId = overrideActiveId ??
        _storage.getActiveProfileId() ??
        (profiles.isNotEmpty ? profiles.first.id : '');
    state = ProfilesState(profiles: profiles, activeProfileId: activeId);
  }

  Future<void> selectProfile(String profileId) async {
    await _storage.setActiveProfileId(profileId);
    _reload(profileId);
  }

  Future<ChildProfile> createProfile({
    required String name,
    required String avatar,
    required String defaultPackId,
  }) async {
    final now = DateTime.now();
    final today =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final profile = ChildProfile(
      id: 'child_${now.millisecondsSinceEpoch}',
      name: name.trim(),
      avatar: avatar,
      activePackId: defaultPackId,
      coins: 50,
      xp: 0,
      streak: 1,
      lastPlayedDate: today,
    );
    await _storage.saveProfile(profile);
    await _storage.setActiveProfileId(profile.id);
    _reload(profile.id);
    return profile;
  }

  Future<void> setActivePack(String packId) async {
    final updated = state.activeProfile.copyWith(activePackId: packId);
    await _storage.saveProfile(updated);
    _reload();
  }

  Future<void> setPackForProfile(String profileId, String packId) async {
    final target = state.profiles.firstWhere(
      (p) => p.id == profileId,
      orElse: () => state.activeProfile,
    );
    await _storage.saveProfile(target.copyWith(activePackId: packId));
    _reload();
  }

  Future<void> awardRewards({
    int coins = 0,
    int xp = 0,
    bool refillFuelOnRound = true,
  }) async {
    final current = state.activeProfile;
    final now = DateTime.now();
    final today =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    int newStreak = current.streak;
    if (current.lastPlayedDate != today) {
      final yesterday = now.subtract(const Duration(days: 1));
      final yesterdayIso =
          '${yesterday.year}-${yesterday.month.toString().padLeft(2, '0')}-${yesterday.day.toString().padLeft(2, '0')}';
      if (current.lastPlayedDate == yesterdayIso) {
        newStreak = current.streak + 1;
      } else if (current.lastPlayedDate.isEmpty) {
        newStreak = 1;
      } else {
        newStreak = 1;
      }
    }

    final updated = current.copyWith(
      coins: current.coins + coins,
      xp: current.xp + xp,
      streak: newStreak,
      lastPlayedDate: today,
    );
    await _storage.saveProfile(updated);
    if (refillFuelOnRound && xp >= 20) {
      await _storage.refillDrivingFuel(current.id, amount: 1);
      onFuelRefilled?.call();
    }
    _reload();
  }

  Future<bool> spendCoins(int amount) async {
    final current = state.activeProfile;
    if (current.coins < amount) return false;
    final updated = current.copyWith(coins: current.coins - amount);
    await _storage.saveProfile(updated);
    _reload();
    return true;
  }

  Future<bool> purchaseCarPaint(String carId, CarPaintOption option) async {
    final ok = await _storage.purchaseCarPaint(
      state.activeProfile.id,
      carId,
      option,
    );
    if (ok) _reload();
    return ok;
  }

  Future<bool> equipCarPaint(String carId, CarPaintOption option) async {
    final ok = await _storage.equipCarPaint(
      state.activeProfile.id,
      carId,
      option,
    );
    if (ok) _reload();
    return ok;
  }
}

/// Bump counter so [garageProvider] refreshes automatically when another
/// learning game awards round-completion XP and refills +1 driving fuel.
final garageVersionProvider = StateProvider<int>((ref) => 0);

final profilesProvider =
    StateNotifierProvider<ProfilesNotifier, ProfilesState>(
  (ref) => ProfilesNotifier(
    ref.watch(storageProvider),
    onFuelRefilled: () => ref.read(garageVersionProvider.notifier).state++,
  ),
);

final activeProfileProvider = Provider<ChildProfile>(
  (ref) => ref.watch(profilesProvider).activeProfile,
);

final activePackProvider = Provider<VocabPack>((ref) {
  final packs = ref.watch(packsProvider);
  final activeProfile = ref.watch(activeProfileProvider);
  return packs.firstWhere(
    (p) => p.packId == activeProfile.activePackId,
    orElse: () => packs.first,
  );
});

// -------------------- PARENT SETTINGS --------------------

class ParentSettingsNotifier extends StateNotifier<ParentSettings> {
  ParentSettingsNotifier(this._storage) : super(_storage.getParentSettings());

  final LocalStorageService _storage;

  Future<void> update(ParentSettings settings) async {
    await _storage.saveParentSettings(settings);
    AudioService.instance.soundEnabled = settings.soundEnabled;
    globalHapticsEnabled = settings.hapticsEnabled;
    state = settings;
  }
}

final parentSettingsProvider =
    StateNotifierProvider<ParentSettingsNotifier, ParentSettings>(
  (ref) => ParentSettingsNotifier(ref.watch(storageProvider)),
);

// -------------------- EXPLORER MAP PROGRESS --------------------

class MapProgressNotifier extends StateNotifier<Map<String, UnitMapProgress>> {
  MapProgressNotifier(this._storage, this._profileId)
      : super(_storage.getMapProgressForProfile(_profileId));

  final LocalStorageService _storage;
  final String _profileId;

  Future<void> saveUnitResult({
    required String unitId,
    required int stars,
    required int score,
  }) async {
    final existing = state[unitId] ?? UnitMapProgress(unitId: unitId);
    final updated = existing.copyWith(
      stars: stars > existing.stars ? stars : existing.stars,
      bestScore: score > existing.bestScore ? score : existing.bestScore,
      completed: existing.completed || stars >= 1,
    );
    await _storage.saveMapProgress(_profileId, updated);
    state = {...state, unitId: updated};
  }

  Future<void> claimChest(String unitId) async {
    final existing = state[unitId] ?? UnitMapProgress(unitId: unitId);
    final updated = existing.copyWith(chestClaimed: true);
    await _storage.saveMapProgress(_profileId, updated);
    state = {...state, unitId: updated};
  }
}

final mapProgressProvider =
    StateNotifierProvider<MapProgressNotifier, Map<String, UnitMapProgress>>(
  (ref) {
    final profile = ref.watch(activeProfileProvider);
    return MapProgressNotifier(ref.watch(storageProvider), profile.id);
  },
);

/// Bump counter to trigger reactive rebuilds whenever SRS records change.
final srsVersionProvider = StateProvider<int>((ref) => 0);

final mistakesDeckProvider = Provider<List<VocabWord>>((ref) {
  ref.watch(srsVersionProvider);
  final profile = ref.watch(activeProfileProvider);
  final pack = ref.watch(activePackProvider);
  final srs = ref.watch(srsServiceProvider);
  return srs.getMistakesDeck(profile.id, pack.activeWords);
});

// -------------------- ISLAND BUILDER STATE --------------------

class IslandNotifier extends StateNotifier<IslandState> {
  IslandNotifier(this._storage, this._profileId)
      : super(_storage.getIslandState(_profileId));

  final LocalStorageService _storage;
  final String _profileId;

  Future<void> addResources({int wood = 0, int stars = 0}) async {
    final updated = state.copyWith(
      wood: state.wood + wood,
      stars: state.stars + stars,
    );
    await _storage.saveIslandState(_profileId, updated);
    state = updated;
  }

  Future<bool> placeOrUpgrade({
    required int plotIndex,
    required String buildingId,
    required int woodCost,
  }) async {
    if (state.wood < woodCost) return false;
    final existing = state.plots[plotIndex];
    final nextLevel =
        (existing != null && existing.buildingId == buildingId)
            ? (existing.level + 1).clamp(1, 3)
            : 1;
    final updatedPlots = Map<int, IslandBuildingPlacement>.from(state.plots);
    updatedPlots[plotIndex] = IslandBuildingPlacement(
      buildingId: buildingId,
      level: nextLevel,
    );
    final updated = state.copyWith(
      wood: state.wood - woodCost,
      plots: updatedPlots,
    );
    await _storage.saveIslandState(_profileId, updated);
    state = updated;
    return true;
  }
}

final islandStateProvider =
    StateNotifierProvider<IslandNotifier, IslandState>((ref) {
  final profile = ref.watch(activeProfileProvider);
  return IslandNotifier(ref.watch(storageProvider), profile.id);
});
