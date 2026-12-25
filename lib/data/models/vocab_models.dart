import 'dart:convert';

enum AgeMode {
  standard,
  earlyKids;

  String get wireValue => this == AgeMode.earlyKids ? 'early_kids' : 'standard';

  static AgeMode fromWire(String? value) {
    if (value == 'early_kids') return AgeMode.earlyKids;
    return AgeMode.standard;
  }
}

class VocabWord {
  const VocabWord({
    required this.id,
    required this.en,
    required this.ar,
    required this.ttsText,
    this.visual = '',
    this.audio = '',
    this.unitId = '',
    this.packId = '',
  });

  final String id;
  final String en;
  final String ar;
  final String ttsText;
  final String visual;
  final String audio;
  final String unitId;
  final String packId;

  /// Primary clean English word (e.g. "a lot of" from "a lot of / lots of")
  String get cleanEn => en.split('/').first.trim();

  /// Primary clean Arabic meaning for compact displays
  String get shortAr => ar.split('/').first.split('،').first.trim();

  VocabWord copyWith({
    String? id,
    String? en,
    String? ar,
    String? ttsText,
    String? visual,
    String? audio,
    String? unitId,
    String? packId,
  }) {
    return VocabWord(
      id: id ?? this.id,
      en: en ?? this.en,
      ar: ar ?? this.ar,
      ttsText: ttsText ?? this.ttsText,
      visual: visual ?? this.visual,
      audio: audio ?? this.audio,
      unitId: unitId ?? this.unitId,
      packId: packId ?? this.packId,
    );
  }

  factory VocabWord.fromJson(
    Map<String, dynamic> json, {
    String unitId = '',
    String packId = '',
  }) {
    final en = (json['en'] ?? '').toString().trim();
    final tts = (json['tts_text'] ?? '').toString().trim();
    return VocabWord(
      id: (json['id'] ?? '${packId}_${en.hashCode}').toString(),
      en: en,
      ar: (json['ar'] ?? '').toString().trim(),
      ttsText: tts.isNotEmpty ? tts : en.split('/').first.trim(),
      visual: (json['visual'] ?? '').toString().trim(),
      audio: (json['audio'] ?? '').toString().trim(),
      unitId: (json['unit_id'] ?? unitId).toString(),
      packId: (json['pack_id'] ?? packId).toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'en': en,
        'ar': ar,
        'tts_text': ttsText,
        'visual': visual,
        'audio': audio,
      };
}

class VocabUnit {
  const VocabUnit({
    required this.unitId,
    required this.order,
    required this.title,
    this.titleEn = '',
    this.themeIcon = 'book_3d',
    this.enabled = true,
    required this.words,
  });

  final String unitId;
  final int order;
  final String title;
  final String titleEn;
  final String themeIcon;
  final bool enabled;
  final List<VocabWord> words;

  VocabUnit copyWith({
    String? unitId,
    int? order,
    String? title,
    String? titleEn,
    String? themeIcon,
    bool? enabled,
    List<VocabWord>? words,
  }) {
    return VocabUnit(
      unitId: unitId ?? this.unitId,
      order: order ?? this.order,
      title: title ?? this.title,
      titleEn: titleEn ?? this.titleEn,
      themeIcon: themeIcon ?? this.themeIcon,
      enabled: enabled ?? this.enabled,
      words: words ?? this.words,
    );
  }

  factory VocabUnit.fromJson(
    Map<String, dynamic> json, {
    required String packId,
    int fallbackOrder = 1,
  }) {
    final unitId = (json['unit_id'] ?? '${packId}_u$fallbackOrder').toString();
    final rawWords = (json['words'] as List<dynamic>? ?? []);
    final words = rawWords
        .whereType<Map>()
        .map(
          (w) => VocabWord.fromJson(
            Map<String, dynamic>.from(w),
            unitId: unitId,
            packId: packId,
          ),
        )
        .toList();

    return VocabUnit(
      unitId: unitId,
      order: (json['order'] as num?)?.toInt() ?? fallbackOrder,
      title: (json['title'] ?? 'الوحدة $fallbackOrder').toString(),
      titleEn: (json['title_en'] ?? 'Unit $fallbackOrder').toString(),
      themeIcon: (json['theme_icon'] ?? 'book_3d').toString(),
      enabled: json['enabled'] is bool ? json['enabled'] as bool : true,
      words: words,
    );
  }

