enum DrivingTheme {
  desertDay,
  riverBridge,
  nightCity;

  String get webThemeId {
    switch (this) {
      case DrivingTheme.desertDay:
        return 'desert';
      case DrivingTheme.riverBridge:
        return 'bridge';
      case DrivingTheme.nightCity:
        return 'night';
    }
  }

  String get titleAr {
    switch (this) {
      case DrivingTheme.desertDay:
        return 'الطريق الصحراوي';
      case DrivingTheme.riverBridge:
        return 'جسر النهر';
      case DrivingTheme.nightCity:
        return 'المدينة الليلية';
    }
  }

  String get emoji {
    switch (this) {
      case DrivingTheme.desertDay:
        return '🏜️';
      case DrivingTheme.riverBridge:
        return '🌉';
      case DrivingTheme.nightCity:
        return '🌙';
    }
  }
}

/// Paint swatch option for the coin-based Car Paint Shop ("ورشة الطلاء 🎨").
/// Works across all 17 3D cars at 0 KB extra APK cost via `car_body_paint`.
class CarPaintOption {
  const CarPaintOption({
    required this.id,
    required this.nameAr,
    required this.hex,
    required this.price,
  });

  final String id;
  final String nameAr;
  /// `null` means restore the car's factory `accentHex`.
  final String? hex;
  final int price;

  bool get isFactory => id == 'factory' || hex == null;

  String resolvedHexFor(CarModel car) => hex ?? car.accentHex;

  static const List<CarPaintOption> catalog = <CarPaintOption>[
    CarPaintOption(
      id: 'factory',
      nameAr: 'اللون الأصلي',
      hex: null,
      price: 0,
    ),
    CarPaintOption(
      id: 'racing_red',
      nameAr: 'أحمر رياضي',
      hex: '#D62828',
      price: 80,
    ),
    CarPaintOption(
      id: 'royal_blue',
      nameAr: 'أزرق ملكي',
      hex: '#1D5FD1',
      price: 80,
    ),
    CarPaintOption(
      id: 'pearl_white',
      nameAr: 'أبيض لؤلؤي',
      hex: '#F2F4F7',
      price: 90,
    ),
    CarPaintOption(
      id: 'taxi_yellow',
      nameAr: 'أصفر لامع',
      hex: '#F5B818',
      price: 90,
    ),
    CarPaintOption(
      id: 'midnight_black',
      nameAr: 'أسود ملكي',
      hex: '#1A1D24',
      price: 100,
    ),
    CarPaintOption(
      id: 'sport_green',
      nameAr: 'أخضر رياضي',
      hex: '#2ECC71',
      price: 100,
    ),
    CarPaintOption(
      id: 'sunset_orange',
      nameAr: 'برتقالي ناري',
      hex: '#E86A1F',
      price: 110,
    ),
    CarPaintOption(
      id: 'ice_blue',
      nameAr: 'أزرق ثلجي',
      hex: '#4BC0E8',
      price: 110,
    ),
    CarPaintOption(
      id: 'vip_gold',
      nameAr: 'ذهبي ملكي',
      hex: '#D4AF37',
      price: 150,
    ),
  ];

  static CarPaintOption? findById(String id) {
    for (final p in catalog) {
      if (p.id == id) return p;
    }
    return null;
  }

  static CarPaintOption findByHexOrFactory(String? hex) {
    if (hex == null || hex.trim().isEmpty) return catalog.first;
    final norm = hex.trim().toUpperCase();
    for (final p in catalog) {
      if (p.hex != null && p.hex!.toUpperCase() == norm) return p;
    }
    return catalog.first;
  }
}

class NpcTrafficCar {
  const NpcTrafficCar({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.rearAssetPath,
    this.model3dPath = '',
    this.speedFactor = 0.85,
    this.widthFactor = 1.0,
  });

  final String id;
  final String nameEn;
  final String nameAr;
  final String rearAssetPath;
  final String model3dPath;
  final double speedFactor;
  final double widthFactor;

