import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/mascot_companion.dart';
import '../../../core/widgets/tactile_3d_button.dart';
import '../../../core/widgets/wood_plaque_header.dart';
import '../../../data/models/vocab_models.dart';
import '../../../data/providers/app_providers.dart';
import 'flip_match_game_screen.dart';
import 'glow_connect_game_screen.dart';
import 'quick_flash_game_screen.dart';

/// Warm cozy wooden-table 3D backdrop shared across Game 5 sub-modes.
class CozyWoodTableBackground extends StatelessWidget {
  const CozyWoodTableBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: CustomPaint(painter: _WoodTablePainter()),
        ),
        child,
      ],
    );
  }
}

class _WoodTablePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final bg = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          AppColors.woodTableLight,
          AppColors.woodTableMid,
          Color(0xFFD4A373),
        ],
      ).createShader(rect);
    canvas.drawRect(rect, bg);

    // Soft wooden plank seams
    final seamPaint = Paint()
      ..color = AppColors.woodDark.withValues(alpha: 0.10)
      ..strokeWidth = 2;
    const plankCount = 7;
    for (var i = 1; i < plankCount; i++) {
      final y = size.height * (i / plankCount);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), seamPaint);
    }

    // Warm overhead lamp glow
    canvas.drawCircle(
      Offset(size.width * 0.5, size.height * 0.28),
      size.width * 0.65,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.25),
            Colors.white.withValues(alpha: 0.0),
          ],
        ).createShader(
          Rect.fromCircle(
            center: Offset(size.width * 0.5, size.height * 0.28),
            radius: size.width * 0.65,
          ),
        ),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class MemoryHubScreen extends ConsumerStatefulWidget {
  const MemoryHubScreen({super.key});

  @override
  ConsumerState<MemoryHubScreen> createState() => _MemoryHubScreenState();
}

class _MemoryHubScreenState extends ConsumerState<MemoryHubScreen> {
  String? _selectedUnitId; // null = all active units

  @override
  Widget build(BuildContext context) {
    final pack = ref.watch(activePackProvider);
    final units = pack.enabledUnits;

    List<VocabWord> pool;
    if (_selectedUnitId == null) {
      pool = pack.activeWords;
    } else {
      pool = units
          .where((u) => u.unitId == _selectedUnitId)
          .expand((u) => u.words)
          .toList();
      if (pool.isEmpty) pool = pack.activeWords;
    }

    return Scaffold(
      body: CozyWoodTableBackground(
        child: SafeArea(
          child: Column(
            children: [
              WoodPlaqueHeader(
                title: 'ألعاب الذاكرة والتحدي الهادئ',
                subtitle: pack.title,
                onBack: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                  children: [
                    MascotCompanion(
                      size: 86,
                      mood: MascotMood.idle,
                      speechBubble:
                          'أهلاً بك على طاولة الخشب الدافئة! اختر تحديك المفضل 🪵✨',
                    ),
                    const SizedBox(height: 12),

                    // Unit Scope Filter
                    if (units.length > 1) ...[
                      Tactile3DCard(
                        color: AppColors.cream,
                        rimColor: AppColors.woodBase,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String?>(
                            isExpanded: true,
                            value: _selectedUnitId,
                            items: [
                              DropdownMenuItem<String?>(
                                value: null,
                                child: Text(
                                  'جميع الوحدات المفعلة (${pack.activeWords.length} كلمة)',
                                  style: AppTheme.arabicText(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              for (final u in units)
                                DropdownMenuItem<String?>(
                                  value: u.unitId,
                                  child: Text(
                                    '${u.title} (${u.words.length} كلمة)',
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.arabicText(fontSize: 14),
                                  ),
                                ),
                            ],
                            onChanged: (v) =>
                                setState(() => _selectedUnitId = v),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    _MemoryModeCard(
                      emoji: '🃏',
                      title: 'قلب البطاقات 3D',
                      subtitle: pack.ageMode == AgeMode.earlyKids
                          ? 'اقلب البطاقات وطابق الصورة والصوت مع المعنى (شبكة 2×2 أو 3×2)'
                          : 'اقلب البطاقات ثلاثية الأبعاد وطابق الإنجليزية مع العربية',
                      color: AppColors.royal,
                      onTap: () {
                        if (pool.length < 2) {
                          _showNotEnoughWords(context);
                          return;
                        }
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => FlipMatchGameScreen(
                              pack: pack,
                              wordPool: pool,
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    _MemoryModeCard(
                      emoji: '⚡',
                      title: 'توصيل الأزواج المضيء',
                      subtitle:
                          'صل بين العمودين بخطوط مضيئة ساحرة مع مؤثرات صوتية متصاعدة',
                      color: AppColors.teal,
                      onTap: () {
                        if (pool.length < 3) {
                          _showNotEnoughWords(context);
                          return;
                        }
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => GlowConnectGameScreen(
                              pack: pack,
                              wordPool: pool,
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    _MemoryModeCard(
                      emoji: '⚡✅',
                      title: 'وميض الصح والخطأ',
                      subtitle:
                          'بطاقات سريعة وهادئة: قرر هل الترجمة صحيحة أم خاطئة واجمع السلسلة!',
                      color: AppColors.orange,
                      onTap: () {
                        if (pool.length < 2) {
                          _showNotEnoughWords(context);
                          return;
                        }
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => QuickFlashGameScreen(
                              pack: pack,
                              wordPool: pool,
                            ),
                          ),
                        );
                      },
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

  void _showNotEnoughWords(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تحتاج هذه الوحدة إلى كلمتين على الأقل للعب.'),
      ),
    );
  }
}

class _MemoryModeCard extends StatelessWidget {
  const _MemoryModeCard({
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  final String emoji;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tactile3DButton(
      color: color,
      borderRadius: 24,
      depth: 7,
      padding: const EdgeInsets.all(16),
      onPressed: onTap,
      child: Row(
        children: [
          Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.45),
                width: 1.5,
              ),
            ),
            alignment: Alignment.center,
            child: Text(emoji, style: const TextStyle(fontSize: 28)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTheme.arabicText(
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: AppTheme.arabicText(
                    fontSize: 13,
                    color: Colors.white.withValues(alpha: 0.92),
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.play_arrow_rounded,
            color: Colors.white,
            size: 32,
          ),
        ],
      ),
    );
  }
}
