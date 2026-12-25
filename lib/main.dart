import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/constants/app_assets.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/tactile_3d_button.dart';
import 'data/providers/app_providers.dart';
import 'data/repositories/local_storage_service.dart';
import 'features/home/home_hub_screen.dart';
import 'services/audio_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize offline local storage (Hive) & seed built-in JSON packs
  await LocalStorageService.instance.init();
  final settings = LocalStorageService.instance.getParentSettings();
  globalHapticsEnabled = settings.hapticsEnabled;
  await AudioService.instance.init(enabled: settings.soundEnabled);

  runApp(const ProviderScope(child: WordQuest3DApp()));
}

class WordQuest3DApp extends ConsumerStatefulWidget {
  const WordQuest3DApp({super.key});

  @override
  ConsumerState<WordQuest3DApp> createState() => _WordQuest3DAppState();
}

class _WordQuest3DAppState extends ConsumerState<WordQuest3DApp> {
  static const _deepLinkChannel = MethodChannel('com.wordquest3d/deeplink');
  bool _precached = false;

  @override
  void initState() {
    super.initState();
    _initDeepLinks();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      AppAssets.precacheAll(context);
    }
  }

  Future<void> _initDeepLinks() async {
    _deepLinkChannel.setMethodCallHandler((call) async {
      if (call.method == 'onDeepLink' && call.arguments is String) {
        await _handleDeepLinkUri(call.arguments as String);
      }
    });
    try {
      final initial =
          await _deepLinkChannel.invokeMethod<String>('getInitialDeepLink');
      if (initial != null && initial.isNotEmpty) {
        await _handleDeepLinkUri(initial);
      }
    } catch (_) {
      // Safe no-op on non-Android platforms or unit tests
    }
  }

  /// Handles `wordquest://launch?pack=a2_speaking_pack` by switching the active
  /// child's pack seamlessly.
  Future<void> _handleDeepLinkUri(String rawUri) async {
    final uri = Uri.tryParse(rawUri);
    if (uri == null || uri.scheme != 'wordquest') return;
    final requestedPackId = uri.queryParameters['pack'];
    if (requestedPackId == null || requestedPackId.isEmpty) return;

    final packs = ref.read(packsProvider);
    final exists = packs.any((p) => p.packId == requestedPackId);
    if (exists) {
      await ref.read(profilesProvider.notifier).setActivePack(requestedPackId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Word Quest 3D — رحلة الكلمات',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [
        Locale('ar'),
        Locale('en'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.buildTheme(),
      home: const HomeHubScreen(),
    );
  }
}
