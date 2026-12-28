import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'hive_service.dart';
import 'player_controls.dart';

enum UpdateCheckStatus { available, upToDate, failed }

class UpdateCheckResult {
  final UpdateCheckStatus status;
  final AppUpdateInfo? info;

  const UpdateCheckResult._(this.status, [this.info]);

  const UpdateCheckResult.available(AppUpdateInfo info)
      : this._(UpdateCheckStatus.available, info);
  const UpdateCheckResult.upToDate() : this._(UpdateCheckStatus.upToDate);
  const UpdateCheckResult.failed() : this._(UpdateCheckStatus.failed);
}

/// Metadata for a newer GitHub release of Pickd.
class AppUpdateInfo {
  final String version;
  final String downloadUrl;
  final String notes;

  const AppUpdateInfo({
    required this.version,
    required this.downloadUrl,
    this.notes = '',
  });
}

/// Returns true when semantic version [latest] is strictly newer than [current].
bool isNewerVersion(String latest, String current) {
  List<int> parse(String raw) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^[vV]'), '');
    final core = cleaned.split('+').first.split('-').first;
    return core
        .split('.')
        .map((part) => int.tryParse(part) ?? 0)
        .toList();
  }

  final a = parse(latest);
  final b = parse(current);
  final maxLen = a.length > b.length ? a.length : b.length;
  for (var i = 0; i < maxLen; i++) {
    final av = i < a.length ? a[i] : 0;
    final bv = i < b.length ? b[i] : 0;
    if (av != bv) return av > bv;
  }
  return false;
}

/// Checks GitHub Releases for a newer Pickd APK, throttled to once every 24h
/// unless [force] is true.
class UpdateService {
  static const _latestReleaseUrl =
      'https://api.github.com/repos/J-Derek/Pickd/releases/latest';
  static Dio? _testDio;

  @visibleForTesting
  static void useClient(Dio? client) => _testDio = client;

  static Future<UpdateCheckResult> checkForUpdateResult({
    Dio? dio,
    String? currentVersion,
    bool force = false,
  }) async {
    if (!force) {
      final last = HiveService.getLastUpdateCheckAt();
      if (last != null && DateTime.now().difference(last).inHours < 24) {
        return const UpdateCheckResult.upToDate();
      }
    }

    final client = dio ??
        _testDio ??
        Dio(BaseOptions(
          connectTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 6),
          headers: {'Accept': 'application/vnd.github+json'},
        ));

    try {
      final installed = currentVersion ?? await PlayerControls.getAppVersion();
      final response = await client.get<Map<String, dynamic>>(_latestReleaseUrl);
      await HiveService.setLastUpdateCheckAt(DateTime.now());
      final data = response.data;
      if (data == null) return const UpdateCheckResult.failed();

      final tag = (data['tag_name'] as String? ?? '').trim();
      final cleanVersion = tag.replaceFirst(RegExp(r'^[vV]'), '');
      if (cleanVersion.isEmpty || !isNewerVersion(cleanVersion, installed)) {
        return const UpdateCheckResult.upToDate();
      }

      if (!force && HiveService.getDismissedUpdateVersion() == cleanVersion) {
        return const UpdateCheckResult.upToDate();
      }

      String? apkUrl;
      final assets = data['assets'] as List? ?? const [];
      for (final asset in assets) {
        if (asset is Map && asset['name'] is String) {
          final name = (asset['name'] as String).toLowerCase();
          if (name.endsWith('.apk') && asset['browser_download_url'] is String) {
            apkUrl = asset['browser_download_url'] as String;
            break;
          }
        }
      }
      final fallbackUrl = data['html_url'] as String? ??
          'https://github.com/J-Derek/Pickd/releases';
      final body = (data['body'] as String? ?? '').trim();

      return UpdateCheckResult.available(AppUpdateInfo(
        version: cleanVersion,
        downloadUrl: apkUrl ?? fallbackUrl,
        notes: body.length > 400 ? '${body.substring(0, 400)}...' : body,
      ));
    } catch (_) {
      return const UpdateCheckResult.failed();
    }
  }

  /// Launch auto-check helper: returns `null` when up to date or on error.
  static Future<AppUpdateInfo?> checkForUpdate({
    Dio? dio,
    String? currentVersion,
    bool force = false,
  }) async {
    final result = await checkForUpdateResult(
      dio: dio,
      currentVersion: currentVersion,
      force: force,
    );
    return result.info;
  }
}
