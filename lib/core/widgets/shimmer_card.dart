import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

import '../config/app_theme.dart';

class ShimmerCard extends StatelessWidget {
  final double borderRadius;

  const ShimmerCard({super.key, this.borderRadius = AppTheme.radiusSmall});

  @override
  Widget build(BuildContext context) {
    final box = DecoratedBox(
      decoration: BoxDecoration(
        color: AppTheme.bgSurface,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: const SizedBox.expand(),
    );
    if (MediaQuery.disableAnimationsOf(context)) return box;
    return Shimmer.fromColors(
      baseColor: AppTheme.bgSurface,
      highlightColor: AppTheme.bgElevated,
      child: box,
    );
  }
}

/// Placeholder in the shape of the swipe deck.
class DeckSkeleton extends StatelessWidget {
  const DeckSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading',
      child: const Padding(
        padding: EdgeInsets.fromLTRB(AppTheme.gutter, 8, AppTheme.gutter, 8),
        child: Column(
          children: [
            Expanded(
              child: AspectRatio(
                aspectRatio: 2 / 3,
                child: ShimmerCard(borderRadius: AppTheme.radius),
              ),
            ),
            SizedBox(height: 32),
            SizedBox(width: 200, height: 36, child: ShimmerCard()),
            SizedBox(height: 128),
          ],
        ),
      ),
    );
  }
}
