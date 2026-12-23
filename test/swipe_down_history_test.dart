import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/services/supabase_auth_service.dart';
import 'package:pickd/features/profile/screens/swipe_history_screen.dart';
import 'package:pickd/features/watchlist/providers/watchlist_provider.dart';

/// Older versions saved a title on a swipe down, as the action "heart". Those
/// entries still count as saved and can still be undone.
void main() {
  setUpAll(() async {
    Hive.registerAdapter(UserProfileModelAdapter());
    await Hive.openBox<UserProfileModel>('userProfile', bytes: Uint8List(0));
    for (final name in ['swipeHistoryV2', 'recentSearches', 'appPrefs']) {
      await Hive.openBox<String>(name, bytes: Uint8List(0));
    }
  });
  tearDownAll(Hive.close);

  testWidgets('an old swipe-down entry shows as saved and can be undone',
      (tester) async {
    await HiveService.addToSwipeHistory(
        MediaItem.movie(MovieModel(
          id: 1,
          title: 'Old Film',
          overview: '',
          voteAverage: 7,
          popularity: 1,
          genreIds: const [18],
        )),
        'heart');
    final container = ProviderContainer(
        overrides: [currentUserProvider.overrideWithValue(null)]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
          theme: AppTheme.theme, home: const SwipeHistoryScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('SAVED'), findsOneWidget);
    expect(container.read(watchlistProvider).map((m) => m.id), [1]);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(HiveService.getSwipeHistoryList(), isEmpty);
    expect(container.read(watchlistProvider), isEmpty);
  });
}
