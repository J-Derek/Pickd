import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_theme.dart';
import '../services/hive_service.dart';
import '../services/player_controls.dart';
import '../services/update_service.dart';

/// Opens the Cinema Darkroom update dialog for [info].
Future<void> showUpdateDialog(BuildContext context, AppUpdateInfo info) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => UpdateDialog(info: info),
  );
}

/// Downloads a newer APK inside Pickd with a progress bar and hands it off to
/// the Android Package Installer. Falls back to external browser on failure.
class UpdateDialog extends StatefulWidget {
  final AppUpdateInfo info;

  const UpdateDialog({super.key, required this.info});

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  bool _downloading = false;
  double? _progress;
  String? _statusMessage;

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

    setState(() {
      _downloading = true;
      _progress = 0;
      _statusMessage = null;
    });

    try {
      final cacheDir = await PlayerControls.getCacheDir();
      if (cacheDir == null || cacheDir.isEmpty) {
        await _openExternally(url);
        if (mounted) Navigator.of(context).pop();
        return;
      }

      final savePath = '$cacheDir/pickd-update.apk';
      await Dio().download(
        url,
        savePath,
        onReceiveProgress: (received, total) {
          if (!mounted || total <= 0) return;
          setState(() => _progress = (received / total).clamp(0.0, 1.0));
        },
      );

      if (!mounted) return;
      final status = await PlayerControls.installApk(savePath);
      if (!mounted) return;

      if (status == 'permission_needed') {
        setState(() {
          _downloading = false;
          _progress = null;
          _statusMessage =
              'Enable "Install unknown apps" for Pickd, then tap Update now again.';
        });
        return;
      }

      if (status == 'started') {
        Navigator.of(context).pop();
        return;
      }

      await _openExternally(url);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      await _openExternally(url);
      if (mounted) Navigator.of(context).pop();
    }
  }

  Future<void> _openExternally(String url) => launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    final pct = _progress == null ? null : (_progress! * 100).round();
    return AlertDialog(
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
        if (!_downloading)
          TextButton(
            onPressed: () {
              HiveService.setDismissedUpdateVersion(info.version);
              Navigator.of(context).pop();
            },
            child: const Text('Later'),
          ),
        FilledButton(
          onPressed: _downloading ? null : _startUpdate,
          child: const Text('Update now'),
        ),
      ],
    );
  }
}
