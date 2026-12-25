import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_assets.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/asset_3d_view.dart';
import '../../core/widgets/car_sprite_image.dart';
import '../../core/widgets/mascot_companion.dart';
import '../../core/widgets/sky_parallax_background.dart';
import '../../core/widgets/tactile_3d_button.dart';
import '../../data/models/vocab_models.dart';
import '../../data/providers/app_providers.dart';
import '../../providers/garage_providers.dart';
import '../../services/update_service.dart';
import '../games/driving/driving_hub_screen.dart';
import '../games/explorer_map/explorer_expedition_screen.dart';
import '../games/explorer_map/explorer_map_screen.dart';
import '../games/galaxy_defender/galaxy_defender_screen.dart';
import '../games/hero_duel/hero_duel_screen.dart';
import '../games/island_builder/island_builder_screen.dart';
import '../games/memory/memory_hub_screen.dart';
import '../games/speaking/speaking_hub_screen.dart';
import '../garage/cars_showroom_screen.dart';
import '../parent_studio/parent_gate_screen.dart';

class HomeHubScreen extends ConsumerStatefulWidget {
  const HomeHubScreen({super.key});

  @override
  ConsumerState<HomeHubScreen> createState() => _HomeHubScreenState();
}

class _HomeHubScreenState extends ConsumerState<HomeHubScreen> {
  AppUpdateManifest? _availableUpdate;
  bool _updateBannerDismissed = false;

  @override
  void initState() {
    super.initState();
    _checkOtaSilently();
  }

