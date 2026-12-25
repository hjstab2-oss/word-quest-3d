import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_assets.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/asset_3d_view.dart';
import '../../core/widgets/sky_parallax_background.dart';
import '../../core/widgets/tactile_3d_button.dart';
import '../../core/widgets/wood_plaque_header.dart';
import '../../data/providers/app_providers.dart';

const List<String> kChildAvatars = [
  'avatar_boy',
  'avatar_girl',
  'avatar_robot',
  'avatar_lion',
  'avatar_owl',
  'avatar_star',
];

class ProfilePickerScreen extends ConsumerWidget {
  const ProfilePickerScreen({super.key, this.canGoBack = true});

  final bool canGoBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profilesState = ref.watch(profilesProvider);
    final packs = ref.watch(packsProvider);

    return Scaffold(
      body: SkyParallaxBackground(
        child: SafeArea(
          child: Column(
            children: [
              WoodPlaqueHeader(
                title: 'اختر بطل المغامرة',
                subtitle: 'ملفات الأطفال المستقلة',
                onBack: canGoBack ? () => Navigator.of(context).pop() : null,
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.all(16),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 16,
                    childAspectRatio: 0.86,
                  ),
                  itemCount: profilesState.profiles.length + 1,
                  itemBuilder: (context, index) {
                    if (index == profilesState.profiles.length) {
                      return _AddChildCard(
                        onTap: () => _showCreateProfileSheet(context, ref),
                      );
                    }

                    final profile = profilesState.profiles[index];
                    final isActive =
                        profile.id == profilesState.activeProfileId;
                    final packTitle = packs
                        .where((p) => p.packId == profile.activePackId)
                        .map((p) => p.title)
                        .firstOrNull ??
                        'منهج الصف الرابع';

                    return Tactile3DCard(
                      color: isActive ? AppColors.cream : Colors.white,
                      rimColor: isActive ? AppColors.sunnyDark : const Color(0xFFCBD5E1),
                      onTap: () async {
                        await ref
                            .read(profilesProvider.notifier)
                            .selectProfile(profile.id);
                        if (context.mounted && canGoBack) {
                          Navigator.of(context).pop();
                        }
                      },
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Asset3DView(
                                name: profile.avatar,
                                size: 74,
                                borderRadius: 24,
                              ),
                              if (isActive)
                                Positioned(
                                  top: -6,
                                  right: -6,
                                  child: Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: const BoxDecoration(
                                      color: AppColors.emerald,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.check_rounded,
                                      color: Colors.white,
                                      size: 16,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            profile.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.arabicText(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            packTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.arabicText(
                              fontSize: 12,
                              color: AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _MiniStatChip(
                                spriteAsset: AppAssets.rewardStar,
                                value: 'م${profile.level}',
                                bg: AppColors.creamDark,
                              ),
                              const SizedBox(width: 6),
                              _MiniStatChip(
                                spriteAsset: AppAssets.goldCoin,
                                value: '${profile.coins}',
                                bg: const Color(0xFFE0F2FE),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showCreateProfileSheet(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final nameController = TextEditingController();
    String selectedAvatar = kChildAvatars.first;
    final packs = ref.read(packsProvider);
    String selectedPackId = packs.first.packId;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Container(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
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
                    Center(
                      child: Container(
                        width: 48,
                        height: 5,
                        decoration: BoxDecoration(
                          color: Colors.black12,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'إضافة طفل جديد',
                      textAlign: TextAlign.center,
                      style: AppTheme.arabicText(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: nameController,
                      textAlign: TextAlign.right,
                      decoration: InputDecoration(
                        labelText: 'اسم الطفل',
                        hintText: 'مثال: سارة أو علي',
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'اختر الشخصية 3D:',
                      style: AppTheme.arabicText(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final avatar in kChildAvatars)
                          GestureDetector(
                            onTap: () =>
                                setModalState(() => selectedAvatar = avatar),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(
                                  color: selectedAvatar == avatar
                                      ? AppColors.emerald
                                      : Colors.transparent,
                                  width: 3,
                                ),
                              ),
                              child: Asset3DView(
                                name: avatar,
                                size: 58,
                                borderRadius: 18,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'الحزمة الافتراضية:',
                      style: AppTheme.arabicText(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: selectedPackId,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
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
                      onChanged: (v) {
                        if (v != null) {
                          setModalState(() => selectedPackId = v);
                        }
                      },
                    ),
                    const SizedBox(height: 20),
                    Tactile3DButton(
                      color: AppColors.emerald,
                      onPressed: () async {
                        final name = nameController.text.trim();
                        if (name.isEmpty) return;
                        await ref.read(profilesProvider.notifier).createProfile(
                              name: name,
                              avatar: selectedAvatar,
                              defaultPackId: selectedPackId,
                            );
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (context.mounted && canGoBack) {
                          Navigator.of(context).pop();
                        }
                      },
                      child: Text(
                        'بدء المغامرة!',
                        style: AppTheme.arabicText(
                          fontSize: 18,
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

class _AddChildCard extends StatelessWidget {
  const _AddChildCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tactile3DCard(
      color: Colors.white.withValues(alpha: 0.92),
      rimColor: AppColors.skyTop,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: AppColors.skyBottom,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.skyTop, width: 2.5),
            ),
            child: const Icon(
              Icons.add_rounded,
              size: 40,
              color: AppColors.ocean,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'إضافة طفل جديد',
            textAlign: TextAlign.center,
            style: AppTheme.arabicText(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.ocean,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStatChip extends StatelessWidget {
  const _MiniStatChip({
    required this.spriteAsset,
    required this.value,
    required this.bg,
  });

  final String spriteAsset;
  final String value;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(spriteAsset, width: 15, height: 15, fit: BoxFit.contain),
          const SizedBox(width: 4),
          Text(
            value,
            style: AppTheme.arabicText(
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
