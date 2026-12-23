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
import '../../../core/widgets/cinema_surface.dart';
import '../../../core/widgets/media_deck.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/shimmer_card.dart';
import '../../../core/widgets/state_message.dart';
import '../../onboarding/providers/onboarding_provider.dart';
import '../providers/swipe_provider.dart';
import 'auth_gate_sheet.dart';
import 'mood_sheet.dart';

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

  Future<void> _changeMood() async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const MoodSheet(),
    );
    if (changed != true || !mounted) return;
    // The full picker on Profile starts from the saved mood.
    ref.invalidate(onboardingProvider);
    ref.read(swipeDeckProvider.notifier).loadDeck();
    ref.read(gemsRefreshProvider.notifier).state++;
  }

  void _pickTogether() => context.push('/together');

  String _moodLabel() {
    final labels = HiveService.getProfile()
        .selectedMoodIds
        .map((id) => kGenreLabels[int.tryParse(id)])
        .whereType<String>()
        .toList();
    if (HiveService.tonightFilterActive) labels.add('Tonight');
    if (labels.isEmpty) return 'Mood';
    return labels.length == 1
        ? labels.first
        : '${labels.first} +${labels.length - 1}';
  }

  @override
  Widget build(BuildContext context) {
    // Only what this screen shows: the swipe count changes on every swipe.
    ref.watch(swipeDeckProvider
        .select((s) => (s.deck, s.isLoading, s.error, s.filter)));
    final state = ref.read(swipeDeckProvider);
    final notifier = ref.read(swipeDeckProvider.notifier);

    ref.listen<SwipeDeckState>(swipeDeckProvider, (prev, next) {
      if (next.hasReachedSwipeGate && !(prev?.hasReachedSwipeGate ?? false)) {
        _showAuthGate();
      }
    });

    final mood = _moodLabel();
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(
          AppTheme.gutter, 4, AppTheme.gutter, 0),
      child: Row(
        children: [
          SizedBox(
            // Narrower, or the longest mood is cut beside the two buttons.
            width: MediaQuery.sizeOf(context).width < 460 ? 156 : 184,
            child: SlidingSegmentedPill<MediaFilter>(
              items: const [
                (MediaFilter.both, 'All'),
                (MediaFilter.moviesOnly, 'Movies'),
                (MediaFilter.tvOnly, 'TV'),
              ],
              selected: state.filter,
              onSelected: (filter) {
                if (filter != state.filter) notifier.setFilter(filter);
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: Semantics(
                button: true,
                label: mood == 'Mood' ? 'Change mood' : 'Change mood, $mood',
                onTap: _changeMood,
                excludeSemantics: true,
                child: Tooltip(
                  message: 'Change mood',
                  child: BouncyTap(
                    onTap: _changeMood,
                    haptic: TapHaptic.selection,
                    child: Container(
                      height: 48,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: AppTheme.bgElevated,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: AppTheme.lineStrong),
                      ),
                      child: Center(
                        widthFactor: 1,
                        child: Text(
                          mood,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.text(13, weight: 600),
                        ),
                      ),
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
    );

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
          end: StateMessage(
            title: 'That is a wrap',
            message:
                'You have been through everything for this mood. Look for more, or tap the mood at the top to change it or its filters.',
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
                              'Check your connection, or change the mood and filters at the top.',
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
