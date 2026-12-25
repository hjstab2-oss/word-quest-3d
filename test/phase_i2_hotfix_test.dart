import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:word_quest_3d/core/theme/app_theme.dart';
import 'package:word_quest_3d/data/car_models.dart';
import 'package:word_quest_3d/data/models/profile_models.dart';
import 'package:word_quest_3d/data/models/vocab_models.dart';
import 'package:word_quest_3d/data/providers/app_providers.dart';
import 'package:word_quest_3d/data/repositories/local_storage_service.dart';
import 'package:word_quest_3d/features/games/driving/driving_hub_screen.dart';
import 'package:word_quest_3d/services/audio_service.dart';
import 'package:word_quest_3d/services/local_asset_server.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Hotfix v1.2.1: Android Cleartext Loopback, JS MIME & Fuel Station Quiz', () {
    late Directory tempDir;

    setUpAll(() async {
      AppTheme.useSystemFonts = true;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      for (final chName in const [
        'xyz.luan/audioplayers.global',
        'xyz.luan/audioplayers',
        'flutter_tts',
      ]) {
        messenger.setMockMethodCallHandler(
          MethodChannel(chName),
          (MethodCall call) async => null,
        );
      }

      tempDir = await Directory.systemTemp.createTemp('wq3d_hotfix_v121_');
      await LocalStorageService.instance.initForTest(tempDir.path);
      AudioService.instance.soundEnabled = false;
    });

    tearDownAll(() async {
      AppTheme.useSystemFonts = false;
      try {
        await Hive.close().timeout(const Duration(seconds: 1));
      } catch (_) {}
      try {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      } catch (_) {}
    });

    test('Android network_security_config.xml and AndroidManifest.xml allow cleartext for 127.0.0.1', () {
      final netConfigFile = File(
        'android/app/src/main/res/xml/network_security_config.xml',
      );
      expect(netConfigFile.existsSync(), isTrue);
      final netXml = netConfigFile.readAsStringSync();
      expect(netXml, contains('cleartextTrafficPermitted="true"'));
      expect(netXml, contains('>127.0.0.1<'));
      expect(netXml, contains('>localhost<'));

      final manifestXml =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(
        manifestXml,
        contains('android:networkSecurityConfig="@xml/network_security_config"'),
      );
      expect(manifestXml, contains('android:usesCleartextTraffic="true"'));
      expect(manifestXml, contains('android:hardwareAccelerated="true"'));
    });

    test('LocalAssetServer serves all Three.js vendor .js modules as application/javascript; charset=utf-8', () {
      for (final file in [
        'assets/web/driving3d/vendor/three.module.min.js',
        'assets/web/driving3d/vendor/three.core.min.js',
        'assets/web/driving3d/vendor/BufferGeometryUtils.js',
        'assets/web/driving3d/vendor/GLTFLoader.js',
        'assets/web/driving3d/vendor/DRACOLoader.js',
        'assets/web/driving3d/vendor/OrbitControls.js',
        'assets/web/driving3d/vendor/RoomEnvironment.js',
        'assets/web/driving3d/vendor/draco_wasm_wrapper.js',
        'assets/web/driving3d/engine.js',
        'assets/web/driving3d/shared_car_utils.js',
      ]) {
        expect(
          LocalAssetServer.mimeTypeForPath(file),
          'application/javascript; charset=utf-8',
          reason: 'Wrong MIME type for $file',
        );
      }
    });

    testWidgets(
      'FuelStationQuizSheet requires 3 correct answers, stays open after question 2, and increments fuel by +1',
      (WidgetTester tester) async {
        final storage = LocalStorageService.instance;
        const profileId = 'fuel_quiz_child';
        final words = <VocabWord>[
          const VocabWord(
            id: 'w_simple',
            en: 'Simple',
            ar: 'بسيط',
            ttsText: 'Simple',
            unitId: 'u1',
            packId: 'p_fuel',
          ),
          const VocabWord(
            id: 'w_brother',
            en: 'Brother',
            ar: 'أخ',
            ttsText: 'Brother',
            unitId: 'u1',
            packId: 'p_fuel',
          ),
          const VocabWord(
            id: 'w_school',
            en: 'School',
            ar: 'مدرسة',
            ttsText: 'School',
            unitId: 'u1',
            packId: 'p_fuel',
          ),
          const VocabWord(
            id: 'w_water',
            en: 'Water',
            ar: 'ماء',
            ttsText: 'Water',
            unitId: 'u1',
            packId: 'p_fuel',
          ),
        ];
        final testPack = VocabPack(
          packId: 'p_fuel',
          title: 'حزمة اختبار الوقود',
          ageMode: AgeMode.standard,
          units: [
            VocabUnit(
              unitId: 'u1',
              order: 1,
              title: 'الوحدة 1',
              titleEn: 'Unit 1',
              enabled: true,
              words: words,
            ),
          ],
        );

        await tester.runAsync(() async {
          await storage.savePack(testPack);
          await storage.saveProfile(
            const ChildProfile(
              id: profileId,
              name: 'بطل الوقود',
              activePackId: 'p_fuel',
              coins: 100,
            ),
          );
          await storage.setActiveProfileId(profileId);
          // Set fuel strictly to 0 / 3 for today
          final todayIso = storage.getGarageState(profileId).lastFuelDate;
          await storage.saveGarageState(
            profileId,
            GarageState(dailyFuel: 0, lastFuelDate: todayIso),
          );
        });
        expect(storage.getGarageState(profileId).dailyFuel, 0);

        final wordToAr = {for (final w in words) w.cleanEn: w.shortAr};
        bool? sheetResult;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              storageProvider.overrideWithValue(storage),
            ],
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () async {
                        sheetResult = await showModalBottomSheet<bool>(
                          context: context,
                          isScrollControlled: true,
                          builder: (_) => const FuelStationQuizSheet(),
                        );
                      },
                      child: const Text('OPEN_FUEL'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('OPEN_FUEL'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        String findPromptEn() {
          for (final en in wordToAr.keys) {
            if (find.text(en).evaluate().isNotEmpty) return en;
          }
          fail('No known English prompt word found in FuelStationQuizSheet');
        }

        Future<void> flushHiveAndAdvance(int ms) async {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump();
          await tester.pump(Duration(milliseconds: ms));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump();
        }

        // Step 1 / 3
        expect(find.textContaining('(1 / 3)'), findsOneWidget);
        final q1 = findPromptEn();
        await tester.tap(find.text(wordToAr[q1]!));
        await flushHiveAndAdvance(500);

        // Step 2 / 3 — must still be open & fuel still 0
        expect(find.byType(FuelStationQuizSheet), findsOneWidget);
        expect(find.textContaining('(2 / 3)'), findsOneWidget);
        expect(storage.getGarageState(profileId).dailyFuel, 0);

        final q2 = findPromptEn();
        await tester.tap(find.text(wordToAr[q2]!));
        await flushHiveAndAdvance(500);

        // Step 3 / 3 — MUST NOT close early after question 2!
        expect(find.byType(FuelStationQuizSheet), findsOneWidget);
        expect(find.textContaining('(3 / 3)'), findsOneWidget);
        expect(storage.getGarageState(profileId).dailyFuel, 0);

        final q3 = findPromptEn();
        await tester.tap(find.text(wordToAr[q3]!));
        await flushHiveAndAdvance(600);
        // Pump dismissal animation after addFuel Hive write completes and pops sheet
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        // Now modal closes with true AND fuel is persisted as +1 (0 -> 1)
        expect(find.byType(FuelStationQuizSheet), findsNothing);
        expect(sheetResult, isTrue);
        expect(storage.getGarageState(profileId).dailyFuel, 1);
      },
    );
  });
}