  factory NpcTrafficCar.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? '').toString().trim();
    return NpcTrafficCar(
      id: id,
      nameEn: (json['name_en'] ?? '').toString().trim(),
      nameAr: (json['name_ar'] ?? '').toString().trim(),
      rearAssetPath: (json['rear_asset_path'] ?? '').toString().trim(),
      model3dPath: (json['model_3d_path'] ?? 'assets/models/cars/$id.glb')
          .toString()
          .trim(),
      speedFactor: (json['speed_factor'] as num?)?.toDouble() ?? 0.85,
      widthFactor: (json['width_factor'] as num?)?.toDouble() ?? 1.0,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name_en': nameEn,
        'name_ar': nameAr,
        'rear_asset_path': rearAssetPath,
        'model_3d_path': model3dPath,
        'speed_factor': speedFactor,
        'width_factor': widthFactor,
      };
}

class CarSpecs {
  const CarSpecs({
    required this.speed,
    required this.power,
    required this.durability,
    required this.seats,
  });

  final int speed;
  final int power;
  final int durability;
  final int seats;

  factory CarSpecs.fromJson(Map<String, dynamic> json) {
    return CarSpecs(
      speed: (json['speed'] as num?)?.toInt() ?? 3,
      power: (json['power'] as num?)?.toInt() ?? 3,
      durability: (json['durability'] as num?)?.toInt() ?? 3,
      seats: (json['seats'] as num?)?.toInt() ?? 4,
    );
  }

  Map<String, dynamic> toJson() => {
        'speed': speed,
        'power': power,
        'durability': durability,
        'seats': seats,
      };
}

class CarVocabItem {
  const CarVocabItem({
    required this.en,
    required this.ar,
    this.audio = '',
  });

  final String en;
  final String ar;
  final String audio;

  String get vocabKey => en.trim().toLowerCase();

