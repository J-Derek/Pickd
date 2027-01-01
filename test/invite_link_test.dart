import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive/hive.dart';
import 'package:pickd/app.dart';
import 'package:pickd/core/config/env.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/invite_link.dart';
import 'package:pickd/core/services/supabase_db_service.dart';
import 'package:pickd/core/services/tmdb_service.dart';
import 'package:pickd/core/services/together_room_service.dart';
import 'package:pickd/features/together/screens/together_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/fake_account.dart';
import 'support/fake_room.dart';
import 'support/fake_tmdb.dart';

const _invite = 'io.supabase.pickd://join#5VVA';
const _other = 'io.supabase.pickd://join#abcd';

class _NoStorage extends GotrueAsyncStorage {
  @override
  Future<String?> getItem({required String key}) async => null;
  @override
  Future<void> removeItem({required String key}) async {}
  @override
  Future<void> setItem({required String key, required String value}) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('links', () {
    Uri u(String s) => Uri.parse(s);

    test('a valid code in any letter case, and nothing else', () {
      expect(inviteCode(u(_invite)), '5VVA');
      expect(inviteCode(u(_other)), 'ABCD');
      for (final bad in [
        'io.supabase.pickd://join',
        'io.supabase.pickd://join#5VV',
        'io.supabase.pickd://join#5VVAA',
        'io.supabase.pickd://join#0OIL',
        'io.supabase.pickd://join?code=5VVA',
        'io.supabase.pickd://reset-password#5VVA',
        'https://example.com/join#5VVA', // no site is set
        'pickd://join#5VVA',
        '/',
      ]) {
        expect(inviteCode(u(bad), host: ''), isNull, reason: bad);
      }
    });

    test('the site\'s link counts only when a site is set', () {
      const host = 'example.com';
      expect(
          inviteCode(u('https://example.com/join#5vva'), host: host), '5VVA');
      expect(
          inviteCode(u('https://example.com/join/#5VVA'), host: host), '5VVA');
      for (final bad in [
        'http://example.com/join#5VVA',
        'https://example.org/join#5VVA',
        'https://example.com/other#5VVA',
      ]) {
        expect(inviteCode(u(bad), host: host), isNull, reason: bad);
      }
      expect(inviteText('5VVA', host: host),
          'Pick a film with me on Pickd: https://example.com/join#5VVA (room 5VVA).');
    });

    test('without a site the invite reads as before', () {
      expect(
          inviteText('5VVA', host: ''),
          'Pick a film with me on Pickd. Open Pick together and join room '
          '5VVA.');
    });

    test('a password-reset link is never an invite', () {
      for (final link in [
        'io.supabase.pickd://reset-password#access_token=x&type=recovery',
        'io.supabase.pickd://reset-password?code=abc',
      ]) {
        expect(isInviteLink(u(link), host: 'example.com'), isFalse);
      }
      // And an invite carries none of what marks a sign-in link.
      final sent = u(_invite);
      for (final key in ['access_token', 'code', 'error', 'error_code']) {
        expect(sent.queryParameters, isNot(contains(key)));
        expect(Uri.splitQueryString(sent.fragment), isNot(contains(key)));
      }
    });

    test('the web page accepts the same codes as the app', () {
      final page = File('web-invite/join/index.html').readAsStringSync();
      final pattern = RegExp(r'var valid = /(.+)/\.test').firstMatch(page)![1]!;
      final valid = RegExp(pattern);
      for (final c in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-<'.split('')) {
        expect(valid.hasMatch('AAA$c'), parseRoomCode('AAA$c') != null,
            reason: c);
      }
      expect(page, isNot(contains('innerHTML')));
      // The only address outside the page is where it is downloaded from.
      expect(RegExp(r'https?://[^"\s]+').allMatches(page).map((m) => m[0]),
          ['https://github.com/J-Derek/Pickd/releases']);
    });
  });

