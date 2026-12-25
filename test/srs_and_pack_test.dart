import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:csv/csv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:word_quest_3d/core/constants/app_assets.dart';
import 'package:word_quest_3d/core/widgets/word_visual_badge.dart';
import 'package:word_quest_3d/data/models/profile_models.dart';
import 'package:word_quest_3d/data/models/vocab_models.dart';
import 'package:word_quest_3d/data/repositories/local_storage_service.dart';
import 'package:word_quest_3d/services/audio_service.dart';
import 'package:word_quest_3d/services/srs_service.dart';

void main() {
  group('VocabPack JSON & CSV Import Logic', () {
    test('loads real bundled grade4_curriculum.json v2 with 378 words & 7 units', () {
      final file = File('assets/data/grade4_curriculum.json');
      expect(file.existsSync(), isTrue);

      final decoded = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final pack = VocabPack.fromJson(decoded);

      expect(pack.packId, 'grade4_curriculum');
      expect(pack.schemaVersion, 2);
      expect(pack.ageMode, AgeMode.standard);
      expect(pack.units.length, 7);
      expect(pack.totalWords, 378);
      expect(pack.activeWords.length, 378);

      // Disabling Unit 1 excludes its words from activeWords
      final updated = pack.copyWith(
        units: [
          pack.units.first.copyWith(enabled: false),
          ...pack.units.skip(1),
        ],
      );
      expect(updated.enabledUnits.length, 6);
      expect(updated.activeWords.length, lessThan(378));
    });

    test('loads real bundled grade1_curriculum.json with 117 visual early_kids words & 7 units', () {
      final file = File('assets/data/grade1_curriculum.json');
      expect(file.existsSync(), isTrue);

      final decoded = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final pack = VocabPack.fromJson(decoded);

      expect(pack.packId, 'grade1_curriculum');
      expect(pack.ageMode, AgeMode.earlyKids);
      expect(pack.units.length, 7);
      expect(pack.totalWords, 117);
      for (final word in pack.allWords) {
        expect(WordVisualBadge.hasVisual(word), isTrue, reason: word.en);
      }
    });

    test('non-destructively upgrades v1 grade4_curriculum to v2 while preserving unit toggles & custom parent words', () {
      final bundledV2 = VocabPack.fromJson(
        jsonDecode(File('assets/data/grade4_curriculum.json').readAsStringSync())
            as Map<String, dynamic>,
      );

      // Simulate an older v1 stored pack where Unit 1 was disabled and parent added a custom word
      const customParentWord = VocabWord(
        id: 'parent_custom_1',
        en: 'Spaceship',
        ar: 'سفينة فضاء',
        ttsText: 'Spaceship',
        visual: '🚀',
        unitId: 'g4_u1',
        packId: 'grade4_curriculum',
      );
      final storedV1 = VocabPack(
        schemaVersion: 1,
        packId: 'grade4_curriculum',
        title: 'منهج الصف الرابع (قديم)',
        ageMode: AgeMode.standard,
        isBuiltin: true,
        units: [
          bundledV2.units.first.copyWith(
            enabled: false,
            words: [bundledV2.units.first.words.first, customParentWord],
          ),
        ],
      );

      final upgraded = VocabPack.mergeUpgrade(
        stored: storedV1,
        bundled: bundledV2,
      );

      expect(upgraded.schemaVersion, 2);
      expect(upgraded.units.length, 7);
      // Preserves Unit 1 disabled state while new Units 2-7 default to enabled
      expect(upgraded.units.first.enabled, isFalse);
      expect(upgraded.units[4].enabled, isTrue);
      // Includes all 378 official words + 1 custom parent word = 379
      expect(upgraded.totalWords, 379);
      expect(
        upgraded.units.first.words.any((w) => w.id == 'parent_custom_1'),
        isTrue,
      );
    });

    test('AudioService strips leading assets/ prefix for AssetSource', () {
      expect(
        AudioService.toAssetSourcePath('assets/audio/apple.mp3'),
        'audio/apple.mp3',
      );
      expect(
        AudioService.toAssetSourcePath('audio/cat.mp3'),
        'audio/cat.mp3',
      );
      expect(
        AudioService.toAssetSourcePath('dog.mp3'),
        'audio/dog.mp3',
      );
      expect(
        AudioService.toFullAssetKey('assets/audio/apple.mp3'),
        'assets/audio/apple.mp3',
      );
    });

    test('loads real bundled kg_grade1_starter.json in early_kids mode', () {
      final file = File('assets/data/kg_grade1_starter.json');
      final decoded = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final pack = VocabPack.fromJson(decoded);

      expect(pack.ageMode, AgeMode.earlyKids);
      expect(pack.units.length, 3);
      expect(pack.totalWords, 30);
      expect(pack.allWords.first.visual, isNotEmpty);
    });

    test('parses parent_import_template.csv cleanly', () {
      final csvText = File('assets/data/parent_import_template.csv')
          .readAsStringSync()
          .replaceAll('\r\n', '\n');
      final rows = const CsvToListConverter(eol: '\n').convert(csvText);

      // Header + 4 data rows
      expect(rows.length, greaterThanOrEqualTo(5));
      expect(rows[1][1].toString().trim(), 'Apple');
      expect(rows[1][2].toString().trim(), 'تفاحة');
    });
  });

  group('SRS Record & Island State Models', () {
    test('WordSrsRecord computes accuracy and serializes cleanly', () {
      const rec = WordSrsRecord(
        wordId: 'w1',
        packId: 'grade4_curriculum',
        unitId: 'g4_u1',
        correctCount: 3,
        wrongCount: 1,
        consecutiveCorrect: 3,
        status: SrsStatus.mastered,
      );

      expect(rec.totalAttempts, 4);
      expect(rec.accuracy, closeTo(0.75, 0.001));

      final restored = WordSrsRecord.fromJson(rec.toJson());
      expect(restored.wordId, 'w1');
      expect(restored.status, SrsStatus.mastered);
      expect(restored.correctCount, 3);
    });

    test('IslandState persists plots and upgrade levels cleanly', () {
      const state = IslandState(
        wood: 45,
        stars: 12,
        plots: {
          0: IslandBuildingPlacement(buildingId: 'cottage', level: 2),
          3: IslandBuildingPlacement(buildingId: 'observatory', level: 1),
        },
      );

      final roundTrip = IslandState.fromJson(state.toJson());
      expect(roundTrip.wood, 45);
      expect(roundTrip.stars, 12);
      expect(roundTrip.totalBuildings, 2);
      expect(roundTrip.totalLevels, 3);
      expect(roundTrip.plots[0]?.buildingId, 'cottage');
      expect(roundTrip.plots[0]?.level, 2);
    });

    test('Deep link URI extracts requested pack id', () {
      final uri = Uri.parse('wordquest://launch?pack=a2_speaking_pack');
      expect(uri.scheme, 'wordquest');
      expect(uri.host, 'launch');
      expect(uri.queryParameters['pack'], 'a2_speaking_pack');
    });

    test('All 22 production 3D WebP sprites exist on disk', () {
      expect(AppAssets.allSprites.length, 22);
      for (final path in AppAssets.allSprites) {
        expect(File(path).existsSync(), isTrue, reason: 'Missing sprite: $path');
      }
    });

    test('All KG early_kids words have non-empty visuals for WordVisualBadge', () {
      final file = File('assets/data/kg_grade1_starter.json');
      final pack = VocabPack.fromJson(
        jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
      );
      expect(pack.ageMode, AgeMode.earlyKids);
      for (final word in pack.allWords) {
        expect(WordVisualBadge.hasVisual(word), isTrue, reason: word.en);
      }
    });

    test('SRS never repeats the same word back-to-back across 10 sequential questions', () async {
      final tempDir = await Directory.systemTemp.createTemp('wq_srs_test_');
      try {
        await LocalStorageService.instance.initForTest(tempDir.path);
        final srs = SrsService(LocalStorageService.instance, random: Random(7));
        final pool = [
          for (var i = 0; i < 12; i++)
            VocabWord(
              id: 'w_$i',
              en: 'Word$i',
              ar: 'كلمة$i',
              ttsText: 'Word$i',
              visual: '⭐',
              unitId: 'u1',
              packId: 'p1',
            ),
        ];

        List<String> recent = [];
        final asked = <String>[];
        for (var q = 0; q < 10; q++) {
          final next = srs.selectNextWord(
            profileId: 'child_test',
            pool: pool,
            excludeWordIds: recent,
          );
          expect(next, isNotNull);
          if (asked.isNotEmpty) {
            expect(
              next!.id,
              isNot(equals(asked.last)),
              reason: 'Question $q repeated ${asked.last} back-to-back!',
            );
          }
          asked.add(next!.id);
          recent = SrsService.pushRecentWordId(
            recent,
            next.id,
            poolSize: pool.length,
          );

          final beforeMs = DateTime.now().millisecondsSinceEpoch;
          final rec = await srs.recordAnswer(
            profileId: 'child_test',
            word: next,
            isCorrect: true,
          );
          // Must push nextReviewMs at least +9 minutes forward so it isn't immediately due
          expect(
            rec.nextReviewMs,
            greaterThanOrEqualTo(beforeMs + const Duration(minutes: 9).inMilliseconds),
          );
        }

        // All 10 sequential questions from a 12-word pool should be distinct!
        expect(asked.toSet().length, 10);
      } finally {
        await Hive.close();
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });
  });
}
