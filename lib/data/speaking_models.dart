import 'dart:convert';

class SpeakingTip {
  const SpeakingTip({
    required this.en,
    required this.ar,
  });

  final String en;
  final String ar;

  factory SpeakingTip.fromJson(Map<String, dynamic> json) {
    return SpeakingTip(
      en: (json['en'] ?? '').toString().trim(),
      ar: (json['ar'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'en': en,
        'ar': ar,
      };
}

class SpeakingCharacter {
  const SpeakingCharacter({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    this.voice = 'en-GB-RyanNeural',
    this.side = 'left',
    this.avatar = 'explorer_boy',
  });

  final String id;
  final String nameEn;
  final String nameAr;
  final String voice;
  final String side;
  final String avatar;

  factory SpeakingCharacter.fromJson(Map<String, dynamic> json) {
    return SpeakingCharacter(
      id: (json['id'] ?? '').toString().trim(),
      nameEn: (json['name_en'] ?? '').toString().trim(),
      nameAr: (json['name_ar'] ?? '').toString().trim(),
      voice: (json['voice'] ?? 'en-GB-RyanNeural').toString().trim(),
      side: (json['side'] ?? 'left').toString().trim(),
      avatar: (json['avatar'] ?? 'explorer_boy').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name_en': nameEn,
        'name_ar': nameAr,
        'voice': voice,
        'side': side,
        'avatar': avatar,
      };
}

class DialogueLine {
  const DialogueLine({
    required this.id,
    required this.speaker,
    required this.en,
    required this.ar,
    this.audio = '',
    this.distractors = const [],
  });

  final String id;
  final String speaker;
  final String en;
  final String ar;
  final String audio;
  final List<String> distractors;

  factory DialogueLine.fromJson(Map<String, dynamic> json) {
    final rawDistractors = json['distractors'] as List<dynamic>? ?? const [];
    return DialogueLine(
      id: (json['id'] ?? '').toString().trim(),
      speaker: (json['speaker'] ?? '').toString().trim(),
      en: (json['en'] ?? '').toString().trim(),
      ar: (json['ar'] ?? '').toString().trim(),
      audio: (json['audio'] ?? '').toString().trim(),
      distractors: rawDistractors
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'speaker': speaker,
        'en': en,
        'ar': ar,
        'audio': audio,
        'distractors': distractors,
      };
}

class SpeakingVocabItem {
  const SpeakingVocabItem({
    required this.en,
    required this.ar,
    this.audio = '',
  });

  final String en;
  final String ar;
  final String audio;

  factory SpeakingVocabItem.fromJson(Map<String, dynamic> json) {
    return SpeakingVocabItem(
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

class UsefulExpression {
  const UsefulExpression({
    required this.id,
    required this.patternEn,
    required this.exampleEn,
    required this.ar,
    required this.tiles,
    this.audio = '',
  });

  final String id;
  final String patternEn;
  final String exampleEn;
  final String ar;
  final List<String> tiles;
  final String audio;

  factory UsefulExpression.fromJson(Map<String, dynamic> json) {
    final example = (json['example_en'] ?? '').toString().trim();
    final rawTiles = json['tiles'] as List<dynamic>? ?? const [];
    final parsedTiles = rawTiles
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return UsefulExpression(
      id: (json['id'] ?? '').toString().trim(),
      patternEn: (json['pattern_en'] ?? example).toString().trim(),
      exampleEn: example,
      ar: (json['ar'] ?? '').toString().trim(),
      tiles: parsedTiles.isNotEmpty
          ? parsedTiles
          : example.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList(),
      audio: (json['audio'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'pattern_en': patternEn,
        'example_en': exampleEn,
        'ar': ar,
        'tiles': tiles,
        'audio': audio,
      };
}

class SpeakingTopicField {
  const SpeakingTopicField({
    required this.key,
    required this.labelAr,
    this.placeholder = '',
    this.defaultValue = '',
  });

  final String key;
  final String labelAr;
  final String placeholder;
  final String defaultValue;

  factory SpeakingTopicField.fromJson(Map<String, dynamic> json) {
    return SpeakingTopicField(
      key: (json['key'] ?? '').toString().trim(),
      labelAr: (json['label_ar'] ?? '').toString().trim(),
      placeholder: (json['placeholder'] ?? '').toString().trim(),
      defaultValue: (json['default'] ?? json['default_value'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'key': key,
        'label_ar': labelAr,
        'placeholder': placeholder,
        'default': defaultValue,
      };
}

class SpeakingTopic {
  const SpeakingTopic({
    required this.titleEn,
    required this.titleAr,
    this.instructionAr = '',
    required this.templateEn,
    this.templateAr = '',
    this.fields = const [],
    this.sampleAudio = '',
  });

  final String titleEn;
  final String titleAr;
  final String instructionAr;
  final String templateEn;
  final String templateAr;
  final List<SpeakingTopicField> fields;
  final String sampleAudio;

  /// Substitutes `{key}` placeholders using [values] with fallback to field defaults.
  String renderEnglish(Map<String, String> values) =>
      _renderTemplate(templateEn, values);

  /// Substitutes `{key}` placeholders in the Arabic translation template.
  String renderArabic(Map<String, String> values) =>
      _renderTemplate(templateAr, values);

  /// Returns true if every field matches its default (so bundled sample audio matches).
  bool matchesDefaults(Map<String, String> values) {
    for (final field in fields) {
      final current = (values[field.key] ?? '').trim();
      if (current.isNotEmpty &&
          current.toLowerCase() != field.defaultValue.trim().toLowerCase()) {
        return false;
      }
    }
    return true;
  }

  String _renderTemplate(String template, Map<String, String> values) {
    var result = template;
    for (final field in fields) {
      final custom = (values[field.key] ?? '').trim();
      final replacement = custom.isNotEmpty ? custom : field.defaultValue;
      result = result.replaceAll('{${field.key}}', replacement);
    }
    return result;
  }

  factory SpeakingTopic.fromJson(Map<String, dynamic> json) {
    final rawFields = json['fields'] as List<dynamic>? ?? const [];
    return SpeakingTopic(
      titleEn: (json['title_en'] ?? '').toString().trim(),
      titleAr: (json['title_ar'] ?? '').toString().trim(),
      instructionAr: (json['instruction_ar'] ?? '').toString().trim(),
      templateEn: (json['template_en'] ?? '').toString().trim(),
      templateAr: (json['template_ar'] ?? '').toString().trim(),
      fields: rawFields
          .whereType<Map>()
          .map((f) => SpeakingTopicField.fromJson(Map<String, dynamic>.from(f)))
          .toList(),
      sampleAudio: (json['sample_audio'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'title_en': titleEn,
        'title_ar': titleAr,
        'instruction_ar': instructionAr,
        'template_en': templateEn,
        'template_ar': templateAr,
        'fields': fields.map((f) => f.toJson()).toList(),
        'sample_audio': sampleAudio,
      };
}

class InterviewQuestion {
  const InterviewQuestion({
    required this.id,
    required this.qEn,
    required this.qAr,
    this.starterEn = '',
    this.sampleAnswerEn = '',
    this.audio = '',
  });

  final String id;
  final String qEn;
  final String qAr;
  final String starterEn;
  final String sampleAnswerEn;
  final String audio;

  factory InterviewQuestion.fromJson(Map<String, dynamic> json) {
    return InterviewQuestion(
      id: (json['id'] ?? '').toString().trim(),
      qEn: (json['q_en'] ?? '').toString().trim(),
      qAr: (json['q_ar'] ?? '').toString().trim(),
      starterEn: (json['starter_en'] ?? '').toString().trim(),
      sampleAnswerEn: (json['sample_answer_en'] ?? '').toString().trim(),
      audio: (json['audio'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'q_en': qEn,
        'q_ar': qAr,
        'starter_en': starterEn,
        'sample_answer_en': sampleAnswerEn,
        'audio': audio,
      };
}

class SpeakingLesson {
  const SpeakingLesson({
    required this.lessonId,
    required this.order,
    required this.titleEn,
    required this.titleAr,
    this.icon = 'wave',
    this.accentColor = '#0EA5E9',
    this.contextEn = '',
    this.contextAr = '',
    this.characters = const [],
    this.conversation = const [],
    this.keyVocabulary = const [],
    this.usefulExpressions = const [],
    required this.speakingTopic,
    this.interviewQuestions = const [],
  });

  final String lessonId;
  final int order;
  final String titleEn;
  final String titleAr;
  final String icon;
  final String accentColor;
  final String contextEn;
  final String contextAr;
  final List<SpeakingCharacter> characters;
  final List<DialogueLine> conversation;
  final List<SpeakingVocabItem> keyVocabulary;
  final List<UsefulExpression> usefulExpressions;
  final SpeakingTopic speakingTopic;
  final List<InterviewQuestion> interviewQuestions;

  SpeakingCharacter characterFor(String speakerId) {
    return characters.firstWhere(
      (c) => c.id == speakerId,
      orElse: () => SpeakingCharacter(
        id: speakerId,
        nameEn: speakerId.isEmpty ? 'Speaker' : speakerId,
        nameAr: speakerId.isEmpty ? 'متحدث' : speakerId,
      ),
    );
  }

  factory SpeakingLesson.fromJson(
    Map<String, dynamic> json, {
    int fallbackOrder = 1,
  }) {
    final rawChars = json['characters'] as List<dynamic>? ?? const [];
    final rawConv = json['conversation'] as List<dynamic>? ?? const [];
    final rawVocab = json['key_vocabulary'] as List<dynamic>? ?? const [];
    final rawExpr = json['useful_expressions'] as List<dynamic>? ?? const [];
    final rawTopic = json['speaking_topic'] is Map
        ? Map<String, dynamic>.from(json['speaking_topic'] as Map)
        : const <String, dynamic>{};
    final rawQuestions =
        json['interview_questions'] as List<dynamic>? ?? const [];

    return SpeakingLesson(
      lessonId: (json['lesson_id'] ?? 'lesson_$fallbackOrder').toString().trim(),
      order: (json['order'] as num?)?.toInt() ?? fallbackOrder,
      titleEn: (json['title_en'] ?? 'Lesson $fallbackOrder').toString().trim(),
      titleAr: (json['title_ar'] ?? 'الدرس $fallbackOrder').toString().trim(),
      icon: (json['icon'] ?? 'wave').toString().trim(),
      accentColor: (json['accent_color'] ?? '#0EA5E9').toString().trim(),
      contextEn: (json['context_en'] ?? '').toString().trim(),
      contextAr: (json['context_ar'] ?? '').toString().trim(),
      characters: rawChars
          .whereType<Map>()
          .map((c) => SpeakingCharacter.fromJson(Map<String, dynamic>.from(c)))
          .toList(),
      conversation: rawConv
          .whereType<Map>()
          .map((l) => DialogueLine.fromJson(Map<String, dynamic>.from(l)))
          .toList(),
      keyVocabulary: rawVocab
          .whereType<Map>()
          .map((v) => SpeakingVocabItem.fromJson(Map<String, dynamic>.from(v)))
          .toList(),
      usefulExpressions: rawExpr
          .whereType<Map>()
          .map((e) => UsefulExpression.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      speakingTopic: SpeakingTopic.fromJson(rawTopic),
      interviewQuestions: rawQuestions
          .whereType<Map>()
          .map((q) => InterviewQuestion.fromJson(Map<String, dynamic>.from(q)))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'lesson_id': lessonId,
        'order': order,
        'title_en': titleEn,
        'title_ar': titleAr,
        'icon': icon,
        'accent_color': accentColor,
        'context_en': contextEn,
        'context_ar': contextAr,
        'characters': characters.map((c) => c.toJson()).toList(),
        'conversation': conversation.map((l) => l.toJson()).toList(),
        'key_vocabulary': keyVocabulary.map((v) => v.toJson()).toList(),
        'useful_expressions': usefulExpressions.map((e) => e.toJson()).toList(),
        'speaking_topic': speakingTopic.toJson(),
        'interview_questions':
            interviewQuestions.map((q) => q.toJson()).toList(),
      };
}

class SpeakingChapter {
  const SpeakingChapter({
    required this.chapterId,
    required this.order,
    required this.titleEn,
    required this.titleAr,
    required this.lessons,
  });

  final String chapterId;
  final int order;
  final String titleEn;
  final String titleAr;
  final List<SpeakingLesson> lessons;

  SpeakingChapter copyWith({
    String? chapterId,
    int? order,
    String? titleEn,
    String? titleAr,
    List<SpeakingLesson>? lessons,
  }) {
    return SpeakingChapter(
      chapterId: chapterId ?? this.chapterId,
      order: order ?? this.order,
      titleEn: titleEn ?? this.titleEn,
      titleAr: titleAr ?? this.titleAr,
      lessons: lessons ?? this.lessons,
    );
  }

  factory SpeakingChapter.fromJson(
    Map<String, dynamic> json, {
    int fallbackOrder = 1,
  }) {
    final rawLessons = json['lessons'] as List<dynamic>? ?? const [];
    final lessons = <SpeakingLesson>[];
    for (var i = 0; i < rawLessons.length; i++) {
      final raw = rawLessons[i];
      if (raw is Map) {
        lessons.add(
          SpeakingLesson.fromJson(
            Map<String, dynamic>.from(raw),
            fallbackOrder: i + 1,
          ),
        );
      }
    }
    lessons.sort((a, b) => a.order.compareTo(b.order));

    return SpeakingChapter(
      chapterId:
          (json['chapter_id'] ?? 'ch$fallbackOrder').toString().trim(),
      order: (json['order'] as num?)?.toInt() ?? fallbackOrder,
      titleEn:
          (json['title_en'] ?? 'Chapter $fallbackOrder').toString().trim(),
      titleAr: (json['title_ar'] ?? 'الفصل $fallbackOrder').toString().trim(),
      lessons: lessons,
    );
  }

  Map<String, dynamic> toJson() => {
        'chapter_id': chapterId,
        'order': order,
        'title_en': titleEn,
        'title_ar': titleAr,
        'lessons': lessons.map((l) => l.toJson()).toList(),
      };
}

class SpeakingBook {
  const SpeakingBook({
    this.schemaVersion = 1,
    required this.bookId,
    required this.title,
    this.subtitle = '',
    this.tips = const [],
    required this.chapters,
  });

  final int schemaVersion;
  final String bookId;
  final String title;
  final String subtitle;
  final List<SpeakingTip> tips;
  final List<SpeakingChapter> chapters;

  List<SpeakingLesson> get allLessons => [
        for (final ch in chapters) ...ch.lessons,
      ];

  int get totalDialogueLines =>
      allLessons.fold(0, (sum, l) => sum + l.conversation.length);

  int get totalExpressions =>
      allLessons.fold(0, (sum, l) => sum + l.usefulExpressions.length);

  int get totalInterviewQuestions =>
      allLessons.fold(0, (sum, l) => sum + l.interviewQuestions.length);

  SpeakingBook mergeWith(List<SpeakingChapter> importedChapters) {
    if (importedChapters.isEmpty) return this;
    final chapterMap = <String, SpeakingChapter>{
      for (final ch in chapters) ch.chapterId: ch,
    };

    for (final incoming in importedChapters) {
      final existing = chapterMap[incoming.chapterId];
      if (existing == null) {
        chapterMap[incoming.chapterId] = incoming;
      } else {
        final lessonMap = <String, SpeakingLesson>{
          for (final l in existing.lessons) l.lessonId: l,
        };
        for (final l in incoming.lessons) {
          lessonMap[l.lessonId] = l;
        }
        final mergedLessons = lessonMap.values.toList()
          ..sort((a, b) => a.order.compareTo(b.order));
        chapterMap[incoming.chapterId] = existing.copyWith(
          titleAr: incoming.titleAr.isNotEmpty ? incoming.titleAr : existing.titleAr,
          titleEn: incoming.titleEn.isNotEmpty ? incoming.titleEn : existing.titleEn,
          lessons: mergedLessons,
        );
      }
    }

    final mergedChapters = chapterMap.values.toList()
      ..sort((a, b) => a.order.compareTo(b.order));

    return SpeakingBook(
      schemaVersion: schemaVersion,
      bookId: bookId,
      title: title,
      subtitle: subtitle,
      tips: tips,
      chapters: mergedChapters,
    );
  }

  /// Parses flexible parent-imported JSON:
  /// - Full SpeakingBook (`{"chapters": [...]}`)
  /// - Single SpeakingChapter (`{"chapter_id": ..., "lessons": [...]}`)
  /// - Single SpeakingLesson (`{"lesson_id": ..., "conversation": [...]}`)
  static List<SpeakingChapter> parseImportedChapters(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map) {
      throw const FormatException('الملف ليس كائن JSON صالحاً.');
    }
    final map = Map<String, dynamic>.from(decoded);
    if (map['chapters'] is List) {
      final book = SpeakingBook.fromJson(map);
      return book.chapters;
    }
    if (map['lessons'] is List) {
      return [SpeakingChapter.fromJson(map, fallbackOrder: 99)];
    }
    if (map['conversation'] is List || map['lesson_id'] != null) {
      final lesson = SpeakingLesson.fromJson(map, fallbackOrder: 1);
      return [
        SpeakingChapter(
          chapterId: 'imported_custom',
          order: 99,
          titleEn: 'Imported Lessons',
          titleAr: 'دروس محادثة مستوردة',
          lessons: [lesson],
        ),
      ];
    }
    throw const FormatException(
      'لم يتم العثور على chapters أو lessons أو conversation في ملف المحادثة.',
    );
  }

  factory SpeakingBook.fromJson(Map<String, dynamic> json) {
    final rawTips = json['tips'] as List<dynamic>? ?? const [];
    final rawChapters = json['chapters'] as List<dynamic>? ?? const [];
    final chapters = <SpeakingChapter>[];
    for (var i = 0; i < rawChapters.length; i++) {
      final raw = rawChapters[i];
      if (raw is Map) {
        chapters.add(
          SpeakingChapter.fromJson(
            Map<String, dynamic>.from(raw),
            fallbackOrder: i + 1,
          ),
        );
      }
    }
    chapters.sort((a, b) => a.order.compareTo(b.order));

    return SpeakingBook(
      schemaVersion: (json['schema_version'] as num?)?.toInt() ?? 1,
      bookId: (json['book_id'] ?? 'grade4_speaking_book').toString().trim(),
      title: (json['title'] ?? 'نادي المحادثة').toString().trim(),
      subtitle: (json['subtitle'] ?? '').toString().trim(),
      tips: rawTips
          .whereType<Map>()
          .map((t) => SpeakingTip.fromJson(Map<String, dynamic>.from(t)))
          .toList(),
      chapters: chapters,
    );
  }

  Map<String, dynamic> toJson() => {
        'schema_version': schemaVersion,
        'book_id': bookId,
        'title': title,
        'subtitle': subtitle,
        'tips': tips.map((t) => t.toJson()).toList(),
        'chapters': chapters.map((c) => c.toJson()).toList(),
      };
}

class SpeakingLessonProgress {
  const SpeakingLessonProgress({
    required this.lessonId,
    this.rolePlayDone = false,
    this.expressionsDone = false,
    this.topicDone = false,
    this.interviewDone = false,
  });

  final String lessonId;
  final bool rolePlayDone;
  final bool expressionsDone;
  final bool topicDone;
  final bool interviewDone;

  /// 0–4 stars: 1 star for each completed Speaking Stage activity.
  int get stars =>
      (rolePlayDone ? 1 : 0) +
      (expressionsDone ? 1 : 0) +
      (topicDone ? 1 : 0) +
      (interviewDone ? 1 : 0);

  bool get isFullyCompleted => stars == 4;

  SpeakingLessonProgress copyWith({
    String? lessonId,
    bool? rolePlayDone,
    bool? expressionsDone,
    bool? topicDone,
    bool? interviewDone,
  }) {
    return SpeakingLessonProgress(
      lessonId: lessonId ?? this.lessonId,
      rolePlayDone: rolePlayDone ?? this.rolePlayDone,
      expressionsDone: expressionsDone ?? this.expressionsDone,
      topicDone: topicDone ?? this.topicDone,
      interviewDone: interviewDone ?? this.interviewDone,
    );
  }

  factory SpeakingLessonProgress.fromJson(Map<String, dynamic> json) {
    return SpeakingLessonProgress(
      lessonId: (json['lesson_id'] ?? '').toString(),
      rolePlayDone: json['role_play_done'] == true,
      expressionsDone: json['expressions_done'] == true,
      topicDone: json['topic_done'] == true,
      interviewDone: json['interview_done'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'lesson_id': lessonId,
        'role_play_done': rolePlayDone,
        'expressions_done': expressionsDone,
        'topic_done': topicDone,
        'interview_done': interviewDone,
      };
}
