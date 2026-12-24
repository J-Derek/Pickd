import 'package:flutter/material.dart';

import '../config/app_theme.dart';

/// A loading placeholder with a light passing across it.
///
/// The light is painted straight onto the card. A shader mask made each card in
/// a loading grid its own layer on every frame.
class ShimmerCard extends StatefulWidget {
  final double borderRadius;

  const ShimmerCard({super.key, this.borderRadius = AppTheme.radiusSmall});

  @override
  State<ShimmerCard> createState() => _ShimmerCardState();
}

class _ShimmerCardState extends State<ShimmerCard>
    with SingleTickerProviderStateMixin {
  late final _pass = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1500));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pass.stop();
    } else if (!_pass.isAnimating) {
      _pass.repeat();
    }
  }

  @override
  void dispose() {
    _pass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.bgSurface,
          borderRadius: BorderRadius.circular(widget.borderRadius),
        ),
        child: const SizedBox.expand(),
      );
    }
    return RepaintBoundary(
      child: CustomPaint(
        painter: _ShimmerPainter(_pass, widget.borderRadius),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _ShimmerPainter extends CustomPainter {
  final Animation<double> pass;
  final double radius;

  _ShimmerPainter(this.pass, this.radius) : super(repaint: pass);

  @override
  void paint(Canvas canvas, Size size) {
    // Three cards wide, moving from left of the card to right of it.
    final left = size.width * (2 * pass.value - 2);
    final light = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.centerRight,
      colors: [
        AppTheme.bgSurface,
        AppTheme.bgSurface,
        AppTheme.bgElevated,
        AppTheme.bgSurface,
        AppTheme.bgSurface,
      ],
      stops: [0.0, 0.35, 0.5, 0.65, 1.0],
    ).createShader(Rect.fromLTWH(left, 0, size.width * 3, size.height));
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      Paint()..shader = light,
    );
  }

  @override
  bool shouldRepaint(_ShimmerPainter old) => old.radius != radius;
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
