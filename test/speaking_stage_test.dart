import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:word_quest_3d/data/models/vocab_models.dart';
import 'package:word_quest_3d/data/repositories/local_storage_service.dart';
import 'package:word_quest_3d/data/speaking_models.dart';
import 'package:word_quest_3d/providers/speaking_providers.dart';
import 'package:word_quest_3d/services/audio_service.dart';

void main() {
  group('Speaking Stage Assets & Models', () {
    test(
      'speaking_lessons.json parses 2 lessons, 24 dialogue lines, 10 expressions, 10 interview questions, and all 46 MP3 files exist on disk',
      () {
        final file = File('assets/data/speaking_lessons.json');
        expect(file.existsSync(), isTrue);

        final decoded =
            jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
        final book = SpeakingBook.fromJson(decoded);

        expect(book.bookId, 'grade4_speaking_book');
        expect(book.tips.length, 5);
        expect(book.chapters.length, 1);
        expect(book.allLessons.length, 2);
        expect(book.totalDialogueLines, 24);
        expect(book.totalExpressions, 10);
        expect(book.totalInterviewQuestions, 10);

        final lesson1 = book.allLessons[0];
        final lesson2 = book.allLessons[1];
        expect(lesson1.lessonId, 'ch1_l1');
        expect(lesson1.conversation.length, 12);
        expect(lesson1.usefulExpressions.length, 5);
        expect(lesson1.interviewQuestions.length, 5);
        expect(lesson1.speakingTopic.fields.length, 4);

        expect(lesson2.lessonId, 'ch1_l2');
        expect(lesson2.conversation.length, 12);
        expect(lesson2.usefulExpressions.length, 5);
        expect(lesson2.interviewQuestions.length, 5);
        expect(lesson2.speakingTopic.fields, isEmpty);

        // Verify all 46 speaking MP3 tracks referenced by the book exist on disk
        final referencedTracks = <String>{};
        for (final lesson in book.allLessons) {
          for (final line in lesson.conversation) {
            expect(line.audio, isNotEmpty);
            expect(File(line.audio).existsSync(), isTrue, reason: line.audio);
            referencedTracks.add(line.audio);
            expect(line.distractors.length, greaterThanOrEqualTo(2));
          }
          for (final expr in lesson.usefulExpressions) {
            expect(expr.audio, isNotEmpty);
            expect(File(expr.audio).existsSync(), isTrue, reason: expr.audio);
            referencedTracks.add(expr.audio);
            expect(expr.tiles, isNotEmpty);
          }
          expect(lesson.speakingTopic.sampleAudio, isNotEmpty);
          expect(
            File(lesson.speakingTopic.sampleAudio).existsSync(),
            isTrue,
            reason: lesson.speakingTopic.sampleAudio,
          );
          referencedTracks.add(lesson.speakingTopic.sampleAudio);
          for (final q in lesson.interviewQuestions) {
            expect(q.audio, isNotEmpty);
            expect(File(q.audio).existsSync(), isTrue, reason: q.audio);
            referencedTracks.add(q.audio);
          }
        }
        expect(referencedTracks.length, 46);

        // Verify AudioService path normalization for speaking tracks
        expect(
          AudioService.toAssetSourcePath('assets/audio/speaking/ch1_l1_c01.mp3'),
          'audio/speaking/ch1_l1_c01.mp3',
        );
      },
    );

    test('SpeakingTopic renders personalized fields and detects custom edits', () {
      final decoded = jsonDecode(
        File('assets/data/speaking_lessons.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final book = SpeakingBook.fromJson(decoded);
      final topic = book.allLessons.first.speakingTopic;

      expect(topic.matchesDefaults(const {}), isTrue);
      final defaultEn = topic.renderEnglish(const {});
      expect(defaultEn, contains('My name is Mohammed.'));
      expect(defaultEn, contains('I live in Najaf.'));

      final customFields = {
        'name': 'Zaid',
        'age': 'nine',
        'school': 'Al-Noor',
        'city': 'Baghdad',
      };
      expect(topic.matchesDefaults(customFields), isFalse);
      final customEn = topic.renderEnglish(customFields);
      expect(customEn, contains('My name is Zaid.'));
      expect(customEn, contains('I am nine years old.'));
      expect(customEn, contains('Al-Noor School'));
      expect(customEn, contains('Baghdad'));
    });

    test(
      'speaking_book_g4.json parses 31 words across 2 units (folded into grade4_merged in Phase H) and persists Speaking progress & fields in Hive',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('wq_speaking_test_');
        try {
          await LocalStorageService.instance.initForTest(tempDir.path);

          final rawPack = jsonDecode(
            File('assets/data/speaking_book_g4.json').readAsStringSync(),
          ) as Map<String, dynamic>;
          final bundledPack = VocabPack.fromJson(rawPack);
          expect(bundledPack.packId, 'speaking_book_g4');
          expect(bundledPack.units.length, 2);
          expect(bundledPack.totalWords, 31);

          // Standalone speaking_book_g4 is purged in Phase H (unique words folded into grade4_merged)
          await LocalStorageService.instance.seedOrUpgradeBuiltinPack(bundledPack);
          final storedPacks = LocalStorageService.instance.getAllPacks();
          expect(
            storedPacks.any((p) => p.packId == 'speaking_book_g4'),
            isFalse,
          );

          // Persist per-profile SpeakingLessonProgress (0..4 stars)
          final service = SpeakingService(LocalStorageService.instance);
          final notifier = SpeakingProgressNotifier(service, 'child_1');
          expect(notifier.progressFor('ch1_l1').stars, 0);

          expect(
            await notifier.markActivityDone('ch1_l1', SpeakingActivityType.rolePlay),
            isTrue,
          );
          expect(
            await notifier.markActivityDone('ch1_l1', SpeakingActivityType.rolePlay),
            isFalse,
          );
          await notifier.markActivityDone('ch1_l1', SpeakingActivityType.expressions);
          await notifier.markActivityDone('ch1_l1', SpeakingActivityType.topic);
          await notifier.markActivityDone('ch1_l1', SpeakingActivityType.interview);
          expect(notifier.progressFor('ch1_l1').stars, 4);
          expect(notifier.progressFor('ch1_l1').isFullyCompleted, isTrue);

          // Reload from Hive and confirm persistence
          final reloaded = service.getProgressForProfile('child_1');
          expect(reloaded['ch1_l1']?.stars, 4);

          // Persist custom fill-in-the-blank fields per profile
          final fieldsNotifier = SpeakingFieldsNotifier(service, 'child_1');
          await fieldsNotifier.setFields({
            'name': 'Ali',
            'age': 'ten',
            'school': 'Al-Fajr',
            'city': 'Basra',
          });
          final reloadedFields = service.getTopicFieldsForProfile('child_1');
          expect(reloadedFields['name'], 'Ali');
          expect(reloadedFields['city'], 'Basra');

          // Parent Studio Speaking JSON import merges a new Chapter 2 cleanly
          const chapter2Json = '''
          {
            "chapter_id": "ch2",
            "order": 2,
            "title_en": "Chapter 2: At School",
            "title_ar": "الفصل الثاني: في المدرسة",
            "lessons": [
              {
                "lesson_id": "ch2_l1",
                "order": 1,
                "title_en": "Lesson 1: My Classroom",
                "title_ar": "الدرس الأول: صفي",
                "conversation": [
                  {"id": "c1", "speaker": "ali", "en": "Where is your desk?", "ar": "أين رحلتك؟"}
                ],
                "useful_expressions": [],
                "speaking_topic": {"title_en": "My Class", "title_ar": "صفي", "template_en": "My class is big."},
                "interview_questions": []
              }
            ]
          }
          ''';
          final importedCount = await service.importFromJsonString(chapter2Json);
          expect(importedCount, 1);

          final baseBook = SpeakingBook.fromJson(
            jsonDecode(
              File('assets/data/speaking_lessons.json').readAsStringSync(),
            ) as Map<String, dynamic>,
          );
          final merged = baseBook.mergeWith(service.getImportedChapters());
          expect(merged.chapters.length, 2);
          expect(merged.allLessons.length, 3);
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
