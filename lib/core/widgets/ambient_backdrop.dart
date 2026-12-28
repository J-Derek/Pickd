import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../config/app_theme.dart';

/// Soft projection glow from the current poster fading into deep obsidian.
///
/// The blur is baked once per poster into a tiny picture. Every later frame only
/// draws that picture scaled up with a gradient over it: a live blur here ran
/// again on each frame of a swipe or scroll.
class AmbientBackdrop extends StatefulWidget {
  final String? imageUrl;

  const AmbientBackdrop({super.key, required this.imageUrl});

  /// How much page colour covers the picture, at the top and halfway down.
  /// Strong enough for secondary text to reach 4.5 to 1 over a white poster.
  static const scrimTop = 0.80;
  static const scrimMiddle = 0.86;

  @override
  State<AmbientBackdrop> createState() => _AmbientBackdropState();
}

class _AmbientBackdropState extends State<AmbientBackdrop>
    with SingleTickerProviderStateMixin {
  static const _bakeWidth = 96.0;

  late final _fade = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 350));
  ui.Image? _shown;
  ui.Image? _leaving;
  (String?, Size)? _wanted;
  ImageStream? _stream;
  ImageStreamListener? _listener;

  @override
  void initState() {
    super.initState();
    // Once the change is over, the old glow would only be drawn for nothing.
    _fade.addStatusListener((status) {
      if (status != AnimationStatus.completed || _leaving == null) return;
      setState(() {
        _leaving!.dispose();
        _leaving = null;
      });
    });
  }

  @override
  void dispose() {
    _stopListening();
    _fade.dispose();
    _shown?.dispose();
    _leaving?.dispose();
    super.dispose();
  }

  void _stopListening() {
    final listener = _listener;
    if (listener != null) _stream?.removeListener(listener);
    _listener = null;
  }

  void _load((String?, Size) wanted) {
    if (!mounted || wanted != _wanted) return;
    _stopListening();
    final (url, size) = wanted;
    if (url == null) return _show(null);
    _stream = ResizeImage(CachedNetworkImageProvider(url), width: 64)
        .resolve(ImageConfiguration.empty);
    _listener = ImageStreamListener(
      (info, _) async {
        _stopListening();
        final baked = await _bake(info.image, size);
        info.dispose();
        if (!mounted || wanted != _wanted) return baked.dispose();
        _show(baked);
      },
      onError: (_, __) {
        _stopListening();
        if (mounted && wanted == _wanted) _show(null);
      },
    );
    _stream!.addListener(_listener!);
  }

  /// Cover fit, 1.25 zoom and a 44 blur, as seen at [box] size, drawn small.
  static Future<ui.Image> _bake(ui.Image source, Size box) async {
    final scale = _bakeWidth / box.width;
    final size = Size(_bakeWidth, (box.height * scale).roundToDouble());
    final width = size.width.toInt(), height = size.height.toInt();

    Future<ui.Image> draw(void Function(Canvas) paint) async {
      final recorder = ui.PictureRecorder();
      paint(Canvas(recorder));
      final picture = recorder.endRecording();
      final image = await picture.toImage(width, height);
      picture.dispose();
      return image;
    }

    final covered = await draw((canvas) => paintImage(
          canvas: canvas,
          rect: Offset.zero & size,
          image: source,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
        ));
    final blurred = await draw((canvas) {
      canvas
        ..translate(size.width / 2, size.height / 2)
        ..scale(1.25)
        ..translate(-size.width / 2, -size.height / 2)
        ..drawImage(
          covered,
          Offset.zero,
          Paint()
            ..imageFilter = ui.ImageFilter.blur(
              sigmaX: 44 * scale,
              sigmaY: 44 * scale,
              tileMode: TileMode.clamp,
            ),
        );
    });
    covered.dispose();
    return blurred;
  }

  void _show(ui.Image? image) {
    if (image == null && _shown == null) return;
    setState(() {
      _leaving?.dispose();
      _leaving = _shown;
      _shown = image;
    });
    _fade.forward(from: 0);
  }

  Widget _picture(ui.Image image, Animation<double>? opacity) => RawImage(
        image: image,
        fit: BoxFit.fill,
        opacity: opacity,
        filterQuality: FilterQuality.low,
      );

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    final leaving = _leaving;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: AppTheme.bgPrimary),
            FractionallySizedBox(
              alignment: Alignment.topCenter,
              heightFactor: 0.68,
              child: LayoutBuilder(
                builder: (context, box) {
                  final wanted = (widget.imageUrl, box.biggest);
                  if (wanted != _wanted && !box.biggest.isEmpty) {
                    _wanted = wanted;
                    // After the frame: a cached image answers at once.
                    WidgetsBinding.instance
                        .addPostFrameCallback((_) => _load(wanted));
                  }
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      // The old glow stays under the new one while it fades in,
                      // or fades out by itself when there is no new one.
                      if (leaving != null)
                        _picture(leaving,
                            shown == null ? ReverseAnimation(_fade) : null),
                      if (shown != null) _picture(shown, _fade),
                      // The page colour over the picture, leaving a fifth of it at
                      // the top and none at the bottom.
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0.0, 0.52, 1.0],
                            colors: [
                              AppTheme.bgPrimary
                                  .withValues(alpha: AmbientBackdrop.scrimTop),
                              AppTheme.bgPrimary.withValues(
                                  alpha: AmbientBackdrop.scrimMiddle),
                              AppTheme.bgPrimary,
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
