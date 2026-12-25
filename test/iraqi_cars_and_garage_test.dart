import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:word_quest_3d/core/constants/app_assets.dart';
import 'package:word_quest_3d/data/car_models.dart';
import 'package:word_quest_3d/data/repositories/local_storage_service.dart';
import 'package:word_quest_3d/providers/garage_providers.dart';
import 'package:word_quest_3d/services/audio_service.dart';

void main() {
  group('Iraqi Cars Catalog & Assets', () {
    test(
      'iraqi_cars.json parses 13 cars, 39 vocab items, 7 driving commands, ascending prices, and all 13 sprites + 59 MP3 tracks exist on disk',
      () {
        final file = File('assets/data/iraqi_cars.json');
        expect(file.existsSync(), isTrue);

        final decoded =
            jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
        final catalog = IraqiCarsCatalog.fromJson(decoded);

        expect(catalog.cars.length, 13);
        expect(catalog.totalVocabItems, 39);
        expect(catalog.drivingCommands.length, 7);
        expect(AppAssets.carSprites.length, 13);

        // Verify ascending price order from 150 (Chery QQ) to 2500 (Land Cruiser)
        expect(catalog.cars.first.id, 'car_qq');
        expect(catalog.cars.first.price, 150);
        expect(catalog.cars.last.id, 'car_land_cruiser');
        expect(catalog.cars.last.price, 2500);
        for (var i = 1; i < catalog.cars.length; i++) {
          expect(
            catalog.cars[i].price,
            greaterThanOrEqualTo(catalog.cars[i - 1].price),
            reason:
                '${catalog.cars[i].id} price should be >= ${catalog.cars[i - 1].id}',
          );
        }

        // Verify all 13 car sprites and all 59 audio tracks exist on disk
        final audioFiles = <String>{};
        for (final car in catalog.cars) {
          expect(
            File(car.assetPath).existsSync(),
            isTrue,
            reason: 'Missing sprite: ${car.assetPath}',
          );
          expect(
            File(car.nameAudio).existsSync(),
            isTrue,
            reason: 'Missing car name audio: ${car.nameAudio}',
          );
          audioFiles.add(car.nameAudio);

          expect(car.educationalVocab.length, 3);
          for (final vocab in car.educationalVocab) {
            expect(
              File(vocab.audio).existsSync(),
              isTrue,
              reason: 'Missing vocab audio: ${vocab.audio}',
            );
            audioFiles.add(vocab.audio);
          }
        }

        for (final cmd in catalog.drivingCommands) {
          expect(
            File(cmd.audio).existsSync(),
            isTrue,
            reason: 'Missing command audio: ${cmd.audio}',
          );
          audioFiles.add(cmd.audio);
        }

        expect(audioFiles.length, 59);
        expect(
          AudioService.toAssetSourcePath('assets/audio/cars/cmd_left.mp3'),
          'audio/cars/cmd_left.mp3',
        );
      },
    );

    test(
      'GarageState persists car purchase, active car selection, vocab discovery, and daily fuel reset/refill in Hive',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('wq_garage_test_');
        try {
          await LocalStorageService.instance.initForTest(tempDir.path);
          final catalog = IraqiCarsCatalog.fromJson(
            jsonDecode(File('assets/data/iraqi_cars.json').readAsStringSync())
                as Map<String, dynamic>,
          );

          var walletCoins = 200;
          final service = GarageService(LocalStorageService.instance);
          final notifier = GarageNotifier(
            service,
            'child_driver',
            (amount) async {
              if (walletCoins < amount) return false;
              walletCoins -= amount;
              return true;
            },
          );

          // Initially no cars owned -> uses Loaner QQ with full 3/3 daily fuel
          expect(notifier.state.ownedCarIds, isEmpty);
          expect(notifier.state.isUsingLoaner, isTrue);
          expect(notifier.state.dailyFuel, 3);

          // Cannot afford Land Cruiser (2500 coins)
          final cruiser = catalog.findCarById('car_land_cruiser')!;
          expect(await notifier.purchaseCar(cruiser), isFalse);
          expect(walletCoins, 200);

          // Can afford Chery QQ (150 coins)
          final qq = catalog.findCarById('car_qq')!;
          expect(await notifier.purchaseCar(qq), isTrue);
          expect(walletCoins, 50);
          expect(notifier.state.isOwned('car_qq'), isTrue);
          expect(notifier.state.activeCarId, 'car_qq');
          expect(notifier.state.isUsingLoaner, isFalse);

          // Fuel consumption & refill
          expect(await notifier.consumeFuel(), isTrue);
          expect(await notifier.consumeFuel(), isTrue);
          expect(await notifier.consumeFuel(), isTrue);
          expect(notifier.state.dailyFuel, 0);
          expect(await notifier.consumeFuel(), isFalse);

          await notifier.addFuel(1);
          expect(notifier.state.dailyFuel, 1);

          // Vocab discovery bonus fires once per unique key
          expect(await notifier.markVocabLearned('headlights'), isTrue);
          expect(await notifier.markVocabLearned('headlights'), isFalse);

          // Reload from Hive for same date -> preserves state
          final sameDay = LocalStorageService.instance.getGarageState(
            'child_driver',
            overrideTodayIso: notifier.state.lastFuelDate,
          );
          expect(sameDay.ownedCarIds, contains('car_qq'));
          expect(sameDay.dailyFuel, 1);
          expect(sameDay.hasLearnedVocab('headlights'), isTrue);

          // Reload on a new calendar date -> resets dailyFuel back to 3!
          final nextDay = LocalStorageService.instance.getGarageState(
            'child_driver',
            overrideTodayIso: '2099-01-01',
          );
          expect(nextDay.dailyFuel, GarageState.maxFuel);
          expect(nextDay.ownedCarIds, contains('car_qq'));
        } finally {
          await Hive.close();
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        }
      },
    );
  });
}
