import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/car_models.dart';
import '../data/providers/app_providers.dart';
import '../data/repositories/local_storage_service.dart';

class GarageService {
  GarageService(this._storage);

  static const String catalogAsset = 'assets/data/iraqi_cars.json';

  final LocalStorageService _storage;

  Future<IraqiCarsCatalog> loadCatalog() async {
    final raw = await rootBundle.loadString(catalogAsset);
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return IraqiCarsCatalog.fromJson(decoded);
  }

  GarageState getGarageState(String profileId) =>
      _storage.getGarageState(profileId);

  Future<void> saveGarageState(String profileId, GarageState state) =>
      _storage.saveGarageState(profileId, state);
}

final garageServiceProvider = Provider<GarageService>(
  (ref) => GarageService(ref.watch(storageProvider)),
);

final iraqiCarsCatalogProvider = FutureProvider<IraqiCarsCatalog>((ref) async {
  return ref.watch(garageServiceProvider).loadCatalog();
});

class GarageNotifier extends StateNotifier<GarageState> {
  GarageNotifier(
    this._service,
    this._profileId,
    this._spendCoins,
  ) : super(_service.getGarageState(_profileId));

  final GarageService _service;
  final String _profileId;
  final Future<bool> Function(int amount) _spendCoins;

  /// Purchases [car] with the child's coins, unlocks it, and selects it as active.
  Future<bool> purchaseCar(CarModel car) async {
    if (state.isOwned(car.id)) {
      await selectCar(car.id);
      return true;
    }
    final paid = await _spendCoins(car.price);
    if (!paid) return false;

    final updated = state.copyWith(
      ownedCarIds: [...state.ownedCarIds, car.id],
      activeCarId: car.id,
    );
    await _service.saveGarageState(_profileId, updated);
    state = updated;
    return true;
  }

  /// Selects an already-owned car as the child's active driving vehicle.
  Future<bool> selectCar(String carId) async {
    if (!state.isOwned(carId)) return false;
    final updated = state.copyWith(activeCarId: carId);
    await _service.saveGarageState(_profileId, updated);
    state = updated;
    return true;
  }

  /// Consumes 1 unit of educational fuel to start a driving round.
  Future<bool> consumeFuel() async {
    if (state.dailyFuel <= 0) return false;
    final updated = state.copyWith(dailyFuel: state.dailyFuel - 1);
    await _service.saveGarageState(_profileId, updated);
    state = updated;
    return true;
  }

  /// Refills educational fuel (up to [GarageState.maxFuel] = 3).
  Future<void> addFuel(int amount) async {
    final updated = state.copyWith(
      dailyFuel: (state.dailyFuel + amount).clamp(0, GarageState.maxFuel),
    );
    await _service.saveGarageState(_profileId, updated);
    state = updated;
  }

  /// Marks a car vocabulary item learned; returns `true` the first time only
  /// so the Showroom can award a +5 coin discovery bonus.
  Future<bool> markVocabLearned(String vocabKey) async {
    if (state.hasLearnedVocab(vocabKey)) return false;
    final updated = state.copyWith(
      learnedVocabKeys: [...state.learnedVocabKeys, vocabKey],
    );
    await _service.saveGarageState(_profileId, updated);
    state = updated;
    return true;
  }

  /// Awards a Driver's License star upon completing a Driving Arena run.
  Future<void> addDriverStar() async {
    final updated = state.copyWith(driverStars: state.driverStars + 1);
    await _service.saveGarageState(_profileId, updated);
    state = updated;
  }
}

final garageProvider =
    StateNotifierProvider<GarageNotifier, GarageState>((ref) {
  ref.watch(garageVersionProvider);
  final profile = ref.watch(activeProfileProvider);
  final service = ref.watch(garageServiceProvider);
  return GarageNotifier(
    service,
    profile.id,
    (amount) => ref.read(profilesProvider.notifier).spendCoins(amount),
  );
});

/// Resolves the child's active [CarModel] (or the free Loaner Chery QQ if none owned yet).
final activeCarProvider = Provider<CarModel?>((ref) {
  final catalog = ref.watch(iraqiCarsCatalogProvider).valueOrNull;
  if (catalog == null || catalog.cars.isEmpty) return null;
  final garage = ref.watch(garageProvider);
  if (garage.isUsingLoaner) {
    return catalog.loanerCar;
  }
  return catalog.findCarById(garage.activeCarId) ?? catalog.loanerCar;
});