  Future<void> _checkOtaSilently() async {
    final res = await UpdateService.instance.checkForUpdate();
    if (!mounted) return;
    if (res.hasUpdate && res.manifest != null) {
      setState(() => _availableUpdate = res.manifest);
      if (res.manifest!.forceUpdate) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            UpdateService.instance.showUpdateDialog(context, res.manifest!);
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(activeProfileProvider);
    final activePack = ref.watch(activePackProvider);
    final mistakesDeck = ref.watch(mistakesDeckProvider);
    final settings = ref.watch(parentSettingsProvider);
    final garage = ref.watch(garageProvider);
    final activeCar = ref.watch(activeCarProvider);

    return Scaffold(
      body: SkyParallaxBackground(
        child: SafeArea(
          child: Column(
            children: [
              // Top Bar: Profile + Stats + Parent Gear
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Row(
                  children: [
                    // Child Avatar Pill (Parent-locked: opens Parent Gate)
                    GestureDetector(
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ParentGateScreen(),
                        ),
                      ),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(10, 4, 5, 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: Colors.white,
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.12),
                              blurRadius: 8,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Asset3DView(
                              name: profile.avatar,
                              size: 36,
                              borderRadius: 14,
                            ),
                            const SizedBox(width: 6),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 88),
                              child: Text(
                                profile.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.arabicText(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.lock_rounded,
                              size: 14,
                              color: AppColors.woodBase,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    // Coins, Level/XP, Streak pills with real 3D sprites
                    _StatPill(
                      spriteAsset: AppAssets.goldCoin,
                      label: '${profile.coins}',
                      color: const Color(0xFFFEF3C7),
                      borderColor: AppColors.sunny,
                    ),
                    const SizedBox(width: 6),
                    _StatPill(
                      spriteAsset: AppAssets.rewardStar,
                      label: 'م${profile.level}',
                      color: const Color(0xFFEDE9FE),
                      borderColor: AppColors.royal,
                    ),
                    const SizedBox(width: 6),
                    _StatPill(
                      emoji: '🔥',
                      label: '${profile.streak}',
                      color: const Color(0xFFFFEDD5),
                      borderColor: AppColors.orange,
                    ),
                    const SizedBox(width: 4),
                    // Quick Sound & Haptics Toggle Button
                    IconButton(
                      tooltip: 'الصوت والاهتزاز',
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white.withValues(alpha: 0.72),
                        foregroundColor: settings.soundEnabled
                            ? AppColors.oceanDark
                            : AppColors.slate,
                        padding: const EdgeInsets.all(6),
                        minimumSize: const Size(34, 34),
                      ),
                      onPressed: () => _showAudioHapticsSheet(context, ref),
                      icon: Icon(
                        settings.soundEnabled
                            ? Icons.volume_up_rounded
                            : Icons.volume_off_rounded,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 4),
                    // Discreet Parent Gear Button
                    IconButton(
                      tooltip: 'استوديو الأهل',
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white.withValues(alpha: 0.72),
                        foregroundColor: AppColors.slateDark,
                        padding: const EdgeInsets.all(6),
                        minimumSize: const Size(34, 34),
                      ),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ParentGateScreen(),
                        ),
                      ),
                      icon: const Icon(Icons.settings_rounded, size: 20),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                  children: [
                    // Non-intrusive OTA Update Banner (shown only when a newer GitHub Release exists)
                    if (_availableUpdate != null && !_updateBannerDismissed) ...[
                      Tactile3DCard(
                        color: const Color(0xFFECFDF5),
                        rimColor: AppColors.emerald,
                        borderRadius: 20,
                        depth: 4,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            const Text('🎁', style: TextStyle(fontSize: 24)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'تحديث جديد متوفر! (v${_availableUpdate!.version})',
                                    style: AppTheme.arabicText(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.emeraldDark,
                                    ),
                                  ),
                                  Text(
                                    _availableUpdate!.releaseNotesAr,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.arabicText(
                                      fontSize: 11,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Tactile3DButton(
                              color: AppColors.emerald,
                              borderRadius: 12,
                              depth: 3,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              onPressed: () => UpdateService.instance
                                  .showUpdateDialog(context, _availableUpdate!),
                              child: Text(
                                'تحديث ⬇️',
                                style: AppTheme.arabicText(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            if (!_availableUpdate!.forceUpdate)
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: () => setState(
                                  () => _updateBannerDismissed = true,
                                ),
                                icon: const Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: AppColors.textMuted,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    // 3D Brand Logo Banner
                    Center(
                      child: Image.asset(
                        AppAssets.appLogo,
                        height: 66,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.medium,
                      ),
                    ).animate().fadeIn(duration: 320.ms).scale(
                          begin: const Offset(0.92, 0.92),
                          end: const Offset(1, 1),
                        ),
                    const SizedBox(height: 2),
                    // Animated Mascot Greeting
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: MascotCompanion(
                        size: 96,
                        mood: MascotMood.idle,
                        speechBubble:
                            'أهلاً يا ${profile.name}! مستعد لمغامرة جديدة في رحلة الكلمات؟ ✨',
                      ),
                    ).animate().fadeIn(duration: 380.ms).slideY(begin: 0.08, end: 0),

                    const SizedBox(height: 8),

                    // Read-Only Active Pack Display (Parent-Locked via Parent Gate)
                    _PackSwitcherPill(
                      pack: activePack,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ParentGateScreen(),
                        ),
                      ),
                    ),

                    const SizedBox(height: 10),

                    // Sleek Iraqi Cars Showroom Entry Card
                    Tactile3DCard(
                      color: const Color(0xFF0F172A),
                      rimColor: AppColors.sunnyDark,
                      borderRadius: 22,
                      depth: 5,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const CarsShowroomScreen(),
                        ),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 66,
                            height: 46,
                            child: activeCar != null
                                ? CarSpriteImage(
                                    car: activeCar,
                                    width: 66,
                                    height: 46,
                                  )
                                : Image.asset(
                                    'assets/images/cars/car_land_cruiser.webp',
                                    width: 66,
                                    height: 46,
                                    fit: BoxFit.contain,
                                  ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'معرض السيارات 🚗',
                                  style: AppTheme.arabicText(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                  ),
                                ),
                                Text(
                                  garage.ownedCarIds.isEmpty
                                      ? '13 سيارة عراقية رائعة — اشترِ سيارتك الأولى!'
                                      : 'كراجك: ${garage.ownedCarIds.length} / 13 سيارة • ${activeCar?.iraqiNickname ?? ""}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.arabicText(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.creamDark,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.sunny,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              'الكراج 🔑',
                              style: AppTheme.arabicText(
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                                color: AppColors.woodDark,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Smart SRS "Mistakes Review" Deck Banner (shown when there are missed words)
                    if (mistakesDeck.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Tactile3DButton(
                        color: AppColors.coral,
                        borderRadius: 20,
                        depth: 5,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        onPressed: () {
                          final reviewUnit = VocabUnit(
                            unitId: 'srs_mistakes_review',
                            order: 0,
                            title: 'مراجعة الأخطاء الذكية',
                            titleEn: 'Mistakes Review',
                            themeIcon: 'sparkle_3d',
                            words: mistakesDeck,
                          );
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => ExplorerExpeditionScreen(
                                unit: reviewUnit,
                                pack: activePack,
                                isMistakesReview: true,
                              ),
                            ),
                          );
                        },
                        child: Row(
                          children: [
                            const Text('🎯', style: TextStyle(fontSize: 26)),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'مراجعة الأخطاء (${mistakesDeck.length} كلمة)',
                                    style: AppTheme.arabicText(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                  Text(
                                    'جولة ذكية سريعة لتقوية الكلمات الصعبة!',
                                    style: AppTheme.arabicText(
                                      fontSize: 12,
                                      color: Colors.white.withValues(alpha: 0.92),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.play_circle_fill_rounded,
                              color: Colors.white,
                              size: 32,
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 16),

                    Text(
                      'اختر عالم المغامرة',
                      style: AppTheme.arabicText(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 10),

                    // All 5 Rich 3D Game Mode Cards (100% playable!)
                    _GameModeCard(
                      index: 1,
                      title: 'باني المدينة',
                      subtitle:
                          'ابنِ مدينتك العربية وطوّر معالمها من قرية ناشئة إلى عاصمة الأبطال',
                      leadingWidget: Image.asset(
                        AppAssets.buildingCastleSchool,
                        width: 64,
                        height: 64,
                        fit: BoxFit.contain,
                      ),
                      color: const Color(0xFF10B981),
                      isReady: true,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const IslandBuilderScreen(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _GameModeCard(
                      index: 2,
                      title: 'مدافع المجرة',
                      subtitle: 'فجّر النيازك بالليزر واحمِ الكوكب عبر 10 موجات فضائية',
                      leadingWidget: Image.asset(
                        AppAssets.spaceship,
                        width: 66,
                        height: 66,
                        fit: BoxFit.contain,
                      ),
                      color: const Color(0xFF6366F1),
                      isReady: true,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const GalaxyDefenderScreen(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _GameModeCard(
                      index: 3,
                      title: 'مبارزة الأبطال 3D',
                      subtitle: 'تحدَّ زعيم الآليين بالضربة الخارقة والقوى الخاصة',
                      leadingWidget: const _DuelThumbBadge(),
                      color: AppColors.coral,
                      isReady: true,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const HeroDuelScreen(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _GameModeCard(
                      index: 4,
                      title: 'خريطة المستكشف',
                      subtitle:
                          'رحلة تفاعلية عبر ${activePack.enabledUnits.length} محطة مليئة بالنجوم والكنوز!',
                      leadingWidget: Image.asset(
                        AppAssets.treasureChest,
                        width: 64,
                        height: 64,
                        fit: BoxFit.contain,
                      ),
                      color: AppColors.sunny,
                      textColor: AppColors.woodDark,
                      isReady: true,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ExplorerMapScreen(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _GameModeCard(
                      index: 5,
                      title: 'ألعاب الذاكرة والتحدي الهادئ',
                      subtitle: 'قلب البطاقات 3D • توصيل الأزواج المضيء • وميض الصح والخطأ',
                      leadingWidget: const _MemoryCardsThumbBadge(),
                      color: AppColors.royal,
                      isReady: true,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const MemoryHubScreen(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _GameModeCard(
                      index: 6,
                      title: 'مسرح المحادثة',
                      subtitle: 'كتاب السبيكنك • حوار وتحدث',
                      leadingWidget: const _SpeakingStageThumbBadge(),
                      color: const Color(0xFF7C3AED),
                      gradientColors: const [
                        Color(0xFF8B5CF6),
                        Color(0xFF14B8A6),
                      ],
                      badgeLabel: activePack.ageMode == AgeMode.earlyKids
                          ? 'مخصص للصف الرابع+'
                          : 'تحدث الآن 🎤',
                      isReady: true,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SpeakingHubScreen(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _GameModeCard(
                      index: 7,
                      title: 'ساحة القيادة التعليمية',
                      subtitle:
                          'طريق الكلمات السريع • تاكسي المدينة • رادار الإنجليزية الحية',
                      leadingWidget: activeCar != null
                          ? CarSpriteImage(
                              car: activeCar,
                              width: 66,
                              height: 54,
                            )
                          : Image.asset(
                              'assets/images/cars/car_charger.webp',
                              width: 66,
                              height: 54,
                              fit: BoxFit.contain,
                            ),
                      color: const Color(0xFFDC2626),
                      gradientColors: const [
                        Color(0xFFEA580C),
                        Color(0xFFDC2626),
                      ],
                      badgeLabel: '⛽ ${garage.dailyFuel}/3 • انطلق 🏁',
                      isReady: true,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const DrivingHubScreen(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showAudioHapticsSheet(
    BuildContext context,
    WidgetRef ref,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Consumer(
        builder: (ctx, modalRef, _) {
          final settings = modalRef.watch(parentSettingsProvider);
          return Container(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 26),
            decoration: const BoxDecoration(
              color: AppColors.cream,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'الصوت والاهتزاز',
                  style: AppTheme.arabicText(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  title: Text(
                    '🔊 الأصوات والنطق والمؤثرات',
                    style: AppTheme.arabicText(fontSize: 16),
                  ),
                  value: settings.soundEnabled,
                  onChanged: (v) => modalRef
                      .read(parentSettingsProvider.notifier)
                      .update(settings.copyWith(soundEnabled: v)),
                ),
                SwitchListTile(
                  title: Text(
                    '📳 الاهتزاز التفاعلي (Haptics)',
                    style: AppTheme.arabicText(fontSize: 16),
                  ),
                  value: settings.hapticsEnabled,
                  onChanged: (v) => modalRef
                      .read(parentSettingsProvider.notifier)
                      .update(settings.copyWith(hapticsEnabled: v)),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    this.emoji,
    this.spriteAsset,
    required this.label,
    required this.color,
    required this.borderColor,
  });

  final String? emoji;
  final String? spriteAsset;
  final String label;
  final Color color;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor, width: 1.8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (spriteAsset != null)
            Image.asset(
              spriteAsset!,
              width: 19,
              height: 19,
              fit: BoxFit.contain,
            )
          else if (emoji != null)
            Text(emoji!, style: const TextStyle(fontSize: 14)),
          const SizedBox(width: 4),
          Text(
            label,
            style: AppTheme.arabicText(
              fontSize: 13,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _PackSwitcherPill extends StatelessWidget {
  const _PackSwitcherPill({
    required this.pack,
    required this.onTap,
  });

  final VocabPack pack;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.fromHex(pack.accentColor);
    return Tactile3DCard(
      color: Colors.white,
      rimColor: accent,
      borderRadius: 22,
      depth: 5,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      onTap: onTap,
      child: Row(
        children: [
          Asset3DView(
            name: pack.icon,
            size: 46,
            fallbackColor: accent,
            borderRadius: 14,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'الحزمة النشطة',
                      style: AppTheme.arabicText(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (pack.ageMode == AgeMode.earlyKids)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.creamDark,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'وضع الصغار 🧸',
                          style: AppTheme.arabicText(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: AppColors.woodDark,
                          ),
                        ),
                      ),
                  ],
                ),
                Text(
                  pack.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.arabicText(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_rounded, size: 14, color: accent),
                const SizedBox(width: 4),
                Text(
                  'للأهل',
                  style: AppTheme.arabicText(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: accent,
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

class _GameModeCard extends StatelessWidget {
  const _GameModeCard({
    required this.index,
    required this.title,
    required this.subtitle,
    required this.leadingWidget,
    required this.color,
    this.gradientColors,
    this.badgeLabel,
    required this.isReady,
    required this.onTap,
    this.textColor = Colors.white,
  });

  final int index;
  final String title;
  final String subtitle;
  final Widget leadingWidget;
  final Color color;
  final List<Color>? gradientColors;
  final String? badgeLabel;
  final bool isReady;
  final VoidCallback onTap;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Tactile3DButton(
      color: color,
      gradientColors: gradientColors,
      borderRadius: 24,
      depth: 7,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onPressed: onTap,
      child: Row(
        children: [
          SizedBox(
            width: 68,
            height: 68,
            child: Center(child: leadingWidget),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.arabicText(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: textColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: isReady
                            ? Colors.white.withValues(alpha: 0.28)
                            : Colors.black.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        badgeLabel ?? (isReady ? 'العب الآن ▶' : 'قريباً'),
                        style: AppTheme.arabicText(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: textColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.arabicText(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: textColor.withValues(alpha: 0.90),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ).animate().fadeIn(delay: (index * 55).ms).slideX(begin: 0.06, end: 0);
  }
}

class _DuelThumbBadge extends StatelessWidget {
  const _DuelThumbBadge();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 68,
      height: 68,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            bottom: 2,
            child: Image.asset(
              AppAssets.explorerBoy,
              width: 46,
              height: 46,
              fit: BoxFit.contain,
            ),
          ),
          Positioned(
            right: -2,
            top: 2,
            child: ColorFiltered(
              colorFilter: const ColorFilter.mode(
                Color(0x55FB7185),
                BlendMode.srcATop,
              ),
              child: Image.asset(
                AppAssets.helperRobot,
                width: 42,
                height: 42,
                fit: BoxFit.contain,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MemoryCardsThumbBadge extends StatelessWidget {
  const _MemoryCardsThumbBadge();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 66,
      height: 66,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.rotate(
            angle: -0.18,
            child: Container(
              width: 44,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.sunny, width: 2),
              ),
            ),
          ),
          Transform.rotate(
            angle: 0.14,
            child: Container(
              width: 44,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.cream,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.2),
                    blurRadius: 6,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Image.asset(
                AppAssets.rewardStar,
                width: 30,
                height: 30,
                fit: BoxFit.contain,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpeakingStageThumbBadge extends StatelessWidget {
  const _SpeakingStageThumbBadge();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 68,
      height: 68,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: -2,
            bottom: 4,
            child: Image.asset(
              AppAssets.explorerBoy,
              width: 44,
              height: 44,
              fit: BoxFit.contain,
            ),
          ),
          Positioned(
            right: -2,
            top: 2,
            child: Image.asset(
              AppAssets.helperRobot,
              width: 42,
              height: 42,
              fit: BoxFit.contain,
            ),
          ),
          Positioned(
            right: 16,
            bottom: -2,
            child: Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFFDE047), Color(0xFFF59E0B)],
                ),
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.28),
                    blurRadius: 5,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(
                Icons.mic_rounded,
                size: 15,
                color: AppColors.woodDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
