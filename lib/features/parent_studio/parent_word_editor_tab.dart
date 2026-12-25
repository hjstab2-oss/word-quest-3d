import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/asset_3d_view.dart';
import '../../core/widgets/tactile_3d_button.dart';
import '../../data/models/vocab_models.dart';
import '../../data/providers/app_providers.dart';
import '../../services/audio_service.dart';

const Map<String, List<String>> _categorizedEmojis = {
  'الحيوانات': ['🐱', '🐶', '🦁', '🐘', '🐰', '🐦', '🐟', '🦆', '🐻', '🦓', '🐢', '🦋'],
  'الطعام': ['🍎', '🍌', '🍊', '🍇', '🍓', '🍞', '🥛', '🧀', '🍰', '🍕', '🥕', '🥚'],
  'الألوان': ['🔴', '🔵', '🟢', '🟡', '🟠', '🟣', '⚫', '⚪', '🟤', '🌈'],
  'الطبيعة': ['☀️', '🌙', '⭐', '☁️', '🌧️', '🌳', '🌸', '🌊', '⛰️', '🔥'],
  'الأشياء': ['🏠', '🚗', '✈️', '🚀', '📚', '✏️', '⚽', '🧸', '🎒', '⏰', '👑', '💎'],
  'الأفعال': ['🏃', '🚶', '🛌', '🍽️', '📖', '✍️', '🎨', '🎵', '🏊', '👏'],
};

/// Word Editor tab in Parent Studio:
/// Search words, add/edit/delete words, attach custom image from gallery or
/// emoji/icon, and test-play pronunciation live.
class ParentWordEditorTab extends ConsumerStatefulWidget {
  const ParentWordEditorTab({super.key});

  @override
  ConsumerState<ParentWordEditorTab> createState() =>
      _ParentWordEditorTabState();
}

class _ParentWordEditorTabState extends ConsumerState<ParentWordEditorTab> {
  String? _selectedPackId;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final packs = ref.watch(packsProvider);
    final activePack = ref.watch(activePackProvider);
    final pack = packs.firstWhere(
      (p) => p.packId == _selectedPackId,
      orElse: () => activePack,
    );

