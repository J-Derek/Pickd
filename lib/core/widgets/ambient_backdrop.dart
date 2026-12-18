import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../config/app_theme.dart';

/// Soft projection glow from the current poster fading into deep obsidian.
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
              duration: const Duration(milliseconds: 350),
              layoutBuilder: (current, previous) => Stack(
                fit: StackFit.expand,
                children: [...previous, if (current != null) current],
              ),
              child: url == null
                  ? const SizedBox.shrink()
                  : FractionallySizedBox(
                      key: ValueKey(url),
                      alignment: Alignment.topCenter,
                      heightFactor: 0.68,
                      child: Opacity(
                        opacity: 0.34,
                        child: ShaderMask(
                          shaderCallback: (bounds) => const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: [0.0, 0.52, 1.0],
                            colors: [
                              Colors.black,
                              Color(0x8C000000),
                              Colors.transparent,
                            ],
                          ).createShader(bounds),
                          blendMode: BlendMode.dstIn,
                          child: ClipRect(
                            child: Transform.scale(
                              scale: 1.25,
                              child: ImageFiltered(
                                imageFilter: ImageFilter.blur(
                                  sigmaX: 44,
                                  sigmaY: 44,
                                  tileMode: TileMode.clamp,
                                ),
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
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
