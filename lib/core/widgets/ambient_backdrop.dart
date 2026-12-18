import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../config/app_theme.dart';

/// Fills the screen with a soft, dark blur of the current artwork.
class AmbientBackdrop extends StatelessWidget {
  final String? imageUrl;

  const AmbientBackdrop({super.key, required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    final url = imageUrl;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: AppTheme.bgPrimary),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              layoutBuilder: (current, previous) => Stack(
                fit: StackFit.expand,
                children: [...previous, if (current != null) current],
              ),
              child: url == null
                  ? const SizedBox.shrink()
                  : ClipRect(
                      key: ValueKey(url),
                      child: Transform.scale(
                        scale: 1.3,
                        child: ImageFiltered(
                          imageFilter: ImageFilter.blur(
                              sigmaX: 40, sigmaY: 40, tileMode: TileMode.clamp),
                          // Decoded tiny: the blur hides it and it stays cheap.
                          child: CachedNetworkImage(
                            imageUrl: url,
                            memCacheWidth: 64,
                            fit: BoxFit.cover,
                            errorWidget: (_, __, ___) =>
                                const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, .55, .88],
                  colors: [
                    Color(0xA60B0C0E),
                    Color(0xCC0B0C0E),
                    AppTheme.bgPrimary,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
