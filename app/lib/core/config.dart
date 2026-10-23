import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// Backend base URL. Override with `--dart-define=API_BASE=...`
abstract final class AppConfig {
  static const String _defined = String.fromEnvironment('API_BASE');

  static String get apiBase {
    if (_defined.isNotEmpty) return _defined.replaceAll(RegExp(r'/$'), '');
    if (kIsWeb) return 'http://localhost:8080';
    try {
      if (Platform.isAndroid) return 'http://10.0.2.2:8080';
    } catch (_) {}
    return 'http://localhost:8080';
  }

  static String get wsBase {
    final base = apiBase;
    if (base.startsWith('https://')) {
      return 'wss://${base.substring('https://'.length)}';
    }
    if (base.startsWith('http://')) {
      return 'ws://${base.substring('http://'.length)}';
    }
    return base;
  }
}
