import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/discovery_service.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/services/supabase_auth_service.dart';
import 'package:pickd/core/services/supabase_db_service.dart';
import 'package:pickd/core/services/tmdb_service.dart';
import 'package:pickd/features/gems/screens/gems_screen.dart';
import 'package:pickd/features/swipe/providers/swipe_provider.dart';

import 'support/fake_account.dart';
import 'support/fake_tmdb.dart';

/// The signed-in account's lists shape the picks until Reset.
void main() {
  final catalog = FakeCatalog.generate();
  late FakeTmdbAdapter tmdb;

  setUpAll(() => Hive.registerAdapter(UserProfileModelAdapter()));
  setUp(() async {
    // In memory, as file writes never finish inside a widget test.
    await Hive.openBox<UserProfileModel>('userProfile', bytes: Uint8List(0));
    for (final box in ['swipeHistoryV2', 'recentSearches', 'appPrefs']) {
      await Hive.openBox<String>(box, bytes: Uint8List(0));
    }
    DiscoveryService.clearCache();
    tmdb = FakeTmdbAdapter(catalog);
    TmdbService.useClient(Dio()..httpClientAdapter = tmdb);
  });
  tearDown(Hive.close);

  /// Whether the last deck was built from [movieId] in the account's lists.
  bool learnedFrom(int movieId) =>
      tmdb.calls.contains('/movie/$movieId/recommendations');

  /// A fresh container stands for the app after a restart.
  ProviderContainer app(FakeAccountDb db, {String user = 'a'}) {
    final container = ProviderContainer(overrides: [
      currentUserProvider.overrideWithValue(fakeUser(user)),
      supabaseDbServiceProvider.overrideWithValue(db),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  final past = DateTime.now().subtract(const Duration(days: 1));
  final later = DateTime.now().add(const Duration(days: 1));

  group('Hidden gems', () {
    Future<void> openGems(WidgetTester tester, ProviderContainer container) async {
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.theme, home: const GemsScreen()),
      ));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tmdb.calls, isNotEmpty);
    }

    testWidgets('learn from the account', (tester) async {
      final db = FakeAccountDb([FakeAccountDb.row(7, past)]);
      await openGems(tester, app(db));
      expect(learnedFrom(7), isTrue);
      expect(db.watchlistReads, 1);
    });

    testWidgets('stop learning from the account after Reset', (tester) async {
      final container = app(FakeAccountDb([FakeAccountDb.row(7, past)]));
      container.read(swipeDeckProvider.notifier).forgetAccountTaste();
      await openGems(tester, container);
      expect(learnedFrom(7), isFalse);
    });
  });

  group('Reset recommendations', () {
    test('lasts after a restart, and later saves count again', () async {
      final db = FakeAccountDb([FakeAccountDb.row(7, past)]);
      app(db).read(swipeDeckProvider.notifier).forgetAccountTaste();

      await app(db).read(swipeDeckProvider.notifier).loadDeck();
      expect(learnedFrom(7), isFalse);

      db.watchlist.add(FakeAccountDb.row(8, later));
      await app(db).read(swipeDeckProvider.notifier).loadDeck();
      expect(learnedFrom(8), isTrue);
      expect(learnedFrom(7), isFalse);
    });

    test('leaves another account on this phone alone', () async {
      final db = FakeAccountDb([FakeAccountDb.row(7, past)]);
      app(db).read(swipeDeckProvider.notifier).forgetAccountTaste();
      await app(db, user: 'b').read(swipeDeckProvider.notifier).loadDeck();
      expect(learnedFrom(7), isTrue);
    });

    test('is forgotten on sign-out', () async {
      final db = FakeAccountDb([FakeAccountDb.row(7, past)]);
      app(db).read(swipeDeckProvider.notifier).forgetAccountTaste();
      await HiveService.clearAllUserData();
      await app(db).read(swipeDeckProvider.notifier).loadDeck();
      expect(learnedFrom(7), isTrue);
    });
  });
}
