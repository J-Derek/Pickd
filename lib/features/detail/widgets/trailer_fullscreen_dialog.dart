import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/widgets/cinema_surface.dart';
import '../../../core/widgets/motion.dart';

/// Full-screen Cinema Darkroom trailer player with timestamp handoff and YouTube fallback.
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
  bool _isPlaying = true;
  bool _isMuted = false;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    _controller = YoutubePlayerController.fromVideoId(
      videoId: widget.videoId,
      autoPlay: true,
      startSeconds: widget.startSeconds,
      params: const YoutubePlayerParams(
        showControls: true,
        showFullscreenButton: false,
      ),
    );
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    _controller.close();
    super.dispose();
  }

  Future<void> _togglePlay() async {
    final state = await _controller.playerState;
    if (!mounted) return;
    if (state == PlayerState.playing) {
      _controller.pauseVideo();
      setState(() => _isPlaying = false);
    } else {
      _controller.playVideo();
      setState(() => _isPlaying = true);
    }
  }

  Future<void> _toggleMute() async {
    final isMuted = await _controller.isMuted;
    if (!mounted) return;
    if (isMuted) {
      _controller.unMute();
      setState(() => _isMuted = false);
    } else {
      _controller.mute();
      setState(() => _isMuted = true);
    }
  }

  Future<void> _seekRelative(int seconds) async {
    final currentTime = await _controller.currentTime;
    _controller.seekTo(seconds: currentTime + seconds, allowSeekAhead: true);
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
            Padding(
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
            ),
            Expanded(
              child: Center(
                child: YoutubePlayer(
                  controller: _controller,
                  aspectRatio: 16 / 9,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: CinemaSurface(
                radius: 32,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Back 10 seconds',
                      icon: const Icon(Icons.replay_10_rounded, size: 26),
                      onPressed: () => _seekRelative(-10),
                    ),
                    const SizedBox(width: 8),
                    BouncyTap(
                      onTap: _togglePlay,
                      haptic: TapHaptic.medium,
                      child: Semantics(
                        label: _isPlaying ? 'Pause' : 'Play',
                        child: Container(
                          width: 52,
                          height: 52,
                          decoration: const BoxDecoration(
                            color: AppTheme.textPrimary,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            _isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 30,
                            color: AppTheme.bgPrimary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Forward 10 seconds',
                      icon: const Icon(Icons.forward_10_rounded, size: 26),
                      onPressed: () => _seekRelative(10),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: _isMuted ? 'Turn sound on' : 'Mute',
                      icon: Icon(
                        _isMuted
                            ? Icons.volume_off_rounded
                            : Icons.volume_up_rounded,
                        size: 22,
                        color: _isMuted
                            ? AppTheme.textMuted
                            : AppTheme.textPrimary,
                      ),
                      onPressed: _toggleMute,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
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