  Map<String, dynamic> toJson() => {
        'unit_id': unitId,
        'order': order,
        'title': title,
        'title_en': titleEn,
        'theme_icon': themeIcon,
        'enabled': enabled,
        'words': words.map((w) => w.toJson()).toList(),
      };
}

class VocabPack {
  const VocabPack({
    this.schemaVersion = 1,
    required this.packId,
    required this.title,
    this.subtitle = '',
    this.ageMode = AgeMode.standard,
    this.icon = 'book_3d',
    this.accentColor = '#2563EB',
    this.isBuiltin = false,
    required this.units,
  });

  final int schemaVersion;
  final String packId;
  final String title;
  final String subtitle;
  final AgeMode ageMode;
  final String icon;
  final String accentColor;
  final bool isBuiltin;
  final List<VocabUnit> units;

  int get totalWords => units.fold(0, (sum, u) => sum + u.words.length);

  List<VocabUnit> get enabledUnits => units.where((u) => u.enabled).toList();

  List<VocabWord> get allWords => [
        for (final u in units) ...u.words,
      ];

  List<VocabWord> get activeWords => [
        for (final u in enabledUnits) ...u.words,
      ];

  VocabPack copyWith({
    int? schemaVersion,
    String? packId,
    String? title,
    String? subtitle,
    AgeMode? ageMode,
    String? icon,
    String? accentColor,
    bool? isBuiltin,
    List<VocabUnit>? units,
  }) {
    return VocabPack(
      schemaVersion: schemaVersion ?? this.schemaVersion,
      packId: packId ?? this.packId,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      ageMode: ageMode ?? this.ageMode,
      icon: icon ?? this.icon,
      accentColor: accentColor ?? this.accentColor,
      isBuiltin: isBuiltin ?? this.isBuiltin,
      units: units ?? this.units,
    );
  }

  /// Non-destructively upgrades an existing stored built-in pack with a newer
  /// bundled curriculum pack while preserving:
  /// - existing unit enabled/disabled toggles (new units default to enabled)
  /// - any custom words manually added by parents inside existing units
  /// - any custom units manually added by parents to this pack
  static VocabPack mergeUpgrade({
    required VocabPack stored,
    required VocabPack bundled,
  }) {
    final storedUnitsById = {
      for (final u in stored.units) u.unitId: u,
    };
    final bundledUnitIds = <String>{};
    final mergedUnits = <VocabUnit>[];

    for (final bUnit in bundled.units) {
      bundledUnitIds.add(bUnit.unitId);
      final sUnit = storedUnitsById[bUnit.unitId];
      if (sUnit == null) {
        mergedUnits.add(bUnit);
      } else {
        final bundledIds = {for (final w in bUnit.words) w.id};
        final bundledEnKeys = {
          for (final w in bUnit.words) w.en.trim().toLowerCase(),
        };
        final customParentWords = [
          for (final w in sUnit.words)
            if (!bundledIds.contains(w.id) &&
                !bundledEnKeys.contains(w.en.trim().toLowerCase()))
              w,
        ];
        mergedUnits.add(
          bUnit.copyWith(
            enabled: sUnit.enabled,
            words: [...bUnit.words, ...customParentWords],
          ),
        );
      }
    }

    // Preserve any completely custom units added by parents
    for (final sUnit in stored.units) {
      if (!bundledUnitIds.contains(sUnit.unitId)) {
        mergedUnits.add(sUnit);
      }
    }

    return bundled.copyWith(
      units: mergedUnits,
    );
  }

