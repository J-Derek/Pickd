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

  /// What GitHub lists for the APK, to check the download against. Releases
  /// published before GitHub added digests have no [sha256].
  final int? size;
  final String? sha256;

  const AppUpdateInfo({
    required this.version,
    required this.downloadUrl,
    this.notes = '',
    this.size,
    this.sha256,
  });
}

/// Returns true when version [latest] is strictly newer than [current].
///
/// `2.0.0-beta.7` is newer than `2.0.0-beta.6`, and `2.0.0` is newer than any
/// of its betas. The build number after `+` is ignored.
bool isNewerVersion(String latest, String current) {
  List<int> parse(String raw) {
    final parts = raw
        .trim()
        .replaceFirst(RegExp(r'^[vV]'), '')
        .split('+')
        .first
        .split('-');
    final core =
        parts.first.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    while (core.length < 3) {
      core.add(0);
    }
    // The last number ranks betas; a full release ranks above all of them.
    final rank = parts.length == 1
        ? 1 << 30
        : int.tryParse(parts.last.split('.').last) ?? 0;
    return [...core.take(3), rank];
  }

  final a = parse(latest);
  final b = parse(current);
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return a[i] > b[i];
  }
  return false;
}

/// Checks GitHub Releases for a newer Pickd APK, throttled to once every 24h
/// unless [force] is true.
class UpdateService {
  static const _latestReleaseUrl =
      'https://api.github.com/repos/J-Derek/Pickd/releases/latest';
  // Unlike `latest`, this one lists the pre-releases too.
  static const _allReleasesUrl =
      'https://api.github.com/repos/J-Derek/Pickd/releases';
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
      final Map? data;
      if (HiveService.getBetaUpdates()) {
        final response = await client.get<List<dynamic>>(_allReleasesUrl);
        data = _newestRelease(response.data ?? const []);
        await HiveService.setLastUpdateCheckAt(DateTime.now());
        if (data == null) return const UpdateCheckResult.upToDate();
      } else {
        final response =
            await client.get<Map<String, dynamic>>(_latestReleaseUrl);
        await HiveService.setLastUpdateCheckAt(DateTime.now());
        data = response.data;
        if (data == null) return const UpdateCheckResult.failed();
      }

      final tag = (data['tag_name'] as String? ?? '').trim();
      final cleanVersion = tag.replaceFirst(RegExp(r'^[vV]'), '');
      if (cleanVersion.isEmpty || !isNewerVersion(cleanVersion, installed)) {
        return const UpdateCheckResult.upToDate();
      }

      if (!force && HiveService.getDismissedUpdateVersion() == cleanVersion) {
        return const UpdateCheckResult.upToDate();
      }

      final apk = _apkAsset(data);
      final digest = apk?['digest'] as String? ?? '';
      final fallbackUrl = data['html_url'] as String? ??
          'https://github.com/J-Derek/Pickd/releases';
      final body = (data['body'] as String? ?? '').trim();

      return UpdateCheckResult.available(AppUpdateInfo(
        version: cleanVersion,
        downloadUrl: apk?['browser_download_url'] as String? ?? fallbackUrl,
        size: apk?['size'] as int?,
        sha256: digest.startsWith('sha256:')
            ? digest.substring(7).toLowerCase()
            : null,
        notes: body.length > 400 ? '${body.substring(0, 400)}...' : body,
      ));
    } catch (_) {
      return const UpdateCheckResult.failed();
    }
  }

  static Map? _apkAsset(Map release) {
    for (final asset in release['assets'] as List? ?? const []) {
      if (asset is Map &&
          asset['browser_download_url'] is String &&
          '${asset['name']}'.toLowerCase().endsWith('.apk')) {
        return asset;
      }
    }
    return null;
  }

  /// The highest version with an APK. GitHub lists by date, not by version.
  static Map? _newestRelease(List<dynamic> releases) {
    Map? newest;
    for (final release in releases) {
      if (release is! Map ||
          release['draft'] == true ||
          _apkAsset(release) == null) {
        continue;
      }
      if (newest == null ||
          isNewerVersion('${release['tag_name']}', '${newest['tag_name']}')) {
        newest = release;
      }
    }
    return newest;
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
