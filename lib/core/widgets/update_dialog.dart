import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_theme.dart';
import '../services/hive_service.dart';
import '../services/player_controls.dart';
import '../services/update_service.dart';

/// Opens the Cinema Darkroom update dialog for [info].
Future<void> showUpdateDialog(
  BuildContext context,
  AppUpdateInfo info, {
  Dio? dio,
  ApkDownloader? downloader,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => UpdateDialog(
      info: info,
      dio: dio,
      downloader: downloader,
    ),
  );
}

typedef ApkDownloader = Future<void> Function(
  String url,
  String savePath,
  CancelToken cancelToken,
  ProgressCallback onReceiveProgress,
);

/// Downloads a newer APK inside Pickd with a progress bar and hands it off to
/// Android, after checking it against the release. Failures can be retried.
class UpdateDialog extends StatefulWidget {
  final AppUpdateInfo info;
  final Dio? dio;
  final ApkDownloader? downloader;

  const UpdateDialog({
    super.key,
    required this.info,
    this.dio,
    this.downloader,
  });

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  static CancelToken? _activeCancel;
  static Future<void>? _activeDownload;

  bool _downloading = false;
  double? _progress;
  String? _statusMessage;
  CancelToken? _token;
  bool _installing = false;
  bool _failed = false;

  /// A download that passed the check, so a retry does not fetch it again.
  String? _checkedPath;

  /// Android's installer has the download, or is still reading it.
  bool _handedOver = false;

  @override
  void dispose() {
    _token?.cancel('dialog_closed');
    // Nothing else will use it: free the space.
    final path = _checkedPath;
    if (path != null && !_handedOver && File(path).existsSync()) {
      File(path).deleteSync();
    }
    super.dispose();
  }

  Future<void> _startUpdate() async {
    final url = widget.info.downloadUrl;
    final canSelfInstall = !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        url.toLowerCase().endsWith('.apk');

    if (!canSelfInstall) {
      await _openExternally(url);
      if (mounted) Navigator.of(context).pop();
      return;
    }

    // Check and request install permission BEFORE downloading ~60 MB.
    final allowed = await PlayerControls.canRequestPackageInstalls();
    if (!mounted) return;
    if (!allowed) {
      await PlayerControls.openInstallPermissionSettings();
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _progress = null;
        _statusMessage =
            'Enable "Install unknown apps" for Pickd, then tap Update now again.';
      });
      return;
    }

    setState(() {
      _downloading = true;
      _progress = 0;
      _statusMessage = null;
      _failed = false;
    });

    try {
      // Abort any previous download and wait for it to finish so two writes
      // never target the same APK file concurrently.
      _activeCancel?.cancel('replaced');
      final prev = _activeDownload;
      if (prev != null) {
        await prev.catchError((_) {});
      }
      if (!mounted) return;

      final cacheDir = await PlayerControls.getCacheDir();
      if (!mounted) return;
      if (cacheDir == null || cacheDir.isEmpty) {
        await _openExternally(url);
        if (mounted) Navigator.of(context).pop();
        return;
      }

      final savePath = '$cacheDir/pickd-update.apk';
      if (_checkedPath != savePath || !File(savePath).existsSync()) {
        final token = CancelToken();
        _token = token;
        _activeCancel = token;
        void onProgress(int received, int total) {
          if (!mounted || total <= 0) return;
          setState(() => _progress = (received / total).clamp(0.0, 1.0));
        }

        final downloadFuture = widget.downloader != null
            ? widget.downloader!(url, savePath, token, onProgress)
            : (widget.dio ??
                    Dio(BaseOptions(
                      connectTimeout: const Duration(seconds: 15),
                      // Between two pieces of the file, not for all of it.
                      receiveTimeout: const Duration(seconds: 30),
                    )))
                .download(
                  url,
                  savePath,
                  cancelToken: token,
                  onReceiveProgress: onProgress,
                )
                .then((_) {});
        _activeDownload = downloadFuture;
        await downloadFuture;
        if (!mounted) return;

        if (!await _matchesRelease(savePath)) {
          final file = File(savePath);
          if (file.existsSync()) file.deleteSync();
          _fail('The download was damaged, so it was deleted and not '
              'installed.');
          return;
        }
        if (!mounted) return;
        _checkedPath = savePath;
      }

      setState(() {
        _downloading = false;
        _installing = true;
      });
      _handedOver = true;
      final status = await PlayerControls.installApk(savePath);
      _handedOver = status == 'started' || status == 'installed';
      if (!mounted) return;

      switch (status) {
        case 'started' || 'installed':
          Navigator.of(context).pop();
        case 'permission_needed':
          setState(() {
            _installing = false;
            _progress = null;
            _statusMessage =
                'Enable "Install unknown apps" for Pickd, then tap Update now again.';
          });
        case 'cancelled':
          _fail('The install was cancelled.');
        default:
          _fail('Android could not install the update.');
      }
    } catch (e) {
      if (e is DioException && e.type == DioExceptionType.cancel) {
        return;
      }
      _fail('The download failed. Check your connection.');
    } finally {
      if (identical(_activeCancel, _token)) {
        _activeCancel = null;
        _activeDownload = null;
      }
      _token = null;
    }
  }

  Future<bool> _matchesRelease(String path) async {
    final info = widget.info;
    if (info.size != null) {
      final file = File(path);
      // Sync, as real file reads never finish inside a widget test.
      if (!file.existsSync() || file.lengthSync() != info.size) return false;
    }
    if (info.sha256 == null) return true;
    return await PlayerControls.sha256Of(path) == info.sha256;
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _downloading = false;
      _installing = false;
      _failed = true;
      _progress = null;
      _statusMessage = message;
    });
  }

  Future<void> _openExternally(String url) => launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    final pct = _progress == null ? null : (_progress! * 100).round();
    return PopScope(
      canPop: !_downloading && !_installing,
      child: AlertDialog(
        backgroundColor: AppTheme.bgSurface,
        title: Text('Update available (${info.version})'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              info.notes.isEmpty
                  ? 'A newer version of Pickd is available on GitHub.'
                  : info.notes,
              style: AppTheme.text(13.5,
                  color: AppTheme.textSecondary, height: 1.4),
            ),
            if (_downloading) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(
                value: _progress,
                color: AppTheme.pick,
                backgroundColor: AppTheme.line,
              ),
              const SizedBox(height: 8),
              Text(
                pct == null ? 'Downloading...' : 'Downloading $pct%...',
                style: AppTheme.text(12.5, color: AppTheme.textSecondary),
              ),
            ],
            if (_installing) ...[
              const SizedBox(height: 16),
              // Still text: Android may show nothing, and the app then closes.
              Text(
                'Installing. Pickd may close; open it again afterwards.',
                style: AppTheme.text(12.5, color: AppTheme.textSecondary),
              ),
            ],
            if (_statusMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                _statusMessage!,
                style: AppTheme.text(12.5, color: AppTheme.pick, height: 1.35),
              ),
            ],
          ],
        ),
        actions: [
          if (_installing)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            )
          else if (!_downloading)
            TextButton(
              onPressed: () {
                HiveService.setDismissedUpdateVersion(info.version);
                Navigator.of(context).pop();
              },
              child: const Text('Later'),
            )
          else
            TextButton(
              onPressed: () {
                _token?.cancel('user_cancelled');
                Navigator.of(context).pop();
              },
              child: const Text('Cancel'),
            ),
          FilledButton(
            onPressed: _downloading || _installing ? null : _startUpdate,
            child: Text(_failed ? 'Try again' : 'Update now'),
          ),
        ],
      ),
    );
  }
}
