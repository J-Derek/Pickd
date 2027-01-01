import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/services/discovery_service.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/services/supabase_auth_service.dart';
import 'package:pickd/core/services/supabase_db_service.dart';
import 'package:pickd/features/profile/screens/profile_screen.dart';
import 'package:pickd/features/profile/services/account_deletion.dart';
import 'package:pickd/features/swipe/providers/swipe_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/fake_account.dart';

/// Delete my account: the server first, then nothing is left on the phone.
void main() {
  setUpAll(() => Hive.registerAdapter(UserProfileModelAdapter()));
  setUp(() async {
    // In memory, as file writes never finish inside a widget test.
    await Hive.openBox<UserProfileModel>('userProfile', bytes: Uint8List(0));
    for (final box in [
      'swipeHistoryV2',
      'recentSearches',
      'appPrefs',
      'pastMatches',
    ]) {
      await Hive.openBox<String>(box, bytes: Uint8List(0));
    }
  });
  tearDown(Hive.close);

  Box<String> box(String name) => Hive.box<String>(name);

  Future<void> fill() async {
    await HiveService.saveProfile(UserProfileModel(
        onboardingComplete: true,
        selectedMoodIds: ['18'],
        tasteSeedMovieIds: [1],
        totalSwipeCount: 4));
    await box('swipeHistoryV2').put(
        'movie_1',
        jsonEncode({
          'id': 1,
          'mediaType': 'movie',
          'action': 'watched',
          'rating': 8,
          'pendingSync': true,
          'timestamp': '2026-01-01T00:00:00',
        }));
    await HiveService.addRecentSearch('heat');
    await HiveService.setTasteResetAt(null, DateTime(2026));
    await HiveService.setTasteResetAt('a', DateTime(2026));
    await HiveService.setTasteResetAt('someone-else', DateTime(2026));
    await HiveService.setStreamingProviderIds([8]);
    await HiveService.setWatchRegion('KE');
    await HiveService.setShortRuntimeOnly(true);
    await HiveService.setBetaUpdates(true);
    await HiveService.setLastRoom('ABCD', 'peer');
    await HiveService.setRoomProgress({'index': 2});
    await box('pastMatches').put('rooms', '[]');
  }

  void expectNothingLeft() {
    expect(box('swipeHistoryV2'), isEmpty);
    expect(box('recentSearches'), isEmpty);
    expect(box('appPrefs'), isEmpty);
    expect(box('pastMatches'), isEmpty);
    // Reading the profile writes a blank one.
    final profile = HiveService.getProfile();
    expect(profile.onboardingComplete, isFalse);
    expect(profile.selectedMoodIds, isEmpty);
    expect(profile.tasteSeedMovieIds, isEmpty);
    expect(profile.totalSwipeCount, 0);
  }

  void expectUntouched() {
    expect(box('swipeHistoryV2'), hasLength(1));
    expect(box('recentSearches'), hasLength(1));
    expect(box('pastMatches'), hasLength(1));
    expect(HiveService.getTasteResetAt('a'), isNotNull);
    expect(HiveService.getProfile().onboardingComplete, isTrue);
  }

  group('with a real client and a server on this computer', () {
    late List<String> requests;

    /// A client signed in as `a`, against a server that answers [rpc] to the
    /// delete and [logout] to the sign-out. No server means no connection.
    Future<(SupabaseClient, ProviderContainer)> signedIn(
        {int rpc = 204, int logout = 204, bool offline = false}) async {
      // Widget tests answer every request themselves; these are for real.
      final overrides = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = overrides);
      requests = [];
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        await request.drain<void>();
        requests.add(request.uri.path);
        final status = request.uri.path.endsWith('/logout') ? logout : rpc;
        request.response.statusCode = status;
        if (status >= 400) {
          request.response.headers.contentType = ContentType.json;
          request.response.write(jsonEncode(
              {'code': 'PGRST202', 'message': 'Could not find the function'}));
        }
        await request.response.close();
      });
      final port = server.port;
      if (offline) {
        await server.close(force: true);
      } else {
        addTearDown(() => server.close(force: true));
      }
      final client = SupabaseClient('http://127.0.0.1:$port', 'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false));
      addTearDown(client.dispose);
      String part(Map<String, dynamic> json) =>
          base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
      await client.auth.recoverSession(jsonEncode({
        'access_token':
            '${part({'alg': 'HS256'})}.${part({'exp': 4102444800})}.x',
        'refresh_token': 'r',
        'token_type': 'bearer',
        'expires_in': 3600,
        'user': fakeUser('a').toJson(),
      }));
      expect(client.auth.currentSession, isNotNull);
      final app = ProviderContainer(overrides: [
        supabaseClientProvider.overrideWithValue(client),
        supabaseDbServiceProvider.overrideWithValue(SupabaseDbService(client)),
      ]);
      addTearDown(app.dispose);
      return (client, app);
    }

    test('deletes on the server first, then signs out and clears', () async {
      await fill();
      final (client, app) = await signedIn();

      expect(await deleteAccount(app), isTrue);
      expect(requests, ['/rest/v1/rpc/delete_my_account', '/auth/v1/logout']);
      expect(client.auth.currentSession, isNull);
      expectNothingLeft();
    });

    for (final (name, rpc, offline) in [
      ('the function is missing', 404, false),
      ('there is no connection', 204, true),
    ]) {
      test('clears nothing when $name', () async {
        await fill();
        final (client, app) = await signedIn(rpc: rpc, offline: offline);

        expect(await deleteAccount(app), isFalse);
        expect(client.auth.currentSession, isNotNull);
        expect(requests, isNot(contains('/auth/v1/logout')));
        expectUntouched();
      });
    }

    test('still clears when the sign-out request fails', () async {
      await fill();
      final (client, app) = await signedIn(logout: 500);

      expect(await deleteAccount(app), isTrue);
      expect(client.auth.currentSession, isNull);
      expectNothingLeft();
    });
  });

  group('in Profile', () {
    late _Auth auth;
    late _Db db;
    late GoRouter router;
    late List<String> built;

    Future<void> open(WidgetTester tester,
        {User? user, bool serverUser = true, bool offline = false}) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await fill();
      db = _Db(offline);
      final who = ValueNotifier<User?>(user);
      auth = _Auth(serverUser, () => who.value = null);
      built = [];
      Widget page(String path) {
        built.add(path);
        return Scaffold(body: Text('page $path'));
      }

      router = GoRouter(initialLocation: '/profile', routes: [
        GoRoute(path: '/', builder: (_, __) => page('/')),
        GoRoute(
            path: '/onboarding/mood',
            builder: (_, __) => page('/onboarding/mood')),
        GoRoute(
          path: '/profile',
          // Like the app, a new account rebuilds the screen from scratch.
          builder: (_, __) => ValueListenableBuilder<User?>(
            valueListenable: who,
            builder: (_, value, __) => KeyedSubtree(
              key: ValueKey(value?.id),
              child: const ProfileScreen(),
            ),
          ),
        ),
      ]);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(user),
          authServiceProvider.overrideWithValue(auth),
          supabaseDbServiceProvider.overrideWithValue(db),
          swipeDeckProvider.overrideWith((ref) => _Quiet(ref)),
        ],
        child: MaterialApp.router(theme: AppTheme.theme, routerConfig: router),
      ));
      await tester.pumpAndSettle();
    }

    bool canDelete(WidgetTester tester) =>
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Delete'))
            .onPressed !=
        null;

    Future<void> ask(WidgetTester tester, String row, String word) async {
      await tester.tap(find.text(row));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), word);
      await tester.pump();
    }

    final anonymous =
        User.fromJson({...fakeUser('a').toJson(), 'is_anonymous': true});

    for (final (name, row, user, serverUser) in [
      ('an account', 'Delete my account', fakeUser('a'), true),
      ('a guest', 'Delete my data', anonymous, true),
      ('a guest the server never knew', 'Delete my data', null, false),
    ]) {
      testWidgets('$name ends at the mood choice with nothing left',
          (tester) async {
        await open(tester, user: user, serverUser: serverUser);
        await ask(tester, row, 'DELETE');
        await tester.tap(find.widgetWithText(TextButton, 'Delete'));
        await tester.pumpAndSettle();

        expect(db.deletes, serverUser ? 1 : 0);
        expect(auth.signOuts, 1);
        expect(find.text('page /onboarding/mood'), findsOneWidget);
        // The start screen would sign in a new anonymous user.
        expect(built, isNot(contains('/')));
        expect(find.byType(AlertDialog), findsNothing);
        expectNothingLeft();
      });
    }

    testWidgets('offline, says so, clears nothing and can try again',
        (tester) async {
      await open(tester, user: fakeUser('a'), offline: true);
      await ask(tester, 'Delete my account', 'DELETE');
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Could not delete'), findsOneWidget);
      expect(canDelete(tester), isTrue);
      expect(auth.signOuts, 0);
      expect(built, isEmpty);
      expectUntouched();
    });

    testWidgets('a wrong word does not delete, and Cancel leaves it all',
        (tester) async {
      await open(tester, user: fakeUser('a'));
      for (final word in ['', 'delete', 'DELET']) {
        if (word.isEmpty) {
          await ask(tester, 'Delete my account', word);
        } else {
          await tester.enterText(find.byType(TextField), word);
          await tester.pump();
        }
        expect(canDelete(tester), isFalse, reason: word);
      }
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(db.deletes, 0);
      expectUntouched();
    });
  });
}

class _Auth implements SupabaseAuthService {
  _Auth(this.hasServerUser, this.onSignOut);

  @override
  final bool hasServerUser;
  final void Function() onSignOut;
  int signOuts = 0;

  @override
  Future<void> signOutThisPhone() async {
    signOuts++;
    onSignOut();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Db extends FakeAccountDb {
  _Db(this.offline) : super([]);

  final bool offline;
  int deletes = 0;

  @override
  Future<void> deleteMyAccount() async {
    if (offline) throw const SocketException('offline');
    deletes++;
  }

  @override
  Future<Map<String, dynamic>?> getProfileDetails(String userId) async => null;
}

class _Quiet extends SwipeDeckNotifier {
  _Quiet(super.ref);

  @override
  Future<void> loadDeck({bool? gems, MediaFilter? filter}) async {}
}
