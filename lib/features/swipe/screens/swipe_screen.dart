import 'package:flutter/material.dart';
import 'package:flutter_card_swiper/flutter_card_swiper.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/config/mood_config.dart';
import '../../../core/models/media_item.dart';
import '../../../core/services/discovery_service.dart';
import '../../../core/services/hive_service.dart';
import '../../../core/widgets/media_deck.dart';
import '../../../core/widgets/shimmer_card.dart';
import '../../../core/widgets/state_message.dart';
import '../../../core/widgets/underline_tabs.dart';
import '../../onboarding/providers/onboarding_provider.dart';
import '../providers/swipe_provider.dart';
import 'auth_gate_sheet.dart';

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
      ref.read(swipeDeckProvider.notifier).loadDeck();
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
        CardSwiperDirection.bottom => SwipeAction.heart,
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

  void _changeMood() {
    // Start the picker fresh; the saved profile is kept until it is completed.
    ref.invalidate(onboardingProvider);
    context.push('/onboarding/mood');
  }

  String _moodLabel() {
    final labels = HiveService.getProfile()
        .selectedMoodIds
        .map((id) => kGenreLabels[int.tryParse(id)])
        .whereType<String>()
        .toList();
    if (labels.isEmpty) return 'Mood';
    return labels.length == 1
        ? labels.first
        : '${labels.first} +${labels.length - 1}';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(swipeDeckProvider);
    final notifier = ref.read(swipeDeckProvider.notifier);

    ref.listen<SwipeDeckState>(swipeDeckProvider, (prev, next) {
      if (next.hasReachedSwipeGate && !(prev?.hasReachedSwipeGate ?? false)) {
        _showAuthGate();
      }
    });

    final header = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11),
      child: Row(
        children: [
          UnderlineTabs<MediaFilter>(
            options: const {
              MediaFilter.both: 'All',
              MediaFilter.moviesOnly: 'Movies',
              MediaFilter.tvOnly: 'TV shows',
            },
            selected: state.filter,
            onChanged: (filter) {
              if (filter != state.filter) notifier.setFilter(filter);
            },
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: Tooltip(
                message: 'Change mood',
                child: TextButton.icon(
                  onPressed: _changeMood,
                  style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8)),
                  icon: const Icon(LucideIcons.slidersHorizontal, size: 20),
                  label: Text(_moodLabel(),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    if (!state.isLoading && state.error == null && state.deck.isNotEmpty) {
      return Scaffold(
        body: MediaDeck(
          header: header,
          items: state.deck,
          allDirections: true,
          hint: _showHint
              ? 'Swipe right to save, left to skip, up if you have seen it. Tap for details.'
              : null,
          onSwipe: _onSwipe,
          onUndo: (item, direction) =>
              notifier.onUndo(item, _actionFor(direction)),
          end: StateMessage(
            title: 'That is a wrap',
            message:
                'You have been through everything for this mood. Look for more, or tap the mood at the top to change it.',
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
                  : state.error != null
                      ? StateMessage(
                          title: 'Films did not load',
                          message: 'Check your connection and try again.',
                          actionLabel: 'Try again',
                          onAction: notifier.loadDeck,
                        )
                      : StateMessage(
                          title: 'No films to show',
                          message:
                              'Check your connection, or pick a different mood at the top.',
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
