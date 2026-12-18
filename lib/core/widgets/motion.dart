import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/app_theme.dart';

enum TapHaptic { none, selection, light, medium }

/// Tactile spring-scale press wrapper with optional haptic feedback.
class BouncyTap extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final TapHaptic haptic;
  final double pressedScale;

  /// Read out by screen readers for choices such as chips.
  final bool? selected;

  const BouncyTap({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.haptic = TapHaptic.selection,
    this.pressedScale = 0.96,
    this.selected,
  });

  @override
  State<BouncyTap> createState() => _BouncyTapState();
}

class _BouncyTapState extends State<BouncyTap> {
  bool _pressed = false;

  void _triggerHaptic() {
    switch (widget.haptic) {
      case TapHaptic.none:
        return;
      case TapHaptic.selection:
        HapticFeedback.selectionClick();
      case TapHaptic.light:
        HapticFeedback.lightImpact();
      case TapHaptic.medium:
        HapticFeedback.mediumImpact();
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final enabled = widget.onTap != null || widget.onLongPress != null;
    return Semantics(
      container: true,
      button: enabled,
      selected: widget.selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown:
            enabled && !reduce ? (_) => setState(() => _pressed = true) : null,
        onTapUp:
            enabled && !reduce ? (_) => setState(() => _pressed = false) : null,
        onTapCancel:
            enabled && !reduce ? () => setState(() => _pressed = false) : null,
        onTap: widget.onTap == null
            ? null
            : () {
                _triggerHaptic();
                widget.onTap!();
              },
        onLongPress: widget.onLongPress == null
            ? null
            : () {
                HapticFeedback.mediumImpact();
                widget.onLongPress!();
              },
        child: AnimatedScale(
          scale: _pressed ? widget.pressedScale : 1.0,
          duration: Duration(milliseconds: _pressed ? 80 : 160),
          curve: _pressed ? Curves.easeOut : Curves.easeOutBack,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Snappy one-shot fade + upward slide entrance for list/grid items.
class StaggeredReveal extends StatelessWidget {
  final int index;
  final Widget child;

  const StaggeredReveal({
    super.key,
    required this.index,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final delayMs = (index.clamp(0, 8)) * 24;
    final totalMs = 200 + delayMs;
    final threshold = delayMs / totalMs;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: totalMs),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, raw, child) {
        final t = raw <= threshold
            ? 0.0
            : ((raw - threshold) / (1 - threshold)).clamp(0.0, 1.0);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * 10),
            child: child,
          ),
        );
      },
    );
  }
}

/// One-shot diagonal metallic glint triggered when [active] flips true.
class SpecularSheen extends StatefulWidget {
  final bool active;
  final double radius;
  final Widget child;

  const SpecularSheen({
    super.key,
    required this.active,
    this.radius = AppTheme.radiusCard,
    required this.child,
  });

  @override
  State<SpecularSheen> createState() => _SpecularSheenState();
}

class _SpecularSheenState extends State<SpecularSheen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void didUpdateWidget(SpecularSheen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active &&
        widget.active &&
        !MediaQuery.disableAnimationsOf(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          widget.child,
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (_, __) {
                  if (!_controller.isAnimating) return const SizedBox.shrink();
                  final t = Curves.easeOutCubic.transform(_controller.value);
                  final slide = -1.2 + t * 2.4;
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment(slide - 0.5, -1),
                        end: Alignment(slide + 0.5, 1),
                        colors: [
                          Colors.transparent,
                          Colors.white.withValues(alpha: 0.16),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Matte segmented pill with a smooth sliding active thumb.
class SlidingSegmentedPill<T> extends StatelessWidget {
  final List<(T value, String label)> items;
  final T selected;
  final ValueChanged<T> onSelected;
  final double height;
  final bool warmThumb;

  const SlidingSegmentedPill({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
    this.height = 48,
    this.warmThumb = false,
  });

  @override
  Widget build(BuildContext context) {
    final idx =
        items.indexWhere((e) => e.$1 == selected).clamp(0, items.length - 1);
    final alignX =
        items.length <= 1 ? 0.0 : -1.0 + (2.0 * idx / (items.length - 1));

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: AppTheme.bgSurface,
        borderRadius: BorderRadius.circular(height / 2),
        border: Border.all(color: AppTheme.line),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final thumbWidth = constraints.maxWidth / items.length;
          return Stack(
            children: [
              AnimatedAlign(
                alignment: Alignment(alignX, 0),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: Container(
                  width: thumbWidth - 6,
                  margin: const EdgeInsets.all(3),
                  height: double.infinity,
                  decoration: BoxDecoration(
                    color:
                        warmThumb ? AppTheme.textPrimary : AppTheme.bgElevated,
                    borderRadius: BorderRadius.circular((height - 6) / 2),
                    border: warmThumb
                        ? null
                        : Border.all(color: AppTheme.lineStrong),
                  ),
                ),
              ),
              Row(
                children: [
                  for (final (value, label) in items)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: value == selected,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            if (value != selected) {
                              HapticFeedback.selectionClick();
                              onSelected(value);
                            }
                          },
                          child: Center(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textScaler: MediaQuery.textScalerOf(context)
                                  .clamp(maxScaleFactor: 1.15),
                              style: AppTheme.text(
                                13,
                                weight: value == selected ? 700 : 600,
                                color: value == selected
                                    ? (warmThumb
                                        ? AppTheme.bgPrimary
                                        : AppTheme.textPrimary)
                                    : AppTheme.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
