import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/asset_3d_view.dart';
import '../../core/widgets/tactile_3d_button.dart';
import '../../data/providers/app_providers.dart';
import '../../services/audio_service.dart';

/// Child Progress Dashboard inside Parent Studio:
/// Shows mastered words count, toughest words, and accuracy per unit.
class ParentProgressTab extends ConsumerStatefulWidget {
  const ParentProgressTab({super.key});

  @override
  ConsumerState<ParentProgressTab> createState() => _ParentProgressTabState();
}

class _ParentProgressTabState extends ConsumerState<ParentProgressTab> {
  String? _selectedProfileId;
  String? _selectedPackId;

  @override
  Widget build(BuildContext context) {
    ref.watch(srsVersionProvider);
    final profilesState = ref.watch(profilesProvider);
    final packs = ref.watch(packsProvider);
    final srs = ref.watch(srsServiceProvider);

    final profile = profilesState.profiles.firstWhere(
      (p) => p.id == _selectedProfileId,
      orElse: () => profilesState.activeProfile,
    );
    final pack = packs.firstWhere(
      (p) => p.packId == _selectedPackId,
      orElse: () => packs.firstWhere(
        (p) => p.packId == profile.activePackId,
        orElse: () => packs.first,
      ),
    );

    final analytics = srs.computePackAnalytics(profile.id, pack);
    final accuracyPct = (analytics.overallAccuracy * 100).round();

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // Selectors row
        Tactile3DCard(
          color: Colors.white,
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              DropdownButtonFormField<String>(
                initialValue: profile.id,
                decoration: InputDecoration(
                  labelText: 'ملف الطفل',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                items: [
                  for (final p in profilesState.profiles)
                    DropdownMenuItem(
                      value: p.id,
                      child: Text(p.name, style: AppTheme.arabicText(fontSize: 15)),
                    ),
                ],
                onChanged: (v) => setState(() => _selectedProfileId = v),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: pack.packId,
                decoration: InputDecoration(
                  labelText: 'الحزمة التعليمية',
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
                onChanged: (v) => setState(() => _selectedPackId = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Summary KPI Cards
        Row(
          children: [
            Expanded(
              child: _KpiTile(
                title: 'متقنة',
                value: '${analytics.masteredCount}',
                subtitle: 'من ${analytics.totalWords}',
                color: AppColors.emerald,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KpiTile(
                title: 'قيد التعلم',
                value: '${analytics.learningCount}',
                subtitle: 'كلمة',
                color: AppColors.sunnyDark,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KpiTile(
                title: 'الدقة العامة',
                value: '$accuracyPct%',
                subtitle: 'إجابات صحيحة',
                color: AppColors.ocean,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Toughest Words
        Text(
          'أصعب الكلمات (تحتاج مراجعة)',
          style: AppTheme.arabicText(fontSize: 17, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 8),
        if (analytics.toughestWords.isEmpty)
          Tactile3DCard(
            color: Colors.white,
            child: Text(
              'رائع! لا توجد كلمات صعبة مسجلة حتى الآن.',
              textAlign: TextAlign.center,
              style: AppTheme.arabicText(color: AppColors.textMuted),
            ),
          )
        else
          Tactile3DCard(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
            child: Column(
              children: [
                for (final item in analytics.toughestWords)
                  ListTile(
                    dense: true,
                    leading: Asset3DView(
                      name: item.word.visual.isNotEmpty
                          ? item.word.visual
                          : 'sparkle_3d',
                      size: 38,
                      borderRadius: 12,
                    ),
                    title: EnText(
                      item.word.en,
                      style: AppTheme.englishText(fontSize: 16),
                    ),
                    subtitle: Text(
                      '${item.word.ar} • أخطاء: ${item.record.wrongCount} | صحيحة: ${item.record.correctCount}',
                      style: AppTheme.arabicText(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.volume_up_rounded, color: AppColors.ocean),
                      onPressed: () => AudioService.instance.speakWord(item.word),
                    ),
                  ),
              ],
            ),
          ),

        const SizedBox(height: 16),

        // Accuracy Per Unit
        Text(
          'الدقة والتقدم حسب الوحدة',
          style: AppTheme.arabicText(fontSize: 17, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 8),
        for (final uStat in analytics.unitStats) ...[
          Tactile3DCard(
            color: Colors.white,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        uStat.unit.title,
                        style: AppTheme.arabicText(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      uStat.attempts == 0
                          ? 'لم تُلعب بعد'
                          : 'الدقة ${(uStat.accuracy * 100).round()}%',
                      style: AppTheme.arabicText(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: uStat.attempts == 0
                            ? AppColors.textMuted
                            : AppColors.ocean,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                    minHeight: 10,
                    value: uStat.unit.words.isEmpty
                        ? 0
                        : uStat.masteredCount / uStat.unit.words.length,
                    backgroundColor: const Color(0xFFE2E8F0),
                    valueColor: const AlwaysStoppedAnimation(AppColors.emerald),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'متقنة: ${uStat.masteredCount} | قيد التعلم: ${uStat.learningCount} | جديدة: ${uStat.newCount}',
                  style: AppTheme.arabicText(
                    fontSize: 11.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.color,
  });

  final String title;
  final String value;
  final String subtitle;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Tactile3DCard(
      color: color,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      child: Column(
        children: [
          Text(
            title,
            style: AppTheme.arabicText(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: Colors.white.withValues(alpha: 0.92),
            ),
          ),
          Text(
            value,
            style: AppTheme.englishText(
              fontSize: 26,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
          Text(
            subtitle,
            style: AppTheme.arabicText(
              fontSize: 11,
              color: Colors.white.withValues(alpha: 0.9),
            ),
          ),
        ],
      ),
    );
  }
}
