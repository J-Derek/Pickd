import 'dart:async';
import 'dart:collection';

import 'package:flutter/gestures.dart';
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

  /// Adds the up gesture and the "Seen it" button. Down does nothing.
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

  // How long a card takes to leave, to come back or to settle.
  static const _flight = Duration(milliseconds: 140);

  // The swiper loses touches and button presses made while a card is moving, so
  // the deck holds them and does them when it lands. A null move is an undo.
  final _flying = ValueNotifier(false);
  final _waiting = Queue<CardSwiperDirection?>();
  final _touches = <int, Offset>{};
  Timer? _stuck;
  int _frontX = 0, _frontY = 0;
  final _directions = _NoDownSwipe();
  int _undoable = 0;
  // Set while a card is coming back, then once it has been seen away.
  bool _returning = false, _away = false;

  void _move(CardSwiperDirection? direction) {
    if (_flying.value) return _waiting.add(direction);
    if (_index >= widget.items.length) return;
    if (direction == null) {
      if (_undoable == 0) return;
      _returning = true;
      _away = false;
      _controller.undo();
    } else {
      _controller.swipe(direction);
    }
    _takeOff();
  }

  void _takeOff() {
    _flying.value = true;
    _stuck?.cancel();
    // Only so that the deck can never stay locked: a flight ends when the swiper
    // says so, however slow the frames are.
    _stuck = Timer(const Duration(seconds: 1), _land);
  }

  void _land() {
    _stuck?.cancel();
    _returning = false;
    if (!mounted) return;
    _flying.value = false;
    // A move can be refused (nothing to undo), so carry on until one takes off.
    while (!_flying.value && _waiting.isNotEmpty) {
      _move(_waiting.removeFirst());
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    // Heard before the swiper's own end of drag.
    _directions.lifted = true;
    final start = _touches.remove(event.pointer);
    if (start != null) {
      // A swipe made while the last card was leaving. The finger travels as far
      // as the swiper itself asks for.
      final moved = event.position - start;
      const enough = 60 + kPanSlop;
      if (moved.dx.abs() > enough) {
        _move(moved.dx > 0
            ? CardSwiperDirection.right
            : CardSwiperDirection.left);
      } else if (widget.allDirections && moved.dy < -enough) {
        _move(CardSwiperDirection.top);
      }
      return;
    }
    // The swiper has this one. Once it has acted, see whether the card moves.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // x and y are percentages of the swipe threshold.
      if (!mounted || _flying.value || (_frontX == 0 && _frontY == 0)) return;
      // Short of the threshold, the card is on its way back to its place.
      // Down is refused however far it went.
      if (_frontX.abs() <= 100 && _frontY >= -100) {
        _returning = true;
        _away = true;
      }
      _takeOff();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _stuck?.cancel();
    _flying.dispose();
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
      _undoable++;
    });
    // After the frame, when the swiper is ready for the next one.
    WidgetsBinding.instance.addPostFrameCallback((_) => _land());
    return true;
  }

  bool _onUndo(int? _, int restored, CardSwiperDirection direction) {
    HapticFeedback.lightImpact();
    widget.onUndo(widget.items[restored], direction);
    setState(() {
      _index = restored;
      _undoable--;
    });
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (_index >= items.length) {
      // The swiper goes with its cards, and its undo history with it.
      _undoable = 0;
      _frontX = _frontY = 0;
      _waiting.clear();
      return SafeArea(
        child: Column(children: [widget.header, Expanded(child: widget.end)]),
      );
    }
    final item = items[_index];
    final showHint = widget.hint != null && !_swiped;
    // A screen with height to spare gives a long title a second line. The
    // height is fixed either way, so the buttons never move between titles.
    final tall = MediaQuery.sizeOf(context).height /
            MediaQuery.textScalerOf(context).scale(1) >=
        600;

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
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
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
              // The swiper marks its layout on every drag step. The boundary and
              // fixed size keep that from laying out and repainting the page.
              Expanded(
                child: RepaintBoundary(
                  child: SizedBox.expand(child: _cards(items)),
                ),
              ),
              SizedBox(height: tall ? 8 : 14),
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
                        height: MediaQuery.textScalerOf(context)
                            .scale(tall ? 56 : 38),
                        child: tall
                            ? Center(child: _title(item, lines: 2))
                            : FittedBox(
                                fit: BoxFit.scaleDown,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                      maxWidth:
                                          MediaQuery.sizeOf(context).width *
                                              1.35),
                                  child: _title(item, lines: 1),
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
              SizedBox(height: tall ? 6 : 12),
              _actions(),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ],
    );
  }

  Widget _title(MediaItem item, {required int lines}) => Text(
        item.title,
        maxLines: lines,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: AppTheme.title(36),
      );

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
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (event) {
                _directions.lifted = false;
                if (_flying.value) _touches[event.pointer] = event.position;
              },
              onPointerUp: _onPointerUp,
              onPointerCancel: (event) {
                _directions.lifted = true;
                _touches.remove(event.pointer);
              },
              child: ValueListenableBuilder<bool>(
                valueListenable: _flying,
                builder: (context, flying, child) =>
                    IgnorePointer(ignoring: flying, child: child),
                child: CardSwiper(
                  controller: _controller,
                  cardsCount: items.length,
                  initialIndex: _index,
                  numberOfCardsDisplayed: items.length < 2 ? items.length : 2,
                  isLoop: false,
                  duration: _flight,
                  padding: EdgeInsets.zero,
                  maxAngle: 9,
                  threshold: 60,
                  scale: .94,
                  backCardOffset: Offset(0, height * .025 + peek),
                  allowedSwipeDirection: widget.allDirections
                      ? _directions
                      : const AllowedSwipeDirection.symmetric(horizontal: true),
                  onSwipe: _onSwipe,
                  onUndo: _onUndo,
                  cardBuilder: (context, index, x, y) {
                    if (index == _index) {
                      _frontX = x;
                      _frontY = y;
                      // Coming back reports no end: it is over when the card,
                      // having been away, is back in its place.
                      if (_returning && (x != 0 || y != 0)) {
                        _away = true;
                      } else if (_returning && _away) {
                        _away = false;
                        WidgetsBinding.instance
                            .addPostFrameCallback((_) => _land());
                      }
                    }
                    // A finger going down drifts sideways: no stamp for that,
                    // short of where letting go would save or skip.
                    final goingDown =
                        widget.allDirections && y > x.abs() && x.abs() <= 100;
                    return _DeckCard(
                      item: items[index],
                      isFront: index == _index,
                      poster: _posters[(items[index], index == _index)] ??=
                          RepaintBoundary(
                        child: Poster(items[index],
                            radius: AppTheme.radiusPosterHero,
                            elevated: index == _index),
                      ),
                      dragX:
                          goingDown ? 0 : (x / 100).clamp(-1.0, 1.0).toDouble(),
                      dragY: widget.allDirections
                          ? (y / 100).clamp(-1.0, 0.0).toDouble()
                          : 0,
                      likeWording: widget.likeWording,
                    );
                  },
                ),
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
              onPressed: () => _move(null),
            ),
            const SizedBox(width: 8),
            _RailSquareAction(
              icon: LucideIcons.x,
              label: 'Skip',
              iconColor: AppTheme.error,
              onPressed: () => _move(CardSwiperDirection.left),
            ),
            const SizedBox(width: 8),
            _RailSavePill(
              likeWording: widget.likeWording,
              onPressed: () => _move(CardSwiperDirection.right),
            ),
            if (widget.allDirections) ...[
              const SizedBox(width: 8),
              _RailSquareAction(
                icon: LucideIcons.eye,
                label: 'Seen it',
                onPressed: () => _move(CardSwiperDirection.top),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Right, left and up. The swiper asks `down` twice: while the finger moves,
/// where "no" also throws away every later movement up, and when it lifts.
class _NoDownSwipe extends AllowedSwipeDirection {
  _NoDownSwipe() : super.only(left: true, right: true, up: true);

  bool lifted = false;

  @override
  bool get down => !lifted;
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
        : ('SEEN IT', LucideIcons.eye, AppTheme.textPrimary);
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
                  color:
                      AppTheme.bgPrimary.withValues(alpha: isFront ? 0 : .48),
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
                      color: stampColor.withValues(alpha: strength),
                      width: 2.5),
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
          // Wider than the square only when large text needs it.
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 50),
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
                  style: AppTheme.text(12,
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
                  likeWording ? Icons.favorite_rounded : Icons.bookmark_rounded,
                  size: 19,
                  color: AppTheme.bgPrimary),
              const SizedBox(width: 7),
              Text(
                label,
                style:
                    AppTheme.text(15, weight: 700, color: AppTheme.bgPrimary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
