import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/sky_parallax_background.dart';
import '../../core/widgets/tactile_3d_button.dart';
import '../../core/widgets/wood_plaque_header.dart';
import '../../data/providers/app_providers.dart';
import 'parent_studio_screen.dart';

/// Protects Parent Studio with either a 4-digit PIN (if configured)
/// or a quick multiplication challenge so young children don't enter accidentally.
class ParentGateScreen extends ConsumerStatefulWidget {
  const ParentGateScreen({super.key});

  @override
  ConsumerState<ParentGateScreen> createState() => _ParentGateScreenState();
}

class _ParentGateScreenState extends ConsumerState<ParentGateScreen> {
  late int _a;
  late int _b;
  String _input = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _generateMath();
  }

  void _generateMath() {
    final rng = Random();
    _a = 4 + rng.nextInt(6); // 4..9
    _b = 4 + rng.nextInt(6); // 4..9
    _input = '';
    _error = null;
  }

  void _onDigit(String digit, String? pin) {
    final maxLen = pin != null ? 4 : 3;
    if (_input.length >= maxLen) return;
    setState(() {
      _input += digit;
      _error = null;
    });

    if (pin != null && _input.length == 4) {
      _verify(pin);
    }
  }

  void _onBackspace() {
    if (_input.isEmpty) return;
    setState(() {
      _input = _input.substring(0, _input.length - 1);
      _error = null;
    });
  }

  void _verify(String? pin) {
    final bool ok = pin != null
        ? _input == pin
        : int.tryParse(_input) == (_a * _b);

    if (ok) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const ParentStudioScreen()),
      );
    } else {
      setState(() {
        _error = pin != null ? 'الرمز السري غير صحيح' : 'إجابة غير صحيحة، حاول مرة أخرى';
        _input = '';
        if (pin == null) _generateMath();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(parentSettingsProvider);
    final pin = settings.pin;

    return Scaffold(
      body: SkyParallaxBackground(
        showHills: false,
        child: SafeArea(
          child: Column(
            children: [
              WoodPlaqueHeader(
                title: 'بوابة الأهل',
                subtitle: 'مخصصة لأولياء الأمور فقط',
                onBack: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: Tactile3DCard(
                        color: AppColors.cream,
                        rimColor: AppColors.woodBase,
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.lock_rounded,
                              size: 46,
                              color: AppColors.woodMid,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              pin != null
                                  ? 'أدخل الرمز السري (4 أرقام)'
                                  : 'أجب عن المسألة للدخول:',
                              style: AppTheme.arabicText(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (pin == null)
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text(
                                  '$_a × $_b = ?',
                                  style: AppTheme.englishText(
                                    fontSize: 34,
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.ocean,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 12),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: _error != null
                                      ? AppColors.coral
                                      : AppColors.skyTop,
                                  width: 2,
                                ),
                              ),
                              child: Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text(
                                  pin != null
                                      ? '• ' * _input.length +
                                          '_ ' * (4 - _input.length)
                                      : (_input.isEmpty ? '___' : _input),
                                  textAlign: TextAlign.center,
                                  style: AppTheme.englishText(
                                    fontSize: 28,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                _error!,
                                style: AppTheme.arabicText(
                                  fontSize: 13,
                                  color: AppColors.coral,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                            const SizedBox(height: 16),
                            // Numeric Keypad (always LTR order 1-9, 0)
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: Column(
                                children: [
                                  for (final row in const [
                                    ['1', '2', '3'],
                                    ['4', '5', '6'],
                                    ['7', '8', '9'],
                                  ]) ...[
                                    Row(
                                      children: [
                                        for (final d in row)
                                          Expanded(
                                            child: Padding(
                                              padding: const EdgeInsets.all(4),
                                              child: Tactile3DButton(
                                                color: Colors.white,
                                                shadowColor: const Color(0xFFCBD5E1),
                                                depth: 4,
                                                padding: const EdgeInsets.symmetric(
                                                  vertical: 12,
                                                ),
                                                onPressed: () => _onDigit(d, pin),
                                                child: Text(
                                                  d,
                                                  style: AppTheme.englishText(
                                                    fontSize: 22,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Padding(
                                          padding: const EdgeInsets.all(4),
                                          child: Tactile3DButton(
                                            color: AppColors.coral,
                                            depth: 4,
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 12,
                                            ),
                                            onPressed: _onBackspace,
                                            child: const Icon(
                                              Icons.backspace_rounded,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Padding(
                                          padding: const EdgeInsets.all(4),
                                          child: Tactile3DButton(
                                            color: Colors.white,
                                            shadowColor: const Color(0xFFCBD5E1),
                                            depth: 4,
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 12,
                                            ),
                                            onPressed: () => _onDigit('0', pin),
                                            child: Text(
                                              '0',
                                              style: AppTheme.englishText(
                                                fontSize: 22,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Padding(
                                          padding: const EdgeInsets.all(4),
                                          child: Tactile3DButton(
                                            color: AppColors.emerald,
                                            depth: 4,
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 12,
                                            ),
                                            onPressed: () => _verify(pin),
                                            child: const Icon(
                                              Icons.check_rounded,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
