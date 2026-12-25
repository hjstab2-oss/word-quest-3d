import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers/app_providers.dart';
import '../data/repositories/local_storage_service.dart';
import '../data/speaking_models.dart';

/// Service responsible for loading the bundled Speaking Book JSON,
/// merging any parent-imported chapters stored in Hive, and persisting
/// per-profile lesson completion stars and personalized speaking-card fields.
class SpeakingService {
  SpeakingService(this._storage);

  static const String builtinBookAsset = 'assets/data/speaking_lessons.json';

  final LocalStorageService _storage;

  Future<SpeakingBook> loadBook() async {
    final rawJson = await rootBundle.loadString(builtinBookAsset);
    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    final baseBook = SpeakingBook.fromJson(decoded);
    final imported = _storage.getImportedSpeakingChapters();
    return baseBook.mergeWith(imported);
  }

  /// Parses & persists parent-imported Speaking JSON (full book, chapter, or lesson)
  /// and returns the number of imported lessons.
  Future<int> importFromJsonString(String rawJson) async {
    final chapters = SpeakingBook.parseImportedChapters(rawJson);
    final lessonCount =
        chapters.fold<int>(0, (sum, ch) => sum + ch.lessons.length);
    if (lessonCount == 0) {
      throw const FormatException('لم يتم العثور على دروس محادثة صالحة في الملف.');
    }
    await _storage.saveImportedSpeakingChapters(chapters);
    return lessonCount;
  }

  List<SpeakingChapter> getImportedChapters() =>
      _storage.getImportedSpeakingChapters();

  Future<void> clearImportedChapters() =>
      _storage.clearImportedSpeakingChapters();

  Map<String, SpeakingLessonProgress> getProgressForProfile(String profileId) =>
      _storage.getSpeakingProgressForProfile(profileId);

  Future<void> saveProgress(
    String profileId,
    SpeakingLessonProgress progress,
  ) =>
      _storage.saveSpeakingProgress(profileId, progress);

  Map<String, String> getTopicFieldsForProfile(String profileId) =>
      _storage.getSpeakingTopicFields(profileId);

  Future<void> saveTopicFields(
    String profileId,
    Map<String, String> fields,
  ) =>
      _storage.saveSpeakingTopicFields(profileId, fields);
}

final speakingServiceProvider = Provider<SpeakingService>(
  (ref) => SpeakingService(ref.watch(storageProvider)),
);

/// Bump counter to force [speakingBookProvider] to reload after Parent Studio imports.
final speakingBookVersionProvider = StateProvider<int>((ref) => 0);

final speakingBookProvider = FutureProvider<SpeakingBook>((ref) async {
  ref.watch(speakingBookVersionProvider);
  final service = ref.watch(speakingServiceProvider);
  return service.loadBook();
});

// -------------------- PER-PROFILE SPEAKING PROGRESS --------------------

enum SpeakingActivityType {
  rolePlay,
  expressions,
  topic,
  interview,
}

class SpeakingProgressNotifier
    extends StateNotifier<Map<String, SpeakingLessonProgress>> {
  SpeakingProgressNotifier(this._service, this._profileId)
      : super(_service.getProgressForProfile(_profileId));

  final SpeakingService _service;
  final String _profileId;

  SpeakingLessonProgress progressFor(String lessonId) {
    return state[lessonId] ?? SpeakingLessonProgress(lessonId: lessonId);
  }

  /// Marks an activity complete for [lessonId]. Returns `true` if this is
  /// the first time the child earned this star.
  Future<bool> markActivityDone(
    String lessonId,
    SpeakingActivityType activity,
  ) async {
    final existing = progressFor(lessonId);
    final alreadyDone = switch (activity) {
      SpeakingActivityType.rolePlay => existing.rolePlayDone,
      SpeakingActivityType.expressions => existing.expressionsDone,
      SpeakingActivityType.topic => existing.topicDone,
      SpeakingActivityType.interview => existing.interviewDone,
    };
    if (alreadyDone) return false;

    final updated = switch (activity) {
      SpeakingActivityType.rolePlay => existing.copyWith(rolePlayDone: true),
      SpeakingActivityType.expressions =>
        existing.copyWith(expressionsDone: true),
      SpeakingActivityType.topic => existing.copyWith(topicDone: true),
      SpeakingActivityType.interview => existing.copyWith(interviewDone: true),
    };

    await _service.saveProgress(_profileId, updated);
    state = {...state, lessonId: updated};
    return true;
  }
}

final speakingProgressProvider = StateNotifierProvider<
    SpeakingProgressNotifier, Map<String, SpeakingLessonProgress>>((ref) {
  final profile = ref.watch(activeProfileProvider);
  return SpeakingProgressNotifier(
    ref.watch(speakingServiceProvider),
    profile.id,
  );
});

// -------------------- PER-PROFILE SPEAKING CARD FIELDS --------------------

class SpeakingFieldsNotifier extends StateNotifier<Map<String, String>> {
  SpeakingFieldsNotifier(this._service, this._profileId)
      : super(_service.getTopicFieldsForProfile(_profileId));

  final SpeakingService _service;
  final String _profileId;

  Future<void> setField(String key, String value) async {
    final updated = {...state, key: value};
    await _service.saveTopicFields(_profileId, updated);
    state = updated;
  }

  Future<void> setFields(Map<String, String> values) async {
    final updated = {...state, ...values};
    await _service.saveTopicFields(_profileId, updated);
    state = updated;
  }
}

final speakingFieldsProvider =
    StateNotifierProvider<SpeakingFieldsNotifier, Map<String, String>>((ref) {
  final profile = ref.watch(activeProfileProvider);
  return SpeakingFieldsNotifier(
    ref.watch(speakingServiceProvider),
    profile.id,
  );
});
