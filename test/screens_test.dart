import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/services/supabase_auth_service.dart';
import 'package:pickd/features/auth/screens/auth_screen.dart';
import 'package:pickd/features/auth/screens/reset_password_screen.dart';
import 'package:pickd/features/onboarding/screens/mood_selection_screen.dart';
import 'package:pickd/features/onboarding/screens/taste_profile_screen.dart';
import 'package:pickd/features/profile/screens/profile_screen.dart';
import 'package:pickd/features/profile/screens/profile_sheets.dart';
import 'package:pickd/features/profile/screens/swipe_history_screen.dart';
import 'package:pickd/features/search/screens/search_screen.dart';
import 'package:pickd/features/swipe/screens/auth_gate_sheet.dart';
import 'package:pickd/features/swipe/screens/filters_sheet.dart';
import 'package:pickd/features/watchlist/screens/watchlist_screen.dart';

/// Opens each screen as a guest without a connection, on three phone widths at
/// two text sizes, and checks that nothing overflows or throws.
void main() {
  late Directory dir;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('pickd_screens');
    Hive.init(dir.path);
    Hive.registerAdapter(UserProfileModelAdapter());
    await HiveService.openBoxes();
    await Hive.box<UserProfileModel>('userProfile')
        .put('profile', UserProfileModel());
  });
  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  final screens = <String, (Widget, String)>{
    'mood': (const MoodSelectionScreen(), 'What are you in the mood for?'),
    'taste': (const TasteProfileScreen(), 'Pick 3 you already love'),
    'watchlist': (const WatchlistScreen(), 'Nothing saved yet'),
    'search': (const SearchScreen(), 'Trending this week'),
    'profile': (const ProfileScreen(), 'Keep your watchlist safe'),
    'history': (const SwipeHistoryScreen(), 'No swipes yet'),
    'auth': (const AuthScreen(), 'Create your account'),
    'reset': (const ResetPasswordScreen(), 'Choose a new password'),
    'edit profile': (const Scaffold(body: EditProfileSheet()), 'Edit profile'),
    'change password': (
      const Scaffold(body: ChangePasswordSheet()),
      'New password again'
    ),
    'filters sheet': (const Scaffold(body: FiltersSheet()), 'Filters'),
    'guest prompt': (
      const Scaffold(body: AuthGateSheet()),
      'Keep swiping as a guest'
    ),
  };

  for (final (size, scale) in [
    for (final width in [320.0, 360.0, 412.0])
      for (final scale in [1.0, 1.3]) (Size(width, 640), scale)
  ]) {
    for (final MapEntry(key: name, value: (screen, text)) in screens.entries) {
      testWidgets('$name screen, $size at ${scale}x', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await tester.pumpWidget(ProviderScope(
          overrides: [currentUserProvider.overrideWithValue(null)],
          child: MaterialApp.router(
            theme: AppTheme.theme,
            routerConfig: GoRouter(
                routes: [GoRoute(path: '/', builder: (_, __) => screen)]),
          ),
        ));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));

        expect(find.text(text), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('the Filters panel saves the mood and keeps the favorites',
      (tester) async {
    final profile = HiveService.getProfile()
      ..selectedMoodIds = ['28']
      ..tasteSeedMovieIds = [1, 2, 3];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.theme,
      home: const Scaffold(body: FiltersSheet()),
    ));
    await tester.tap(find.text('Action'));
    await tester.tap(find.text('Adventure'));
    await tester.pump();
    await tester.runAsync(() => tester.tap(find.text('Apply')));
    await tester.pump(const Duration(seconds: 1));
    expect(profile.selectedMoodIds, ['12']);
    expect(profile.tasteSeedMovieIds, [1, 2, 3]);
  });

  testWidgets('how to use sheet renders guide items and dismiss button',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.theme,
      home: const Scaffold(body: HowToUseSheet()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('How Pickd works'), findsOneWidget);
    expect(find.text('Save (swipe right)'), findsOneWidget);
    expect(find.text('Skip (swipe left)'), findsOneWidget);
    expect(find.text('Seen it'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(find.text('Moods & filters'), findsOneWidget);
    expect(find.text('Hidden Gems & Reset'), findsOneWidget);
    expect(find.text('Got it'), findsOneWidget);
  });
}
