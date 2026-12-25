import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/asset_3d_view.dart';
import '../../core/widgets/tactile_3d_button.dart';
import '../../core/widgets/wood_plaque_header.dart';
import '../../data/models/vocab_models.dart';
import '../../data/providers/app_providers.dart';
import '../../services/audio_service.dart';
import '../../services/update_service.dart';
import 'parent_import_tab.dart';
import 'parent_progress_tab.dart';
import 'parent_word_editor_tab.dart';

class ParentStudioScreen extends ConsumerStatefulWidget {
  const ParentStudioScreen({super.key});

  @override
  ConsumerState<ParentStudioScreen> createState() => _ParentStudioScreenState();
}

class _ParentStudioScreenState extends ConsumerState<ParentStudioScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      body: SafeArea(
        child: Column(
          children: [
            WoodPlaqueHeader(
              title: 'استوديو الأهل',
              subtitle: 'إدارة المناهج والكلمات وتقدم الأطفال',
              compact: true,
              onBack: () => Navigator.of(context).pop(),
            ),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.black12),
              ),
              child: TabBar(
                controller: _tabController,
                isScrollable: false,
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                indicator: BoxDecoration(
                  color: AppColors.ocean,
                  borderRadius: BorderRadius.circular(16),
                ),
                labelColor: Colors.white,
                unselectedLabelColor: AppColors.textMuted,
                labelStyle: AppTheme.arabicText(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
                tabs: const [
                  Tab(text: 'الحزم'),
                  Tab(text: 'الكلمات'),
                  Tab(text: 'استيراد'),
                  Tab(text: 'التقدم'),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: const [
                  _PackManagerTab(),
                  ParentWordEditorTab(),
                  ParentImportTab(),
                  ParentProgressTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PackManagerTab extends ConsumerWidget {
  const _PackManagerTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final packs = ref.watch(packsProvider);
    final profilesState = ref.watch(profilesProvider);
    final settings = ref.watch(parentSettingsProvider);

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // Parent-Only Child Profiles & Active Curriculum Manager
        Tactile3DCard(
          color: Colors.white,
          rimColor: AppColors.ocean,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.family_restroom_rounded, color: AppColors.ocean),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'إدارة حسابات الأبناء والحزمة النشطة',
                      style: AppTheme.arabicText(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'التحكم بحسابات الأطفال وتعيين المنهج لكل ابن محمي ببوابة الأهل فقط 🔒',
                style: AppTheme.arabicText(
                  fontSize: 12,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 10),
              for (final child in profilesState.profiles) ...[
                Builder(
                  builder: (context) {
                    final isCurrent = child.id == profilesState.activeProfileId;
                    final validPackId = packs.any((p) => p.packId == child.activePackId)
                        ? child.activePackId
                        : (packs.isNotEmpty ? packs.first.packId : child.activePackId);

                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? const Color(0xFFEFF6FF)
                            : AppColors.cream,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isCurrent
                              ? AppColors.ocean
                              : const Color(0xFFE2E8F0),
                          width: isCurrent ? 2 : 1.2,
                        ),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Asset3DView(
                                name: child.avatar,
                                size: 42,
                                borderRadius: 12,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      child.name,
                                      style: AppTheme.arabicText(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                    Text(
                                      'المستوى ${child.level} • ${child.coins} 🪙 • 🔥 ${child.streak}',
                                      style: AppTheme.arabicText(
                                        fontSize: 11.5,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (isCurrent)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.emerald,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    'النشط الآن ✓',
                                    style: AppTheme.arabicText(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                )
                              else
                                Tactile3DButton(
                                  color: AppColors.ocean,
                                  borderRadius: 12,
                                  depth: 3,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  onPressed: () => ref
                                      .read(profilesProvider.notifier)
                                      .selectProfile(child.id),
                                  child: Text(
                                    'تفعيل الحساب',
                                    style: AppTheme.arabicText(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            initialValue: validPackId,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: 'الحزمة المنهجية لـ ${child.name}',
                              isDense: true,
                              filled: true,
                              fillColor: Colors.white,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            items: [
                              for (final p in packs)
                                DropdownMenuItem(
                                  value: p.packId,
                                  child: Text(
                                    '${p.title} (${p.totalWords} كلمة)',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.arabicText(fontSize: 13),
                                  ),
                                ),
                            ],
                            onChanged: (packId) {
                              if (packId != null) {
                                ref
                                    .read(profilesProvider.notifier)
                                    .setPackForProfile(child.id, packId);
                              }
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
              Tactile3DButton(
                color: AppColors.emerald,
                borderRadius: 16,
                depth: 4,
                padding: const EdgeInsets.symmetric(vertical: 10),
                onPressed: () => _showCreateChildDialog(context, ref, packs),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.person_add_alt_1_rounded, color: Colors.white, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'إضافة حساب طفل جديد',
                      style: AppTheme.arabicText(
                        fontSize: 14.5,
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
        const SizedBox(height: 14),

        // General Parent Settings Card
        Tactile3DCard(
          color: Colors.white,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'إعدادات الأهل والأمان',
                style: AppTheme.arabicText(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'فتح جميع محطات خريطة المستكشف',
                  style: AppTheme.arabicText(fontSize: 14.5),
                ),
                subtitle: Text(
                  'يتيح للطفل اللعب في أي وحدة دون انتظار فتح المراحل السابقة',
                  style: AppTheme.arabicText(
                    fontSize: 12,
                    color: AppColors.textMuted,
                  ),
                ),
                value: settings.unlockAllUnits,
                onChanged: (v) => ref
                    .read(parentSettingsProvider.notifier)
                    .update(settings.copyWith(unlockAllUnits: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'تفعيل الأصوات والمؤثرات الصوتية',
                  style: AppTheme.arabicText(fontSize: 14.5),
                ),
                value: settings.soundEnabled,
                onChanged: (v) => ref
                    .read(parentSettingsProvider.notifier)
                    .update(settings.copyWith(soundEnabled: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'تفعيل الاهتزاز التفاعلي (Haptics)',
                  style: AppTheme.arabicText(fontSize: 14.5),
                ),
                value: settings.hapticsEnabled,
                onChanged: (v) => ref
                    .read(parentSettingsProvider.notifier)
                    .update(settings.copyWith(hapticsEnabled: v)),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Tactile3DButton(
                      color: AppColors.woodBase,
                      depth: 4,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      onPressed: () => _showPinDialog(context, ref),
                      child: Text(
                        settings.pin == null
                            ? 'تعيين رمز PIN'
                            : 'تغيير/إلغاء PIN',
                        style: AppTheme.arabicText(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Tactile3DButton(
                      color: AppColors.ocean,
                      depth: 4,
                      playSfx: false,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      onPressed: () => _runAudioDiagnostic(context),
                      child: Text(
                        '🔊 اختبار الصوت (MP3 / TTS)',
                        textAlign: TextAlign.center,
                        style: AppTheme.arabicText(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              FutureBuilder<({String version, int buildNumber})>(
                future: UpdateService.instance.getLocalVersion(),
                builder: (context, snap) {
                  final ver = snap.data;
                  final versionLabel = ver != null
                      ? 'v${ver.version} (${ver.buildNumber})'
                      : 'v1.1.0 (2)';
                  return Tactile3DButton(
                    color: AppColors.teal,
                    depth: 4,
                    padding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 12,
                    ),
                    onPressed: () => _checkForUpdatesManually(context),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.system_update_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '🔄 التحقق من التحديثات • الإصدار $versionLabel',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.arabicText(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Create New Pack Button
        Tactile3DButton(
          color: AppColors.emerald,
          onPressed: () => _showCreatePackDialog(context, ref),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.add_circle_outline_rounded, color: Colors.white),
              const SizedBox(width: 8),
              Text(
                'إنشاء حزمة كلمات جديدة',
                style: AppTheme.arabicText(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Existing Packs
        for (final pack in packs) ...[
          _PackManagerCard(pack: pack),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Future<void> _showCreateChildDialog(
    BuildContext context,
    WidgetRef ref,
    List<VocabPack> packs,
  ) async {
    final nameCtrl = TextEditingController();
    String selectedAvatar = 'avatar_boy';
    String selectedPackId = packs.any((p) => p.packId == 'grade4_merged')
        ? 'grade4_merged'
        : (packs.isNotEmpty ? packs.first.packId : 'grade4_merged');
    const avatars = [
      'avatar_boy',
      'avatar_girl',
      'avatar_robot',
      'avatar_lion',
      'avatar_owl',
      'avatar_star',
    ];

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(
            'إضافة حساب طفل جديد',
            style: AppTheme.arabicText(fontSize: 18, fontWeight: FontWeight.w900),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم الطفل (مثلاً: علي، زينب)',
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final av in avatars)
                      GestureDetector(
                        onTap: () => setModalState(() => selectedAvatar = av),
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: selectedAvatar == av
                                  ? AppColors.emerald
                                  : Colors.transparent,
                              width: 2.5,
                            ),
                          ),
                          child: Asset3DView(name: av, size: 44, borderRadius: 12),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedPackId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'الحزمة المنهجية الافتراضية',
                  ),
                  items: [
                    for (final p in packs)
                      DropdownMenuItem(
                        value: p.packId,
                        child: Text(
                          p.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.arabicText(fontSize: 13),
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setModalState(() => selectedPackId = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                await ref.read(profilesProvider.notifier).createProfile(
                      name: name,
                      avatar: selectedAvatar,
                      defaultPackId: selectedPackId,
                    );
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('إنشاء الحساب'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _checkForUpdatesManually(BuildContext context) async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('جاري التحقق من وجود تحديثات جديدة... 🔄'),
        duration: Duration(seconds: 2),
      ),
    );
    final res = await UpdateService.instance.checkForUpdate();
    if (!context.mounted) return;
    if (res.hasUpdate && res.manifest != null) {
      await UpdateService.instance.showUpdateDialog(context, res.manifest!);
    } else if (res.status == UpdateCheckStatus.upToDate) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'أنت على أحدث إصدار بالفعل (v${res.currentVersion} — بناء ${res.currentBuild}) ✅',
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'لا يوجد اتصال بالإنترنت حالياً — يعمل التطبيق بالكامل أوفلاين 🌐',
          ),
        ),
      );
    }
  }

  Future<void> _runAudioDiagnostic(BuildContext context) async {
    final mp3Report = await AudioService.instance.speakText(
      'Apple',
      audioAsset: 'assets/audio/apple.mp3',
    );
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(
          '🔊 تشخيص النطق الإنجليزي',
          style: AppTheme.arabicText(fontSize: 18, fontWeight: FontWeight.w900),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'نتيجة اختبار MP3:\n${mp3Report.source == SpeechPlaybackSource.mp3 ? "✅" : "⚠️"} ${mp3Report.detail}',
              style: AppTheme.arabicText(fontSize: 14),
            ),
            const SizedBox(height: 14),
            Tactile3DButton(
              color: AppColors.emerald,
              depth: 4,
              playSfx: false,
              padding: const EdgeInsets.symmetric(vertical: 10),
              onPressed: () async {
                final ttsReport = await AudioService.instance.speakText(
                  'Hello explorer! Welcome to Word Quest.',
                  forceTts: true,
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        '${ttsReport.source == SpeechPlaybackSource.tts ? "✅" : "⚠️"} ${ttsReport.detail}',
                      ),
                    ),
                  );
                }
              },
              child: Text(
                'اختبار محرك النطق TTS مباشرة',
                style: AppTheme.arabicText(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  Future<void> _showPinDialog(BuildContext context, WidgetRef ref) async {
    final settings = ref.read(parentSettingsProvider);
    final pinCtrl = TextEditingController(text: settings.pin ?? '');
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(
          'رمز PIN لبوابة الأهل',
          style: AppTheme.arabicText(fontSize: 18, fontWeight: FontWeight.w900),
        ),
        content: TextField(
          controller: pinCtrl,
          maxLength: 4,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(
            hintText: '1234',
            labelText: 'أدخل 4 أرقام (أو اتركه فارغاً لاستخدام جدول الضرب)',
          ),
        ),
        actions: [
          if (settings.pin != null)
            TextButton(
              onPressed: () async {
                await ref
                    .read(parentSettingsProvider.notifier)
                    .update(settings.copyWith(clearPin: true));
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('إلغاء الرمز'),
            ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إغلاق'),
          ),
          ElevatedButton(
            onPressed: () async {
              final v = pinCtrl.text.trim();
              if (v.isEmpty) {
                await ref
                    .read(parentSettingsProvider.notifier)
                    .update(settings.copyWith(clearPin: true));
                if (ctx.mounted) Navigator.of(ctx).pop();
              } else if (RegExp(r'^\d{4}$').hasMatch(v)) {
                await ref
                    .read(parentSettingsProvider.notifier)
                    .update(settings.copyWith(pin: v));
                if (ctx.mounted) Navigator.of(ctx).pop();
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  Future<void> _showCreatePackDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final titleCtrl = TextEditingController();
    final subCtrl = TextEditingController();
    AgeMode mode = AgeMode.standard;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(
            'إنشاء حزمة جديدة',
            style: AppTheme.arabicText(fontSize: 18, fontWeight: FontWeight.w900),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'عنوان الحزمة'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: subCtrl,
                decoration: const InputDecoration(labelText: 'وصف مختصر'),
              ),
              const SizedBox(height: 12),
              SegmentedButton<AgeMode>(
                segments: const [
                  ButtonSegment(
                    value: AgeMode.standard,
                    label: Text('قياسي'),
                  ),
                  ButtonSegment(
                    value: AgeMode.earlyKids,
                    label: Text('صغار (KG)'),
                  ),
                ],
                selected: {mode},
                onSelectionChanged: (s) =>
                    setModalState(() => mode = s.first),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () async {
                final title = titleCtrl.text.trim();
                if (title.isEmpty) return;
                final id = 'custom_${DateTime.now().millisecondsSinceEpoch}';
                final pack = VocabPack(
                  packId: id,
                  title: title,
                  subtitle: subCtrl.text.trim(),
                  ageMode: mode,
                  icon: mode == AgeMode.earlyKids ? 'toy_3d' : 'book_3d',
                  accentColor: mode == AgeMode.earlyKids ? '#F59E0B' : '#7C3AED',
                  isBuiltin: false,
                  units: [
                    VocabUnit(
                      unitId: '${id}_u1',
                      order: 1,
                      title: 'الوحدة الأولى',
                      titleEn: 'Unit 1',
                      words: const [],
                    ),
                  ],
                );
                await ref.read(packsProvider.notifier).savePack(pack);
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('إنشاء'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PackManagerCard extends ConsumerWidget {
  const _PackManagerCard({required this.pack});
  final VocabPack pack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = AppColors.fromHex(pack.accentColor);
    return Tactile3DCard(
      color: Colors.white,
      rimColor: accent,
      padding: const EdgeInsets.all(12),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(top: 6),
        leading: Asset3DView(
          name: pack.icon,
          size: 46,
          fallbackColor: accent,
          borderRadius: 14,
        ),
        title: Text(
          pack.title,
          style: AppTheme.arabicText(fontSize: 16, fontWeight: FontWeight.w900),
        ),
        subtitle: Text(
          '${pack.totalWords} كلمة • ${pack.units.length} وحدة',
          style: AppTheme.arabicText(fontSize: 12, color: AppColors.textMuted),
        ),
        children: [
          // Age Mode Toggle
          Row(
            children: [
              Text(
                'نمط العمر:',
                style: AppTheme.arabicText(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SegmentedButton<AgeMode>(
                  segments: const [
                    ButtonSegment(
                      value: AgeMode.standard,
                      label: Text('قياسي'),
                    ),
                    ButtonSegment(
                      value: AgeMode.earlyKids,
                      label: Text('وضع الصغار'),
                    ),
                  ],
                  selected: {pack.ageMode},
                  onSelectionChanged: (s) => ref
                      .read(packsProvider.notifier)
                      .setAgeMode(pack.packId, s.first),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Units ON/OFF switches
          for (final unit in pack.units)
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${unit.title} (${unit.words.length} كلمة)',
                style: AppTheme.arabicText(fontSize: 13.5),
              ),
              value: unit.enabled,
              onChanged: (v) => ref
                  .read(packsProvider.notifier)
                  .toggleUnit(pack.packId, unit.unitId, v),
            ),
          const Divider(),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _exportPackJson(context, pack),
                  icon: const Icon(Icons.ios_share_rounded, size: 18),
                  label: const Text('تصدير JSON'),
                ),
              ),
              if (!pack.isBuiltin) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.coral,
                    ),
                    onPressed: () =>
                        ref.read(packsProvider.notifier).deletePack(pack.packId),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('حذف الحزمة'),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _exportPackJson(BuildContext context, VocabPack pack) async {
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/${pack.packId}_backup.json');
      await file.writeAsString(pack.toPrettyJson());
      await Share.shareXFiles(
        [XFile(file.path)],
        text: 'نسخة احتياطية من حزمة ${pack.title} — Word Quest 3D',
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر التصدير: $e')),
        );
      }
    }
  }
}
