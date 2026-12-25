import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:word_quest_3d/data/car_models.dart';
import 'package:word_quest_3d/data/models/profile_models.dart';
import 'package:word_quest_3d/data/repositories/local_storage_service.dart';
import 'package:word_quest_3d/services/local_asset_server.dart';
import 'package:word_quest_3d/services/update_service.dart';

void main() {
  group('Phase I-2: Car Paint Shop, LocalAssetServer & 3D Assets', () {
    late Directory tempDir;

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp('wq3d_phase_i2_');
      await LocalStorageService.instance.initForTest(tempDir.path);
    });

    tearDownAll(() async {
      await Hive.close();
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('CarPaintOption catalog has 10 presets and non-destructive legacy profile migration', () {
      expect(CarPaintOption.catalog.length, 10);
      expect(CarPaintOption.catalog.first.id, 'factory');
      expect(CarPaintOption.catalog.first.price, 0);
      expect(CarPaintOption.catalog.last.id, 'vip_gold');
      expect(CarPaintOption.catalog.last.price, 150);

      // Legacy ChildProfile JSON without paint fields must load cleanly with empty maps
      final legacy = ChildProfile.fromJson({
        'id': 'legacy_child',
        'name': 'علي',
        'coins': 250,
        'xp': 120,
      });
      expect(legacy.coins, 250);
      expect(legacy.unlockedCarPaints, isEmpty);
      expect(legacy.selectedCarPaintHex, isEmpty);
      expect(legacy.isCarPaintUnlocked('car_optra', 'factory'), isTrue);
      expect(legacy.isCarPaintUnlocked('car_optra', 'racing_red'), isFalse);
      expect(legacy.activePaintHexForCar('car_optra'), isNull);
    });

    test('Hive purchaseCarPaint deducts coins, guards insufficient balance, and equips cleanly', () async {
      final storage = LocalStorageService.instance;
      const profileId = 'paint_tester';
      await storage.saveProfile(
        const ChildProfile(
          id: profileId,
          name: 'نور',
          coins: 120,
          xp: 50,
        ),
      );

      final vipGold = CarPaintOption.findById('vip_gold')!; // 150 coins
      final racingRed = CarPaintOption.findById('racing_red')!; // 80 coins
      final factory = CarPaintOption.findById('factory')!; // 0 coins

      // Insufficient coins -> fails cleanly, coins unchanged
      final tooExpensive =
          await storage.purchaseCarPaint(profileId, 'car_optra', vipGold);
      expect(tooExpensive, isFalse);
      expect(storage.isPaintUnlocked(profileId, 'car_optra', 'vip_gold'), isFalse);
      final afterFail = storage
          .getAllProfiles()
          .firstWhere((p) => p.id == profileId);
      expect(afterFail.coins, 120);

      // Affordable purchase -> deducts 80 coins, unlocks & equips racing_red
      final bought =
          await storage.purchaseCarPaint(profileId, 'car_optra', racingRed);
      expect(bought, isTrue);
      expect(storage.isPaintUnlocked(profileId, 'car_optra', 'racing_red'), isTrue);
      expect(storage.getActiveCarPaintHex(profileId, 'car_optra'), '#D62828');
      final afterBuy = storage
          .getAllProfiles()
          .firstWhere((p) => p.id == profileId);
      expect(afterBuy.coins, 40);

      // Equip factory -> clears custom hex without losing unlocked racing_red
      final eqFactory =
          await storage.equipCarPaint(profileId, 'car_optra', factory);
      expect(eqFactory, isTrue);
      expect(storage.getActiveCarPaintHex(profileId, 'car_optra'), isNull);
      expect(storage.isPaintUnlocked(profileId, 'car_optra', 'racing_red'), isTrue);

      // Re-equip unlocked racing_red -> 0 coin cost
      final eqRed =
          await storage.equipCarPaint(profileId, 'car_optra', racingRed);
      expect(eqRed, isTrue);
      expect(storage.getActiveCarPaintHex(profileId, 'car_optra'), '#D62828');
      final afterReEquip = storage
          .getAllProfiles()
          .firstWhere((p) => p.id == profileId);
      expect(afterReEquip.coins, 40);
    });

    test('LocalAssetServer maps 3D web MIME types accurately', () {
      expect(
        LocalAssetServer.mimeTypeForPath('assets/models/cars/car_optra.glb'),
        'model/gltf-binary',
      );
      expect(
        LocalAssetServer.mimeTypeForPath('assets/web/driving3d/vendor/draco_decoder.wasm'),
        'application/wasm',
      );
      expect(
        LocalAssetServer.mimeTypeForPath('assets/web/driving3d/engine.js'),
        'application/javascript; charset=utf-8',
      );
      expect(
        LocalAssetServer.mimeTypeForPath('assets/images/cars/car_qq.webp'),
        'image/webp',
      );
      expect(
        LocalAssetServer.mimeTypeForPath('assets/web/driving3d/index.html?v=1'),
        'text/html; charset=utf-8',
      );
    });

    test('All 17 iraqi_cars.json v3 GLBs and 100% offline Three.js vendor files exist with zero CDN URLs', () {
      final rawJson = File('assets/data/iraqi_cars.json').readAsStringSync();
      final catalog = IraqiCarsCatalog.fromJson(
        jsonDecode(rawJson) as Map<String, dynamic>,
      );

      expect(catalog.schemaVersion, greaterThanOrEqualTo(3));
      expect(catalog.cars.length, 13);
      expect(catalog.npcTraffic.length, 4);

      // Verify car_qq renamed to Wuling Mini EV while keeping id car_qq
      final qq = catalog.findCarById('car_qq')!;
      expect(qq.nameEn, 'Wuling Mini EV');
      expect(qq.accentHex.toUpperCase(), '#98CEDC');

      for (final c in catalog.cars) {
        expect(c.model3dPath, 'assets/models/cars/${c.id}.glb');
        expect(File(c.model3dPath).existsSync(), isTrue, reason: 'Missing ${c.model3dPath}');
      }
      for (final n in catalog.npcTraffic) {
        expect(n.model3dPath, 'assets/models/cars/${n.id}.glb');
        expect(File(n.model3dPath).existsSync(), isTrue, reason: 'Missing ${n.model3dPath}');
      }

      // Verify bundled offline Three.js + Draco vendor assets
      const requiredWebFiles = [
        'assets/web/driving3d/index.html',
        'assets/web/driving3d/showroom.html',
        'assets/web/driving3d/engine.js',
        'assets/web/driving3d/shared_car_utils.js',
        'assets/web/driving3d/vendor/three.module.min.js',
        'assets/web/driving3d/vendor/three.core.min.js',
        'assets/web/driving3d/vendor/GLTFLoader.js',
        'assets/web/driving3d/vendor/DRACOLoader.js',
        'assets/web/driving3d/vendor/OrbitControls.js',
        'assets/web/driving3d/vendor/RoomEnvironment.js',
        'assets/web/driving3d/vendor/draco_decoder.wasm',
        'assets/web/driving3d/vendor/draco_wasm_wrapper.js',
      ];
      for (final p in requiredWebFiles) {
        expect(File(p).existsSync(), isTrue, reason: 'Missing offline web asset $p');
      }

      // Zero external https:// CDN links inside app HTML/JS files
      for (final p in [
        'assets/web/driving3d/index.html',
        'assets/web/driving3d/showroom.html',
        'assets/web/driving3d/engine.js',
        'assets/web/driving3d/shared_car_utils.js',
      ]) {
        final content = File(p).readAsStringSync();
        expect(content.contains('https://'), isFalse, reason: 'CDN URL leaked in $p');
        expect(content.contains('http://'), isFalse, reason: 'External URL leaked in $p');
      }

      // Verify root version.json targets v1.2.1 build 4 on hjstab2-oss/word-quest-3d
      final verMap =
          jsonDecode(File('version.json').readAsStringSync()) as Map<String, dynamic>;
      final manifest = AppUpdateManifest.fromJson(verMap);
      expect(manifest.version, '1.2.1');
      expect(manifest.buildNumber, 4);
      expect(
        manifest.apkUrlArm64,
        'https://github.com/hjstab2-oss/word-quest-3d/releases/download/v1.2.1/app-arm64-v8a-release.apk',
      );
      expect(
        UpdateService.manifestUrl,
        'https://raw.githubusercontent.com/hjstab2-oss/word-quest-3d/main/version.json',
      );
    });
  });
}
