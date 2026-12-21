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
import 'package:pickd/features/swipe/providers/swipe_provider.dart';
import 'package:pickd/features/swipe/screens/swipe_screen.dart';

/// A deck without posters, so nothing is loaded from the network.
class _Deck extends SwipeDeckNotifier {
  _Deck(super.ref);

  @override
  Future<void> loadDeck({bool gemsMode = false, MediaFilter? filter}) async {
    state = state.copyWith(isLoading: false, deck: [
      for (var i = 1; i <= 20; i++)
        MediaItem.movie(MovieModel(
          id: i, title: 'Movie $i', overview: '', voteAverage: 7,
          popularity: 0, genreIds: const [18], releaseDate: '2020-01-01',
        )),
    ]);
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

  int swiped() => HiveService.getSwipedKeys().length;

  /// Drags in small steps over several frames, as a finger does.
  Future<void> drag(WidgetTester tester) => tester.timedDragFrom(
      tester.getCenter(find.byType(MediaDeck)),
      const Offset(260, 0),
      const Duration(milliseconds: 150));

  /// Opens Discover as a guest and swipes until the prompt shows.
  Future<void> reachPrompt(WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentUserProvider.overrideWithValue(null),
        swipeDeckProvider.overrideWith((ref) => _Deck(ref)),
      ],
      child: MaterialApp(theme: AppTheme.theme, home: const SwipeScreen()),
    ));
    await tester.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      await drag(tester);
      await tester.pumpAndSettle();
    }
    expect(swiped(), 5);
  }

  testWidgets('swipes after the guest prompt count', (tester) async {
    await reachPrompt(tester);
    await tester.tap(find.text('Keep swiping as a guest'));
    await tester.pumpAndSettle();
    for (var count = 6; count <= 8; count++) {
      await drag(tester);
      await tester.pumpAndSettle();
      expect(swiped(), count);
    }
  });

  for (final ms in [0, 50, 150, 250]) {
    testWidgets('a swipe $ms ms into the closing prompt counts',
        (tester) async {
      await reachPrompt(tester);
      await tester.tap(find.text('Keep swiping as a guest'));
      await tester.pump();
      await tester.pump(Duration(milliseconds: ms));
      await drag(tester);
      await tester.pumpAndSettle();
      expect(swiped(), 6);
    });
  }
}
