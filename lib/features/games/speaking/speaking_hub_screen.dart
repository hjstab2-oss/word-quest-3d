import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/sky_parallax_background.dart';
import '../../../core/widgets/tactile_3d_button.dart';
import '../../../core/widgets/wood_plaque_header.dart';
import '../../../data/speaking_models.dart';
import '../../../providers/speaking_providers.dart';
import '../../../services/audio_service.dart';
import 'speaking_lesson_screen.dart';

class SpeakingHubScreen extends ConsumerStatefulWidget {
  const SpeakingHubScreen({super.key});

  @override
  ConsumerState<SpeakingHubScreen> createState() => _SpeakingHubScreenState();
}

class _SpeakingHubScreenState extends ConsumerState<SpeakingHubScreen> {
  bool _tipsExpanded = false;

  @override
  Widget build(BuildContext context) {
    final bookAsync = ref.watch(speakingBookProvider);
    final progressMap = ref.watch(speakingProgressProvider);

    return Scaffold(
      body: SkyParallaxBackground(
        child: SafeArea(
          child: bookAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Column(
              children: [
                WoodPlaqueHeader(
                  title: 'مسرح المحادثة',
                  onBack: () => Navigator.of(context).pop(),
                ),
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Tactile3DCard(
                        child: Text(
                          'تعذر تحميل كتاب المحادثة: $err',
                          textAlign: TextAlign.center,
                          style: AppTheme.arabicText(fontSize: 16),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            data: (book) {
              final allLessons = book.allLessons;
              final earnedStars = allLessons.fold<int>(
                0,
                (sum, l) => sum + (progressMap[l.lessonId]?.stars ?? 0),
              );
              final totalStars = allLessons.length * 4;

              return Column(
                children: [
                  WoodPlaqueHeader(
                    title: 'مسرح المحادثة 🎭',
                    subtitle: book.title,
                    onBack: () => Navigator.of(context).pop(),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.cream,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.sunny, width: 1.8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Image.asset(
                            AppAssets.rewardStar,
                            width: 18,
                            height: 18,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '$earnedStars/$totalStars',
                            style: AppTheme.arabicText(
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              color: AppColors.woodDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 28),
                      children: [
                        // Collapsible "نصائح المتحدث البطل" Pill
                        if (book.tips.isNotEmpty) ...[
                          _SpeakingTipsCard(
                            tips: book.tips,
                            expanded: _tipsExpanded,
                            onToggle: () => setState(
                              () => _tipsExpanded = !_tipsExpanded,
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],

                        // Chapters & Lessons
                        for (final chapter in book.chapters) ...[
                          _ChapterHeader(chapter: chapter),
                          const SizedBox(height: 10),
                          for (var i = 0; i < chapter.lessons.length; i++) ...[
                            _LessonStageCard(
                              lesson: chapter.lessons[i],
                              progress: progressMap[chapter.lessons[i].lessonId] ??
                                  SpeakingLessonProgress(
                                    lessonId: chapter.lessons[i].lessonId,
                                  ),
                              index: i,
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => SpeakingLessonScreen(
                                      lesson: chapter.lessons[i],
                                    ),
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 12),
                          ],
                          const SizedBox(height: 6),
                        ],
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SpeakingTipsCard extends StatelessWidget {
  const _SpeakingTipsCard({
    required this.tips,
    required this.expanded,
    required this.onToggle,
  });

  final List<SpeakingTip> tips;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Tactile3DCard(
      color: AppColors.cream,
      rimColor: AppColors.sunnyDark,
      borderRadius: 22,
      depth: 4,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      onTap: onToggle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.sunny.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: const Text('💡', style: TextStyle(fontSize: 20)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'نصائح المتحدث البطل',
                      style: AppTheme.arabicText(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: AppColors.woodDark,
                      ),
                    ),
                    Text(
                      expanded
                          ? 'اضغط على أي نصيحة للاستماع لها بالإنجليزية'
                          : '5 قواعد ذهبية لتتحدث الإنجليزية بثقة — اضغط للعرض',
                      style: AppTheme.arabicText(
                        fontSize: 11.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedRotation(
                turns: expanded ? 0.5 : 0.0,
                duration: const Duration(milliseconds: 220),
                child: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: AppColors.woodDark,
                  size: 28,
                ),
              ),
            ],
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox.shrink(),
            secondChild: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Column(
                children: [
                  for (var i = 0; i < tips.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => AudioService.instance.playSpeakingTrack(
                          '',
                          tips[i].en,
                          forceTts: true,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: AppColors.sunny.withValues(alpha: 0.5),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 26,
                                height: 26,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppColors.sunny,
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  '${i + 1}',
                                  style: AppTheme.arabicText(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.woodDark,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      tips[i].ar,
                                      style: AppTheme.arabicText(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    EnText(
                                      tips[i].en,
                                      style: AppTheme.englishText(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.oceanDark,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.volume_up_rounded,
                                size: 20,
                                color: AppColors.ocean,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            crossFadeState:
                expanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 240),
          ),
        ],
      ),
    );
  }
}

class _ChapterHeader extends StatelessWidget {
  const _ChapterHeader({required this.chapter});

  final SpeakingChapter chapter;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: const Color(0xFFEDE9FE),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Text(
              '${chapter.order}',
              style: AppTheme.arabicText(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: AppColors.royalDark,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  chapter.titleAr,
                  style: AppTheme.arabicText(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                EnText(
                  chapter.titleEn,
                  style: AppTheme.englishText(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LessonStageCard extends StatelessWidget {
  const _LessonStageCard({
    required this.lesson,
    required this.progress,
    required this.index,
    required this.onTap,
  });

  final SpeakingLesson lesson;
  final SpeakingLessonProgress progress;
  final int index;
  final VoidCallback onTap;

  String _emojiForIcon(String icon) {
    switch (icon.toLowerCase()) {
      case 'wave':
        return '👋';
      case 'family':
        return '👨‍👩‍👧‍👦';
      case 'school':
        return '🏫';
      case 'food':
        return '🍎';
      case 'hobbies':
        return '⚽';
      default:
        return '🎭';
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.fromHex(lesson.accentColor, fallback: AppColors.ocean);
    final stars = progress.stars;

    return Tactile3DCard(
      color: Colors.white,
      rimColor: accent,
      borderRadius: 24,
      depth: 6,
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // 3D Stage Icon Badge
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppColors.lighten(accent, 0.14),
                      accent,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.32),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Text(
                  _emojiForIcon(lesson.icon),
                  style: const TextStyle(fontSize: 30),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      lesson.titleAr,
                      style: AppTheme.arabicText(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    EnText(
                      lesson.titleEn,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.englishText(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: accent,
                      ),
                    ),
                    if (lesson.contextAr.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        lesson.contextAr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.arabicText(
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.play_arrow_rounded,
                  color: accent,
                  size: 26,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 4-Star Progress + Activity Chips
          Row(
            children: [
              // 4 Stars indicator
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.cream,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.sunny.withValues(alpha: 0.7),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var s = 0; s < 4; s++)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1),
                        child: Icon(
                          s < stars
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          size: 18,
                          color: s < stars
                              ? AppColors.sunnyDark
                              : AppColors.slate.withValues(alpha: 0.4),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _MiniActivityChip(
                      label: '🎭 محادثة',
                      done: progress.rolePlayDone,
                      accent: accent,
                    ),
                    _MiniActivityChip(
                      label: '🧩 عبارات',
                      done: progress.expressionsDone,
                      accent: accent,
                    ),
                    _MiniActivityChip(
                      label: '🪪 بطاقتي',
                      done: progress.topicDone,
                      accent: accent,
                    ),
                    _MiniActivityChip(
                      label: '🎤 مقابلة',
                      done: progress.interviewDone,
                      accent: accent,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    ).animate().fadeIn(delay: (index * 70).ms).slideY(begin: 0.06, end: 0);
  }
}

class _MiniActivityChip extends StatelessWidget {
  const _MiniActivityChip({
    required this.label,
    required this.done,
    required this.accent,
  });

  final String label;
  final bool done;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: done
            ? AppColors.emerald.withValues(alpha: 0.14)
            : AppColors.slate.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: done
              ? AppColors.emerald.withValues(alpha: 0.6)
              : Colors.transparent,
        ),
      ),
      child: Text(
        done ? '$label ✓' : label,
        style: AppTheme.arabicText(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: done ? AppColors.emeraldDark : AppColors.textMuted,
        ),
      ),
    );
  }
}
