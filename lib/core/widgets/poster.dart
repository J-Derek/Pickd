import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../config/env.dart';
import '../models/media_item.dart';
import 'motion.dart';

/// How a picture that has to load comes in. The placeholder eases out slowly at
/// first, so it still covers most of the page while the picture arrives.
const kPictureFade = Duration(milliseconds: 150);

/// Screen pixels across [width], so a picture is decoded no bigger than shown.
int pixelsFor(BuildContext context, double width) =>
    (width * MediaQuery.devicePixelRatioOf(context)).ceil().clamp(1, 4096);

/// The smallest TMDB size of a 16:9 picture that covers [pixels] across, as the
/// original can be several thousand wide.
String sizedBackdrop(String url, int pixels) => url.replaceFirst(
    '/original/',
    pixels <= 780
        ? '/w780/'
        : pixels <= 1280
            ? '/w1280/'
            : '/original/');

/// The decode width for a poster [pixels] across, or null for the whole file.
/// Large posters are left whole: the gain is small, and the deck card changes
/// size when its hint goes, which would load the picture again and flash.
int? posterDecodeWidth(int pixels) => pixels < 400 ? pixels : null;

/// Loads the posters coming up in a deck whose cards are [pixels] across. The
/// first one is waited for, so the others never slow the card being looked at.
Future<void> preloadPosters(
    BuildContext context, List<MediaItem> items, int pixels) async {
  Future<void> load(MediaItem item) async {
    if (item.posterPath == null || !context.mounted) return;
    final image = ResizeImage.resizeIfNeeded(posterDecodeWidth(pixels), null,
        CachedNetworkImageProvider(item.posterUrl));
    // The card shows its own fallback when this fails.
    await precacheImage(image, context, onError: (_, __) {});
  }

  if (items.isEmpty) return;
  await load(items.first);
  await Future.wait(items.skip(1).map(load));
}

/// A whole, uncropped 2:3 poster with a crisp 1px hairline rim.
class Poster extends StatelessWidget {
  final MediaItem item;
  final double radius;
  final bool elevated;

  /// Downloads the smaller image when it is sharp enough, for grids of many
  /// small posters.
  final bool compact;

  const Poster(
    this.item, {
    super.key,
    this.radius = AppTheme.radiusSmall,
    this.elevated = false,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    final fallback = ColoredBox(
      color: AppTheme.bgElevated,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: 110,
              child: Text(
                item.title,
                textAlign: TextAlign.center,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.title(22),
              ),
            ),
          ),
        ),
      ),
    );
    return Semantics(
      image: true,
      label: item.title,
      excludeSemantics: true,
      child: AspectRatio(
        aspectRatio: 2 / 3,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            boxShadow: elevated
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.55),
                      blurRadius: 28,
                      offset: const Offset(0, 14),
                    ),
                  ]
                : null,
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: borderRadius,
            border: Border.all(
              color: elevated ? AppTheme.lineStrong : AppTheme.line,
              width: 1,
            ),
          ),
          child: ClipRRect(
            borderRadius: borderRadius,
            child: item.posterPath == null
                ? fallback
                : LayoutBuilder(builder: (context, box) {
                    final pixels = pixelsFor(context, box.maxWidth);
                    return CachedNetworkImage(
                      fadeInDuration: kPictureFade,
                      fadeOutDuration: kPictureFade,
                      fadeOutCurve: Curves.easeIn,
                      imageUrl: compact && pixels <= 342
                          ? '${Env.tmdbImageBaseW342}${item.posterPath}'
                          : item.posterUrl,
                      memCacheWidth: posterDecodeWidth(pixels),
                      fit: BoxFit.cover,
                      placeholder: (_, __) =>
                          const ColoredBox(color: AppTheme.bgSurface),
                      errorWidget: (_, __, ___) => fallback,
                    );
                  }),
          ),
        ),
      ),
    );
  }
}

/// A poster that opens something when tapped with tactile feedback.
class PosterButton extends StatelessWidget {
  final MediaItem item;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const PosterButton(
    this.item, {
    super.key,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: item.title,
      onTap: onTap,
      excludeSemantics: true,
      child: BouncyTap(
        onTap: onTap,
        onLongPress: onLongPress,
        haptic: TapHaptic.light,
        child: Poster(item, compact: true),
      ),
    );
  }
}

/// Three posters across on a phone, more on wider screens.
/// [caption] is extra height under each poster.
SliverGridDelegate posterGrid(BuildContext context, {double caption = 0}) {
  const gap = 12.0;
  final width = MediaQuery.sizeOf(context).width - AppTheme.gutter * 2;
  final count = (width / 150).ceil();
  final tile = (width - gap * (count - 1)) / count;
  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: count,
    crossAxisSpacing: gap,
    mainAxisSpacing: gap,
    mainAxisExtent: tile * 1.5 + caption,
  );
}
