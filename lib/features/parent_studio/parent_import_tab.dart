import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/tactile_3d_button.dart';
import '../../data/models/vocab_models.dart';
import '../../data/providers/app_providers.dart';
import '../../providers/speaking_providers.dart';

enum _ImportMode { addNewPack, replaceCurrentPack }

/// Bulk Import & Quick Paste tab in Parent Studio:
/// - Import `.json` or `.csv` (`unit_title,en,ar,visual`) via `file_picker`
/// - Explicit choice: "إضافة كحزمة جديدة" OR "استبدال كلمات الحزمة الحالية"
/// - Quick Paste Mode: `English = عربي` lines to create or replace a unit
class ParentImportTab extends ConsumerStatefulWidget {
  const ParentImportTab({super.key});

  @override
  ConsumerState<ParentImportTab> createState() => _ParentImportTabState();
}

class _ParentImportTabState extends ConsumerState<ParentImportTab> {
  _ImportMode _importMode = _ImportMode.addNewPack;
  String? _targetPackId;

  final _pasteUnitTitleCtrl = TextEditingController(text: 'وحدة سريعة جديدة');
  final _pasteAreaCtrl = TextEditingController();
  bool _pasteReplaceFirstUnit = false;

  @override
  void dispose() {
    _pasteUnitTitleCtrl.dispose();
    _pasteAreaCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final packs = ref.watch(packsProvider);
    final activePack = ref.watch(activePackProvider);
    ref.watch(speakingBookVersionProvider);
    final importedSpeakingChapters =
        ref.read(speakingServiceProvider).getImportedChapters();
    final importedSpeakingLessonCount = importedSpeakingChapters.fold<int>(
      0,
      (sum, ch) => sum + ch.lessons.length,
    );
    final selectedPack = packs.firstWhere(
      (p) => p.packId == _targetPackId,
      orElse: () => activePack,
    );

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // Mode & Target Pack Selector
        Tactile3DCard(
          color: Colors.white,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '1. استيراد ملف JSON أو CSV',
                style: AppTheme.arabicText(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'تنسيق CSV المدعوم: unit_title,en,ar,visual',
                style: AppTheme.arabicText(
                  fontSize: 12.5,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 12),
              RadioGroup<_ImportMode>(
                groupValue: _importMode,
                onChanged: (v) {
                  if (v != null) setState(() => _importMode = v);
                },
                child: Column(
                  children: [
                    RadioListTile<_ImportMode>(
                      value: _ImportMode.addNewPack,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'إضافة كحزمة جديدة',
                        style: AppTheme.arabicText(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    RadioListTile<_ImportMode>(
                      value: _ImportMode.replaceCurrentPack,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'استبدال كلمات الحزمة الحالية',
                        style: AppTheme.arabicText(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_importMode == _ImportMode.replaceCurrentPack) ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: selectedPack.packId,
                  decoration: InputDecoration(
                    labelText: 'الحزمة المستهدفة للاستبدال',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  items: [
                    for (final p in packs)
                      DropdownMenuItem(
                        value: p.packId,
                        child: Text(
                          p.title,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.arabicText(fontSize: 14),
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _targetPackId = v),
                ),
              ],
              const SizedBox(height: 14),
              Tactile3DButton(
                color: AppColors.ocean,
                onPressed: () => _pickAndImportFile(selectedPack),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.upload_file_rounded, color: Colors.white),
                    const SizedBox(width: 8),
                    Text(
                      'اختر ملف (.json أو .csv)',
                      style: AppTheme.arabicText(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Quick Paste Mode
        Tactile3DCard(
          color: Colors.white,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '2. وضع اللصق السريع (Quick Paste)',
                style: AppTheme.arabicText(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'اكتب أو الصق كل كلمة في سطر بصيغة: English = عربي',
                style: AppTheme.arabicText(
                  fontSize: 12.5,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: selectedPack.packId,
                decoration: InputDecoration(
                  labelText: 'الحزمة المستهدفة',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                items: [
                  for (final p in packs)
                    DropdownMenuItem(
                      value: p.packId,
                      child: Text(
                        p.title,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.arabicText(fontSize: 14),
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _targetPackId = v),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _pasteUnitTitleCtrl,
                decoration: InputDecoration(
                  labelText: 'اسم الوحدة',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'استبدال كلمات الحزمة بهذه الوحدة فقط',
                  style: AppTheme.arabicText(fontSize: 14),
                ),
                value: _pasteReplaceFirstUnit,
                onChanged: (v) => setState(() => _pasteReplaceFirstUnit = v),
              ),
              TextField(
                controller: _pasteAreaCtrl,
                maxLines: 6,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  hintText: 'Apple = تفاحة\nSun = شمس\nHappy = سعيد',
                  filled: true,
                  fillColor: AppColors.cream,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Tactile3DButton(
                color: AppColors.emerald,
                onPressed: () => _applyQuickPaste(selectedPack),
                child: Text(
                  _pasteReplaceFirstUnit
                      ? 'استبدال كلمات الحزمة الآن'
                      : 'إضافة الوحدة فوراً',
                  style: AppTheme.arabicText(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 3. Speaking Book JSON Import (Extensible Chapters & Lessons)
        Tactile3DCard(
          color: Colors.white,
          rimColor: const Color(0xFF7C3AED),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text('🎭', style: TextStyle(fontSize: 22)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '3. دروس مسرح المحادثة (Speaking JSON)',
                      style: AppTheme.arabicText(
                        fontSize: 17.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'استورد فصولاً أو دروساً جديدة من كتاب السبيكنك بصيغة JSON لتظهر فوراً داخل مسرح المحادثة دون إعادة بناء التطبيق.',
                style: AppTheme.arabicText(
                  fontSize: 12.5,
                  color: AppColors.textMuted,
                ),
              ),
              if (importedSpeakingLessonCount > 0) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3E8FF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'يوجد حالياً $importedSpeakingLessonCount درس محادثة مستورد (${importedSpeakingChapters.length} فصل).',
                          style: AppTheme.arabicText(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.royalDark,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _clearImportedSpeakingLessons,
                        child: Text(
                          'مسح المستورد',
                          style: AppTheme.arabicText(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.coralDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Tactile3DButton(
                color: const Color(0xFF7C3AED),
                gradientColors: const [
                  Color(0xFF8B5CF6),
                  Color(0xFF14B8A6),
                ],
                onPressed: _pickAndImportSpeakingJson,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.mic_rounded, color: Colors.white),
                    const SizedBox(width: 8),
                    Text(
                      'استيراد دروس محادثة (Speaking JSON)',
                      style: AppTheme.arabicText(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _pickAndImportFile(VocabPack targetPack) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json', 'csv'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final picked = result.files.first;
      String content;
      if (picked.bytes != null) {
        content = utf8.decode(picked.bytes!);
      } else if (picked.path != null) {
        content = await File(picked.path!).readAsString();
      } else {
        return;
      }

      final ext = (picked.extension ?? '').toLowerCase();
      late VocabPack parsedPack;

      if (ext == 'json') {
        final decoded = jsonDecode(content) as Map<String, dynamic>;
        parsedPack = VocabPack.fromJson(decoded).copyWith(isBuiltin: false);
      } else {
        parsedPack = _parseCsvToPack(content, picked.name);
      }

      if (parsedPack.totalWords == 0) {
        _showSnack('لم يتم العثور على كلمات صالحة في الملف.');
        return;
      }

      if (_importMode == _ImportMode.addNewPack) {
        final uniqueId = 'custom_${DateTime.now().millisecondsSinceEpoch}';
        final newPack = parsedPack.copyWith(
          packId: uniqueId,
          isBuiltin: false,
        );
        await ref.read(packsProvider.notifier).savePack(newPack);
        _showSnack('تمت إضافة الحزمة "${newPack.title}" (${newPack.totalWords} كلمة) بنجاح!');
      } else {
        final replaced = targetPack.copyWith(units: parsedPack.units);
        await ref.read(packsProvider.notifier).savePack(replaced);
        _showSnack('تم استبدال كلمات "${targetPack.title}" (${replaced.totalWords} كلمة) بنجاح!');
      }
    } catch (e) {
      _showSnack('تعذر قراءة الملف: $e');
    }
  }

  VocabPack _parseCsvToPack(String csvText, String filename) {
    final rows = const CsvToListConverter(eol: '\n').convert(
      csvText.replaceAll('\r\n', '\n'),
    );
    final packId = 'csv_${DateTime.now().millisecondsSinceEpoch}';
    final Map<String, List<VocabWord>> grouped = {};

    for (var i = 0; i < rows.length; i++) {
      final row = rows[i].map((e) => e.toString().trim()).toList();
      if (row.length < 3) continue;
      // Skip header row
      if (i == 0 &&
          row[0].toLowerCase().contains('unit') &&
          row[1].toLowerCase() == 'en') {
        continue;
      }
      final unitTitle = row[0].isEmpty ? 'الوحدة الأولى' : row[0];
      final en = row[1];
      final ar = row[2];
      final visual = row.length >= 4 ? row[3] : '';
      if (en.isEmpty || ar.isEmpty) continue;

      final list = grouped.putIfAbsent(unitTitle, () => []);
      list.add(
        VocabWord(
          id: '${packId}_${i}_${en.hashCode}',
          en: en,
          ar: ar,
          ttsText: en.split('/').first.trim(),
          visual: visual,
          packId: packId,
        ),
      );
    }

    final units = <VocabUnit>[];
    int order = 1;
    grouped.forEach((title, words) {
      final unitId = '${packId}_u$order';
      units.add(
        VocabUnit(
          unitId: unitId,
          order: order,
          title: title,
          titleEn: 'Unit $order',
          words: [for (final w in words) w.copyWith(unitId: unitId)],
        ),
      );
      order++;
    });

    return VocabPack(
      packId: packId,
      title: filename.replaceAll(RegExp(r'\.(csv|json)$', caseSensitive: false), ''),
      subtitle: 'مستوردة من ملف CSV',
      isBuiltin: false,
      units: units,
    );
  }

  Future<void> _applyQuickPaste(VocabPack targetPack) async {
    final lines = _pasteAreaCtrl.text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    if (lines.isEmpty) {
      _showSnack('اكتب سطراً واحداً على الأقل بصيغة: English = عربي');
      return;
    }

    final unitTitle = _pasteUnitTitleCtrl.text.trim().isEmpty
        ? 'وحدة مخصصة'
        : _pasteUnitTitleCtrl.text.trim();
    final unitId = '${targetPack.packId}_paste_${DateTime.now().millisecondsSinceEpoch}';
    final words = <VocabWord>[];

    for (var i = 0; i < lines.length; i++) {
      final parts = lines[i].split('=');
      if (parts.length < 2) continue;
      final en = parts[0].trim();
      final ar = parts.sublist(1).join('=').trim();
      if (en.isEmpty || ar.isEmpty) continue;
      words.add(
        VocabWord(
          id: '${unitId}_$i',
          en: en,
          ar: ar,
          ttsText: en.split('/').first.trim(),
          unitId: unitId,
          packId: targetPack.packId,
        ),
      );
    }

    if (words.isEmpty) {
      _showSnack('لم يتم التعرف على صيغة "English = عربي" في النص.');
      return;
    }

    final newUnit = VocabUnit(
      unitId: unitId,
      order: _pasteReplaceFirstUnit ? 1 : targetPack.units.length + 1,
      title: unitTitle,
      titleEn: unitTitle,
      words: words,
    );

    final updatedPack = targetPack.copyWith(
      units: _pasteReplaceFirstUnit
          ? [newUnit]
          : [...targetPack.units, newUnit],
    );
    await ref.read(packsProvider.notifier).savePack(updatedPack);
    _pasteAreaCtrl.clear();
    _showSnack('تم حفظ ${words.length} كلمة في "$unitTitle" بنجاح!');
  }

  Future<void> _pickAndImportSpeakingJson() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final picked = result.files.first;
      String content;
      if (picked.bytes != null) {
        content = utf8.decode(picked.bytes!);
      } else if (picked.path != null) {
        content = await File(picked.path!).readAsString();
      } else {
        return;
      }

      final count = await ref
          .read(speakingServiceProvider)
          .importFromJsonString(content);
      ref.read(speakingBookVersionProvider.notifier).state++;
      _showSnack(
        'تم استيراد $count درس محادثة إلى مسرح المحادثة بنجاح! 🎭',
      );
    } catch (e) {
      _showSnack('تعذر استيراد ملف المحادثة: $e');
    }
  }

  Future<void> _clearImportedSpeakingLessons() async {
    await ref.read(speakingServiceProvider).clearImportedChapters();
    ref.read(speakingBookVersionProvider.notifier).state++;
    _showSnack('تم مسح دروس المحادثة المستوردة والعودة للدروس المدمجة.');
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}
