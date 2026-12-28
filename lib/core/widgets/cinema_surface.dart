import 'package:flutter/material.dart';

import '../config/app_theme.dart';

/// Matte darkroom card with crisp 1px hairline border and optional top sheen.
class CinemaSurface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final Color? color;
  final Color? borderColor;
  final double borderWidth;
  final bool topSheen;
  final bool aquaCornerWash;

  const CinemaSurface({
    super.key,
    required this.child,
    this.padding,
    this.radius = AppTheme.radiusCard,
    this.color,
    this.borderColor,
    this.borderWidth = 1,
    this.topSheen = false,
    this.aquaCornerWash = false,
  });

  @override
  Widget build(BuildContext context) {
    final base = color ?? AppTheme.bgSurface;
    // A gradient replaces the color, so its tints are mixed into it first.
    return DecoratedBox(
      decoration: BoxDecoration(
        color: base,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: borderColor ?? AppTheme.line,
          width: borderWidth,
        ),
        gradient: aquaCornerWash
            ? RadialGradient(
                center: const Alignment(-0.85, -0.9),
                radius: 1.35,
                colors: [
                  Color.alphaBlend(AppTheme.pickTint, base),
                  base,
                ],
              )
            : topSheen
                ? LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0, 0.25],
                    colors: [
                      Color.alphaBlend(
                          Colors.white.withValues(alpha: 0.03), base),
                      base,
                    ],
                  )
                : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Material(
          type: MaterialType.transparency,
          child: padding == null
              ? child
              : Padding(padding: padding!, child: child),
        ),
      ),
    );
  }
}
