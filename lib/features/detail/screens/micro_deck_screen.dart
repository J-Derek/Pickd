import 'package:flutter/material.dart';
import 'package:flutter_card_swiper/flutter_card_swiper.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/models/media_item.dart';
import '../../../core/services/discovery_service.dart';
import '../../../core/services/hive_service.dart';
import '../../../core/widgets/media_deck.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/shimmer_card.dart';
import '../../../core/widgets/state_message.dart';
import '../../swipe/providers/swipe_provider.dart';
import '../../watchlist/providers/watched_vault_provider.dart';
import '../../watchlist/providers/watchlist_provider.dart';

/// Temporary 15-card discovery deck seeded from a single movie or TV show.
/// Saves go to Watchlist; skips stay local without mutating the main Discover profile.
class MicroDeckScreen extends ConsumerStatefulWidget {
  final MediaItem seed;

  const MicroDeckScreen({super.key, required this.seed});

  @override
  ConsumerState<MicroDeckScreen> createState() => _MicroDeckScreenState();
}

class _MicroDeckScreenState extends ConsumerState<MicroDeckScreen> {
  List<MediaItem> _items = const [];
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      // Titles they already have stay out, so Undo here never deletes an old save.
      final deck = await DiscoveryService.buildMicroDeck(
        widget.seed,
        excludeKeys: {
          ...HiveService.getSwipedKeys(),
          for (final i in ref.read(watchlistProvider)) i.mediaKey,
          for (final i in ref.read(watchedVaultProvider)) i.mediaKey,
        },
      );
      if (!mounted) return;
      setState(() {
        _items = deck;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  void _onSwipe(MediaItem item, CardSwiperDirection direction) {
    if (direction != CardSwiperDirection.right) return;
    ref.read(swipeDeckProvider.notifier)
      ..record(item, SwipeAction.save)
      ..removeMedia(item.mediaKey);
  }

  void _onUndo(MediaItem item, CardSwiperDirection direction) {
    if (direction != CardSwiperDirection.right) return;
    ref.read(swipeDeckProvider.notifier).forget(item, SwipeAction.save);
  }

  Widget _header() {
    return Padding(
      padding:
          const EdgeInsets.fromLTRB(AppTheme.gutter, 8, AppTheme.gutter, 6),
      child: Row(
        children: [
          BouncyTap(
            onTap: () =>
                context.canPop() ? context.pop() : context.go('/swipe'),
            haptic: TapHaptic.selection,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppTheme.bgSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.line),
              ),
              child: const Icon(LucideIcons.chevronLeft,
                  size: 20, color: AppTheme.textPrimary),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('MORE LIKE THIS', style: AppTheme.kicker(AppTheme.pick)),
                Text(
                  widget.seed.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.title(24),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              _header(),
              const Expanded(
                child: Padding(
                  padding: EdgeInsets.all(AppTheme.gutter),
                  child: ShimmerCard(),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (_failed || _items.isEmpty) {
      return Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              _header(),
              Expanded(
                child: StateMessage(
                  title: _failed
                      ? 'Could not load similar picks'
                      : 'No similar picks found',
                  message: _failed
                      ? 'Check your connection and try again.'
                      : 'Try More like this on another title.',
                  actionLabel: _failed ? 'Try again' : 'Go back',
                  onAction: _failed
                      ? _load
                      : () => context.canPop()
                          ? context.pop()
                          : context.go('/swipe'),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      body: SafeArea(
        child: MediaDeck(
          key: ValueKey('micro_${widget.seed.mediaKey}'),
          header: _header(),
          items: _items,
          onSwipe: _onSwipe,
          onUndo: _onUndo,
          end: StateMessage(
            title: 'End of this deck',
            message:
                'You went through every similar pick for ${widget.seed.title}.',
            actionLabel: 'Back to details',
            onAction: () =>
                context.canPop() ? context.pop() : context.go('/swipe'),
          ),
        ),
      ),
    );
  }
}
