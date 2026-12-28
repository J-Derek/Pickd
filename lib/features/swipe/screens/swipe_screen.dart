import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_card_swiper/flutter_card_swiper.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/config/mood_config.dart';
import '../../../core/models/media_item.dart';
import '../../../core/services/discovery_service.dart';
import '../../../core/services/hive_service.dart';
import '../../../core/services/supabase_auth_service.dart';
import '../../../core/services/supabase_db_service.dart';
import '../../../core/widgets/cinema_surface.dart';
import '../../../core/widgets/media_deck.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/shimmer_card.dart';
import '../../../core/widgets/state_message.dart';
import '../../onboarding/providers/onboarding_provider.dart';
import '../providers/swipe_provider.dart';
import 'auth_gate_sheet.dart';
import 'filters_sheet.dart';

class SwipeScreen extends ConsumerStatefulWidget {
  const SwipeScreen({super.key});

  @override
  ConsumerState<SwipeScreen> createState() => _SwipeScreenState();
}

class _SwipeScreenState extends ConsumerState<SwipeScreen> {
  bool _gateShown = false;
  late final bool _showHint = !HiveService.getProfile().hasSeenWalkthrough;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Tabs stay alive, so a deck that is already here (or loading) is kept.
      final deck = ref.read(swipeDeckProvider);
      if (deck.deck.isEmpty && !deck.isLoading) {
        ref.read(swipeDeckProvider.notifier).loadDeck();
      }
    });
  }

  void _showAuthGate() {
    if (_gateShown) return;
    if (HiveService.getProfile().suppressAuthGate) {
      ref.read(swipeDeckProvider.notifier).resetSwipeGate();
      return;
    }
    _gateShown = true;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const AuthGateSheet(),
    ).then((_) {
      if (!mounted) return;
      _gateShown = false;
      ref.read(swipeDeckProvider.notifier).resetSwipeGate();
    });
  }

  SwipeAction _actionFor(CardSwiperDirection direction) => switch (direction) {
        CardSwiperDirection.right => SwipeAction.save,
        CardSwiperDirection.top => SwipeAction.watched,
        _ => SwipeAction.skip,
      };

  void _onSwipe(MediaItem item, CardSwiperDirection direction) {
    final profile = HiveService.getProfile();
    if (!profile.hasSeenWalkthrough) {
      profile.hasSeenWalkthrough = true;
      HiveService.saveProfile(profile);
    }
    ref.read(swipeDeckProvider.notifier).onSwiped(item, _actionFor(direction));
  }

  Future<void> _openFilters() async {
    final deck = ref.read(swipeDeckProvider);
    final wasOld = HiveService.getProfile().allowOldMovies;
    // The panel opens inside the tabs: the room is this screen's, not the
    // phone's. 64 of page stays above it, below the status bar.
    final room = context.size!.height - MediaQuery.paddingOf(context).top - 64;
    final chosen = await showModalBottomSheet<FilterChoice>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      // 640 is the usual width.
      constraints: BoxConstraints(maxWidth: 640, maxHeight: room),
      builder: (_) => FiltersSheet(show: deck.filter, gems: deck.gems),
    );
    if (chosen == null || !mounted) return;
    // The full picker on Profile starts from the saved mood.
    ref.invalidate(onboardingProvider);
    ref
        .read(swipeDeckProvider.notifier)
        .loadDeck(gems: chosen.gems, filter: chosen.show);
    final allowOld = HiveService.getProfile().allowOldMovies;
    if (allowOld != wasOld) unawaited(_saveAllowOld(allowOld));
  }

  /// The account keeps a copy of the older-films choice.
  Future<void> _saveAllowOld(bool value) async {
    try {
      final user = ref.read(currentUserProvider);
      if (user == null || user.isAnonymous) return;
      await ref
          .read(supabaseDbServiceProvider)
          .updateAllowOldMovies(user.id, value);
    } catch (e) {
      debugPrint('Preference sync failed: $e');
    }
  }

  void _pickTogether() => context.push('/together');

  /// The Filters button: what is shown, the first choice after it and how many
  /// more there are. [spoken] names them all.
  ({String? what, String? first, int more, String spoken}) _filterLabel(
      SwipeDeckState state) {
    final profile = HiveService.getProfile();
    final moods = profile.selectedMoodIds
        .map((id) => kGenreLabels[int.tryParse(id)])
        .whereType<String>()
        .toList();
    final kind = switch (state.filter) {
      MediaFilter.both => null,
      MediaFilter.moviesOnly => 'Movies',
      MediaFilter.tvOnly => 'TV',
    };
    final what = !state.gems
        ? kind
        : switch (state.filter) {
            MediaFilter.both => 'Gems',
            MediaFilter.moviesOnly => 'Movie gems',
            MediaFilter.tvOnly => 'TV gems',
          };
    final choices = [
      ...moods,
      if (HiveService.tonightFilterActive) 'Tonight',
      if (profile.allowOldMovies) 'Older films',
    ];
    final services = HiveService.getStreamingProviderIds().length;
    final spoken = [
      'Filters',
      if (kind != null) kind,
      if (state.gems) 'Hidden gems',
      ...moods,
      if (HiveService.getShortRuntimeOnly()) 'About 90 minutes or less',
      if (services > 0)
        '$services streaming service${services == 1 ? '' : 's'}',
      if (profile.allowOldMovies) 'Films from 1990 and older',
    ].join(', ');
    return (
      what: what,
      first: choices.firstOrNull,
      more: choices.length > 1 ? choices.length - 1 : 0,
      spoken: spoken,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Only what this screen shows: the swipe count changes on every swipe.
    ref.watch(swipeDeckProvider
        .select((s) => (s.deck, s.isLoading, s.error, s.filter, s.gems)));
    final state = ref.read(swipeDeckProvider);
    final notifier = ref.read(swipeDeckProvider.notifier);

    ref.listen<SwipeDeckState>(swipeDeckProvider, (prev, next) {
      if (next.hasReachedSwipeGate && !(prev?.hasReachedSwipeGate ?? false)) {
        _showAuthGate();
      }
    });

    final (:what, :first, :more, :spoken) = _filterLabel(state);
    final style = AppTheme.text(13, weight: 600);
    // Very large text would push the first choice out on a narrow phone.
    final header = MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Padding(
        padding:
            const EdgeInsets.fromLTRB(AppTheme.gutter, 4, AppTheme.gutter, 0),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                button: true,
                label: spoken,
                onTap: _openFilters,
                excludeSemantics: true,
                child: Tooltip(
                  message: 'Filters',
                  child: BouncyTap(
                    onTap: _openFilters,
                    haptic: TapHaptic.selection,
                    child: Container(
                      height: 48,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: AppTheme.bgElevated,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: AppTheme.lineStrong),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(LucideIcons.slidersHorizontal, size: 16),
                          const SizedBox(width: 6),
                          if (what == null && first == null)
                            Text('Filters', style: style),
                          if (what != null)
                            Text(first == null ? what : '$what · ',
                                maxLines: 1, style: style),
                          // Only the first choice may be shortened.
                          if (first != null)
                            Flexible(
                              child: Text(first,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: style),
                            ),
                          if (more > 0)
                            Text(' +$more', maxLines: 1, style: style),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Semantics(
              button: true,
              label: 'Pick together',
              onTap: _pickTogether,
              excludeSemantics: true,
              child: Tooltip(
                message: 'Pick together',
                child: BouncyTap(
                  onTap: _pickTogether,
                  child: const CinemaSurface(
                    radius: 24,
                    child: SizedBox(
                      width: 46,
                      height: 46,
                      child: Icon(LucideIcons.users, size: 20),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    final missing = state.filter == MediaFilter.tvOnly
        ? DiscoveryService.missingOnTv(HiveService.getProfile().selectedMoodIds)
        : const <String>[];

    if (!state.isLoading && state.error == null && state.deck.isNotEmpty) {
      return Scaffold(
        body: MediaDeck(
          header: header,
          items: state.deck,
          startIndex: notifier.deckIndex,
          allDirections: true,
          hint: _showHint
              ? 'Swipe right to save, left to skip, up if you have seen it. Tap for details.'
              : null,
          onSwipe: _onSwipe,
          onUndo: (item, direction) =>
              notifier.onUndo(item, _actionFor(direction)),
          end: state.gems
              ? StateMessage(
                  title: 'That is a wrap',
                  message:
                      'That is all the hidden gems we found for these filters.',
                  actionLabel: 'Turn off Hidden gems',
                  onAction: () => notifier.loadDeck(gems: false),
                )
              : StateMessage(
                  title: 'That is a wrap',
                  message:
                      'You have been through everything for these filters. Look for more, or tap Filters at the top to change them.',
                  actionLabel: 'Find more',
                  onAction: notifier.loadDeck,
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
              child: state.isLoading
                  ? const DeckSkeleton()
                  : missing.isNotEmpty
                      ? StateMessage(
                          title: 'TV has no ${missing.join(' or ')}',
                          message: 'Try Movies instead.',
                          actionLabel: 'Try Movies',
                          onAction: () => notifier.loadDeck(
                              filter: MediaFilter.moviesOnly),
                        )
                  : state.error != null
                      ? StateMessage(
                          title: 'Films did not load',
                          message: 'Check your connection and try again.',
                          actionLabel: 'Try again',
                          onAction: notifier.loadDeck,
                        )
                      : state.gems
                          ? StateMessage(
                              title: 'No hidden gems to show',
                              message: 'Nothing hidden fits these filters.',
                              actionLabel: 'Turn off Hidden gems',
                              onAction: () => notifier.loadDeck(gems: false),
                            )
                          : StateMessage(
                              title: 'No films to show',
                              message:
                                  'Check your connection, or change the filters at the top.',
                              actionLabel: 'Try again',
                              onAction: notifier.loadDeck,
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
