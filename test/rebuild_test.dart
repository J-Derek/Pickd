import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/discovery_service.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/services/supabase_auth_service.dart';
import 'package:pickd/core/widgets/media_deck.dart';
import 'package:pickd/core/widgets/poster.dart';
import 'package:pickd/features/profile/screens/profile_screen.dart';
import 'package:pickd/features/swipe/providers/swipe_provider.dart';
import 'package:pickd/features/swipe/screens/swipe_screen.dart';

// No poster paths, so nothing is loaded from the network.
MediaItem _film(int id) => MediaItem.movie(MovieModel(
      id: id,
      title: 'Film $id',
      overview: '',
      voteAverage: 7,
      popularity: 0,
      genreIds: const [18],
      releaseDate: '2020-01-01',
    ));

/// A deck without posters that is there at once.
class _Deck extends SwipeDeckNotifier {
  _Deck(super.ref);

  @override
  Future<void> loadDeck({bool gemsMode = false, MediaFilter? filter}) async {
    state = state.copyWith(deck: [for (var i = 1; i <= 20; i++) _film(i)]);
  }
}

void main() {
  setUpAll(() => Hive.registerAdapter(UserProfileModelAdapter()));
  setUp(() async {
    // In memory, as file writes never finish inside a widget test.
    await Hive.openBox<UserProfileModel>('userProfile', bytes: Uint8List(0));
    for (final box in ['swipeHistoryV2', 'recentSearches', 'appPrefs']) {
      await Hive.openBox<String>(box, bytes: Uint8List(0));
    }
  });
  tearDown(Hive.close);

  Widget app(Widget home) => ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(null),
          swipeDeckProvider.overrideWith((ref) => _Deck(ref)),
        ],
        child: MaterialApp(theme: AppTheme.theme, home: home),
      );

  /// How often a [T] is rebuilt while [action] runs.
  Future<int> rebuilds<T>(
      WidgetTester tester, Future<void> Function() action) async {
    var count = 0;
    debugOnRebuildDirtyWidget = (element, _) {
      if (element.widget is T) count++;
    };
    await action();
    await tester.pumpAndSettle();
    debugOnRebuildDirtyWidget = null;
    return count;
  }

  testWidgets('a swipe does not rebuild the Discover screen and header',
      (tester) async {
    await tester.pumpWidget(app(const SwipeScreen()));
    await tester.pumpAndSettle();

    final count = await rebuilds<SwipeScreen>(
        tester, () => tester.tap(find.bySemanticsLabel('Skip')));

    expect(HiveService.getSwipedKeys(), hasLength(1));
    expect(count, 0);
    // Undo still finds the card.
    await tester.tap(find.bySemanticsLabel('Undo'));
    await tester.pumpAndSettle();
    expect(HiveService.getSwipedKeys(), isEmpty);
  });

  testWidgets('Profile rebuilds once per swipe and shows the new count',
      (tester) async {
    await tester.pumpWidget(app(const ProfileScreen()));
    await tester.pumpAndSettle();
    final notifier = ProviderScope.containerOf(
            tester.element(find.byType(ProfileScreen)))
        .read(swipeDeckProvider.notifier);

    // A deck change that alters nothing Profile shows.
    expect(
        await rebuilds<ProfileScreen>(
            tester, () async => notifier.resetSwipeGate()),
        0);

    final count = await rebuilds<ProfileScreen>(
        tester, () => notifier.onSwiped(_film(1), SwipeAction.skip));

    expect(count, 1);
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('dragging a card does not rebuild its posters', (tester) async {
    tester.view.physicalSize = const Size(360, 806);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(
            body: MediaDeck(
          header: const SizedBox(height: 48),
          items: [for (var i = 1; i <= 5; i++) _film(i)],
          onSwipe: (_, __) {},
          onUndo: (_, __) {},
          end: const Text('end'),
        ))));
    await tester.pumpAndSettle();

    final gesture = await tester.startGesture(const Offset(180, 350));
    await gesture.moveBy(const Offset(30, 0));
    await tester.pump();
    var rebuilt = 0;
    debugOnRebuildDirtyWidget = (element, _) {
      if (element.widget is Poster) rebuilt++;
    };
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(4, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    debugOnRebuildDirtyWidget = null;
    await gesture.up();
    await tester.pumpAndSettle();

    expect(rebuilt, 0);
  });
}
