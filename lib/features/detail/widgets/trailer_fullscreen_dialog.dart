import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../../../core/config/app_theme.dart';

/// Full-screen dialog for playing YouTube trailers with custom player controls and Pop-Out.
class TrailerFullScreenDialog extends StatefulWidget {
  final String videoId;

  const TrailerFullScreenDialog({super.key, required this.videoId});

  @override
  State<TrailerFullScreenDialog> createState() => _TrailerFullScreenDialogState();
}

class _TrailerFullScreenDialogState extends State<TrailerFullScreenDialog> {
  late YoutubePlayerController _controller;
  bool _isPlaying = true;
  bool _isMuted = false;

  @override
  void initState() {
    super.initState();
    _controller = YoutubePlayerController.fromVideoId(
      videoId: widget.videoId,
      autoPlay: true,
      params: const YoutubePlayerParams(
        showControls: true,
        showFullscreenButton: false,
      ),
    );
  }

  @override
  void dispose() {
    _controller.close();
    super.dispose();
  }

  void _togglePlay() async {
    final state = await _controller.playerState;
    if (state == PlayerState.playing) {
      _controller.pauseVideo();
      setState(() => _isPlaying = false);
    } else {
      _controller.playVideo();
      setState(() => _isPlaying = true);
    }
  }

  void _toggleMute() async {
    final isMuted = await _controller.isMuted;
    if (isMuted) {
      _controller.unMute();
      setState(() => _isMuted = false);
    } else {
      _controller.mute();
      setState(() => _isMuted = true);
    }
  }

  void _seekRelative(int seconds) async {
    final currentTime = await _controller.currentTime;
    _controller.seekTo(seconds: currentTime + seconds, allowSeekAhead: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      Navigator.of(context).pop('popout');
                    },
                    icon: const Icon(Icons.picture_in_picture_alt_rounded,
                        size: 20),
                    label: const Text('Keep playing while I browse'),
                  ),
                  IconButton(
                    tooltip: 'Close trailer',
                    icon: const Icon(Icons.close_rounded, size: 26),
                    onPressed: () => Navigator.of(context).pop('close'),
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
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    tooltip: 'Back 10 seconds',
                    icon: const Icon(Icons.replay_10_rounded, size: 30),
                    onPressed: () => _seekRelative(-10),
                  ),
                  IconButton.filled(
                    tooltip: _isPlaying ? 'Pause' : 'Play',
                    style: IconButton.styleFrom(
                      backgroundColor: AppTheme.textPrimary,
                      foregroundColor: AppTheme.bgPrimary,
                      minimumSize: const Size(64, 64),
                    ),
                    icon: Icon(
                        _isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: 34),
                    onPressed: _togglePlay,
                  ),
                  IconButton(
                    tooltip: 'Forward 10 seconds',
                    icon: const Icon(Icons.forward_10_rounded, size: 30),
                    onPressed: () => _seekRelative(10),
                  ),
                  IconButton(
                    tooltip: _isMuted ? 'Turn sound on' : 'Mute',
                    icon: Icon(
                        _isMuted
                            ? Icons.volume_off_rounded
                            : Icons.volume_up_rounded,
                        size: 26),
                    onPressed: _toggleMute,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
