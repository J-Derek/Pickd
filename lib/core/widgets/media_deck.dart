import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_card_swiper/flutter_card_swiper.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../config/app_theme.dart';
import '../models/media_item.dart';
import 'ambient_backdrop.dart';
import 'cinema_surface.dart';
import 'media_meta.dart';
import 'motion.dart';
import 'poster.dart';
import 'quick_peek_sheet.dart';

typedef DeckCallback = void Function(
    MediaItem item, CardSwiperDirection direction);

/// The swipe deck used by Discover, Hidden gems and Pick Together.
class MediaDeck extends StatefulWidget {
  final Widget header;
  final List<MediaItem> items;
  final DeckCallback onSwipe;
  final DeckCallback onUndo;

  /// Shown once every card has been swiped.
  final Widget end;

  /// Adds the up and down gestures and the "Seen it" button.
  final bool allDirections;

  /// Short how-to line, shown until the first swipe.
  final String? hint;

  /// Card to start on, so a rebuilt screen resumes where the deck left off.
  final int startIndex;

  /// A right swipe reads "Like", not "Save": in a room nothing is saved.
  final bool likeWording;

  const MediaDeck({
    super.key,
    required this.header,
    required this.items,
    required this.onSwipe,
    required this.onUndo,
    required this.end,
    this.allDirections = false,
    this.hint,
    this.startIndex = 0,
    this.likeWording = false,
  });

  @override
  State<MediaDeck> createState() => _MediaDeckState();
}

class _MediaDeckState extends State<MediaDeck> {
  final _controller = CardSwiperController();
  late int _index = widget.startIndex;
  bool _swiped = false;
  int? _preloaded;
  // One widget per card, so a drag moves the poster without rebuilding it.
  final _posters = <(MediaItem, bool), Widget>{};

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _onSwipe(int previous, int? current, CardSwiperDirection direction) {
    direction == CardSwiperDirection.left
        ? HapticFeedback.lightImpact()
        : HapticFeedback.mediumImpact();
    widget.onSwipe(widget.items[previous], direction);
    setState(() {
      _index = current ?? previous + 1;
      _swiped = true;
    });
    return true;
  }