  factory CarVocabItem.fromJson(Map<String, dynamic> json) {
    return CarVocabItem(
      en: (json['en'] ?? '').toString().trim(),
      ar: (json['ar'] ?? '').toString().trim(),
      audio: (json['audio'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'en': en,
        'ar': ar,
        'audio': audio,
      };
}

class DrivingCommand {
  const DrivingCommand({
    required this.id,
    required this.action,
    required this.en,
    required this.ar,
    this.audio = '',
  });

  final String id;
  final String action;
  final String en;
  final String ar;
  final String audio;

  factory DrivingCommand.fromJson(Map<String, dynamic> json) {
    return DrivingCommand(
      id: (json['id'] ?? '').toString().trim(),
      action: (json['action'] ?? 'straight').toString().trim(),
      en: (json['en'] ?? '').toString().trim(),
      ar: (json['ar'] ?? '').toString().trim(),
      audio: (json['audio'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'action': action,
        'en': en,
        'ar': ar,
        'audio': audio,
      };
}

class CarModel {
  const CarModel({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.iraqiNickname,
    required this.colorEn,
    required this.colorAr,
    required this.category,
    required this.categoryAr,
    required this.price,
    this.isStarterFriendly = false,
    required this.assetPath,
    String rearAssetPath = '',
    this.model3dPath = '',
    this.accentHex = '#3B82F6',
    this.hornPitchHz = 440,
    this.enginePitchHz = 135,
    this.coinMultiplier = 1.0,
    this.shieldHits = 0,
    required this.specs,
    this.educationalVocab = const [],
  }) : _rearAssetPath = rearAssetPath;

  final String id;
  final String nameEn;
  final String nameAr;
  final String iraqiNickname;
  final String colorEn;
  final String colorAr;
  final String category;
  final String categoryAr;
  final int price;
  final bool isStarterFriendly;
  final String assetPath;
  final String _rearAssetPath;
  final String model3dPath;
  final String accentHex;

  String get rearAssetPath => _rearAssetPath.isNotEmpty
      ? _rearAssetPath
      : (assetPath.endsWith('.webp')
          ? assetPath.replaceFirst('.webp', '_rear.webp')
          : assetPath);
  final int hornPitchHz;
  final int enginePitchHz;
  final double coinMultiplier;
  final int shieldHits;
  final CarSpecs specs;
  final List<CarVocabItem> educationalVocab;

  /// Bundled offline neural MP3 announcing the English car name.
  String get nameAudio => 'assets/audio/cars/$id.mp3';

  /// Graceful `.png` fallback path if `.webp` is missing.
  String get pngFallbackPath => assetPath.endsWith('.webp')
      ? assetPath.replaceFirst('.webp', '.png')
      : assetPath;

  String get rearPngFallbackPath => rearAssetPath.endsWith('.webp')
      ? rearAssetPath.replaceFirst('.webp', '.png')
      : rearAssetPath;

  factory CarModel.fromJson(Map<String, dynamic> json) {
    final rawSpecs = json['specs'] is Map
        ? Map<String, dynamic>.from(json['specs'] as Map)
        : const <String, dynamic>{};
    final rawVocab = json['educational_vocab'] as List<dynamic>? ?? const [];

    return CarModel(
      id: (json['id'] ?? '').toString().trim(),
      nameEn: (json['name_en'] ?? '').toString().trim(),
      nameAr: (json['name_ar'] ?? '').toString().trim(),
      iraqiNickname: (json['iraqi_nickname'] ?? json['name_ar'] ?? '')
          .toString()
          .trim(),
      colorEn: (json['color_en'] ?? '').toString().trim(),
      colorAr: (json['color_ar'] ?? '').toString().trim(),
      category: (json['category'] ?? 'sedan').toString().trim(),
      categoryAr: (json['category_ar'] ?? '').toString().trim(),
      price: (json['price'] as num?)?.toInt() ?? 150,
      isStarterFriendly: json['is_starter_friendly'] == true,
      assetPath: (json['asset_path'] ?? '').toString().trim(),
      rearAssetPath: (json['rear_asset_path'] ?? '').toString().trim(),
      model3dPath: (json['model_3d_path'] ??
              'assets/models/cars/${(json['id'] ?? '').toString().trim()}.glb')
          .toString()
          .trim(),
      accentHex: (json['accent_hex'] ?? '#3B82F6').toString().trim(),
      hornPitchHz: (json['horn_pitch_hz'] as num?)?.toInt() ?? 440,
      enginePitchHz: (json['engine_pitch_hz'] as num?)?.toInt() ?? 135,
      coinMultiplier: (json['coin_multiplier'] as num?)?.toDouble() ?? 1.0,
      shieldHits: (json['shield_hits'] as num?)?.toInt() ?? 0,
      specs: CarSpecs.fromJson(rawSpecs),
      educationalVocab: rawVocab
          .whereType<Map>()
          .map((v) => CarVocabItem.fromJson(Map<String, dynamic>.from(v)))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name_en': nameEn,
        'name_ar': nameAr,
        'iraqi_nickname': iraqiNickname,
        'color_en': colorEn,
        'color_ar': colorAr,
        'category': category,
        'category_ar': categoryAr,
        'price': price,
        'is_starter_friendly': isStarterFriendly,
        'asset_path': assetPath,
        'rear_asset_path': rearAssetPath,
        'model_3d_path': model3dPath,
        'accent_hex': accentHex,
        'horn_pitch_hz': hornPitchHz,
        'engine_pitch_hz': enginePitchHz,
        'coin_multiplier': coinMultiplier,
        'shield_hits': shieldHits,
        'specs': specs.toJson(),
        'educational_vocab': educationalVocab.map((v) => v.toJson()).toList(),
      };
}

class IraqiCarsCatalog {
  const IraqiCarsCatalog({
    this.schemaVersion = 2,
    required this.cars,
    required this.drivingCommands,
    this.npcTraffic = const [],
  });

  final int schemaVersion;
  final List<CarModel> cars;
  final List<DrivingCommand> drivingCommands;
  final List<NpcTrafficCar> npcTraffic;

  int get totalVocabItems =>
      cars.fold<int>(0, (sum, c) => sum + c.educationalVocab.length);

  CarModel get loanerCar => cars.firstWhere(
        (c) => c.id == 'car_qq',
        orElse: () => cars.first,
      );

  CarModel? findCarById(String id) {
    for (final c in cars) {
      if (c.id == id) return c;
    }
    return null;
  }

  factory IraqiCarsCatalog.fromJson(Map<String, dynamic> json) {
    final rawCars = json['cars'] as List<dynamic>? ?? const [];
    final rawCmds = json['driving_commands'] as List<dynamic>? ?? const [];
    final rawNpc = json['npc_traffic'] as List<dynamic>? ?? const [];

    return IraqiCarsCatalog(
      schemaVersion: (json['schema_version'] as num?)?.toInt() ?? 1,
      cars: rawCars
          .whereType<Map>()
          .map((c) => CarModel.fromJson(Map<String, dynamic>.from(c)))
          .toList(),
      drivingCommands: rawCmds
          .whereType<Map>()
          .map((c) => DrivingCommand.fromJson(Map<String, dynamic>.from(c)))
          .toList(),
      npcTraffic: rawNpc
          .whereType<Map>()
          .map((n) => NpcTrafficCar.fromJson(Map<String, dynamic>.from(n)))
          .toList(),
    );
  }
}

/// Per-child persisted garage & educational fuel tank state.
/// All 13 cars start locked/purchasable; until the child buys their first car,
/// they can practice driving with a free loaner Chery QQ ("سيارة التدريب").
class GarageState {
  const GarageState({
    this.ownedCarIds = const [],
    this.activeCarId = 'car_qq',
    this.dailyFuel = maxFuel,
    this.lastFuelDate = '',
    this.learnedVocabKeys = const [],
    this.driverStars = 0,
  });

  static const int maxFuel = 3;

  final List<String> ownedCarIds;
  final String activeCarId;
  final int dailyFuel;
  final String lastFuelDate;
  final List<String> learnedVocabKeys;
  final int driverStars;

  bool isOwned(String carId) => ownedCarIds.contains(carId);

  /// True when the child has not yet bought any car and drives the free loaner QQ.
  bool get isUsingLoaner => ownedCarIds.isEmpty || !ownedCarIds.contains(activeCarId);

  bool hasLearnedVocab(String key) => learnedVocabKeys.contains(key);

  /// Ensures daily fuel resets to [maxFuel] (3) on a new calendar date.
  GarageState normalizedForDate(String todayIso) {
    if (lastFuelDate == todayIso) return this;
    return copyWith(
      dailyFuel: maxFuel,
      lastFuelDate: todayIso,
    );
  }

  GarageState copyWith({
    List<String>? ownedCarIds,
    String? activeCarId,
    int? dailyFuel,
    String? lastFuelDate,
    List<String>? learnedVocabKeys,
    int? driverStars,
  }) {
    return GarageState(
      ownedCarIds: ownedCarIds ?? this.ownedCarIds,
      activeCarId: activeCarId ?? this.activeCarId,
      dailyFuel: (dailyFuel ?? this.dailyFuel).clamp(0, maxFuel),
      lastFuelDate: lastFuelDate ?? this.lastFuelDate,
      learnedVocabKeys: learnedVocabKeys ?? this.learnedVocabKeys,
      driverStars: driverStars ?? this.driverStars,
    );
  }

  factory GarageState.fromJson(Map<String, dynamic> json) {
    final rawOwned = json['owned_car_ids'] as List<dynamic>? ?? const [];
    final rawVocab = json['learned_vocab_keys'] as List<dynamic>? ?? const [];
    return GarageState(
      ownedCarIds: rawOwned.map((e) => e.toString()).toList(),
      activeCarId: (json['active_car_id'] ?? 'car_qq').toString(),
      dailyFuel:
          ((json['daily_fuel'] as num?)?.toInt() ?? maxFuel).clamp(0, maxFuel),
      lastFuelDate: (json['last_fuel_date'] ?? '').toString(),
      learnedVocabKeys: rawVocab.map((e) => e.toString()).toList(),
      driverStars: (json['driver_stars'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'owned_car_ids': ownedCarIds,
        'active_car_id': activeCarId,
        'daily_fuel': dailyFuel,
        'last_fuel_date': lastFuelDate,
        'learned_vocab_keys': learnedVocabKeys,
        'driver_stars': driverStars,
      };
}
