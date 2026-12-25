import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../core/theme/app_theme.dart';
import '../core/widgets/tactile_3d_button.dart';

enum UpdateCheckStatus {
  upToDate,
  updateAvailable,
  offlineOrError,
}

class AppUpdateManifest {
  const AppUpdateManifest({
    required this.version,
    required this.buildNumber,
    this.minSupportedBuild = 1,
    this.releaseNotesAr = '',
    this.apkUrlArm64 = '',
    this.apkUrlArmeabi = '',
    this.apkUrlUniversal = '',
    this.forceUpdate = false,
  });

  final String version;
  final int buildNumber;
  final int minSupportedBuild;
  final String releaseNotesAr;
  final String apkUrlArm64;
  final String apkUrlArmeabi;
  final String apkUrlUniversal;
  final bool forceUpdate;

  /// Returns `true` if this remote release is newer than [currentBuild] / [currentVersion].
  bool isNewerThan({
    required int currentBuild,
    required String currentVersion,
  }) {
    if (buildNumber > currentBuild) return true;
    if (buildNumber < currentBuild) return false;
    return compareSemver(version, currentVersion) > 0;
  }

  /// Picks the optimal ABI-matched APK URL for [supportedAbis].
  String selectApkUrlForAbis(List<String> supportedAbis) {
    final normalized = supportedAbis.map((e) => e.toLowerCase()).toList();
    if (normalized.any((a) => a.contains('arm64')) && apkUrlArm64.isNotEmpty) {
      return apkUrlArm64;
    }
    if (normalized.any((a) => a.contains('armeabi-v7a')) &&
        apkUrlArmeabi.isNotEmpty) {
      return apkUrlArmeabi;
    }
    if (apkUrlUniversal.isNotEmpty) return apkUrlUniversal;
    if (apkUrlArm64.isNotEmpty) return apkUrlArm64;
    return apkUrlArmeabi;
  }

  static int compareSemver(String a, String b) {
    List<int> parse(String s) {
      final clean = s.split('+').first.split('-').first.trim();
      return clean
          .split('.')
          .map((part) => int.tryParse(part.trim()) ?? 0)
          .toList();
    }

    final pa = parse(a);
    final pb = parse(b);
    final maxLen = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < maxLen; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }

  factory AppUpdateManifest.fromJson(Map<String, dynamic> json) {
    return AppUpdateManifest(
      version: (json['version'] ?? '1.0.0').toString().trim(),
      buildNumber: (json['build_number'] as num?)?.toInt() ?? 1,
      minSupportedBuild: (json['min_supported_build'] as num?)?.toInt() ?? 1,
      releaseNotesAr: (json['release_notes_ar'] ?? '').toString().trim(),
      apkUrlArm64: (json['apk_url_arm64'] ?? '').toString().trim(),
      apkUrlArmeabi: (json['apk_url_armeabi'] ?? '').toString().trim(),
      apkUrlUniversal: (json['apk_url_universal'] ?? '').toString().trim(),
      forceUpdate: json['force_update'] == true,
    );
  }
}

class UpdateCheckResult {
  const UpdateCheckResult({
    required this.status,
    required this.currentVersion,
    required this.currentBuild,
    this.manifest,
    this.errorDetail,
  });

  final UpdateCheckStatus status;
  final String currentVersion;
  final int currentBuild;
  final AppUpdateManifest? manifest;
  final String? errorDetail;

  bool get hasUpdate =>
      status == UpdateCheckStatus.updateAvailable && manifest != null;
}

/// Self-hosted GitHub Releases OTA Auto-Updater (`hjstab2-oss/word-quest-3d`).
/// 100% graceful offline — never throws or blocks offline gameplay.
class UpdateService {
  UpdateService._();
  static final UpdateService instance = UpdateService._();

  static const String manifestUrl =
      'https://raw.githubusercontent.com/hjstab2-oss/word-quest-3d/main/version.json';

  static const Duration _timeout = Duration(seconds: 6);