    final q = _query.trim().toLowerCase();
    final filtered = <({VocabUnit unit, VocabWord word})>[];
    for (final unit in pack.units) {
      for (final word in unit.words) {
        if (q.isEmpty ||
            word.en.toLowerCase().contains(q) ||
            word.ar.contains(q) ||
            unit.title.toLowerCase().contains(q)) {
          filtered.add((unit: unit, word: word));
        }
      }
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
          child: Tactile3DCard(
            color: Colors.white,
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                DropdownButtonFormField<String>(
                  initialValue: pack.packId,
                  decoration: InputDecoration(
                    labelText: 'الحزمة',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  items: [
                    for (final p in packs)
                      DropdownMenuItem(
                        value: p.packId,
                        child: Text(
                          '${p.title} (${p.totalWords})',
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.arabicText(fontSize: 14),
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _selectedPackId = v),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        onChanged: (v) => setState(() => _query = v),
                        decoration: InputDecoration(
                          hintText: 'ابحث بالإنجليزية أو العربية...',
                          prefixIcon: const Icon(Icons.search_rounded),
                          filled: true,
                          fillColor: AppColors.cream,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Tactile3DButton(
                      color: AppColors.emerald,
                      borderRadius: 14,
                      depth: 4,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      onPressed: () => _openWordDialog(pack, null, null),
                      child: const Icon(Icons.add_rounded, color: Colors.white),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    'لا توجد كلمات مطابقة للبحث.',
                    style: AppTheme.arabicText(color: AppColors.textMuted),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final item = filtered[index];
                    return Tactile3DCard(
                      color: Colors.white,
                      depth: 3,
                      borderRadius: 18,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Asset3DView(
                            name: item.word.visual.isNotEmpty
                                ? item.word.visual
                                : 'sparkle_3d',
                            size: 46,
                            borderRadius: 14,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                EnText(
                                  item.word.en,
                                  style: AppTheme.englishText(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  item.word.ar,
                                  style: AppTheme.arabicText(
                                    fontSize: 14,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                                Text(
                                  item.unit.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.arabicText(
                                    fontSize: 11,
                                    color: AppColors.ocean,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'اختبار النطق',
                            icon: const Icon(
                              Icons.volume_up_rounded,
                              color: AppColors.ocean,
                            ),
                            onPressed: () =>
                                AudioService.instance.speakWord(item.word),
                          ),
                          IconButton(
                            tooltip: 'تعديل',
                            icon: const Icon(
                              Icons.edit_rounded,
                              color: AppColors.sunnyDark,
                            ),
                            onPressed: () =>
                                _openWordDialog(pack, item.unit, item.word),
                          ),
                          IconButton(
                            tooltip: 'حذف',
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              color: AppColors.coral,
                            ),
                            onPressed: () =>
                                _deleteWord(pack, item.unit, item.word),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Future<void> _deleteWord(
    VocabPack pack,
    VocabUnit unit,
    VocabWord word,
  ) async {
    final updatedUnits = [
      for (final u in pack.units)
        if (u.unitId == unit.unitId)
          u.copyWith(words: u.words.where((w) => w.id != word.id).toList())
        else
          u,
    ];
    await ref.read(packsProvider.notifier).savePack(pack.copyWith(units: updatedUnits));
  }

  Future<void> _openWordDialog(
    VocabPack pack,
    VocabUnit? existingUnit,
    VocabWord? existingWord,
  ) async {
    final enCtrl = TextEditingController(text: existingWord?.en ?? '');
    final arCtrl = TextEditingController(text: existingWord?.ar ?? '');
    String visual = existingWord?.visual ?? '';
    String selectedEmojiCategory = _categorizedEmojis.keys.first;
    String selectedUnitId = existingUnit?.unitId ??
        (pack.units.isNotEmpty ? pack.units.first.unitId : '');

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Container(
              padding: EdgeInsets.fromLTRB(
                18,
                16,
                18,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              decoration: const BoxDecoration(
                color: AppColors.cream,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      existingWord == null ? 'إضافة كلمة جديدة' : 'تعديل الكلمة',
                      textAlign: TextAlign.center,
                      style: AppTheme.arabicText(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (pack.units.isNotEmpty) ...[
                      DropdownButtonFormField<String>(
                        initialValue: selectedUnitId,
                        decoration: InputDecoration(
                          labelText: 'الوحدة',
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        items: [
                          for (final u in pack.units)
                            DropdownMenuItem(
                              value: u.unitId,
                              child: Text(
                                u.title,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.arabicText(fontSize: 14),
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setModalState(() => selectedUnitId = v);
                        },
                      ),
                      const SizedBox(height: 10),
                    ],
                    TextField(
                      controller: enCtrl,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: 'الكلمة بالإنجليزية (English)',
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        suffixIcon: IconButton(
                          tooltip: 'اختبار النطق',
                          icon: const Icon(Icons.volume_up_rounded),
                          onPressed: () {
                            final t = enCtrl.text.trim();
                            if (t.isNotEmpty) {
                              AudioService.instance.speakText(
                                t,
                                audioAsset: existingWord?.audio,
                              );
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: arCtrl,
                      decoration: InputDecoration(
                        labelText: 'المعنى بالعربية',
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Asset3DView(
                          name: visual.isNotEmpty ? visual : 'sparkle_3d',
                          size: 56,
                          borderRadius: 16,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Tactile3DButton(
                            color: AppColors.ocean,
                            depth: 4,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            onPressed: () async {
                              final picker = ImagePicker();
                              final picked = await picker.pickImage(
                                source: ImageSource.gallery,
                                maxWidth: 512,
                                maxHeight: 512,
                              );
                              if (picked != null) {
                                setModalState(() => visual = picked.path);
                              }
                            },
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.photo_library_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'صورة من المعرض',
                                  style: AppTheme.arabicText(
                                    fontSize: 13.5,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'أو اختر رمزاً مصنفاً (مثالي لوضع الصغار KG):',
                      style: AppTheme.arabicText(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final cat in _categorizedEmojis.keys)
                            Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: ChoiceChip(
                                label: Text(
                                  cat,
                                  style: AppTheme.arabicText(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: selectedEmojiCategory == cat
                                        ? Colors.white
                                        : AppColors.textDark,
                                  ),
                                ),
                                selected: selectedEmojiCategory == cat,
                                selectedColor: AppColors.ocean,
                                onSelected: (_) => setModalState(
                                  () => selectedEmojiCategory = cat,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final e
                            in _categorizedEmojis[selectedEmojiCategory]!)
                          GestureDetector(
                            onTap: () => setModalState(() => visual = e),
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: visual == e
                                    ? AppColors.creamDark
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: visual == e
                                      ? AppColors.sunnyDark
                                      : Colors.black12,
                                  width: 2,
                                ),
                              ),
                              child: Text(e, style: const TextStyle(fontSize: 24)),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Tactile3DButton(
                      color: AppColors.emerald,
                      onPressed: () async {
                        final en = enCtrl.text.trim();
                        final ar = arCtrl.text.trim();
                        if (en.isEmpty || ar.isEmpty) return;

                        final List<VocabUnit> units = [...pack.units];
                        if (units.isEmpty) {
                          final uid = '${pack.packId}_u1';
                          selectedUnitId = uid;
                          units.add(
                            VocabUnit(
                              unitId: uid,
                              order: 1,
                              title: 'الوحدة الأولى',
                              titleEn: 'Unit 1',
                              words: const [],
                            ),
                          );
                        }

                        final word = VocabWord(
                          id: existingWord?.id ??
                              '${pack.packId}_${DateTime.now().millisecondsSinceEpoch}',
                          en: en,
                          ar: ar,
                          ttsText: en.split('/').first.trim(),
                          visual: visual,
                          audio: existingWord?.audio ?? '',
                          unitId: selectedUnitId,
                          packId: pack.packId,
                        );

                        final updatedUnits = [
                          for (final u in units)
                            if (u.unitId == selectedUnitId)
                              u.copyWith(
                                words: existingWord == null
                                    ? [...u.words, word]
                                    : [
                                        for (final w in u.words)
                                          if (w.id == existingWord.id)
                                            word
                                          else
                                            w,
                                      ],
                              )
                            else if (existingUnit != null &&
                                u.unitId == existingUnit.unitId &&
                                existingUnit.unitId != selectedUnitId)
                              u.copyWith(
                                words: u.words
                                    .where((w) => w.id != existingWord?.id)
                                    .toList(),
                              )
                            else
                              u,
                        ];

                        await ref
                            .read(packsProvider.notifier)
                            .savePack(pack.copyWith(units: updatedUnits));
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      },
                      child: Text(
                        'حفظ الكلمة',
                        style: AppTheme.arabicText(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
