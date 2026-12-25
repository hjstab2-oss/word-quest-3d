import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// 100% Offline Loopback HTTP Asset Server for Three.js + Draco WebView.
///
/// Android WebView blocks `fetch()` for `.glb` and `.wasm` over `file://` due
/// to CORS restrictions. This singleton serves bundled Flutter assets directly
/// from `rootBundle` on `http://127.0.0.1:<ephemeral-port>/` with accurate MIME
/// types and permissive CORS headers — zero internet required.
class LocalAssetServer {
  LocalAssetServer._();

  static final LocalAssetServer instance = LocalAssetServer._();

  HttpServer? _server;
  Future<Uri>? _starting;
  final Map<String, Uint8List> _cache = <String, Uint8List>{};

  bool get isRunning => _server != null;

  int get port => _server?.port ?? 0;

  Uri? get baseUri =>
      _server == null ? null : Uri.parse('http://127.0.0.1:${_server!.port}/');

  /// Starts the loopback server lazily (safe to call repeatedly; idempotent).
  Future<Uri> ensureStarted() async {
    if (_server != null) {
      return Uri.parse('http://127.0.0.1:${_server!.port}/');
    }
    if (_starting != null) return _starting!;

    _starting = _bindAndListen();
    try {
      return await _starting!;
    } finally {
      _starting = null;
    }
  }

  /// Resolves a bundled asset path (e.g. `assets/web/driving3d/index.html`)
  /// into a full loopback URL `http://127.0.0.1:<port>/assets/...`.
  Future<String> urlForAsset(
    String assetPath, {
    Map<String, String>? queryParameters,
  }) async {
    final base = await ensureStarted();
    final normalized =
        assetPath.startsWith('/') ? assetPath.substring(1) : assetPath;
    final uri = base.resolve(normalized);
    if (queryParameters == null || queryParameters.isEmpty) {
      return uri.toString();
    }
    return uri.replace(queryParameters: queryParameters).toString();
  }

  /// Maps file extension to the exact MIME type expected by WebView / ES
  /// modules / WebAssembly / glTF 2.0 loaders.
  static String mimeTypeForPath(String path) {
    final clean = path.split('?').first.split('#').first.toLowerCase();
    if (clean.endsWith('.html') || clean.endsWith('.htm')) {
      return 'text/html; charset=utf-8';
    }
    if (clean.endsWith('.js') || clean.endsWith('.mjs')) {
      return 'application/javascript; charset=utf-8';
    }
    if (clean.endsWith('.wasm')) {
      return 'application/wasm';
    }
    if (clean.endsWith('.glb')) {
      return 'model/gltf-binary';
    }
    if (clean.endsWith('.gltf')) {
      return 'model/gltf+json';
    }
    if (clean.endsWith('.json')) {
      return 'application/json; charset=utf-8';
    }
    if (clean.endsWith('.css')) {
      return 'text/css; charset=utf-8';
    }
    if (clean.endsWith('.webp')) {
      return 'image/webp';
    }
    if (clean.endsWith('.png')) {
      return 'image/png';
    }
    if (clean.endsWith('.jpg') || clean.endsWith('.jpeg')) {
      return 'image/jpeg';
    }
    if (clean.endsWith('.svg')) {
      return 'image/svg+xml';
    }
    if (clean.endsWith('.mp3')) {
      return 'audio/mpeg';
    }
    return 'application/octet-stream';
  }

  Future<Uri> _bindAndListen() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = server;
    unawaited(_serveLoop(server));
    return Uri.parse('http://127.0.0.1:${server.port}/');
  }

  Future<void> _serveLoop(HttpServer server) async {
    await for (final request in server) {
      unawaited(_handleRequest(request));
    }
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final response = request.response;
    response.headers
      ..set('Access-Control-Allow-Origin', '*')
      ..set('Access-Control-Allow-Methods', 'GET, HEAD, OPTIONS')
      ..set('Access-Control-Allow-Headers', '*')
      ..set('Cache-Control', 'public, max-age=3600');

    if (request.method == 'OPTIONS') {
      response.statusCode = HttpStatus.noContent;
      await response.close();
      return;
    }

    var path = Uri.decodeComponent(request.uri.path);
    if (path.startsWith('/')) path = path.substring(1);
    if (path.isEmpty) {
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }

    // Security guard: restrict strictly to bundled Flutter assets/
    if (path.contains('..') || !path.startsWith('assets/')) {
      response.statusCode = HttpStatus.forbidden;
      await response.close();
      return;
    }

    try {
      final bytes = await _loadAssetBytes(path);
      final mime = mimeTypeForPath(path);
      response.headers.set(HttpHeaders.contentTypeHeader, mime);
      response.headers.set(HttpHeaders.contentLengthHeader, bytes.length);
      if (request.method != 'HEAD') {
        response.add(bytes);
      }
      await response.close();
    } catch (_) {
      response.statusCode = HttpStatus.notFound;
      response.write('Asset not found: $path');
      await response.close();
    }
  }

  Future<Uint8List> _loadAssetBytes(String assetPath) async {
    final cached = _cache[assetPath];
    if (cached != null) return cached;

    final data = await rootBundle.load(assetPath);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );

    // Cache hot vendor scripts / HTML / WASM & recently used GLBs (cap at 24 entries)
    if (_cache.length >= 24) {
      // Evict largest non-vendor entry first
      String? evictKey;
      for (final k in _cache.keys) {
        if (!k.contains('/vendor/')) {
          evictKey = k;
          break;
        }
      }
      if (evictKey != null) {
        _cache.remove(evictKey);
      }
    }
    _cache[assetPath] = bytes;
    return bytes;
  }

  Future<void> stop() async {
    final s = _server;
    _server = null;
    _cache.clear();
    await s?.close(force: true);
  }
}
