import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../../../core/config/app_theme.dart';

enum MiniPlayerSize { small, medium, large }

/// Draggable floating YouTube trailer player widget with 3 size presets and fullscreen expand.
class FloatingTrailerPlayer extends StatefulWidget {
  final String videoId;
  final double startSeconds;
  final VoidCallback onClose;
  final ValueChanged<double>? onExpandToFullscreen;

  const FloatingTrailerPlayer({
    super.key,
    required this.videoId,
    this.startSeconds = 0,
    required this.onClose,
    this.onExpandToFullscreen,
  });

  @override
  State<FloatingTrailerPlayer> createState() => _FloatingTrailerPlayerState();
}

class _FloatingTrailerPlayerState extends State<FloatingTrailerPlayer> {
  late YoutubePlayerController _controller;
  double _xPos = 16.0;
  double _yPos = 100.0;
  MiniPlayerSize _playerSize = MiniPlayerSize.medium;

  @override
  void initState() {
    super.initState();
    _controller = YoutubePlayerController.fromVideoId(
      videoId: widget.videoId,
      autoPlay: true,
      startSeconds: widget.startSeconds,
      params: const YoutubePlayerParams(
        showControls: true,
        showFullscreenButton: false,
        origin: 'https://www.youtube.com',
        privacyEnhancedMode: false,
      ),
    );
  }

  @override
  void dispose() {
    _controller.close();
    super.dispose();
  }

  double _getWidth(double maxAvailableWidth) {
    switch (_playerSize) {
      case MiniPlayerSize.small:
        return 180.0;
      case MiniPlayerSize.medium:
        return 250.0;
      case MiniPlayerSize.large:
        return (maxAvailableWidth - 32.0).clamp(280.0, 340.0);
    }
  }

  void _cycleSize() {
    setState(() {
      if (_playerSize == MiniPlayerSize.small) {
        _playerSize = MiniPlayerSize.medium;
      } else if (_playerSize == MiniPlayerSize.medium) {
        _playerSize = MiniPlayerSize.large;
      } else {
        _playerSize = MiniPlayerSize.small;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final safeArea = MediaQuery.of(context).padding;
    final width = _getWidth(screenSize.width);
    final height = width * (9 / 16) + 48; // video plus the button bar

    const minX = 8.0;
    final maxX = (screenSize.width - width - 8.0).clamp(8.0, double.infinity);
    final minY = safeArea.top + 8.0;
    final maxY = (screenSize.height - height - safeArea.bottom - 60.0).clamp(minY, double.infinity);

    final clampedX = _xPos.clamp(minX, maxX);
    final clampedY = _yPos.clamp(minY, maxY);

    return Positioned(
      left: clampedX,
      top: clampedY,
      child: Material(
        color: AppTheme.bgPrimary,
        elevation: 12,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radius),
          side: const BorderSide(color: AppTheme.lineStrong),
        ),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: width,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onScaleUpdate: (details) {
                  setState(() {
                    _xPos =
                        (_xPos + details.focalPointDelta.dx).clamp(minX, maxX);
                    _yPos =
                        (_yPos + details.focalPointDelta.dy).clamp(minY, maxY);
                    if (details.scale > 1.25 &&
                        _playerSize != MiniPlayerSize.large) {
                      _playerSize = _playerSize == MiniPlayerSize.small
                          ? MiniPlayerSize.medium
                          : MiniPlayerSize.large;
                    } else if (details.scale < 0.75 &&
                        _playerSize != MiniPlayerSize.small) {
                      _playerSize = _playerSize == MiniPlayerSize.large
                          ? MiniPlayerSize.medium
                          : MiniPlayerSize.small;
                    }
                  });
                },
                child: ColoredBox(
                  color: AppTheme.bgElevated,
                  child: Row(
                    children: [
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Icon(Icons.drag_indicator_rounded,
                              size: 20, color: AppTheme.textMuted),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Open in YouTube',
                        onPressed: () => launchUrl(
                          Uri.parse(
                              'https://www.youtube.com/watch?v=${widget.videoId}'),
                          mode: LaunchMode.externalApplication,
                        ),
                        icon: const Icon(LucideIcons.externalLink, size: 17),
                      ),
                      IconButton(
                        tooltip: 'Change size',
                        onPressed: _cycleSize,
                        icon: const Icon(Icons.aspect_ratio_rounded, size: 20),
                      ),
                      if (widget.onExpandToFullscreen != null)
                        IconButton(
                          tooltip: 'Full screen',
                          onPressed: () async {
                            final pos = await _controller.currentTime;
                            widget.onExpandToFullscreen?.call(pos);
                          },
                          icon: const Icon(Icons.fullscreen_rounded, size: 24),
                        ),
                      IconButton(
                        tooltip: 'Close trailer',
                        onPressed: widget.onClose,
                        icon: const Icon(Icons.close_rounded, size: 22),
                      ),
                    ],
                  ),
                ),
              ),
              YoutubePlayer(controller: _controller, aspectRatio: 16 / 9),
            ],
          ),
        ),
      ),
    );
  }
}
