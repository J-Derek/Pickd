import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../models/media_item.dart';

/// A whole, uncropped 2:3 poster. Falls back to the title when there is no art.
class Poster extends StatelessWidget {
  final MediaItem item;
  final double radius;

  const Poster(this.item, {super.key, this.radius = AppTheme.radiusSmall});

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: AppTheme.bgElevated,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(8),
          // Shrinks on small posters instead of splitting words.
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
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: item.posterPath == null
              ? fallback
              : CachedNetworkImage(
                  imageUrl: item.posterUrl,
                  fit: BoxFit.cover,
                  placeholder: (_, __) =>
                      const ColoredBox(color: AppTheme.bgSurface),
                  errorWidget: (_, __, ___) => fallback,
                ),
        ),
      ),
    );
  }
}

/// A poster that opens something when tapped.
class PosterButton extends StatelessWidget {
  final MediaItem item;
  final VoidCallback onTap;

  const PosterButton(this.item, {super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: item.title,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(onTap: onTap, child: Poster(item)),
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
