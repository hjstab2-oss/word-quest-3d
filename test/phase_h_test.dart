import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:word_quest_3d/core/constants/app_assets.dart';
import 'package:word_quest_3d/data/car_models.dart';
import 'package:word_quest_3d/data/models/profile_models.dart';
import 'package:word_quest_3d/data/models/vocab_models.dart';
import 'package:word_quest_3d/data/repositories/local_storage_service.dart';
import 'package:word_quest_3d/data/speaking_models.dart';
import 'package:word_quest_3d/services/srs_service.dart';
import 'package:word_quest_3d/services/update_service.dart';

void main() {
  group('Phase H Verification Suite', () {
    test(
      '1. iraqi_cars.json v2 parses 13 rear player sprites + 4 Iraqi NPC traffic cars and all 17 rear WebPs exist on disk',
      () {
        final decoded = jsonDecode(
          File('assets/data/iraqi_cars.json').readAsStringSync(),
        ) as Map<String, dynamic>;
        final catalog = IraqiCarsCatalog.fromJson(decoded);

        expect(catalog.schemaVersion, greaterThanOrEqualTo(2));
        expect(catalog.cars.length, 13);
        expect(catalog.npcTraffic.length, 4);
        expect(AppAssets.carRearSprites.length, 17);

        for (final car in catalog.cars) {
          expect(car.rearAssetPath, endsWith('_rear.webp'));
          expect(
            File(car.rearAssetPath).existsSync(),
            isTrue,
            reason: 'Missing player rear sprite: ${car.rearAssetPath}',
          );
        }

        final npcIds = catalog.npcTraffic.map((n) => n.id).toSet();
        expect(
          npcIds,
          containsAll([
            'npc_elantra_taxi',
            'npc_saipa',
            'npc_peugeot_405',
            'npc_sportage',
          ]),
        );
        for (final npc in catalog.npcTraffic) {
          expect(
            File(npc.rearAssetPath).existsSync(),
            isTrue,
            reason: 'Missing NPC rear sprite: ${npc.rearAssetPath}',
          );
        }
      },
    );

    test(
      '2. Phase H curriculum migration purges kg_sample & speaking_book_g4, builds grade4_merged default, migrates profiles non-destructively, and keeps Speaking Stage intact',
      () async {
        final tempDir =
            await Directory.systemTemp.createTemp('wq_phase_h_mig_');
        try {
          await LocalStorageService.instance.initForTest(tempDir.path);

          final g4 = VocabPack.fromJson(
            jsonDecode(
              File('assets/data/grade4_curriculum.json').readAsStringSync(),
            ) as Map<String, dynamic>,
          );
          final a2 = VocabPack.fromJson(
            jsonDecode(
              File('assets/data/a2_speaking_pack.json').readAsStringSync(),
            ) as Map<String, dynamic>,
          );
          final g1 = VocabPack.fromJson(
            jsonDecode(
              File('assets/data/grade1_curriculum.json').readAsStringSync(),
            ) as Map<String, dynamic>,
          );
          final spkBookG4 = VocabPack.fromJson(
            jsonDecode(
              File('assets/data/speaking_book_g4.json').readAsStringSync(),
            ) as Map<String, dynamic>,
          );
          final kgStarter = VocabPack.fromJson(
            jsonDecode(
              File('assets/data/kg_grade1_starter.json').readAsStringSync(),
            ) as Map<String, dynamic>,
          );

          await LocalStorageService.instance.savePack(g4);
          await LocalStorageService.instance.savePack(a2);
          await LocalStorageService.instance.savePack(g1);
          await LocalStorageService.instance.savePack(spkBookG4);
          await LocalStorageService.instance.savePack(kgStarter);

          // Simulate existing child profiles with coins & legacy pack IDs
          await LocalStorageService.instance.saveProfile(
            const ChildProfile(
              id: 'kid_kg',
              name: 'يوسف',
              activePackId: 'kg_grade1_starter',
              coins: 320,
              xp: 140,
            ),
          );
          await LocalStorageService.instance.saveProfile(
            const ChildProfile(
              id: 'kid_g4',
              name: 'محمد',
              activePackId: 'speaking_book_g4',
              coins: 850,
              xp: 410,
            ),
          );

          await LocalStorageService.instance.runPhaseHCurriculumMigration(
            speakingBookG4Extra: spkBookG4,
          );

          final packs = LocalStorageService.instance.getAllPacks();
          final packIds = packs.map((p) => p.packId).toList();
          expect(packIds, isNot(contains('kg_grade1_starter')));
          expect(packIds, isNot(contains('kg_sample')));
          expect(packIds, isNot(contains('speaking_book_g4')));
          expect(packIds.first, 'grade4_merged');
          expect(
            packIds,
            containsAll([
              'grade4_merged',
              'grade4_curriculum',
              'a2_speaking_pack',
              'grade1_curriculum',
            ]),
          );

          final merged = packs.firstWhere((p) => p.packId == 'grade4_merged');
          expect(merged.totalWords, greaterThanOrEqualTo(378 + 554));

          // Profiles migrated cleanly with coins & XP 100% preserved
          final profiles = {
            for (final p in LocalStorageService.instance.getAllProfiles())
              p.id: p,
          };
          expect(profiles['kid_kg']?.activePackId, 'grade1_curriculum');
          expect(profiles['kid_kg']?.coins, 320);
          expect(profiles['kid_g4']?.activePackId, 'grade4_merged');
          expect(profiles['kid_g4']?.coins, 850);

          // Speaking Stage lessons JSON remains 100% intact
          final speakingBook = SpeakingBook.fromJson(
            jsonDecode(
              File('assets/data/speaking_lessons.json').readAsStringSync(),
            ) as Map<String, dynamic>,
          );
          expect(speakingBook.allLessons.length, 2);
          expect(speakingBook.totalDialogueLines, 24);
        } finally {
          await Hive.close();
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        }
      },
    );

    test(
      '3. SRS 50-question simulation repeats wrong words far more frequently than correct words with zero back-to-back repeats',
      () async {
        final tempDir =
            await Directory.systemTemp.createTemp('wq_phase_h_srs_');
        try {
          await LocalStorageService.instance.initForTest(tempDir.path);
          final srs = SrsService(
            LocalStorageService.instance,
            random: Random(42),
          );

          final pool = [
            for (var i = 0; i < 20; i++)
              VocabWord(
                id: 'word_$i',
                en: 'Word$i',
                ar: 'كلمة$i',
                ttsText: 'Word$i',
                visual: '⭐',
                unitId: 'u1',
                packId: 'grade4_merged',
              ),
          ];

          // Pre-seed 3 tough words answered wrong once, and 10 easy words answered right once
          final toughIds = {'word_0', 'word_1', 'word_2'};
          final easyIds = {for (var i = 3; i < 13; i++) 'word_$i'};
          for (final w in pool) {
            if (toughIds.contains(w.id)) {
              await srs.recordAnswer(
                profileId: 'sim_kid',
                word: w,
                isCorrect: false,
              );
            } else if (easyIds.contains(w.id)) {
              final rec = await srs.recordAnswer(
                profileId: 'sim_kid',
                word: w,
                isCorrect: true,
              );
              expect(rec.box, 1);
            }
          }

          var recent = <String>[];
          String? lastId;
          final counts = <String, int>{};

          for (var step = 0; step < 50; step++) {
            final next = srs.selectNextWord(
              profileId: 'sim_kid',
              pool: pool,
              excludeWordIds: recent,
            );
            expect(next, isNotNull);
            // Zero back-to-back repeats
            expect(
              next!.id,
              isNot(equals(lastId)),
              reason: 'Repeated ${next.id} back-to-back at question $step',
            );
            lastId = next.id;
            counts[next.id] = (counts[next.id] ?? 0) + 1;

            recent = SrsService.pushRecentWordId(
              recent,
              next.id,
              poolSize: pool.length,
              maxWindow: 8,
            );

            // Child keeps missing the 3 tough words, answers all others right
            await srs.recordAnswer(
              profileId: 'sim_kid',
              word: next,
              isCorrect: !toughIds.contains(next.id),
            );
          }

          final avgToughRepeats = toughIds
                  .map((id) => counts[id] ?? 0)
                  .reduce((a, b) => a + b) /
              toughIds.length;
          final avgEasyRepeats = easyIds
                  .map((id) => counts[id] ?? 0)
                  .reduce((a, b) => a + b) /
              easyIds.length;

          expect(
            avgToughRepeats,
            greaterThan(avgEasyRepeats * 2.5),
            reason:
                'Expected wrong words (avg=$avgToughRepeats) to repeat far more than easy words (avg=$avgEasyRepeats)',
          );
        } finally {
          await Hive.close();
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        }
      },
    );

    test(
      '4. UpdateService parses version.json, compares build numbers, selects ABI APK URL, and handles offline errors gracefully',
      () async {
        final rawManifest = File('version.json').readAsStringSync();
        final manifest = AppUpdateManifest.fromJson(
          jsonDecode(rawManifest) as Map<String, dynamic>,
        );

        expect(manifest.version, '1.2.1');
        expect(manifest.buildNumber, 4);
        expect(
          manifest.isNewerThan(currentBuild: 3, currentVersion: '1.2.0'),
          isTrue,
        );
        expect(
          manifest.isNewerThan(currentBuild: 4, currentVersion: '1.2.1'),
          isFalse,
        );
        expect(
          manifest.isNewerThan(currentBuild: 5, currentVersion: '1.3.0'),
          isFalse,
        );

        // ABI APK URL selection
        expect(
          manifest.selectApkUrlForAbis(['arm64-v8a', 'armeabi-v7a']),
          manifest.apkUrlArm64,
        );
        expect(
          manifest.selectApkUrlForAbis(['armeabi-v7a']),
          manifest.apkUrlArmeabi,
        );
        expect(
          manifest.selectApkUrlForAbis(['x86_64']),
          manifest.apkUrlUniversal,
        );

        // Simulated online newer manifest
        final okClient = MockClient(
          (_) async => http.Response(
            jsonEncode({
              'version': '1.2.0',
              'build_number': 3,
              'release_notes_ar': 'تحديث تجريبي',
              'apk_url_arm64': 'https://example.com/arm64.apk',
              'apk_url_armeabi': 'https://example.com/armeabi.apk',
              'apk_url_universal': 'https://example.com/uni.apk',
              'force_update': false,
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ),
        );
        final updateRes = await UpdateService.instance.checkForUpdate(
          client: okClient,
          overrideCurrentVersion: '1.1.0',
          overrideCurrentBuild: 2,
        );
        expect(updateRes.status, UpdateCheckStatus.updateAvailable);
        expect(updateRes.hasUpdate, isTrue);
        expect(updateRes.manifest?.version, '1.2.0');

        // Simulated offline SocketException -> returns offlineOrError cleanly without throwing
        final offlineClient = MockClient(
          (_) async => throw const SocketException('No internet'),
        );
        final offlineRes = await UpdateService.instance.checkForUpdate(
          client: offlineClient,
          overrideCurrentVersion: '1.1.0',
          overrideCurrentBuild: 2,
        );
        expect(offlineRes.status, UpdateCheckStatus.offlineOrError);
        expect(offlineRes.hasUpdate, isFalse);
      },
    );
  });
}
