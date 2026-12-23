import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../config/app_theme.dart';
import '../models/media_item.dart';
import '../utils/tv_commitment.dart';
import 'cinema_surface.dart';
import 'media_meta.dart';
import 'poster.dart';

/// Instant darkroom preview sheet shown on press-and-hold of a deck card.
/// Avoids embedding a WebView inside the swipe deck.
class QuickPeekSheet extends StatelessWidget {
  final MediaItem item;

  const QuickPeekSheet({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final commitment = tvCommitmentFor(item);
    final pixels = pixelsFor(
        context, MediaQuery.sizeOf(context).width - AppTheme.gutter * 2);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            AppTheme.gutter, 4, AppTheme.gutter, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (item.backdropPath != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(AppTheme.radius),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: CachedNetworkImage(
                    fadeInDuration: kPictureFade,
                    fadeOutDuration: kPictureFade,
                    fadeOutCurve: Curves.easeIn,
                    imageUrl: sizedBackdrop(item.backdropUrl, pixels),
                    memCacheWidth: pixels,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => const ColoredBox(
                      color: AppTheme.bgElevated,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (item.backdropPath == null) ...[
                  SizedBox(
                    width: 72,
                    child: Poster(item, radius: AppTheme.radiusSmall),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('QUICK PEEK', style: AppTheme.kicker(AppTheme.pick)),
                      const SizedBox(height: 2),
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.title(28),
                      ),
                      const SizedBox(height: 6),
                      MediaMeta(item),
                    ],
                  ),
                ),
              ],
            ),
            if (commitment != null) ...[
              const SizedBox(height: 12),
              CinemaSurface(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    Icon(
                      commitment.isWarning
                          ? LucideIcons.triangleAlert
                          : LucideIcons.clock,
                      size: 15,
                      color:
                          commitment.isWarning ? AppTheme.love : AppTheme.pick,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${commitment.label} · ${commitment.detail}',
                        style: AppTheme.text(
                          12.5,
                          weight: 600,
                          color: commitment.isWarning
                              ? AppTheme.love
                              : AppTheme.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (item.overview.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                item.overview,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.text(14,
                    color: AppTheme.textSecondary, height: 1.45),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                context.push('/movie/${item.id}', extra: item);
              },
              icon: const Icon(LucideIcons.arrowRight, size: 16),
              label: const Text('Open details'),
            ),
          ],
        ),
      ),
    );
  }
}
