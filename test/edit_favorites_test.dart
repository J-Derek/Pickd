import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/services/supabase_auth_service.dart';
import 'package:pickd/core/services/tmdb_service.dart';
import 'package:pickd/core/widgets/poster.dart';
import 'package:pickd/features/onboarding/screens/mood_selection_screen.dart';
import 'package:pickd/features/onboarding/screens/taste_profile_screen.dart';
import 'package:pickd/features/profile/screens/profile_screen.dart';

import 'support/fake_tmdb.dart';

/// "Edit" beside YOUR TOP 3 changes the favourites and nothing else.
void main() {
  setUpAll(() async {
    Hive.registerAdapter(UserProfileModelAdapter());
    // Boxes in memory: a write to disk would never finish in a widget test.
    await Hive.openBox<UserProfileModel>('userProfile', bytes: Uint8List(0));
    for (final name in ['swipeHistoryV2', 'recentSearches', 'appPrefs']) {
      await Hive.openBox<String>(name, bytes: Uint8List(0));
    }
    TmdbService.useClient(Dio(BaseOptions(baseUrl: 'https://tmdb.test'))
      ..httpClientAdapter = FakeTmdbAdapter(FakeCatalog.generate()));
  });
  tearDownAll(Hive.close);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  testWidgets('Edit changes the favourites and keeps the rest', (tester) async {
    await Hive.box<UserProfileModel>('userProfile').put(
        'profile',
        UserProfileModel(
          onboardingComplete: true,
          selectedMoodIds: ['18'],
          tasteSeedMovieIds: [1, 2, 3],
          // TMDB has no answer for this show: it must survive a save.
          tasteSeedTvIds: [999],
          totalSwipeCount: 7,
        ));
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(initialLocation: '/profile', routes: [
      GoRoute(path: '/profile', builder: (_, __) => const ProfileScreen()),
      GoRoute(
          path: '/onboarding/mood',
          builder: (_, __) => const MoodSelectionScreen()),
      GoRoute(
          path: '/onboarding/taste',
          builder: (_, s) => TasteProfileScreen(isEditing: s.extra == true)),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [currentUserProvider.overrideWithValue(null)],
      child: MaterialApp.router(theme: AppTheme.theme, routerConfig: router),
    ));
    await settle(tester);

    await tester.tap(find.text('Edit'));
    await settle(tester);
    expect(find.text('Pick 3 you already love'), findsOneWidget);
    for (final id in [1, 2, 3]) {
      expect(find.bySemanticsLabel('Remove Film $id'), findsOneWidget);
    }

    // Going back changes nothing.
    await tester.tap(find.bySemanticsLabel('Remove Film 2'));
    await tester.pump();
    await tester.tap(find.byTooltip('Back'));
    await settle(tester);
    expect(find.text('YOUR TOP 3'), findsOneWidget);
    expect(HiveService.getProfile().tasteSeedMovieIds, [1, 2, 3]);

    await tester.tap(find.text('Edit'));
    await settle(tester);
    expect(find.bySemanticsLabel('Remove Film 2'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Remove Film 1'));
    await tester.pump();
    await tester.tap(find.text('Save').last);
    await settle(tester);

    final profile = HiveService.getProfile();
    expect(find.text('YOUR TOP 3'), findsOneWidget);
    expect(profile.tasteSeedMovieIds, [2, 3]);
    expect(profile.tasteSeedTvIds, [999]);
    expect(profile.selectedMoodIds, ['18']);
    expect(profile.totalSwipeCount, 7);
    expect([
      for (final poster in tester.widgetList<Poster>(find.byType(Poster)))
        poster.item.id,
    ], [2, 3]);
  });
}
