import 'dart:io';

import 'package:flutter/material.dart';

import '../../data/models/vocab_models.dart';
import '../theme/app_theme.dart';

/// Visual-First badge for `early_kids` mode (KG & Grade 1).
/// Displays a custom gallery image if `word.visual` is a file path, or renders
/// `word.visual` emoji/icon at a crisp oversized scale inside a glossy soft
/// medallion; ONLY falls back to `word.ar` if `word.visual` is empty.
class WordVisualBadge extends StatelessWidget {
  const WordVisualBadge({
    super.key,
    required this.word,
    this.size = 64,
    this.backgroundColor = AppColors.cream,
    this.borderColor = AppColors.sunny,
    this.showContainer = true,
  });

  final VocabWord word;
  final double size;
  final Color backgroundColor;
  final Color borderColor;
  final bool showContainer;

  static bool hasVisual(VocabWord word) => word.visual.trim().isNotEmpty;

  bool get _isFilePath {
    final v = word.visual.trim();
    return v.isNotEmpty && (v.contains('/') || v.contains('\\'));
  }

  @override
  Widget build(BuildContext context) {
    final v = word.visual.trim();

    // Fallback to Arabic ONLY when no visual/custom image exists
    if (v.isEmpty) {
      return Text(
        word.shortAr,
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: AppTheme.arabicText(
          fontSize: (size * 0.30).clamp(15.0, 22.0),
          fontWeight: FontWeight.w900,
        ),
      );
    }

    Widget content;
    if (_isFilePath && !v.startsWith('assets/') && File(v).existsSync()) {
      content = ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.24),
        child: Image.file(
          File(v),
          width: size * 0.84,
          height: size * 0.84,
          fit: BoxFit.cover,
        ),
      );
    } else {
      content = Text(
        v,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: size * 0.68, height: 1.05),
      );
    }

    if (!showContainer) {
      return SizedBox(
        width: size,
        height: size,
        child: Center(child: content),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(color: borderColor, width: 2.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: content,
    );
  }
}
