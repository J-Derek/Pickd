import 'package:flutter/services.dart';

/// Platform bridge for fullscreen trailer brightness and media volume slides.
class PlayerControls {
  static const channel = MethodChannel('com.pickd.pickd/player_controls');

  static Future<double> getBrightness() async {
    try {
      final value = await channel.invokeMethod<double>('getBrightness');
      return (value ?? 0.5).clamp(0.01, 1.0);
    } catch (_) {
      return 0.5;
    }
  }

  static Future<void> setBrightness(double value) async {
    try {
      await channel.invokeMethod<void>(
        'setBrightness',
        {'value': value.clamp(0.01, 1.0)},
      );
    } catch (_) {}
  }

  static Future<void> resetBrightness() async {
    try {
      await channel.invokeMethod<void>('resetBrightness');
    } catch (_) {}
  }

  static Future<double> getVolume() async {
    try {
      final value = await channel.invokeMethod<double>('getVolume');
      return (value ?? 0.5).clamp(0.0, 1.0);
    } catch (_) {
      return 0.5;
    }
  }

  static Future<void> setVolume(double value) async {
    try {
      await channel.invokeMethod<void>(
        'setVolume',
        {'value': value.clamp(0.0, 1.0)},
      );
    } catch (_) {}
  }

  static Future<String> getAppVersion() async {
    try {
      final version = await channel.invokeMethod<String>('getAppVersion');
      return (version == null || version.isEmpty) ? '2.0.0' : version;
    } catch (_) {
      return '2.0.0';
    }
  }

  static Future<String?> getCacheDir() async {
    try {
      return await channel.invokeMethod<String>('getCacheDir');
    } catch (_) {
      return null;
    }
  }

  static Future<bool> canRequestPackageInstalls() async {
    try {
      return await channel.invokeMethod<bool>('canRequestPackageInstalls') ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openInstallPermissionSettings() async {
    try {
      await channel.invokeMethod<void>('openInstallPermissionSettings');
    } catch (_) {}
  }

  /// The file's SHA-256 in hex, or null if it could not be read.
  static Future<String?> sha256Of(String path) async {
    try {
      return await channel.invokeMethod<String>('sha256', {'path': path});
    } catch (_) {
      return null;
    }
  }

  /// `started` (Android's installer opened), `installed`, `cancelled`,
  /// `failed`, `permission_needed` or `error`. On Android 12 and newer this
  /// answers only once Android has.
  static Future<String> installApk(String path) async {
    try {
      return await channel.invokeMethod<String>(
            'installApk',
            {'path': path},
          ) ??
          'error';
    } catch (_) {
      return 'error';
    }
  }
}