  /// Dynamically builds the default composite Grade 4 pack (`grade4_merged`)
  /// combining all enabled units from [grade4] (378 words, 7 units) and
  /// [speakingA2] (554 words, 18 units), plus folding in any unique words from
  /// [speakingBookG4] so zero words from Chapter 1 Speaking Book are lost.
  static VocabPack buildGrade4Merged({
    required VocabPack grade4,
    required VocabPack speakingA2,
    VocabPack? speakingBookG4,
    Map<String, bool> unitOverrides = const {},
  }) {
    final seenEn = <String>{};
    final units = <VocabUnit>[];
    var order = 1;

    void appendFrom(VocabPack source) {
      for (final u in source.units) {
        if (!u.enabled) continue;
        final enabledOverride = unitOverrides[u.unitId];
        for (final w in u.words) {
          seenEn.add(w.en.trim().toLowerCase());
        }
        units.add(
          u.copyWith(
            order: order++,
            enabled: enabledOverride ?? true,
          ),
        );
      }
    }

    appendFrom(grade4);
    appendFrom(speakingA2);

    if (speakingBookG4 != null) {
      final extraWords = <VocabWord>[];
      for (final w in speakingBookG4.allWords) {
        final key = w.en.trim().toLowerCase();
        if (key.isNotEmpty && seenEn.add(key)) {
          extraWords.add(w.copyWith(unitId: 'g4_merged_spk_ch1', packId: 'grade4_merged'));
        }
      }
      if (extraWords.isNotEmpty) {
        units.add(
          VocabUnit(
            unitId: 'g4_merged_spk_ch1',
            order: order++,
            title: 'عبارات كتاب السبيكنك (الفصل الأول)',
            titleEn: 'Speaking Book Ch.1',
            themeIcon: 'mic_3d',
            enabled: unitOverrides['g4_merged_spk_ch1'] ?? true,
            words: extraWords,
          ),
        );
      }
    }

    return VocabPack(
      schemaVersion: 2,
      packId: 'grade4_merged',
      title: 'الصف الرابع الشامل: المنهج + السبيكنك',
      subtitle: 'المنهج المدرسي الكامل + مفردات السبيكنك والمحادثة A2',
      ageMode: AgeMode.standard,
      icon: 'book_3d',
      accentColor: '#2563EB',
      isBuiltin: true,
      units: units,
    );
  }

  factory VocabPack.fromJson(Map<String, dynamic> json) {
    final packId = (json['pack_id'] ?? 'custom_${DateTime.now().millisecondsSinceEpoch}').toString();
    final rawUnits = (json['units'] as List<dynamic>? ?? []);
    final units = <VocabUnit>[];
    for (var i = 0; i < rawUnits.length; i++) {
      final raw = rawUnits[i];
      if (raw is Map) {
        units.add(
          VocabUnit.fromJson(
            Map<String, dynamic>.from(raw),
            packId: packId,
            fallbackOrder: i + 1,
          ),
        );
      }
    }
    units.sort((a, b) => a.order.compareTo(b.order));

    return VocabPack(
      schemaVersion: (json['schema_version'] as num?)?.toInt() ?? 1,
      packId: packId,
      title: (json['title'] ?? 'حزمة مخصصة').toString(),
      subtitle: (json['subtitle'] ?? '').toString(),
      ageMode: AgeMode.fromWire(json['age_mode']?.toString()),
      icon: (json['icon'] ?? 'book_3d').toString(),
      accentColor: (json['accent_color'] ?? '#2563EB').toString(),
      isBuiltin: json['is_builtin'] == true,
      units: units,
    );
  }

  Map<String, dynamic> toJson() => {
        'schema_version': schemaVersion,
        'pack_id': packId,
        'title': title,
        'subtitle': subtitle,
        'age_mode': ageMode.wireValue,
        'icon': icon,
        'accent_color': accentColor,
        'is_builtin': isBuiltin,
        'total_words': totalWords,
        'units': units.map((u) => u.toJson()).toList(),
      };

  String toPrettyJson() => const JsonEncoder.withIndent('  ').convert(toJson());
}