  group('opening', () {
    late FakeHub hub;

    setUpAll(() async {
      Hive.registerAdapter(UserProfileModelAdapter());
      await Supabase.initialize(
        url: 'https://project.test',
        publishableKey: 'test-key',
        authOptions: FlutterAuthClientOptions(
          detectSessionInUri: false,
          autoRefreshToken: false,
          localStorage: const EmptyLocalStorage(),
          pkceAsyncStorage: _NoStorage(),
        ),
      );
    });

    setUp(() async {
      // In memory, as file writes never finish inside a widget test.
      await Hive.openBox<UserProfileModel>('userProfile', bytes: Uint8List(0));
      for (final box in [
        'swipeHistoryV2',
        'recentSearches',
        'appPrefs',
        'pastMatches'
      ]) {
        await Hive.openBox<String>(box, bytes: Uint8List(0));
      }
      TmdbService.useClient(
          Dio()..httpClientAdapter = FakeTmdbAdapter(FakeCatalog(const [])));
      hub = FakeHub();
    });
    tearDown(Hive.close);

    String part(Map<String, dynamic> json) =>
        base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');

    /// Who the start screen finds on this phone.
    Future<void> session({required bool anonymous}) async {
      await Supabase.instance.client.auth.recoverSession(jsonEncode({
        'access_token':
            '${part({'alg': 'HS256'})}.${part({'exp': 4102444800})}.x',
        'refresh_token': 'r',
        'token_type': 'bearer',
        'expires_in': 3600,
        'user': {...fakeUser('a').toJson(), 'is_anonymous': anonymous},
      }));
    }

    Future<void> wait(WidgetTester tester, [int seconds = 2]) async {
      for (var i = 0; i < seconds * 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    /// Opens Pickd, from closed by [link] if one is given.
    Future<void> open(WidgetTester tester,
        {String? link, bool onboarded = true, bool withFilms = false}) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final profile = UserProfileModel(onboardingComplete: onboarded);
      await Hive.box<UserProfileModel>('userProfile').put('profile', profile);
      if (link != null) {
        tester.platformDispatcher.defaultRouteNameTestValue = link;
        addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
      }
      await tester.pumpWidget(ProviderScope(
        overrides: [
          roomChannelProvider.overrideWithValue(hub.connect),
          supabaseDbServiceProvider.overrideWithValue(FakeAccountDb([])),
          if (withFilms)
            roomDeckProvider.overrideWithValue((choices, watched,
                    {page = 1, onPage}) =>
                (shown) async => shown.isEmpty
                    ? [
                        MediaItem.movie(MovieModel(
                            id: 1,
                            title: 'Film 1',
                            overview: 'o',
                            voteAverage: 7,
                            popularity: 1,
                            genreIds: const [18]))
                      ]
                    : const []),
        ],
        child: const PickdApp(),
      ));
      await wait(tester);
    }

    /// A link Android hands to the running app.
    Future<void> deliver(WidgetTester tester, String link) async {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'flutter/navigation',
          const JSONMethodCodec().encodeMethodCall(MethodCall(
              'pushRouteInformation', {'location': link, 'state': null})),
          (_) {});
      // Short, as a guest alone in a room gives up after ten seconds.
      await wait(tester, 1);
    }

    Iterable<String> rooms() =>
        hub.channels.where((c) => !c.closed).map((c) => c.code);

    GoRouter router(WidgetTester tester) =>
        GoRouter.of(tester.element(find.byType(Scaffold).last));

    String path(WidgetTester tester) =>
        router(tester).routerDelegate.currentConfiguration.last.matchedLocation;

    Future<void> back(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await wait(tester);
    }

    Future<void> leave(WidgetTester tester) async {
      await back(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Leave'));
      await wait(tester);
    }

    /// Ends the app, so no room timer outlives the test.
    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await wait(tester, 6);
    }

    for (final (who, anonymous, onboarded, behind) in [
      ('signed in', false, true, '/swipe'),
      ('a guest', true, true, '/swipe'),
      ('a new user', null, false, '/onboarding/mood'),
    ]) {
      testWidgets('from closed, $who goes to the room and Back leads on',
          (tester) async {
        if (anonymous != null) await session(anonymous: anonymous);
        await open(tester, link: _invite, onboarded: onboarded);

        expect(path(tester), '/together');
        expect(rooms(), ['5VVA']);
        await leave(tester);
        await back(tester);
        expect(path(tester), behind);
        await close(tester);
        if (anonymous != null) {
          await Supabase.instance.client.auth
              .signOut(scope: SignOutScope.local)
              .catchError((_) {});
        }
      });
    }

    for (final (what, link) in [
      ('a bad code', 'io.supabase.pickd://join#nope!'),
      // Without a site the /join route still leads to the start screen.
      if (Env.inviteHost.isEmpty)
        ('a site link while no site is set', 'https://example.com/join#5VVA'),
    ]) {
      testWidgets('from closed by $what, opens as usual', (tester) async {
        await open(tester, link: link);
        expect(path(tester), '/swipe');
        expect(rooms(), isEmpty);
        await close(tester);
      });
    }

    // Run with --dart-define=INVITE_HOST=example.com.
    const site = 'https://${Env.inviteHost}/join#5VVA';
    testWidgets('the site\'s link from closed opens the room', (tester) async {
      await open(tester, link: site);
      expect(path(tester), '/together');
      expect(rooms(), ['5VVA']);
      await close(tester);
    }, skip: Env.inviteHost.isEmpty);

    testWidgets('the site\'s link while open opens the room', (tester) async {
      await open(tester);
      await deliver(tester, site);
      expect(path(tester), '/together');
      expect(rooms(), ['5VVA']);
      await close(tester);
    }, skip: Env.inviteHost.isEmpty);

    testWidgets('while open, opens the room over where you were',
        (tester) async {
      await open(tester);
      await deliver(tester, _other);

      expect(path(tester), '/together');
      expect(rooms(), ['ABCD']);
      await leave(tester);
      await back(tester);
      expect(path(tester), '/swipe');
      await close(tester);
    });

    testWidgets('a dead code says No room found, and the link can retry it',
        (tester) async {
      await open(tester);
      await deliver(tester, _invite);
      await wait(tester, 12);
      expect(find.text('No room found'), findsOneWidget);

      await deliver(tester, _invite);
      expect(find.text('No room found'), findsNothing);
      expect(rooms(), ['5VVA']);
      await close(tester);
    });

    testWidgets('the same link twice opens one room', (tester) async {
      await open(tester, link: _invite);
      await deliver(tester, _invite);

      expect(hub.channels, hasLength(1));
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(TogetherScreen, skipOffstage: false), findsOneWidget);
      await close(tester);
    });

    testWidgets('in another room it asks first, once, with a page on top',
        (tester) async {
      await open(tester, link: _invite);
      router(tester).push('/swipe-history');
      await wait(tester);

      await deliver(tester, _other);
      await deliver(tester, _other);
      expect(find.text('Join room ABCD?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await wait(tester);
      expect(rooms(), ['5VVA']);
      expect(path(tester), '/swipe-history');

      await deliver(tester, _other);
      await tester.tap(find.widgetWithText(TextButton, 'Join'));
      await wait(tester);
      expect(rooms(), ['ABCD']);
      expect(path(tester), '/together');
      await close(tester);
    });

    testWidgets('a bad link while in a room changes nothing', (tester) async {
      await open(tester, link: _invite);
      await deliver(tester, 'io.supabase.pickd://join#zz');

      expect(path(tester), '/together');
      expect(rooms(), ['5VVA']);
      expect(find.byType(AlertDialog), findsNothing);
      await close(tester);
    });

    testWidgets('a creator with films who joins another room can come back',
        (tester) async {
      await open(tester, withFilms: true);
      router(tester).push('/together');
      await wait(tester);
      await tester.tap(find.text('Create room'));
      await wait(tester);
      final own = rooms().single;

      await deliver(tester, own == 'ABCD' ? _invite : _other);
      await tester.tap(find.widgetWithText(TextButton, 'Join'));
      await wait(tester, 1);
      await leave(tester);
      expect(find.text('Back to room $own'), findsOneWidget);
      expect(hub.sent.where((m) => m.$2 == 'end'), isEmpty);
      await close(tester);
    });

    testWidgets('a creator\'s own link is ignored; another one asks',
        (tester) async {
      await open(tester);
      router(tester).push('/together');
      await wait(tester);
      await tester.tap(find.text('Create room'));
      await wait(tester);
      final own = rooms().single;

      await deliver(tester, 'io.supabase.pickd://join#$own');
      expect(find.byType(AlertDialog), findsNothing);
      await deliver(tester, own == 'ABCD' ? _invite : _other);
      expect(find.textContaining('open your room again'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await wait(tester);
      expect(rooms(), [own]);
      await close(tester);
    });
  });
}
