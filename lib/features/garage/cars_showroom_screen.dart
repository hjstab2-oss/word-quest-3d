import 'dart:convert';
import 'dart:math' as math;

import 'package:confetti/confetti.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/constants/app_assets.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/car_sprite_image.dart';
import '../../core/widgets/sky_parallax_background.dart';
import '../../core/widgets/tactile_3d_button.dart';
import '../../core/widgets/wood_plaque_header.dart';
import '../../data/car_models.dart';
import '../../data/providers/app_providers.dart';
import '../../providers/garage_providers.dart';
import '../../services/audio_service.dart';
import '../../services/local_asset_server.dart';
import '../games/driving/driving_hub_screen.dart';

class CarsShowroomScreen extends ConsumerStatefulWidget {
  const CarsShowroomScreen({super.key});

  @override
  ConsumerState<CarsShowroomScreen> createState() => _CarsShowroomScreenState();
}

class _CarsShowroomScreenState extends ConsumerState<CarsShowroomScreen>
    with TickerProviderStateMixin {
  late final AnimationController _floatCtrl;
  late final ConfettiController _confetti;

  int _selectedIndex = 0;
  bool _initializedSelection = false;
  bool _headlightFlash = false;
  bool _engineRumble = false;

  // Interactive 3D Showroom WebView state
  WebViewController? _webCtrl;
  bool _use3DStage = true;
  bool _webReady = false;
  bool _webFailed = false;
  String? _webErrorMessage;
  String? _loadedModelKey;
  CarPaintOption? _previewPaint;

  @override
  void initState() {
    super.initState();
    _floatCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
    _confetti = ConfettiController(duration: const Duration(seconds: 2));
    _initShowroom3D();
  }

  Future<void> _initShowroom3D() async {
    if (mounted) {
      setState(() {
        _webFailed = false;
        _webErrorMessage = null;
        _webReady = false;
        _loadedModelKey = null;
      });
    }
    try {
      await LocalAssetServer.instance.ensureStarted();
      final url = await LocalAssetServer.instance.urlForAsset(
        'assets/web/driving3d/showroom.html',
      );
      if (!mounted) return;
      final ctrl = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0xFF0F172A))
        ..setOnConsoleMessage((JavaScriptConsoleMessage msg) {
          debugPrint('[Showroom3D ${msg.level.name}] ${msg.message}');
        })
        ..setNavigationDelegate(
          NavigationDelegate(
            onWebResourceError: (WebResourceError err) {
              debugPrint(
                '[Showroom3D WebError] code=${err.errorCode} main=${err.isForMainFrame} desc=${err.description}',
              );
              if (err.isForMainFrame == true && mounted) {
                setState(() {
                  _webFailed = true;
                  _webErrorMessage = err.description;
                });
              }
            },
          ),
        )
        ..addJavaScriptChannel(
          'ShowroomBridge',
          onMessageReceived: (JavaScriptMessage msg) {
            try {
              final data = jsonDecode(msg.message) as Map<String, dynamic>;
              final type = data['type']?.toString();
              if (type == 'ready') {
                if (mounted) {
                  setState(() {
                    _webReady = true;
                    _webFailed = false;
                    _webErrorMessage = null;
                  });
                  _loadedModelKey = null;
                }
              } else if (type == 'error') {
                debugPrint('[Showroom3D JS Error] ${data['message']}');
                if (mounted) {
                  setState(() {
                    _webFailed = true;
                    _webErrorMessage = data['message']?.toString();
                  });
                }
              }
            } catch (_) {}
          },
        )
        ..loadRequest(Uri.parse(url));
      if (mounted) {
        setState(() => _webCtrl = ctrl);
      }
    } catch (e) {
      debugPrint('[Showroom3D Init Error] $e');
      if (mounted) {
        setState(() {
          _webFailed = true;
          _webErrorMessage = e.toString();
        });
      }
    }
  }

  void _sync3DCarIfNeeded(CarModel car, String paintHex) {
    if (!_use3DStage || !_webReady || _webCtrl == null) return;
    final key = '${car.model3dPath}|$paintHex';
    if (_loadedModelKey == key) return;
    final sameModel = _loadedModelKey != null &&
        _loadedModelKey!.startsWith('${car.model3dPath}|');
    _loadedModelKey = key;
    if (sameModel) {
      _webCtrl!.runJavaScript('window.setCarPaint(${jsonEncode(paintHex)});');
    } else {
      _webCtrl!.runJavaScript(
        'window.loadCar(${jsonEncode(car.model3dPath)}, ${jsonEncode(paintHex)});',
      );
    }
  }

  @override
  void dispose() {
    _floatCtrl.dispose();
    _confetti.dispose();
    super.dispose();
  }

  Future<void> _honkHorn(CarModel car) async {
    AudioService.instance.playCarHorn(car.hornPitchHz);
    if (globalHapticsEnabled) HapticFeedback.lightImpact();
    if (_use3DStage && _webReady) {
      _webCtrl?.runJavaScript('window.flashHorn();');
    }
    setState(() => _headlightFlash = true);
    await Future<void>.delayed(const Duration(milliseconds: 360));
    if (mounted) setState(() => _headlightFlash = false);
  }

  Future<void> _revEngine(CarModel car) async {
    AudioService.instance.playCarEngine(car.enginePitchHz);
    if (globalHapticsEnabled) HapticFeedback.mediumImpact();
    if (_use3DStage && _webReady) {
      _webCtrl?.runJavaScript('window.revEngine();');
    }
    setState(() => _engineRumble = true);
    await Future<void>.delayed(const Duration(milliseconds: 520));
    if (mounted) setState(() => _engineRumble = false);
  }

  Future<void> _handleSelectPaintSwatch(
    CarModel car,
    CarPaintOption option,
    bool isUnlocked,
  ) async {
    globalButtonSfxCallback?.call();
    final hex = option.resolvedHexFor(car);
    if (isUnlocked) {
      setState(() => _previewPaint = null);
      await ref.read(profilesProvider.notifier).equipCarPaint(car.id, option);
      if (_use3DStage && _webReady) {
        _webCtrl?.runJavaScript('window.setCarPaint(${jsonEncode(hex)});');
        _loadedModelKey = '${car.model3dPath}|$hex';
      }
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تم تطبيق لون "${option.nameAr}" على ${car.iraqiNickname} 🎨'),
            duration: const Duration(milliseconds: 1400),
          ),
        );
      }
    } else {
      // Live real-time preview before purchase!
      setState(() => _previewPaint = option);
      if (_use3DStage && _webReady) {
        _webCtrl?.runJavaScript('window.setCarPaint(${jsonEncode(hex)});');
        _loadedModelKey = '${car.model3dPath}|$hex';
      }
    }
  }

  Future<void> _handleBuyPaint(CarModel car, CarPaintOption option) async {
    final ok = await ref
        .read(profilesProvider.notifier)
        .purchaseCarPaint(car.id, option);
    if (!mounted) return;
    if (ok) {
      setState(() => _previewPaint = null);
      _confetti.play();
      AudioService.instance.playVictory();
      final hex = option.resolvedHexFor(car);
      if (_use3DStage && _webReady) {
        _webCtrl?.runJavaScript('window.setCarPaint(${jsonEncode(hex)});');
        _loadedModelKey = '${car.model3dPath}|$hex';
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'مبروك! اشتريت لون "${option.nameAr}" لسيارتك ${car.iraqiNickname} 🎨✨',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    } else {
      AudioService.instance.playWrong();
      final coins = ref.read(activeProfileProvider).coins;
      final needed = (option.price - coins).clamp(0, option.price);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تحتاج $needed عملة إضافية لشراء لون "${option.nameAr}" — العب الألعاب واجمع العملات! 🪙',
          ),
        ),
      );
    }
  }

  Future<void> _handleVocabTap(CarVocabItem item) async {
    await AudioService.instance.playCarAudio(item.audio, item.en);
    final isFirstTime = await ref
        .read(garageProvider.notifier)
        .markVocabLearned(item.vocabKey);
    if (isFirstTime) {
      await ref.read(profilesProvider.notifier).awardRewards(
            coins: 5,
            xp: 6,
            refillFuelOnRound: false,
          );
      AudioService.instance.playCombo(2);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'أحسنت! تعلّمت "${item.en}" (${item.ar}) وربحت +5 عملات ذهبية 🪙',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  Future<void> _handleBuyCar(CarModel car) async {
    final purchased =
        await ref.read(garageProvider.notifier).purchaseCar(car);
    if (!mounted) return;
    if (purchased) {
      _confetti.play();
      AudioService.instance.playVictory();
      await Future<void>.delayed(const Duration(milliseconds: 220));
      AudioService.instance.playCarEngine(car.enginePitchHz);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'مبروك! اشتريت "${car.iraqiNickname}" وأصبحت جاهزة في كراجك ومدينتك 🎉🚗',
          ),
        ),
      );
    } else {
      AudioService.instance.playWrong();
      final coins = ref.read(activeProfileProvider).coins;
      final needed = (car.price - coins).clamp(0, car.price);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تحتاج $needed عملة إضافية لشراء ${car.iraqiNickname} — العب الألعاب واجمع العملات! 🪙',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(iraqiCarsCatalogProvider);
    final garage = ref.watch(garageProvider);
    final profile = ref.watch(activeProfileProvider);

    return Scaffold(
      body: SkyParallaxBackground(
        showHills: false,
        child: Stack(
          children: [
            SafeArea(
              child: catalogAsync.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (err, _) => Column(
                  children: [
                    WoodPlaqueHeader(
                      title: 'معرض السيارات 🚗',
                      onBack: () => Navigator.of(context).pop(),
                    ),
                    Expanded(
                      child: Center(
                        child: Text('تعذر تحميل المعرض: $err'),
                      ),
                    ),
                  ],
                ),
                data: (catalog) {
                  final cars = catalog.cars;
                  if (cars.isEmpty) {
                    return const Center(child: Text('لا توجد سيارات متاحة.'));
                  }

                  if (!_initializedSelection) {
                    _initializedSelection = true;
                    final activeIdx =
                        cars.indexWhere((c) => c.id == garage.activeCarId);
                    if (activeIdx >= 0) {
                      _selectedIndex = activeIdx;
                    }
                  }
                  final car = cars[_selectedIndex.clamp(0, cars.length - 1)];
                  final isOwned = garage.isOwned(car.id);
                  final isSelectedForDrive =
                      isOwned && garage.activeCarId == car.id;
                  final equippedPaintHex =
                      profile.activePaintHexForCar(car.id) ?? car.accentHex;
                  final displayPaintHex =
                      _previewPaint?.resolvedHexFor(car) ?? equippedPaintHex;
                  final accent = AppColors.fromHex(
                    displayPaintHex,
                    fallback: AppColors.ocean,
                  );
                  final canAfford = profile.coins >= car.price;

                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) {
                      _sync3DCarIfNeeded(car, displayPaintHex);
                    }
                  });

                  return Column(
                    children: [
                      WoodPlaqueHeader(
                        compact: true,
                        title: 'معرض السيارات 🚗',
                        subtitle:
                            'كراج ${profile.name} • ${garage.ownedCarIds.length} / ${cars.length} سيارة',
                        onBack: () => Navigator.of(context).pop(),
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.cream,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: AppColors.sunnyDark,
                              width: 1.6,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Image.asset(
                                AppAssets.goldCoin,
                                width: 17,
                                height: 17,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${profile.coins}',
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
                          padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
                          children: [
                            // Interactive 3D Showroom Stage (with Arabic Retry Card & 2D Fallback Toggle)
                            if (_use3DStage && _webFailed)
                              Tactile3DCard(
                                color: const Color(0xFF0F172A),
                                rimColor: AppColors.coral,
                                borderRadius: 24,
                                depth: 5,
                                padding: const EdgeInsets.all(18),
                                child: Column(
                                  children: [
                                    const Text(
                                      '⚠️',
                                      style: TextStyle(fontSize: 34),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'تعذر تحميل العرض ثلاثي الأبعاد 3D',
                                      textAlign: TextAlign.center,
                                      style: AppTheme.arabicText(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w900,
                                        color: Colors.white,
                                      ),
                                    ),
                                    if (_webErrorMessage != null &&
                                        _webErrorMessage!.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        _webErrorMessage!,
                                        textAlign: TextAlign.center,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTheme.englishText(
                                          fontSize: 11,
                                          color: Colors.white60,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 12),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Tactile3DButton(
                                          color: AppColors.ocean,
                                          borderRadius: 14,
                                          depth: 4,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 9,
                                          ),
                                          onPressed: _initShowroom3D,
                                          child: Text(
                                            'إعادة المحاولة 🔄',
                                            style: AppTheme.arabicText(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w900,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Tactile3DButton(
                                          color: const Color(0xFF334155),
                                          borderRadius: 14,
                                          depth: 4,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 9,
                                          ),
                                          onPressed: () => setState(
                                            () => _use3DStage = false,
                                          ),
                                          child: Text(
                                            'استخدام العرض 2D',
                                            style: AppTheme.arabicText(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w900,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              )
                            else if (_use3DStage && _webCtrl != null)
                              _Showroom3DStageCard(
                                car: car,
                                accent: accent,
                                isOwned: isOwned,
                                isActive: isSelectedForDrive,
                                isLoanerNote: garage.ownedCarIds.isEmpty &&
                                    car.id == 'car_qq',
                                controller: _webCtrl!,
                                onSpeakName: () => AudioService.instance
                                    .playCarAudio(car.nameAudio, car.nameEn),
                                onToggle2D: () =>
                                    setState(() => _use3DStage = false),
                              )
                            else
                              Column(
                                children: [
                                  _ShowroomPedestalCard(
                                    car: car,
                                    accent: accent,
                                    isOwned: isOwned,
                                    isActive: isSelectedForDrive,
                                    isLoanerNote: garage.ownedCarIds.isEmpty &&
                                        car.id == 'car_qq',
                                    floatCtrl: _floatCtrl,
                                    headlightFlash: _headlightFlash,
                                    engineRumble: _engineRumble,
                                    onSpeakName: () => AudioService.instance
                                        .playCarAudio(car.nameAudio, car.nameEn),
                                  ),
                                  const SizedBox(height: 6),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton.icon(
                                      onPressed: () {
                                        setState(() {
                                          _use3DStage = true;
                                          _loadedModelKey = null;
                                        });
                                        if (_webFailed || _webCtrl == null) {
                                          _initShowroom3D();
                                        }
                                      },
                                      icon: const Icon(Icons.view_in_ar_rounded),
                                      label: Text(
                                        'العودة للمعاينة ثلاثية الأبعاد 3D',
                                        style: AppTheme.arabicText(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),

                            const SizedBox(height: 10),

                            // Horn & Engine Interactive Tactile Controls
                            Row(
                              children: [
                                Expanded(
                                  child: Tactile3DButton(
                                    color: AppColors.sunny,
                                    borderRadius: 16,
                                    depth: 4,
                                    playSfx: false,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                      horizontal: 10,
                                    ),
                                    onPressed: () => _honkHorn(car),
                                    child: Text(
                                      '🔊 بوري (Horn)',
                                      style: AppTheme.arabicText(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w900,
                                        color: AppColors.woodDark,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Tactile3DButton(
                                    color: AppColors.orange,
                                    borderRadius: 16,
                                    depth: 4,
                                    playSfx: false,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                      horizontal: 10,
                                    ),
                                    onPressed: () => _revEngine(car),
                                    child: Text(
                                      '⚡ تشغيل المحرك',
                                      style: AppTheme.arabicText(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w900,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 10),

                            // Coin-Based Car Paint Shop ("ورشة الطلاء 🎨")
                            _CarPaintShopCard(
                              car: car,
                              isOwned: isOwned,
                              coins: profile.coins,
                              equippedHex: profile.activePaintHexForCar(car.id),
                              previewOption: _previewPaint,
                              isUnlocked: (paintId) =>
                                  profile.isCarPaintUnlocked(car.id, paintId),
                              onSelectSwatch: (opt, unlocked) =>
                                  _handleSelectPaintSwatch(car, opt, unlocked),
                              onBuyPreview: (opt) => _handleBuyPaint(car, opt),
                              onCancelPreview: () {
                                setState(() => _previewPaint = null);
                                if (_use3DStage && _webReady) {
                                  _webCtrl?.runJavaScript(
                                    'window.setCarPaint(${jsonEncode(equippedPaintHex)});',
                                  );
                                  _loadedModelKey =
                                      '${car.model3dPath}|$equippedPaintHex';
                                }
                              },
                            ),

                            const SizedBox(height: 10),

                            // Glossy Spec Stat Bars
                            Tactile3DCard(
                              color: Colors.white,
                              rimColor: const Color(0xFFCBD5E1),
                              borderRadius: 20,
                              depth: 4,
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _SpecBar(
                                          label: '⚡ السرعة',
                                          value: car.specs.speed,
                                          color: AppColors.ocean,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: _SpecBar(
                                          label: '💪 القوة',
                                          value: car.specs.power,
                                          color: AppColors.coral,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: _SpecBar(
                                          label: '🛡️ المتانة',
                                          value: car.specs.durability,
                                          color: AppColors.emerald,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceEvenly,
                                    children: [
                                      _PerkPill(
                                        emoji: '🪙',
                                        label:
                                            'مضاعف العملات: ×${car.coinMultiplier.toStringAsFixed(car.coinMultiplier == car.coinMultiplier.roundToDouble() ? 1 : 2)}',
                                        bg: const Color(0xFFFEF3C7),
                                        fg: AppColors.woodDark,
                                      ),
                                      _PerkPill(
                                        emoji: '🛡️',
                                        label: car.shieldHits > 0
                                            ? 'درع الحماية: ${car.shieldHits} ضربة'
                                            : 'درع الحماية: 0',
                                        bg: const Color(0xFFE0F2FE),
                                        fg: AppColors.oceanDark,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 10),

                            // Car English Vocabulary Card (3 tappable chips)
                            Tactile3DCard(
                              color: AppColors.cream,
                              rimColor: AppColors.ocean,
                              borderRadius: 20,
                              depth: 4,
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        '📖 كلمات السيارة بالإنجليزية',
                                        style: AppTheme.arabicText(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w900,
                                          color: AppColors.oceanDark,
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        'اضغط للاستماع (+5 🪙)',
                                        style: AppTheme.arabicText(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.sunnyDark,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      for (var i = 0;
                                          i < car.educationalVocab.length;
                                          i++) ...[
                                        if (i > 0) const SizedBox(width: 6),
                                        Expanded(
                                          child: _CarVocabChip(
                                            item: car.educationalVocab[i],
                                            learned: garage.hasLearnedVocab(
                                              car.educationalVocab[i].vocabKey,
                                            ),
                                            onTap: () => _handleVocabTap(
                                              car.educationalVocab[i],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 12),

                            // Primary Action Row: Buy / Select + Go Drive
                            Row(
                              children: [
                                Expanded(
                                  flex: 5,
                                  child: isOwned
                                      ? Tactile3DButton(
                                          color: isSelectedForDrive
                                              ? AppColors.emerald
                                              : AppColors.ocean,
                                          borderRadius: 18,
                                          depth: 5,
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 12,
                                            horizontal: 10,
                                          ),
                                          onPressed: isSelectedForDrive
                                              ? null
                                              : () async {
                                                  await ref
                                                      .read(garageProvider
                                                          .notifier)
                                                      .selectCar(car.id);
                                                  AudioService.instance
                                                      .playCarHorn(
                                                    car.hornPitchHz,
                                                  );
                                                },
                                          child: Text(
                                            isSelectedForDrive
                                                ? 'مختارة للقيادة ✅'
                                                : 'اختر للقيادة ✅',
                                            style: AppTheme.arabicText(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w900,
                                              color: Colors.white,
                                            ),
                                          ),
                                        )
                                      : Tactile3DButton(
                                          color: canAfford
                                              ? AppColors.emerald
                                              : AppColors.slate,
                                          borderRadius: 18,
                                          depth: 5,
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 12,
                                            horizontal: 10,
                                          ),
                                          onPressed: () => _handleBuyCar(car),
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Image.asset(
                                                AppAssets.goldCoin,
                                                width: 19,
                                                height: 19,
                                              ),
                                              const SizedBox(width: 5),
                                              Flexible(
                                                child: Text(
                                                  'شراء (${car.price})',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: AppTheme.arabicText(
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.w900,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  flex: 5,
                                  child: Tactile3DButton(
                                    color: const Color(0xFF7C3AED),
                                    gradientColors: const [
                                      Color(0xFF2563EB),
                                      Color(0xFF0EA5E9),
                                    ],
                                    borderRadius: 18,
                                    depth: 5,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                      horizontal: 10,
                                    ),
                                    onPressed: () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            const DrivingHubScreen(),
                                      ),
                                    ),
                                    child: Text(
                                      'انطلق للقيادة 🏁',
                                      style: AppTheme.arabicText(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w900,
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

                      // Bottom Horizontal Scrollable 3D Car Strip (All 13 Cars)
                      Container(
                        height: 108,
                        padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.90),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(24),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.12),
                              blurRadius: 10,
                              offset: const Offset(0, -3),
                            ),
                          ],
                        ),
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: cars.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 8),
                          itemBuilder: (context, index) {
                            final c = cars[index];
                            final selected = index == _selectedIndex;
                            final owned = garage.isOwned(c.id);
                            final active =
                                owned && garage.activeCarId == c.id;
                            final cAccent = AppColors.fromHex(
                              c.accentHex,
                              fallback: AppColors.ocean,
                            );

                            return GestureDetector(
                              onTap: () {
                                globalButtonSfxCallback?.call();
                                setState(() {
                                  _selectedIndex = index;
                                  _previewPaint = null;
                                });
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                width: 96,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? cAccent.withValues(alpha: 0.16)
                                      : AppColors.cream,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: selected
                                        ? cAccent
                                        : (owned
                                            ? AppColors.emerald
                                                .withValues(alpha: 0.55)
                                            : const Color(0xFFE2E8F0)),
                                    width: selected ? 2.6 : 1.5,
                                  ),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Expanded(
                                      child: Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          CarSpriteImage(
                                            car: c,
                                            height: 46,
                                            fit: BoxFit.contain,
                                          ),
                                          if (owned)
                                            Positioned(
                                              top: 0,
                                              right: 0,
                                              child: Icon(
                                                active
                                                    ? Icons.stars_rounded
                                                    : Icons
                                                        .check_circle_rounded,
                                                size: 16,
                                                color: active
                                                    ? AppColors.sunnyDark
                                                    : AppColors.emerald,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      c.iraqiNickname,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTheme.arabicText(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                    Text(
                                      owned ? 'مملوكة ✅' : '${c.price} 🪙',
                                      style: AppTheme.arabicText(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: owned
                                            ? AppColors.emeraldDark
                                            : AppColors.sunnyDark,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            Align(
              alignment: Alignment.topCenter,
              child: ConfettiWidget(
                confettiController: _confetti,
                blastDirectionality: BlastDirectionality.explosive,
                shouldLoop: false,
                numberOfParticles: 30,
                colors: const [
                  AppColors.sunny,
                  AppColors.emerald,
                  AppColors.ocean,
                  AppColors.coral,
                  AppColors.royal,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShowroomPedestalCard extends StatelessWidget {
  const _ShowroomPedestalCard({
    required this.car,
    required this.accent,
    required this.isOwned,
    required this.isActive,
    required this.isLoanerNote,
    required this.floatCtrl,
    required this.headlightFlash,
    required this.engineRumble,
    required this.onSpeakName,
  });

  final CarModel car;
  final Color accent;
  final bool isOwned;
  final bool isActive;
  final bool isLoanerNote;
  final AnimationController floatCtrl;
  final bool headlightFlash;
  final bool engineRumble;
  final VoidCallback onSpeakName;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFF0F172A),
            Color.lerp(const Color(0xFF1E293B), accent, 0.25)!,
          ],
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: accent.withValues(alpha: 0.7),
          width: 2.2,
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.26),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          // Top Badges Row
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.25),
                  ),
                ),
                child: Text(
                  '${car.categoryAr} • ${car.colorAr}',
                  style: AppTheme.arabicText(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isOwned
                      ? AppColors.emerald
                      : AppColors.sunny,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  isActive
                      ? '⭐ سيارتك النشطة'
                      : (isOwned ? '✅ في كراجك' : '${car.price} 🪙'),
                  style: AppTheme.arabicText(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    color: isOwned ? Colors.white : AppColors.woodDark,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          // Illuminated 3D Rotating/Floating Pedestal + Car Sprite + Reflection
          SizedBox(
            height: 158,
            child: AnimatedBuilder(
              animation: floatCtrl,
              builder: (context, _) {
                final t = floatCtrl.value;
                final bobY = math.sin(t * math.pi * 2) * 5.0;
                final rumbleX =
                    engineRumble ? math.sin(t * math.pi * 48) * 3.5 : 0.0;
                final hornJump = headlightFlash ? -8.0 : 0.0;

                return Stack(
                  alignment: Alignment.center,
                  children: [
                    // Spotlight halo behind car
                    Container(
                      width: 210,
                      height: 130,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            accent.withValues(alpha: 0.42),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                    // Illuminated Showroom Pedestal Disc
                    Positioned(
                      bottom: 6,
                      child: Container(
                        width: 224,
                        height: 36,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(99),
                          gradient: RadialGradient(
                            colors: [
                              Colors.white.withValues(alpha: 0.45),
                              accent.withValues(alpha: 0.35),
                              Colors.black.withValues(alpha: 0.5),
                            ],
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.55),
                            width: 1.8,
                          ),
                        ),
                      ),
                    ),
                    // Subtle Ground Reflection
                    Positioned(
                      bottom: 4,
                      child: Opacity(
                        opacity: 0.22,
                        child: Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.diagonal3Values(0.86, -0.28, 1.0),
                          child: CarSpriteImage(
                            car: car,
                            height: 120,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                    ),
                    // Headlight Flash Beams on Horn!
                    if (headlightFlash)
                      Positioned(
                        left: 16,
                        bottom: 34,
                        child: Container(
                          width: 90,
                          height: 46,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(99),
                            gradient: RadialGradient(
                              colors: [
                                const Color(0xFFFEF08A).withValues(alpha: 0.92),
                                const Color(0xFFFEF08A).withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    // Main Car 3D Sprite
                    Transform.translate(
                      offset: Offset(rumbleX, bobY + hornJump - 8),
                      child: CarSpriteImage(
                        car: car,
                        height: 136,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),

          // Name & Pronunciation Pill
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Column(
                  children: [
                    Text(
                      car.iraqiNickname,
                      style: AppTheme.arabicText(
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    InkWell(
                      onTap: onSpeakName,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.volume_up_rounded,
                              color: AppColors.sunny,
                              size: 18,
                            ),
                            const SizedBox(width: 6),
                            EnText(
                              car.nameEn,
                              style: AppTheme.englishText(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppColors.cream,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          if (isLoanerNote) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.sunny.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.sunny.withValues(alpha: 0.7),
                ),
              ),
              child: Text(
                '🚗 متاحة مجاناً للتدريب — اشترِ سيارتك الأولى بـ ${car.price} 🪙 لتمتلكها وتتجول في مدينتك!',
                textAlign: TextAlign.center,
                style: AppTheme.arabicText(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppColors.cream,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SpecBar extends StatelessWidget {
  const _SpecBar({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: AppTheme.arabicText(
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
              ),
            ),
            Text(
              '$value/5',
              style: AppTheme.arabicText(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            minHeight: 8,
            value: (value / 5.0).clamp(0.0, 1.0),
            backgroundColor: const Color(0xFFE2E8F0),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}

class _PerkPill extends StatelessWidget {
  const _PerkPill({
    required this.emoji,
    required this.label,
    required this.bg,
    required this.fg,
  });

  final String emoji;
  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        '$emoji $label',
        style: AppTheme.arabicText(
          fontSize: 11.5,
          fontWeight: FontWeight.w900,
          color: fg,
        ),
      ),
    );
  }
}

class _CarVocabChip extends StatelessWidget {
  const _CarVocabChip({
    required this.item,
    required this.learned,
    required this.onTap,
  });

  final CarVocabItem item;
  final bool learned;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tactile3DCard(
      color: learned ? const Color(0xFFECFDF5) : Colors.white,
      rimColor: learned ? AppColors.emerald : AppColors.ocean,
      borderRadius: 14,
      depth: 3,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      onTap: onTap,
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                learned ? Icons.check_circle_rounded : Icons.volume_up_rounded,
                size: 14,
                color: learned ? AppColors.emerald : AppColors.ocean,
              ),
              const SizedBox(width: 3),
              Flexible(
                child: EnText(
                  item.en,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.englishText(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            item.ar,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppTheme.arabicText(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}


class _Showroom3DStageCard extends StatelessWidget {
  const _Showroom3DStageCard({
    required this.car,
    required this.accent,
    required this.isOwned,
    required this.isActive,
    required this.isLoanerNote,
    required this.controller,
    required this.onSpeakName,
    required this.onToggle2D,
  });

  final CarModel car;
  final Color accent;
  final bool isOwned;
  final bool isActive;
  final bool isLoanerNote;
  final WebViewController controller;
  final VoidCallback onSpeakName;
  final VoidCallback onToggle2D;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFF0F172A),
            Color.lerp(const Color(0xFF1E293B), accent, 0.25)!,
          ],
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: accent.withValues(alpha: 0.78),
          width: 2.2,
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.28),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Text(
                    '${car.categoryAr} • 360° 3D',
                    style: AppTheme.arabicText(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: onToggle2D,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white30),
                    ),
                    child: Text(
                      'عرض 2D',
                      style: AppTheme.arabicText(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: isOwned ? AppColors.emerald : AppColors.sunny,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    isActive
                        ? 'مختارة ⭐'
                        : (isOwned ? 'في كراجك ✅' : '${car.price} 🪙'),
                    style: AppTheme.arabicText(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: isOwned ? Colors.white : AppColors.woodDark,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Interactive 360° Three.js WebView Stage
          SizedBox(
            height: 215,
            width: double.infinity,
            child: Stack(
              children: [
                WebViewWidget(
                  controller: controller,
                  gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
                    Factory<EagerGestureRecognizer>(
                      () => EagerGestureRecognizer(),
                    ),
                  },
                ),
                Positioned(
                  bottom: 6,
                  left: 10,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'اسحب بإصبعك لتدوير السيارة 360° 🔄',
                        style: AppTheme.arabicText(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Car Title + Speak English Name Button
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Column(
              children: [
                GestureDetector(
                  onTap: onSpeakName,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.volume_up_rounded,
                          color: AppColors.sunny,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Column(
                            children: [
                              Text(
                                car.iraqiNickname,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.arabicText(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                              EnText(
                                car.nameEn,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.englishText(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.skyMid,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (isLoanerNote) ...[
                  const SizedBox(height: 6),
                  Text(
                    'مستعارة للتدريب مجاناً — اشترِ أول سيارة بـ ${car.price} عملة!',
                    textAlign: TextAlign.center,
                    style: AppTheme.arabicText(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.sunny,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CarPaintShopCard extends StatelessWidget {
  const _CarPaintShopCard({
    required this.car,
    required this.isOwned,
    required this.coins,
    required this.equippedHex,
    required this.previewOption,
    required this.isUnlocked,
    required this.onSelectSwatch,
    required this.onBuyPreview,
    required this.onCancelPreview,
  });

  final CarModel car;
  final bool isOwned;
  final int coins;
  final String? equippedHex;
  final CarPaintOption? previewOption;
  final bool Function(String paintId) isUnlocked;
  final void Function(CarPaintOption option, bool unlocked) onSelectSwatch;
  final void Function(CarPaintOption option) onBuyPreview;
  final VoidCallback onCancelPreview;

  @override
  Widget build(BuildContext context) {
    final equippedOpt = CarPaintOption.findByHexOrFactory(equippedHex);

    return Tactile3DCard(
      color: Colors.white,
      rimColor: const Color(0xFF7C3AED),
      borderRadius: 20,
      depth: 4,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '🎨 ورشة الطلاء (تلوين السيارة)',
                style: AppTheme.arabicText(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: const Color(0xFF5B21B6),
                ),
              ),
              const Spacer(),
              Text(
                isOwned ? 'جرّب الألوان مجاناً!' : 'اشترِ السيارة لفتح الطلاء 🔒',
                style: AppTheme.arabicText(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: isOwned ? AppColors.emeraldDark : AppColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 62,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: CarPaintOption.catalog.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final opt = CarPaintOption.catalog[index];
                final unlocked = isUnlocked(opt.id);
                final isEquipped =
                    previewOption == null && equippedOpt.id == opt.id;
                final isPreviewing = previewOption?.id == opt.id;
                final swatchColor = AppColors.fromHex(
                  opt.resolvedHexFor(car),
                  fallback: AppColors.ocean,
                );

                return GestureDetector(
                  onTap: isOwned
                      ? () => onSelectSwatch(opt, unlocked)
                      : () {
                          ScaffoldMessenger.of(context).hideCurrentSnackBar();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'اشترِ "${car.iraqiNickname}" أولاً لتخصيص لونها في ورشة الطلاء! 🎨',
                              ),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: swatchColor,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isEquipped
                                ? AppColors.emerald
                                : (isPreviewing
                                    ? AppColors.sunnyDark
                                    : const Color(0xFF94A3B8)),
                            width: (isEquipped || isPreviewing) ? 3.2 : 1.8,
                          ),
                          boxShadow: [
                            if (isEquipped || isPreviewing)
                              BoxShadow(
                                color: swatchColor.withValues(alpha: 0.45),
                                blurRadius: 8,
                              ),
                          ],
                        ),
                        child: Center(
                          child: isEquipped
                              ? const Icon(
                                  Icons.check_rounded,
                                  size: 20,
                                  color: Colors.white,
                                  shadows: [
                                    Shadow(
                                      color: Colors.black54,
                                      blurRadius: 4,
                                    ),
                                  ],
                                )
                              : (!unlocked
                                  ? const Icon(
                                      Icons.lock_rounded,
                                      size: 16,
                                      color: Colors.white,
                                      shadows: [
                                        Shadow(
                                          color: Colors.black87,
                                          blurRadius: 4,
                                        ),
                                      ],
                                    )
                                  : null),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        unlocked ? opt.nameAr.split(' ').first : '${opt.price} 🪙',
                        style: AppTheme.arabicText(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: unlocked
                              ? AppColors.textDark
                              : AppColors.sunnyDark,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),

          // Live Preview Purchase Bar when tapping a locked swatch
          if (isOwned && previewOption != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F3FF),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFC4B5FD)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'معاينة: ${previewOption!.nameAr}',
                          style: AppTheme.arabicText(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            color: const Color(0xFF4C1D95),
                          ),
                        ),
                        if (coins < previewOption!.price)
                          Text(
                            'تحتاج ${previewOption!.price - coins} عملة إضافية 🪙',
                            style: AppTheme.arabicText(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.coral,
                            ),
                          ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: onCancelPreview,
                    child: Text(
                      'إلغاء',
                      style: AppTheme.arabicText(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Tactile3DButton(
                    color: coins >= previewOption!.price
                        ? AppColors.emerald
                        : AppColors.slate,
                    borderRadius: 12,
                    depth: 3,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    onPressed: coins >= previewOption!.price
                        ? () => onBuyPreview(previewOption!)
                        : null,
                    child: Text(
                      'شراء هذا اللون — ${previewOption!.price} 🪙',
                      style: AppTheme.arabicText(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
