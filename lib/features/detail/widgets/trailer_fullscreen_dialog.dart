import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/models/media_item.dart';
import '../../../core/services/player_controls.dart';
import '../../../core/widgets/media_meta.dart';
import '../../../core/widgets/motion.dart';

/// Full-screen Cinema Darkroom trailer player with timestamp handoff and YouTube fallback.
/// It opens in full screen; leaving that shows the upright view. A browser only
/// allows full screen after a tap, so on the web it opens upright.
/// The player package draws the controls and holds the fullscreen state. It draws
/// both in the nearest [Overlay], so the player gets one of its own: that keeps
/// them on the video, and leaves the space beside it to this screen.
/// YouTube allows nothing in front of its player, so film info goes beside it.
class TrailerFullScreenDialog extends StatefulWidget {
  final String videoId;
  final MediaItem item;
  final String genres;
  final double startSeconds;

  const TrailerFullScreenDialog({
    super.key,
    required this.videoId,
    required this.item,
    required this.genres,
    this.startSeconds = 0,
  });

  @override
  State<TrailerFullScreenDialog> createState() =>
      _TrailerFullScreenDialogState();
}

class _TrailerFullScreenDialogState extends State<TrailerFullScreenDialog>
    with WidgetsBindingObserver {
  late YoutubePlayerController _controller;
  StreamSubscription<YoutubePlayerValue>? _sub;
  Timer? _loadTimer;
  YoutubeError _error = YoutubeError.none;
  bool _ready = false;
  bool _timedOut = false;

  bool _full = false;
  bool _info = false;
  Timer? _infoTimer;
  // Fingers are only watched, never taken from the player.
  final Set<int> _fingers = {};
  // The single finger that may turn out to be a tap or a swipe.
  PointerDownEvent? _down;
  bool _moved = false;
  // Set while that finger is changing a level: true for brightness.
  bool? _swipeLeft;

  int _fullscreenEpoch = 0;
  double _brightness = 0.5;
  double _volume = 0.5;
  bool _brightnessLoaded = false;
  bool _volumeLoaded = false;
  double _pendingBrightnessDelta = 0;
  double _pendingVolumeDelta = 0;
  double _lastDragHeight = 360;
  bool _showBrightness = false;
  bool _showVolume = false;
  Timer? _meterTimer;

  // YouTube asks for at least 200 x 200, which is this wide at 16:9.
  static const _minVideoWidth = 356.0;
  static const _minInfoWidth = 140.0;
  static const _infoWidth = 220.0;
  static const _stripWidth = 40.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
        _leaveIfFailed();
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
          _leaveIfFailed();
        }
        return;
      }
      if (mounted && value.error != _error) {
        setState(() => _error = value.error);
        _leaveIfFailed();
      }
    });
    // Once, here: tied to playback it could pull the viewer back in.
    if (kIsWeb) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
    } else {
      _controller.enterFullScreen();
    }
  }

  /// The message and its button are upright, so the phone must be too.
  void _leaveIfFailed() {
    if (_full && (_error != YoutubeError.none || _timedOut)) {
      _controller.exitFullScreen();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _loadTimer?.cancel();
    _infoTimer?.cancel();
    _meterTimer?.cancel();
    _sub?.cancel();
    _controller.setFullScreenListener((_) {});
    _restoreSystemUi();
    _controller.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _cancelSwipe();
      PlayerControls.resetBrightness();
    }
  }

  /// Portrait again, with the system bars back. Runs on every way out.
  void _restoreSystemUi() {
    PlayerControls.resetBrightness();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  void _refreshBrightness({bool applyPending = false}) {
    _brightnessLoaded = false;
    final epoch = _fullscreenEpoch;
    PlayerControls.getBrightness().then((v) {
      if (!mounted || !_full || epoch != _fullscreenEpoch) return;
      _brightnessLoaded = true;
      var next = v;
      if (applyPending && _pendingBrightnessDelta != 0) {
        final range = math.max(160.0, _lastDragHeight * 0.65);
        next = (v - _pendingBrightnessDelta / range).clamp(0.01, 1.0);
        _pendingBrightnessDelta = 0;
        PlayerControls.setBrightness(next);
      }
      setState(() => _brightness = next);
    });
  }

  void _refreshVolume({bool applyPending = false}) {
    _volumeLoaded = false;
    final epoch = _fullscreenEpoch;
    PlayerControls.getVolume().then((v) {
      if (!mounted || !_full || epoch != _fullscreenEpoch) return;
      _volumeLoaded = true;
      var next = v;
      if (applyPending && _pendingVolumeDelta != 0) {
        final range = math.max(160.0, _lastDragHeight * 0.65);
        next = (v - _pendingVolumeDelta / range).clamp(0.0, 1.0);
        _pendingVolumeDelta = 0;
        PlayerControls.setVolume(next);
      }
      setState(() => _volume = next);
    });
  }

  void _onBrightnessDragStart() {
    _meterTimer?.cancel();
    _pendingBrightnessDelta = 0;
    _refreshBrightness(applyPending: true);
    setState(() {
      _showBrightness = true;
      _showVolume = false;
    });
  }

  void _onBrightnessDragUpdate(double dy, double height) {
    _lastDragHeight = height;
    if (!_brightnessLoaded) {
      _pendingBrightnessDelta += dy;
      return;
    }
    final range = math.max(160.0, height * 0.65);
    final next = (_brightness - dy / range).clamp(0.01, 1.0);
    setState(() {
      _brightness = next;
      _showBrightness = true;
    });
    PlayerControls.setBrightness(next);
  }

  void _onVolumeDragStart() {
    _meterTimer?.cancel();
    _pendingVolumeDelta = 0;
    _refreshVolume(applyPending: true);
    setState(() {
      _showVolume = true;
      _showBrightness = false;
    });
  }

  void _onVolumeDragUpdate(double dy, double height) {
    _lastDragHeight = height;
    if (!_volumeLoaded) {
      _pendingVolumeDelta += dy;
      return;
    }
    final range = math.max(160.0, height * 0.65);
    final next = (_volume - dy / range).clamp(0.0, 1.0);
    setState(() {
      _volume = next;
      _showVolume = true;
    });
    PlayerControls.setVolume(next);
  }

  Future<void> _stepBrightness(double delta) async {
    _meterTimer?.cancel();
    final epoch = _fullscreenEpoch;
    final base = _brightnessLoaded
        ? _brightness
        : await PlayerControls.getBrightness();
    if (!mounted || !_full || epoch != _fullscreenEpoch) return;
    _brightnessLoaded = true;
    final next = (base + delta).clamp(0.01, 1.0);
    setState(() {
      _brightness = next;
      _showBrightness = true;
      _showVolume = false;
    });
    await PlayerControls.setBrightness(next);
    _scheduleHideMeters();
  }

  Future<void> _stepVolume(double delta) async {
    _meterTimer?.cancel();
    final epoch = _fullscreenEpoch;
    final base =
        _volumeLoaded ? _volume : await PlayerControls.getVolume();
    if (!mounted || !_full || epoch != _fullscreenEpoch) return;
    _volumeLoaded = true;
    final next = (base + delta).clamp(0.0, 1.0);
    setState(() {
      _volume = next;
      _showVolume = true;
      _showBrightness = false;
    });
    await PlayerControls.setVolume(next);
    _scheduleHideMeters();
  }

  void _scheduleHideMeters() {
    _meterTimer?.cancel();
    _meterTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) {
        setState(() {
          _showBrightness = false;
          _showVolume = false;
        });
      }
    });
  }

  void _onFullscreenChanged(bool on) {
    _infoTimer?.cancel();
    _fullscreenEpoch++;
    setState(() {
      // A browser shows its own full screen.
      _full = on && !kIsWeb;
      _info = false;
      if (!on) {
        _pendingBrightnessDelta = 0;
        _pendingVolumeDelta = 0;
        _showBrightness = false;
        _showVolume = false;
      }
    });
    if (on) {
      _refreshBrightness();
      _refreshVolume();
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      _restoreSystemUi();
    }
  }

  void _onPointerDown(PointerDownEvent down) {
    _fingers.add(down.pointer);
    if (_fingers.length > 1) {
      _cancelSwipe();
    } else {
      _down = down;
      _moved = false;
    }
  }

  // The phone's own, as the player's gestures use: much less than kTouchSlop.
  double get _slop =>
      MediaQuery.gestureSettingsOf(context).touchSlop ?? kTouchSlop;

  /// A swipe starts once it is clearly up or down, then follows the finger.
  /// [area] is where one may start, and [middle] parts the two levels.
  void _onPointerMove(
      PointerMoveEvent move, Rect area, double middle, double height) {
    final down = _down;
    if (!_full || down == null || down.pointer != move.pointer) return;
    final left = _swipeLeft;
    if (left != null) {
      left
          ? _onBrightnessDragUpdate(move.delta.dy, height)
          : _onVolumeDragUpdate(move.delta.dy, height);
      return;
    }
    final by = move.localPosition - down.localPosition;
    final slop = _slop;
    if (math.max(by.dx.abs(), by.dy.abs()) <= slop) return;
    _moved = true;
    // Past the slop sideways, the player's seek has the finger.
    if (by.dx.abs() > slop || !area.contains(down.localPosition)) {
      _down = null;
      return;
    }
    // Still slanted: it may yet straighten out.
    if (by.dy.abs() < 2 * by.dx.abs()) return;
    _swipeLeft = down.localPosition.dx < middle;
    _swipeLeft! ? _onBrightnessDragStart() : _onVolumeDragStart();
  }

  void _onPointerUp(PointerUpEvent up) {
    _fingers.remove(up.pointer);
    final down = _down;
    if (down?.pointer != up.pointer) return;
    _down = null;
    if (_swipeLeft != null) {
      _swipeLeft = null;
      _scheduleHideMeters();
    } else if (_full &&
        !_moved &&
        (up.position - down!.position).distance <= _slop &&
        up.timeStamp - down.timeStamp <= kLongPressTimeout) {
      setState(() => _info = !_info);
      _hideInfoLater();
    }
  }

  /// Gives up the finger in hand, and any change still waiting on a level.
  void _cancelSwipe() {
    _down = null;
    if (_swipeLeft == null) return;
    _swipeLeft = null;
    _pendingBrightnessDelta = 0;
    _pendingVolumeDelta = 0;
    _scheduleHideMeters();
  }

  void _hideInfoLater() {
    _infoTimer?.cancel();
    _infoTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _info = false);
    });
  }

  Future<void> _popOut() async {
    HapticFeedback.lightImpact();
    // Until then there is no position to ask for, and asking can wait for good.
    final time =
        _ready ? await _controller.currentTime : widget.startSeconds;
    if (!mounted) return;
    // Or the package still counts a full-screen player, and hides the new one.
    if (_full) _controller.exitFullScreen();
    Navigator.of(context).pop(('popout', time));
  }

  Future<void> _openInYoutube() async {
    final uri = Uri.parse('https://www.youtube.com/watch?v=${widget.videoId}');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final failed = _error != YoutubeError.none || _timedOut;
    final full = _full && !failed;
    // Space to keep clear at the sides: the camera and the edge back gesture.
    final media = MediaQuery.of(context);
    double edge(double camera, double gesture) =>
        [24.0, camera, gesture].reduce(math.max);
    final left = edge(media.padding.left, media.systemGestureInsets.left);
    final right = edge(media.padding.right, media.systemGestureInsets.right);
    // Swipes from the top and bottom belong to the system.
    final top = edge(media.padding.top, media.systemGestureInsets.top);
    final bottom = edge(media.padding.bottom, media.systemGestureInsets.bottom);

    return Scaffold(
      backgroundColor: AppTheme.bgPrimary,
      body: SafeArea(
        left: !full,
        top: !full,
        right: !full,
        bottom: !full,
        child: Column(
          children: [
            if (!full) _header(failed),
            Expanded(
              child: failed
                  ? Center(child: _errorFallback())
                  : LayoutBuilder(
                      builder: (_, box) => _stage(box.biggest, full,
                          EdgeInsets.fromLTRB(left, top, right, bottom))),
            ),
          ],
        ),
      ),
    );
  }

  /// The video in [size], with the film info beside it when that is showing.
  Widget _stage(Size size, bool full, EdgeInsets edges) {
    final left = edges.left, right = edges.right;
    var video = Alignment.center.inscribe(
        applyBoxFit(BoxFit.contain, const Size(16, 9), size).destination,
        Offset.zero & size);
    // Screen readers cannot tap to open the info, so there it stays open.
    // Loading uses that place too: behind the player nothing can be seen.
    final wanted =
        !_ready || _info || MediaQuery.accessibleNavigationOf(context);
    final room = size.width - left - _stripWidth - right;
    // Too narrow only while the phone is still turning, or in a split screen.
    final info =
        full && wanted && room >= _minVideoWidth + _minInfoWidth;
    if (info) {
      final width = math.min(
          video.width, math.max(_minVideoWidth, room - _infoWidth));
      video = Rect.fromLTWH(left + _stripWidth,
          (size.height - width * 9 / 16) / 2, width, width * 9 / 16);
    }

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onPointerDown,
      onPointerMove: (move) => _onPointerMove(move,
          edges.deflateRect(Offset.zero & size), video.center.dx, size.height),
      onPointerUp: _onPointerUp,
      onPointerCancel: (cancel) {
        _fingers.remove(cancel.pointer);
        if (_down?.pointer == cancel.pointer) _cancelSwipe();
      },
      child: Stack(
        children: [
          // Everything else comes before the video, so nothing can cover it.
          if (!_ready && !info)
            Positioned(
              left: 0,
              right: 0,
              // Under the video where there is room: the player covers its own area.
              top: size.height - video.bottom >= 150 ? video.bottom : 0,
              bottom: 0,
              child: Center(child: _loadingFallback()),
            ),
          if (full && video.left - left >= 28)
            Positioned.fromRect(
              rect: Rect.fromLTRB(left, 0, video.left, size.height),
              child: Semantics(
                label: 'Brightness',
                value: '${(_brightness * 100).round()}%',
                increasedValue:
                    '${((_brightness + 0.1).clamp(0.01, 1.0) * 100).round()}%',
                decreasedValue:
                    '${((_brightness - 0.1).clamp(0.01, 1.0) * 100).round()}%',
                onIncrease: () => _stepBrightness(0.1),
                onDecrease: () => _stepBrightness(-0.1),
                child: MetaData(
                  key: const Key('brightness_strip'),
                  behavior: HitTestBehavior.opaque,
                  child: _showBrightness
                      ? _sideMeter(
                          icon: LucideIcons.sun,
                          value: _brightness,
                        )
                      : const SizedBox.expand(),
                ),
              ),
            ),
          if (full && !info && size.width - right - video.right >= 28)
            Positioned.fromRect(
              rect: Rect.fromLTRB(video.right, 0, size.width - right, size.height),
              child: Semantics(
                label: 'Volume',
                value: '${(_volume * 100).round()}%',
                increasedValue:
                    '${((_volume + 0.1).clamp(0.0, 1.0) * 100).round()}%',
                decreasedValue:
                    '${((_volume - 0.1).clamp(0.0, 1.0) * 100).round()}%',
                onIncrease: () => _stepVolume(0.1),
                onDecrease: () => _stepVolume(-0.1),
                child: MetaData(
                  key: const Key('volume_strip'),
                  behavior: HitTestBehavior.opaque,
                  child: _showVolume
                      ? _sideMeter(
                          icon: _volume <= 0.01
                              ? LucideIcons.volumeX
                              : LucideIcons.volume2,
                          value: _volume,
                        )
                      : const SizedBox.expand(),
                ),
              ),
            ),
          if (info)
            Positioned.fromRect(
              rect: Rect.fromLTRB(
                  video.right + 16, 0, size.width - right, size.height),
              child: Padding(
                padding: EdgeInsets.only(bottom: edges.bottom),
                child: Column(
                  children: [
                    Expanded(
                      child: !_ready && !_showVolume
                          ? Center(
                              child: SingleChildScrollView(
                                  child: _loadingFallback(beside: true)))
                          : _volumePanel(),
                    ),
                    Row(
                      children: [
                        _headerOrb(
                          tooltip: 'Exit full screen',
                          icon: LucideIcons.minimize2,
                          onTap: () => _controller.exitFullScreen(),
                        ),
                        const SizedBox(width: 8),
                        _headerOrb(
                          tooltip: 'Keep playing while I browse',
                          icon: Icons.picture_in_picture_alt_rounded,
                          onTap: _popOut,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          AnimatedPositioned.fromRect(
            key: const ValueKey('video'),
            rect: video,
            // As long as the package's own move inside, so they go together.
            duration: Duration(milliseconds: full ? 300 : 0),
            curve: Curves.easeInOut,
            // Behind the player, and outside the overlay it draws in. Unopposed,
            // its sideways seek would take an up or down swipe too.
            child: GestureDetector(
              // Upright, a quick swipe up still enters full screen.
              onVerticalDragEnd: (drag) {
                if (!full && drag.primaryVelocity! < -300) {
                  _controller.enterFullScreen();
                }
              },
              excludeFromSemantics: true,
              child: MediaQuery(
                // In full screen the package fills the size it reads here.
                data: MediaQuery.of(context).copyWith(
                  size: video.size,
                  padding: EdgeInsets.zero,
                  viewPadding: EdgeInsets.zero,
                ),
                child: Overlay.wrap(
                  child: YoutubePlayer(
                    controller: _controller,
                    aspectRatio: 16 / 9,
                    // Our listener owns the orientation; no auto-enter on rotation.
                    autoFullScreen: false,
                    // Or a quick swipe down on the video leaves full screen.
                    enableFullScreenOnVerticalDrag: false,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The film info, or the volume meter while a swipe changes it.
  Widget _volumePanel() {
    return Semantics(
      label: 'Volume',
      value: '${(_volume * 100).round()}%',
      increasedValue: '${((_volume + 0.1).clamp(0.0, 1.0) * 100).round()}%',
      decreasedValue: '${((_volume - 0.1).clamp(0.0, 1.0) * 100).round()}%',
      onIncrease: () => _stepVolume(0.1),
      onDecrease: () => _stepVolume(-0.1),
      child: MetaData(
        key: const Key('volume_strip'),
        behavior: HitTestBehavior.opaque,
        child: _showVolume
            ? _sideMeter(
                icon:
                    _volume <= 0.01 ? LucideIcons.volumeX : LucideIcons.volume2,
                value: _volume,
              )
            : StaggeredReveal(index: 0, child: _filmInfo()),
      ),
    );
  }

  Widget _sideMeter({required IconData icon, required double value}) {
    final pct = (value * 100).round();
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppTheme.textPrimary),
          const SizedBox(height: 8),
          Container(
            width: 4,
            height: 92,
            decoration: BoxDecoration(
              color: AppTheme.line,
              borderRadius: BorderRadius.circular(4),
            ),
            alignment: Alignment.bottomCenter,
            child: FractionallySizedBox(
              heightFactor: value.clamp(0.0, 1.0),
              widthFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppTheme.pick,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '$pct%',
            style: AppTheme.text(12, weight: 600, color: AppTheme.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _filmInfo() {
    return LayoutBuilder(
      // Large text on a small phone shrinks to fit rather than being cut off.
      builder: (_, box) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: SizedBox(
          width: box.maxWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.item.title,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.title(28),
              ),
              const SizedBox(height: 10),
              MediaMeta(widget.item, extra: [widget.item.lengthLabel]),
              if (widget.genres.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(widget.genres,
                    style: AppTheme.text(14, color: AppTheme.textSecondary)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _loadingFallback({bool beside = false}) {
    return Container(
      margin: EdgeInsets.symmetric(horizontal: beside ? 0 : AppTheme.gutter),
      padding: EdgeInsets.symmetric(horizontal: beside ? 8 : 20, vertical: 18),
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

  Widget _header(bool failed) {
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
                if (widget.item.title.isNotEmpty)
                  Text(
                    widget.item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.title(24),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // With no video there is nothing to turn the phone for.
          if (!failed) ...[
            _headerOrb(
              tooltip: 'Full screen',
              icon: Icons.fullscreen_rounded,
              onTap: () => _controller.enterFullScreen(),
            ),
            const SizedBox(width: 8),
          ],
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