  /// Reads current local app version & build number safely.
  Future<({String version, int buildNumber})> getLocalVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return (
        version: info.version,
        buildNumber: int.tryParse(info.buildNumber) ?? 1,
      );
    } catch (_) {
      return (version: '1.1.0', buildNumber: 2);
    }
  }

  /// Checks `version.json` on GitHub with a 6s timeout and silent offline handling.
  Future<UpdateCheckResult> checkForUpdate({
    http.Client? client,
    String? overrideCurrentVersion,
    int? overrideCurrentBuild,
  }) async {
    final local = (overrideCurrentVersion != null && overrideCurrentBuild != null)
        ? (version: overrideCurrentVersion, buildNumber: overrideCurrentBuild)
        : await getLocalVersion();

    final httpClient = client ?? http.Client();
    final shouldClose = client == null;
    try {
      final resp = await httpClient.get(Uri.parse(manifestUrl)).timeout(_timeout);
      if (resp.statusCode != 200) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.offlineOrError,
          currentVersion: local.version,
          currentBuild: local.buildNumber,
          errorDetail: 'HTTP ${resp.statusCode}',
        );
      }

      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      final manifest = AppUpdateManifest.fromJson(decoded);
      final newer = manifest.isNewerThan(
        currentBuild: local.buildNumber,
        currentVersion: local.version,
      );

      return UpdateCheckResult(
        status: newer
            ? UpdateCheckStatus.updateAvailable
            : UpdateCheckStatus.upToDate,
        currentVersion: local.version,
        currentBuild: local.buildNumber,
        manifest: manifest,
      );
    } catch (e) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.offlineOrError,
        currentVersion: local.version,
        currentBuild: local.buildNumber,
        errorDetail: e.toString(),
      );
    } finally {
      if (shouldClose) httpClient.close();
    }
  }

  /// Detects device ABIs on Android (`arm64-v8a` / `armeabi-v7a`).
  Future<List<String>> detectSupportedAbis() async {
    if (!Platform.isAndroid) return const ['arm64-v8a'];
    try {
      final info = await DeviceInfoPlugin().androidInfo;
      return info.supportedAbis;
    } catch (_) {
      return const ['arm64-v8a'];
    }
  }

  /// Streams the ABI-matched APK into cache with live progress & cancel support,
  /// verifies non-empty APK file, and launches Android's native package installer.
  Future<({bool ok, String message})> downloadAndInstall({
    required AppUpdateManifest manifest,
    required void Function(int receivedBytes, int totalBytes) onProgress,
    required bool Function() isCancelled,
  }) async {
    final abis = await detectSupportedAbis();
    final url = manifest.selectApkUrlForAbis(abis);
    if (url.isEmpty) {
      return (ok: false, message: 'رابط التحديث غير متوفر لهذا الجهاز.');
    }

    final client = http.Client();
    IOSink? sink;
    File? apkFile;
    try {
      final req = http.Request('GET', Uri.parse(url));
      final streamed = await client.send(req).timeout(const Duration(seconds: 20));
      if (streamed.statusCode != 200) {
        return (
          ok: false,
          message: 'تعذر تحميل ملف التحديث (HTTP ${streamed.statusCode}).',
        );
      }

      final cacheDir = await _resolveCacheDir();
      apkFile = File('${cacheDir.path}/word_quest_update.apk');
      if (await apkFile.exists()) {
        await apkFile.delete();
      }
      final activeSink = apkFile.openWrite();
      sink = activeSink;

      final totalBytes = streamed.contentLength ?? 0;
      var receivedBytes = 0;

      await for (final chunk in streamed.stream) {
        if (isCancelled()) {
          await activeSink.close();
          sink = null;
          if (await apkFile.exists()) await apkFile.delete();
          return (ok: false, message: 'تم إلغاء تحميل التحديث.');
        }
        activeSink.add(chunk);
        receivedBytes += chunk.length;
        onProgress(receivedBytes, totalBytes);
      }

      await activeSink.flush();
      await activeSink.close();
      sink = null;

      final fileLen = await apkFile.length();
      if (fileLen < 100 * 1024) {
        return (ok: false, message: 'ملف التحديث غير مكتمل، حاول مرة أخرى.');
      }

      final openRes = await OpenFilex.open(
        apkFile.path,
        type: 'application/vnd.android.package-archive',
      );
      if (openRes.type == ResultType.done) {
        return (ok: true, message: 'تم فتح مثبت التحديث بنجاح.');
      }
      return (
        ok: false,
        message: 'تم التحميل ولكن تعذر فتح المثبت: ${openRes.message}',
      );
    } catch (e) {
      return (ok: false, message: 'تعذر إكمال التحميل: $e');
    } finally {
      await sink?.close();
      client.close();
    }
  }

  Future<Directory> _resolveCacheDir() async {
    try {
      final extCaches = await getExternalCacheDirectories();
      if (extCaches != null && extCaches.isNotEmpty) {
        return extCaches.first;
      }
    } catch (_) {}
    return getTemporaryDirectory();
  }

  /// Displays the glossy Arabic OTA Update Dialog with live download progress bar,
  /// MB counter, and Cancel button.
  Future<void> showUpdateDialog(
    BuildContext context,
    AppUpdateManifest manifest,
  ) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: !manifest.forceUpdate,
      builder: (ctx) => _OtaUpdateDialog(manifest: manifest),
    );
  }
}

