import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_card_swiper/flutter_card_swiper.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../config/app_theme.dart';
import '../models/media_item.dart';
import 'ambient_backdrop.dart';
import 'media_meta.dart';
import 'poster.dart';

typedef DeckCallback = void Function(
    MediaItem item, CardSwiperDirection direction);

/// The swipe deck used by Discover and Hidden gems.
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

  const MediaDeck({
    super.key,
    required this.header,
    required this.items,
    required this.onSwipe,
    required this.onUndo,
    required this.end,
    this.allDirections = false,
    this.hint,
  });

  @override
  State<MediaDeck> createState() => _MediaDeckState();
}

class _MediaDeckState extends State<MediaDeck> {
  final _controller = CardSwiperController();
  int _index = 0;
  bool _swiped = false;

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

  // The package passes the card on top first and the restored card second.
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
    return Stack(
      fit: StackFit.expand,
      children: [
        AmbientBackdrop(
            imageUrl: item.posterPath == null ? null : item.posterUrl),
        SafeArea(
          child: Column(
            children: [
              widget.header,
              Expanded(child: _cards(items)),
              const SizedBox(height: 20),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
                child: Column(
                  children: [
                    // Long titles shrink by up to a third, then cut off. The
                    // fixed height keeps the card the same size for all.
                    SizedBox(
                      height: MediaQuery.textScalerOf(context).scale(46),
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
                            style: AppTheme.title(42),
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
              const SizedBox(height: 12),
              _actions(),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ],
    );
  }

  Widget _cards(List<MediaItem> items) {
    return LayoutBuilder(
      builder: (context, box) {
        const peek = 12.0;
        final maxWidth = box.maxWidth - AppTheme.gutter * 2;
        final height =
            (box.maxHeight - peek - 8).clamp(0.0, maxWidth * 1.5).toDouble();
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
              backCardOffset: Offset(0, height * .03 + peek),
              allowedSwipeDirection: widget.allDirections
                  ? const AllowedSwipeDirection.all()
                  : const AllowedSwipeDirection.symmetric(horizontal: true),
              onSwipe: _onSwipe,
              onUndo: _onUndo,
              cardBuilder: (context, index, x, y) => _DeckCard(
                item: items[index],
                isFront: index == _index,
                dragX: (x / 100).clamp(-1.0, 1.0).toDouble(),
                dragY: widget.allDirections
                    ? (y / 100).clamp(-1.0, 1.0).toDouble()
                    : 0,
                hint: index == _index && !_swiped ? widget.hint : null,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _actions() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        _DeckAction(LucideIcons.undo2, 'Undo', _controller.undo),
        _DeckAction(LucideIcons.x, 'Skip',
            () => _controller.swipe(CardSwiperDirection.left),
            large: true),
        _DeckAction(Icons.bookmark_rounded, 'Save',
            () => _controller.swipe(CardSwiperDirection.right),
            large: true, picked: true),
        if (widget.allDirections)
          _DeckAction(LucideIcons.eye, 'Seen it',
              () => _controller.swipe(CardSwiperDirection.top)),
      ],
    );
  }
}

class _DeckCard extends StatelessWidget {
  final MediaItem item;
  final bool isFront;
  final double dragX;
  final double dragY;
  final String? hint;

  const _DeckCard({
    required this.item,
    required this.isFront,
    required this.dragX,
    required this.dragY,
    this.hint,
  });

  @override
  Widget build(BuildContext context) {
    final horizontal = dragX.abs() >= dragY.abs();
    final strength = horizontal ? dragX.abs() : dragY.abs();
    final (label, icon, isPick) = horizontal
        ? (dragX > 0
            ? ('Save', Icons.bookmark_rounded, true)
            : ('Skip', LucideIcons.x, false))
        : (dragY < 0
            ? ('Seen it', LucideIcons.eye, false)
            : ('Love it', Icons.favorite_rounded, true));
    final color = isPick ? AppTheme.pick : AppTheme.textPrimary;
    final onColor = isPick ? AppTheme.onPick : AppTheme.bgPrimary;
    void open() => context.push('/movie/${item.id}', extra: item);

    return Semantics(
      button: true,
      label: 'Open ${item.title}',
      onTap: open,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: open,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTheme.radius),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x99000000),
                  blurRadius: 32,
                  offset: Offset(0, 14)),
            ],
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Poster(item, radius: AppTheme.radius),
              IgnorePointer(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  decoration: BoxDecoration(
                    color:
                        AppTheme.bgPrimary.withValues(alpha: isFront ? 0 : .5),
                    borderRadius: BorderRadius.circular(AppTheme.radius),
                  ),
                ),
              ),
              if (strength > 0) ...[
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppTheme.radius),
                    border: Border.all(
                        color: color.withValues(alpha: strength), width: 4),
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
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius:
                            BorderRadius.circular(AppTheme.radiusSmall),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(icon, size: 28, color: onColor),
                            const SizedBox(width: 8),
                            Text(label,
                                style: AppTheme.title(36)
                                    .copyWith(color: onColor)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ] else if (hint != null)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    margin: const EdgeInsets.all(12),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: AppTheme.bgPrimary.withValues(alpha: .92),
                      borderRadius: BorderRadius.circular(AppTheme.radius),
                    ),
                    child: Text(hint!,
                        textAlign: TextAlign.center,
                        style: AppTheme.text(16, weight: 600, height: 1.35)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeckAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool large;
  final bool picked;

  const _DeckAction(
    this.icon,
    this.label,
    this.onPressed, {
    this.large = false,
    this.picked = false,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: SizedBox(
        width: 80,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: large ? 64 : 54,
              child: IconButton.filled(
                onPressed: onPressed,
                style: IconButton.styleFrom(
                  backgroundColor: picked ? AppTheme.pick : AppTheme.bgElevated,
                  foregroundColor:
                      picked ? AppTheme.onPick : AppTheme.textPrimary,
                ),
                icon: Icon(icon, size: large ? 30 : 23),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              style: AppTheme.text(14,
                  weight: 600,
                  color:
                      picked ? AppTheme.textPrimary : AppTheme.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
