import 'package:flutter/material.dart';
import 'package:flutter_card_swiper/flutter_card_swiper.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/models/media_item.dart';
import '../../../core/services/discovery_service.dart';
import '../../../core/services/hive_service.dart';
import '../../../core/services/supabase_auth_service.dart';
import '../../../core/services/supabase_db_service.dart';
import '../../../core/widgets/media_deck.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/shimmer_card.dart';
import '../../../core/widgets/state_message.dart';
import '../../swipe/providers/swipe_provider.dart';

class GemsScreen extends ConsumerStatefulWidget {
  const GemsScreen({super.key});

  @override
  ConsumerState<GemsScreen> createState() => _GemsScreenState();
}

class _GemsScreenState extends ConsumerState<GemsScreen> {
  List<MediaItem> _gems = [];
  bool _loading = true;
  String? _error;
  int _page = 1;
  // Counts reloads, so a late answer never replaces a newer list.
  int _load = 0;
  List<Map<String, dynamic>> _accountRows = const [];

  @override
  void initState() {
    super.initState();
    _loadGems();
  }

  Future<List<MediaItem>> _fetch(int page) async {
    final profile = HiveService.getProfile();
    final user = ref.read(currentUserProvider);
    var seenKeys = HiveService.getSwipedKeys();
    if (user != null) {
      try {
        seenKeys = {
          ...seenKeys,
          ...await ref
              .read(supabaseDbServiceProvider)
              .getSwipedMediaKeys(user.id),
        };
      } catch (e) {
        debugPrint(
            'Supabase gems seen-keys fetch failed, using local Hive: $e');
      }
    }
    return DiscoveryService.buildDeck(
      tasteSeedMovieIds: profile.tasteSeedMovieIds,
      tasteSeedTvIds: profile.tasteSeedTvIds,
      moodIds: profile.selectedMoodIds,
      gemsMode: true,
      page: page,
      seenKeys: seenKeys,
      accountRows: _accountRows,
    );
  }

  Future<void> _loadGems() async {
    final load = ++_load;
    setState(() {
      _loading = true;
      _error = null;
      _page = 1;
    });
    try {
      final rows = await ref.read(swipeDeckProvider.notifier).accountLikes();
      if (!mounted || load != _load) return;
      _accountRows = rows;
      final gems = await _fetch(1);
      if (!mounted || load != _load) return;
      setState(() {
        _gems = gems;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || load != _load) return;
      setState(() {
        _error = 'Check your connection and try again.';
        _loading = false;
      });
    }
  }

  Future<void> _loadMoreGems() async {
    final load = _load;
    try {
      final more = await _fetch(++_page);
      if (!mounted || load != _load) return;
      final shown = _gems.map((g) => g.mediaKey).toSet();
      setState(
          () => _gems.addAll(more.where((g) => !shown.contains(g.mediaKey))));
    } catch (e) {
      // Ignore background load errors
    }
  }

  SwipeAction _actionFor(CardSwiperDirection direction) =>
      direction == CardSwiperDirection.right
          ? SwipeAction.save
          : SwipeAction.skip;

  void _onSwipe(MediaItem item, CardSwiperDirection direction) {
    ref.read(swipeDeckProvider.notifier).record(item, _actionFor(direction));
    if (_gems.length - _gems.indexOf(item) <= 5) _loadMoreGems();
  }

  void _onUndo(MediaItem item, CardSwiperDirection direction) =>
      ref.read(swipeDeckProvider.notifier).forget(item, _actionFor(direction));

  @override
  Widget build(BuildContext context) {
    // Only taste, mood, age-filter and reset changes bump this; a tab switch does not.
    ref.listen<int>(gemsRefreshProvider, (_, __) => _loadGems());
    final header = Padding(
      padding:
          const EdgeInsets.fromLTRB(AppTheme.gutter, 8, AppTheme.gutter, 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Icon(LucideIcons.gem, size: 12, color: AppTheme.pick),
                    const SizedBox(width: 6),
                    Text('UNDER-THE-RADAR', style: AppTheme.kicker()),
                  ],
                ),
                const SizedBox(height: 2),
                Text('Hidden gems', style: AppTheme.title(32)),
              ],
            ),
          ),
          Tooltip(
            message: 'Find new gems',
            child: BouncyTap(
              onTap: _loading ? null : _loadGems,
              haptic: TapHaptic.light,
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppTheme.bgSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.line),
                ),
                child: Icon(
                  LucideIcons.refreshCw,
                  size: 18,
                  color: _loading ? AppTheme.textMuted : AppTheme.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );

    if (!_loading && _error == null && _gems.isNotEmpty) {
      return Scaffold(
        body: MediaDeck(
          header: header,
          items: _gems,
          onSwipe: _onSwipe,
          onUndo: _onUndo,
          end: StateMessage(
            title: 'That is every gem for now',
            message: 'Look again for more films most people missed.',
            actionLabel: 'Find more',
            onAction: _loadGems,
          ),
        ),
      );
    }
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            header,
            Expanded(
              child: _loading
                  ? const DeckSkeleton()
                  : StateMessage(
                      title: _error == null
                          ? 'No gems to show'
                          : 'Gems did not load',
                      message: _error ??
                          'Check your connection, or pick a different mood on Discover.',
                      actionLabel: 'Try again',
                      onAction: _loadGems,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