class _OtaUpdateDialog extends StatefulWidget {
  const _OtaUpdateDialog({required this.manifest});
  final AppUpdateManifest manifest;

  @override
  State<_OtaUpdateDialog> createState() => _OtaUpdateDialogState();
}

class _OtaUpdateDialogState extends State<_OtaUpdateDialog> {
  bool _downloading = false;
  bool _cancelled = false;
  int _received = 0;
  int _total = 0;
  String? _statusMsg;

  Future<void> _startDownload() async {
    setState(() {
      _downloading = true;
      _cancelled = false;
      _received = 0;
      _total = 0;
      _statusMsg = null;
    });

    final result = await UpdateService.instance.downloadAndInstall(
      manifest: widget.manifest,
      onProgress: (r, t) {
        if (mounted) {
          setState(() {
            _received = r;
            _total = t;
          });
        }
      },
      isCancelled: () => _cancelled,
    );

    if (!mounted) return;
    setState(() {
      _downloading = false;
      _statusMsg = result.message;
    });
    if (result.ok) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final double? pct =
        _total > 0 ? (_received / _total).clamp(0.0, 1.0) : null;
    final recMb = (_received / (1024 * 1024)).toStringAsFixed(1);
    final totMb =
        _total > 0 ? (_total / (1024 * 1024)).toStringAsFixed(1) : '?';

    return PopScope(
      canPop: !widget.manifest.forceUpdate && !_downloading,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        backgroundColor: AppColors.cream,
        title: Row(
          children: [
            const Text('🎁', style: TextStyle(fontSize: 26)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'تحديث جديد متوفر! (v${widget.manifest.version})',
                style: AppTheme.arabicText(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.manifest.releaseNotesAr.isNotEmpty)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Text(
                  widget.manifest.releaseNotesAr,
                  style: AppTheme.arabicText(
                    fontSize: 13.5,
                    color: AppColors.textDark,
                    height: 1.5,
                  ),
                ),
              ),
            if (_downloading) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: LinearProgressIndicator(
                  value: pct,
                  minHeight: 12,
                  backgroundColor: const Color(0xFFE2E8F0),
                  valueColor:
                      const AlwaysStoppedAnimation<Color>(AppColors.emerald),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                pct != null
                    ? 'جاري التحميل: ${(pct * 100).round()}% ($recMb / $totMb MB)'
                    : 'جاري التحميل: $recMb MB...',
                textAlign: TextAlign.center,
                style: AppTheme.arabicText(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w900,
                  color: AppColors.oceanDark,
                ),
              ),
            ],
            if (_statusMsg != null) ...[
              const SizedBox(height: 10),
              Text(
                _statusMsg!,
                textAlign: TextAlign.center,
                style: AppTheme.arabicText(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.coralDark,
                ),
              ),
            ],
          ],
        ),
        actions: [
          if (_downloading)
            TextButton(
              onPressed: () => setState(() => _cancelled = true),
              child: Text(
                'إلغاء التحميل',
                style: AppTheme.arabicText(
                  fontSize: 14,
                  color: AppColors.coralDark,
                ),
              ),
            )
          else ...[
            if (!widget.manifest.forceUpdate)
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  'لاحقاً',
                  style: AppTheme.arabicText(
                    fontSize: 14,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            Tactile3DButton(
              color: AppColors.emerald,
              borderRadius: 16,
              depth: 4,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              onPressed: _startDownload,
              child: Text(
                'تحديث الآن ⬇️',
                style: AppTheme.arabicText(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