  bool _onUndo(int? _, int restored, CardSwiperDirection direction) {
    HapticFeedback.lightImpact();
    widget.onUndo(widget.items[restored], direction);
    setState(() => _index = restored);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (_index >= items.length) {
      return SafeArea(
        child: Column(children: [widget.header, Expanded(child: widget.end)]),
      );
    }
    final item = items[_index];
    final showHint = widget.hint != null && !_swiped;

    return Stack(
      fit: StackFit.expand,
      children: [
        AmbientBackdrop(
            imageUrl: item.posterPath == null ? null : item.posterUrl),
        SafeArea(
          child: Column(
            children: [
              widget.header,
              if (showHint)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                      AppTheme.gutter, 4, AppTheme.gutter, 0),
                  child: CinemaSurface(
                    radius: AppTheme.radiusSmall,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 7),
                    child: Text(
                      widget.hint!,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.text(12,
                          weight: 600, color: AppTheme.textSecondary),
                    ),
                  ),
                ),
              Expanded(child: _cards(items)),
              const SizedBox(height: 14),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
                child: AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  child: Column(
                    key: ValueKey(item.mediaKey),
                    children: [
                      SizedBox(
                        height: MediaQuery.textScalerOf(context).scale(38),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                                maxWidth:
                                    MediaQuery.sizeOf(context).width * 1.35),
                            child: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.title(36),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      MediaMeta(
                        item,
                        alignment: WrapAlignment.center,
                        extra: [
                          if (item.isTv) 'TV series',
                          MediaMeta.genres(item),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _actions(),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ],
    );
  }

  Widget _cards(List<MediaItem> items) {
    return LayoutBuilder(
      builder: (context, box) {
        const peek = 10.0;
        final maxWidth = box.maxWidth - AppTheme.gutter * 2;
        final height =
            (box.maxHeight - peek - 8).clamp(0.0, maxWidth * 1.5).toDouble();
        if (_preloaded != _index) {
          _preloaded = _index;
          // The card in front, then the three after it.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!context.mounted) return;
            preloadPosters(context, items.skip(_index).take(4).toList(),
                pixelsFor(context, height / 1.5));
          });
        }
        return Align(
          alignment: Alignment.topCenter,
          child: Container(
            margin: const EdgeInsets.only(top: 8),
            width: height / 1.5,
            height: height,
            child: CardSwiper(
              controller: _controller,
              cardsCount: items.length,
              initialIndex: _index,
              numberOfCardsDisplayed: items.length < 2 ? items.length : 2,
              isLoop: false,
              padding: EdgeInsets.zero,
              maxAngle: 9,
              threshold: 60,
              scale: .94,
              backCardOffset: Offset(0, height * .025 + peek),
              allowedSwipeDirection: widget.allDirections
                  ? const AllowedSwipeDirection.all()
                  : const AllowedSwipeDirection.symmetric(horizontal: true),
              onSwipe: _onSwipe,
              onUndo: _onUndo,
              cardBuilder: (context, index, x, y) => _DeckCard(
                item: items[index],
                isFront: index == _index,
                poster: _posters[(items[index], index == _index)] ??= Poster(
                    items[index],
                    radius: AppTheme.radiusPosterHero,
                    elevated: index == _index),
                dragX: (x / 100).clamp(-1.0, 1.0).toDouble(),
                dragY: widget.allDirections
                    ? (y / 100).clamp(-1.0, 1.0).toDouble()
                    : 0,
                likeWording: widget.likeWording,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _actions() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _RailSquareAction(
              icon: LucideIcons.undo2,
              label: 'Undo',
              onPressed: _controller.undo,
            ),
            const SizedBox(width: 8),
            _RailSquareAction(
              icon: LucideIcons.x,
              label: 'Skip',
              iconColor: AppTheme.error,
              onPressed: () => _controller.swipe(CardSwiperDirection.left),
            ),
            const SizedBox(width: 8),
            _RailSavePill(
              likeWording: widget.likeWording,
              onPressed: () => _controller.swipe(CardSwiperDirection.right),
            ),
            if (widget.allDirections) ...[
              const SizedBox(width: 8),
              _RailSquareAction(
                icon: LucideIcons.eye,
                label: 'Seen it',
                onPressed: () => _controller.swipe(CardSwiperDirection.top),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DeckCard extends StatelessWidget {
  final MediaItem item;
  final bool isFront;
  final Widget poster;
  final double dragX;
  final double dragY;
  final bool likeWording;

  const _DeckCard({
    required this.item,
    required this.isFront,
    required this.poster,
    required this.dragX,
    required this.dragY,
    required this.likeWording,
  });

  @override
  Widget build(BuildContext context) {
    final horizontal = dragX.abs() >= dragY.abs();
    final strength = horizontal ? dragX.abs() : dragY.abs();
    final (label, icon, stampColor) = horizontal
        ? (dragX > 0
            ? (likeWording
                ? ('LIKED', Icons.favorite_rounded, AppTheme.pick)
                : ('SAVED', Icons.bookmark_rounded, AppTheme.pick))
            : ('SKIP', LucideIcons.x, AppTheme.error))
        : (dragY < 0
            ? ('SEEN IT', LucideIcons.eye, AppTheme.textPrimary)
            : ('LOVE IT', Icons.favorite_rounded, AppTheme.love));
    void open() => context.push('/movie/${item.id}', extra: item);

    return Semantics(
      button: true,
      label: 'Open ${item.title}',
      onTap: open,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: open,
        onLongPress: () {
          HapticFeedback.mediumImpact();
          showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            builder: (_) => QuickPeekSheet(item: item),
          );
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            poster,
            IgnorePointer(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                decoration: BoxDecoration(
                  color: AppTheme.bgPrimary.withValues(alpha: isFront ? 0 : .48),
                  borderRadius:
                      BorderRadius.circular(AppTheme.radiusPosterHero),
                ),
              ),
            ),
            if (isFront && strength > 0) ...[
              // Drag-only specular sheen — strictly 0% at rest.
              IgnorePointer(
                child: ClipRRect(
                  borderRadius:
                      BorderRadius.circular(AppTheme.radiusPosterHero),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment(dragX.clamp(-1, 1) - 0.6, -1),
                        end: Alignment(dragX.clamp(-1, 1) + 0.6, 1),
                        colors: [
                          Colors.transparent,
                          Colors.white.withValues(alpha: strength * 0.11),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius:
                      BorderRadius.circular(AppTheme.radiusPosterHero),
                  border: Border.all(
                      color: stampColor.withValues(alpha: strength), width: 2.5),
                ),
              ),
              Align(
                alignment: horizontal
                    ? (dragX > 0 ? Alignment.topLeft : Alignment.topRight)
                    : (dragY < 0
                        ? Alignment.bottomCenter
                        : Alignment.topCenter),
                child: Opacity(
                  opacity: strength,
                  child: Container(
                    margin: const EdgeInsets.all(16),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: AppTheme.bgPrimary.withValues(alpha: 0.90),
                      borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                      border: Border.all(color: stampColor, width: 1.5),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 20, color: stampColor),
                          const SizedBox(width: 6),
                          Text(
                            label,
                            style: AppTheme.title(24, color: stampColor),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RailSquareAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color iconColor;
  final VoidCallback onPressed;

  const _RailSquareAction({
    required this.icon,
    required this.label,
    this.iconColor = AppTheme.textPrimary,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: BouncyTap(
          onTap: onPressed,
          haptic: TapHaptic.light,
          child: SizedBox(
            width: 50,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppTheme.bgElevated,
                    borderRadius: BorderRadius.circular(AppTheme.radius),
                    border: Border.all(color: AppTheme.line),
                  ),
                  child: Icon(icon, size: 20, color: iconColor),
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.text(10.5,
                      weight: 600, color: AppTheme.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RailSavePill extends StatelessWidget {
  final VoidCallback onPressed;
  final bool likeWording;

  const _RailSavePill({required this.onPressed, required this.likeWording});

  @override
  Widget build(BuildContext context) {
    final label = likeWording ? 'Like' : 'Save';
    return Semantics(
      button: true,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: BouncyTap(
        onTap: onPressed,
        haptic: TapHaptic.medium,
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 22),
          decoration: const ShapeDecoration(
            color: AppTheme.textPrimary,
            shape: StadiumBorder(),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                  likeWording
                      ? Icons.favorite_rounded
                      : Icons.bookmark_rounded,
                  size: 19,
                  color: AppTheme.bgPrimary),
              const SizedBox(width: 7),
              Text(
                label,
                style: AppTheme.text(15,
                    weight: 700, color: AppTheme.bgPrimary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
