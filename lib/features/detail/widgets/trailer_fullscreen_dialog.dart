import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/widgets/motion.dart';

/// Full-screen Cinema Darkroom trailer player with timestamp handoff and YouTube fallback.
/// The player package draws the controls and owns fullscreen (in a Flutter overlay);
/// this screen adds only the header and the orientation change.
class TrailerFullScreenDialog extends StatefulWidget {
  final String videoId;
  final String? title;
  final double startSeconds;

  const TrailerFullScreenDialog({
    super.key,
    required this.videoId,
    this.title,
    this.startSeconds = 0,
  });

  @override
  State<TrailerFullScreenDialog> createState() =>
      _TrailerFullScreenDialogState();
}

class _TrailerFullScreenDialogState extends State<TrailerFullScreenDialog> {
  late YoutubePlayerController _controller;
  StreamSubscription<YoutubePlayerValue>? _sub;
  Timer? _loadTimer;
  YoutubeError _error = YoutubeError.none;
  bool _ready = false;
  bool _timedOut = false;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    _controller = YoutubePlayerController.fromVideoId(
      videoId: widget.videoId,
      autoPlay: true,
      startSeconds: widget.startSeconds,
      params: const YoutubePlayerParams(
        showControls: true,
        showFullscreenButton: false,
        origin: 'https://com.pickd.pickd',
        privacyEnhancedMode: false,
      ),
    );
    _loadTimer = Timer(const Duration(seconds: 10), () {
      if (mounted && !_ready) {
        setState(() => _timedOut = true);
      }
    });
    // Runs for both the header button and the player's own fullscreen button.
    _controller.setFullScreenListener(_onFullscreenChanged);
    _sub = _controller.listen((value) {
      if (value.playerState == PlayerState.playing || value.hasError) {
        debugPrint(
            'Trailer state: ${value.playerState} error: ${value.error}');
      }
      final nowReady = value.playerState != PlayerState.unknown ||
          value.metaData.videoId.isNotEmpty;
      if (!_ready && nowReady) {
        _loadTimer?.cancel();
        if (mounted) {
          setState(() {
            _ready = true;
            _timedOut = false;
            _error = value.error;
          });
        }
        return;
      }
      if (mounted && value.error != _error) {
        setState(() => _error = value.error);
      }
    });
  }

  @override
  void dispose() {
    _loadTimer?.cancel();
    _sub?.cancel();
    _controller.setFullScreenListener((_) {});
    _restoreSystemUi();
    _controller.close();
    super.dispose();
  }

  /// Portrait again, with the system bars back. Runs on every way out.
  void _restoreSystemUi() {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  void _onFullscreenChanged(bool on) {
    if (on) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      _restoreSystemUi();
    }
  }

  Future<void> _popOut() async {
    HapticFeedback.lightImpact();
    final time = await _controller.currentTime;
    if (!mounted) return;
    Navigator.of(context).pop(('popout', time));
  }

  Future<void> _openInYoutube() async {
    final uri = Uri.parse('https://www.youtube.com/watch?v=${widget.videoId}');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgPrimary,
      body: SafeArea(
        child: Column(
          children: [
            _header(),
            Expanded(
              child: (_error != YoutubeError.none || _timedOut)
                  ? Center(child: _errorFallback())
                  : Stack(
                      alignment: Alignment.center,
                      children: [
                        Center(
                          child: YoutubePlayer(
                            controller: _controller,
                            aspectRatio: 16 / 9,
                            // Our listener owns the orientation; no auto-enter on rotation.
                            autoFullScreen: false,
                          ),
                        ),
                        if (!_ready) _loadingFallback(),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _loadingFallback() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        color: AppTheme.bgSurface,
        borderRadius: BorderRadius.circular(AppTheme.radius),
        border: Border.all(color: AppTheme.line),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppTheme.pick,
            ),
          ),
          const SizedBox(height: 12),
          Text('Loading trailer...', style: AppTheme.text(14, weight: 600)),
          const SizedBox(height: 4),
          TextButton.icon(
            onPressed: _openInYoutube,
            icon: const Icon(LucideIcons.externalLink, size: 15),
            label: const Text('Open in YouTube'),
          ),
        ],
      ),
    );
  }

  Widget _errorFallback() {
    final isTimeout = _timedOut && _error == YoutubeError.none;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.bgSurface,
        borderRadius: BorderRadius.circular(AppTheme.radius),
        border: Border.all(color: AppTheme.line),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(LucideIcons.videoOff,
              size: 28, color: AppTheme.textSecondary),
          const SizedBox(height: 12),
          Text(
            isTimeout
                ? "Couldn't load trailer in-app"
                : "Can't play this trailer in-app",
            style: AppTheme.text(16, weight: 600),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            isTimeout
                ? 'Your connection or Private DNS may be blocking the embedded player.'
                : 'The studio disabled embedded playback for this video.',
            style: AppTheme.text(13, color: AppTheme.textSecondary, height: 1.4),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _openInYoutube,
            icon: const Icon(LucideIcons.externalLink, size: 16),
            label: const Text('Open in YouTube'),
          ),
        ],
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('TRAILER', style: AppTheme.kicker(AppTheme.pick)),
                if (widget.title != null && widget.title!.isNotEmpty)
                  Text(
                    widget.title!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.title(24),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _headerOrb(
            tooltip: 'Fullscreen',
            icon: Icons.fullscreen_rounded,
            onTap: () => _controller.enterFullScreen(),
          ),
          const SizedBox(width: 8),
          _headerOrb(
            tooltip: 'Open in YouTube',
            icon: LucideIcons.externalLink,
            onTap: _openInYoutube,
          ),
          const SizedBox(width: 8),
          _headerOrb(
            tooltip: 'Keep playing while I browse',
            icon: Icons.picture_in_picture_alt_rounded,
            onTap: _popOut,
          ),
          const SizedBox(width: 8),
          _headerOrb(
            tooltip: 'Close trailer',
            icon: LucideIcons.x,
            onTap: () => Navigator.of(context).pop(('close', 0.0)),
          ),
        ],
      ),
    );
  }

  Widget _headerOrb({
    required String tooltip,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      label: tooltip,
      onTap: onTap,
      excludeSemantics: true,
      child: Tooltip(
        message: tooltip,
        child: BouncyTap(
          onTap: onTap,
          haptic: TapHaptic.selection,
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppTheme.bgSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.line),
            ),
            child: Icon(icon, size: 18, color: AppTheme.textPrimary),
          ),
        ),
      ),
    );
  }
}
