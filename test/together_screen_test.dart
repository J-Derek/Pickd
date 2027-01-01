import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_card_swiper/flutter_card_swiper.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/services/supabase_auth_service.dart';
import 'package:pickd/core/services/together_room_service.dart';
import 'package:pickd/core/widgets/quick_peek_sheet.dart';
import 'package:pickd/features/together/screens/together_screen.dart';
import 'package:pickd/features/together/widgets/together_match_sheet.dart';
import 'package:pickd/core/services/discovery_service.dart';
import 'package:pickd/features/watchlist/providers/watched_vault_provider.dart';
import 'package:pickd/features/watchlist/providers/watchlist_provider.dart';

import 'support/fake_room.dart';
import 'support/real_fonts.dart';

// No poster paths, so nothing is loaded from the network.
MediaItem _film(int id) => MediaItem.movie(MovieModel(
      id: id,
      title: 'Film $id',
      overview: 'About film $id.',
      voteAverage: 7.4,
      popularity: 1,
      genreIds: const [18],
      releaseDate: '2021-01-01',
    ));

/// Answers with the queued batches, then with nothing.
class _Films {
  final List<List<MediaItem>> batches;
  bool fail = false;
  int? failFrom; // the first call that fails
  int calls = 0;
  Completer<void>? gate; // holds every build after the first
  Set<String> Function()? watched;
  RoomChoices? choices;

  _Films([List<List<MediaItem>>? batches])
      : batches = batches ??
            [
              [for (var id = 1; id <= 8; id++) _film(id)]
            ];

  int? page; // where the last builder was told to start
  void Function(int next)? onPage;

  RoomDeckBuilder make(RoomChoices c, Set<String> Function() w,
      {int page = 1, void Function(int next)? onPage}) {
    this.page = page;
    this.onPage = onPage;
    choices = c;
    watched = w;
    return (shown) async {
      calls++;
      if (calls > 1) await gate?.future;
      if (fail || (failFrom != null && calls >= failFrom!)) {
        throw StateError('offline');
      }
      return batches.isEmpty ? [] : batches.removeAt(0);
    };
  }
}

/// The lists, recording what a room did to them.
class _Watchlist extends WatchlistNotifier {
  final List<String> log;
  _Watchlist(super.ref, this.log);

  static Completer<void>? slow; // as a server that takes its time

  @override
  Future<void> addMedia(MediaItem item) async {
    await slow?.future;
    log.add('save ${item.id}');
    state = [item, ...state];
  }
}

class _Vault extends WatchedVaultNotifier {
  final List<String> log;
  _Vault(super.ref, this.log, List<MediaItem> items) {
    state = items;
  }

  @override
  Future<void> remove(String mediaKey) async {
    log.add('unwatch $mediaKey');
    state = state.where((i) => i.mediaKey != mediaKey).toList();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeHub hub;
  late List<String> log;
  String? copied;

  setUpAll(() async {
    await loadRealFonts();
    // Boxes in memory: a write to disk would never finish in a widget test.
    Hive.registerAdapter(UserProfileModelAdapter());
    await Hive.openBox<UserProfileModel>('userProfile', bytes: Uint8List(0));
    for (final name in [
      'swipeHistoryV2',
      'recentSearches',
      'appPrefs',
      'pastMatches'
    ]) {
      await Hive.openBox<String>(name, bytes: Uint8List(0));
    }
    await Hive.box<UserProfileModel>('userProfile')
        .put('profile', UserProfileModel());
  });
  tearDownAll(Hive.close);

  setUp(() async {
    await HiveService.clearPastMatches();
    await HiveService.clearHostRoom();
    hub = FakeHub();
    log = [];
    copied = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
  });

  /// One phone: the app around the screen, with stubs for where it can go.
  Widget phone(_Films films, {Key? key, List<MediaItem> watched = const []}) {
    return ProviderScope(
      key: key,
      overrides: [
        currentUserProvider.overrideWithValue(null),
        roomChannelProvider.overrideWithValue(hub.connect),
        roomDeckProvider.overrideWithValue(films.make),
        watchlistProvider.overrideWith((ref) => _Watchlist(ref, log)),
        watchedVaultProvider
            .overrideWith((ref) => _Vault(ref, log, [...watched])),
      ],
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        routerConfig: GoRouter(initialLocation: '/together', routes: [
          GoRoute(
              path: '/together', builder: (_, __) => const TogetherScreen()),
          GoRoute(
              path: '/swipe',
              builder: (_, __) => const Scaffold(body: Text('Discover'))),
          GoRoute(
              path: '/movie/:id',
              builder: (_, state) => Scaffold(
                  appBar: AppBar(),
                  body: Text('Details of ${state.pathParameters['id']}'))),
        ]),
      ),
    );
  }

  void smallPhone(WidgetTester tester,
      {double scale = 1, Size size = const Size(360, 800)}) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  /// Lets messages arrive and sheets or pages finish moving.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await settle(tester);
  }

  Finder label(String text) => find.bySemanticsLabel(text);

  /// The other phone, without a screen.
  Future<TogetherRoomSession> friend(WidgetTester tester,
      {required String code}) async {
    final session = TogetherRoomSession.guest(connect: hub.connect, code: code);
    addTearDown(session.dispose);
    await session.start();
    await settle(tester);
    return session;
  }

  /// Creates a room on the screen and returns its code.
  Future<String> create(WidgetTester tester, _Films films,
      {List<MediaItem> watched = const []}) async {
    await tester.pumpWidget(phone(films, watched: watched));
    await settle(tester);
    await tap(tester, find.text('Create room'));
    return hub.channels.last.code;
  }

  /// A host deck on screen with a friend in the room.
  Future<TogetherRoomSession> inRoom(WidgetTester tester, _Films films,
      {List<MediaItem> watched = const []}) async {
    final code = await create(tester, films, watched: watched);
    return friend(tester, code: code);
  }

  Future<void> join(WidgetTester tester, String code) async {
    await tap(tester, find.text('Join'));
    await tester.enterText(find.byType(TextField), code);
    await tap(tester, find.text('Join room'));
  }

  Future<void> friendLikes(
      WidgetTester tester, TogetherRoomSession other, int id) async {
    other.swipe(_film(id), liked: true);
    await settle(tester);
  }

  /// Leaves the screen, so its timers and channel end with the test.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    // Each phone's one repeat of its last picture.
    await tester.pump(kRepeatAfter);
    await settle(tester);
  }

  for (final scale in [1.0, 1.3]) {
    group('at 360x800 with ${scale}x text', () {
      testWidgets('lobby', (tester) async {
        smallPhone(tester, scale: scale);
        await tester.pumpWidget(phone(_Films()));
        await settle(tester);
        expect(find.text('Create room'), findsOneWidget);
        expect(find.text('~90 min or less'), findsOneWidget);
        expect(label('Back'), findsOneWidget);

        await tap(tester, find.text('Join'));
        await tester.enterText(find.byType(TextField), 'O0');
        await tap(tester, find.text('Join room'));
        expect(
            find.text('A room code is 4 letters or numbers.'), findsOneWidget);
        expect(hub.channels, isEmpty);
        expect(tester.takeException(), isNull);
      });

      testWidgets('waiting room, deck, match sheet and matches list',
          (tester) async {
        smallPhone(tester, scale: scale);
        final films = _Films();
        final code = await create(tester, films);
        expect(find.text(code), findsOneWidget);
        expect(find.text('Waiting for friend…'), findsOneWidget);
        expect(find.text('Your films are ready.'), findsOneWidget);
        await tap(tester, find.text('Copy invite'));
        expect(copied, contains(code));
        await tester.pump(const Duration(seconds: 4)); // the snack bar goes
        expect(tester.takeException(), isNull);

        final other = await friend(tester, code: code);
        expect(find.text('2 in room'), findsOneWidget);
        expect(find.text('ROOM $code'), findsOneWidget);
        expect(label('Like'), findsOneWidget);
        expect(label('Leave room'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await friendLikes(tester, other, 1);
        await tap(tester, label('Like'));
        expect(find.byType(TogetherMatchSheet), findsOneWidget);
        for (final text in [
          "TONIGHT'S PICK",
          'View details',
          'Save to Watchlist',
          'Keep swiping',
        ]) {
          expect(find.text(text).hitTestable(), findsOneWidget, reason: text);
        }
        await tap(tester, find.text('Keep swiping'));
        await tap(tester, find.text('Matches (1)'));
        expect(find.byType(TogetherMatchesSheet), findsOneWidget);
        expect(find.text('Film 1'), findsWidgets);
        // A tapped match opens its sheet again.
        await tap(tester, find.text('Film 1').last);
        expect(find.byType(TogetherMatchSheet), findsOneWidget);
        expect(tester.takeException(), isNull);
        await close(tester);
      });

      testWidgets('joining states', (tester) async {
        smallPhone(tester, scale: scale);
        await tester.pumpWidget(phone(_Films()));
        await settle(tester);
        await join(tester, 'wxyz');
        expect(find.text('Looking for the room'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pump(kRoomSearchTime);
        expect(find.text('No room found'), findsOneWidget);
        expect(find.textContaining('WXYZ'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Back to the lobby with the code still there, to try again.
        await tap(tester, find.text('Try again'));
        expect(hub.channels.single.closed, isTrue);
        expect(find.text('wxyz'), findsOneWidget);
        await tap(tester, find.text('Join room'));
        hub.channels.last.disconnect();
        await tester.pump(kRoomSearchTime);
        await settle(tester);
        expect(find.text('Could not connect'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await close(tester);
      });

      testWidgets('room states', (tester) async {
        smallPhone(tester, scale: scale);
        await inRoom(tester, _Films());
        final mine = hub.channels.first;

        await hub.channels.last.close(); // the friend goes
        await settle(tester);
        expect(find.text('Partner disconnected'), findsOneWidget);
        expect(tester.takeException(), isNull);

        mine.disconnect();
        await settle(tester);
        expect(find.text('Reconnecting…'), findsOneWidget);
        expect(find.text('Partner disconnected'), findsNothing);
        expect(tester.takeException(), isNull);
        mine.reconnect();
        await settle(tester);

        for (var i = 0; i < 8; i++) {
          await tap(tester, label('Skip'));
        }
        expect(find.text('No more films'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await close(tester);
      });

      testWidgets('full room, failed build and no films', (tester) async {
        smallPhone(tester, scale: scale);
        final host = TogetherRoomSession.host(
            connect: hub.connect,
            buildDeck: (_) async => [_film(1)],
            code: 'ABCD');
          await host.start();
        await settle(tester);
        await friend(tester, code: 'ABCD');
        // A third phone has no seat saved for it.
        for (final joined in [true, false]) {
          await HiveService.setLastRoom('ZZZZ', 'someoneelse', joined: joined);
        }
        await tester.pumpWidget(phone(_Films()));
        await settle(tester);
        await join(tester, 'ABCD');
        expect(find.text('Room is full (2/2)'), findsOneWidget);
        expect(find.text('This room is for 2 and every place is taken.'),
            findsOneWidget);
        expect(tester.takeException(), isNull);
        // A narrower phone and the largest common text size.
        smallPhone(tester, scale: 2, size: const Size(320, 568));
        await settle(tester);
        await tester.ensureVisible(find.text('Back to lobby'));
        await settle(tester);
        expect(find.text('Back to lobby').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        smallPhone(tester, scale: scale);
        await settle(tester);
        await tap(tester, find.text('Back to lobby'));
        expect(find.text('Join room'), findsOneWidget);
        await close(tester);

        final films = _Films()..fail = true;
        await create(tester, films);
        expect(find.text('Films did not load'), findsOneWidget);
        expect(tester.takeException(), isNull);
        films.fail = false;
        await tap(tester, find.text('Try again'));
        expect(find.text('Your films are ready.'), findsOneWidget);
        await close(tester);

        await HiveService.clearHostRoom(); // or Create asks about it first
        await create(tester, _Films([]));
        expect(find.text('No films to show'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await close(tester);
      });
    });
  }

  testWidgets('a guest sees the films being made while the host builds',
      (tester) async {
    smallPhone(tester);
    final host = TogetherRoomSession.host(
        connect: hub.connect,
        buildDeck: (_) => Completer<List<MediaItem>>().future,
        code: 'ABCD');
    addTearDown(host.dispose);
    unawaited(host.start());
    await settle(tester);
    await tester.pumpWidget(phone(_Films()));
    await settle(tester);
    await join(tester, 'ABCD');
    await tester.pump(kRoomSearchTime);
    expect(find.text('Getting your films ready'), findsOneWidget);
    expect(find.text('No room found'), findsNothing);
    await close(tester);
  });

  testWidgets('a guest told there is no room gets in when the host comes back',
      (tester) async {
    smallPhone(tester);
    await tester.pumpWidget(phone(_Films()));
    await settle(tester);
    await join(tester, 'ABCD');
    await tester.pump(kRoomSearchTime);
    expect(find.text('No room found'), findsOneWidget);
    expect(find.textContaining('right now'), findsOneWidget);

    // The host was in a chat app, sending the invite.
    final host = TogetherRoomSession.host(
        connect: hub.connect, buildDeck: (_) async => [_film(1)], code: 'ABCD');
    addTearDown(host.dispose);
    await host.start();
    await settle(tester);
    expect(find.text('Film 1'), findsWidgets);
    expect(find.text('No room found'), findsNothing);
    await close(tester);
  });

  testWidgets('waiting for films, a guest offline is not told the host is away',
      (tester) async {
    smallPhone(tester);
    var first = true;
    final host = TogetherRoomSession.host(
        connect: hub.connect,
        // The second batch is still being built.
        buildDeck: (_) {
          if (!first) return Completer<List<MediaItem>>().future;
          first = false;
          return Future.value([_film(1)]);
        },
        code: 'ABCD');
    addTearDown(host.dispose);
    unawaited(host.start());
    await settle(tester);
    await tester.pumpWidget(phone(_Films()));
    await settle(tester);
    await join(tester, 'ABCD');
    await tap(tester, label('Skip'));
    expect(find.text('Getting more films'), findsOneWidget);
    hub.channels.last.disconnect();
    await settle(tester);
    expect(find.textContaining('Reconnecting.'), findsOneWidget);
    expect(find.textContaining("friend's phone"), findsNothing);
    await close(tester);
  });

  testWidgets('a failed later build can be retried from the end of the deck',
      (tester) async {
    smallPhone(tester);
    final films = _Films([
      [_film(1)]
    ]);
    films.failFrom = 2; // the next batch, asked for straight away
    await inRoom(tester, films);
    await tap(tester, label('Skip'));
    expect(find.text('Could not get more films'), findsOneWidget);
    films
      ..failFrom = null
      ..batches.add([_film(2)]);
    await tap(tester, find.text('Try again'));
    expect(find.text('Film 2'), findsWidgets);
    await close(tester);
  });

  testWidgets('the lobby passes its choices and the watched titles on',
      (tester) async {
    smallPhone(tester);
    final films = _Films();
    await tester.pumpWidget(phone(films, watched: [_film(9)]));
    await settle(tester);
    await tap(tester, find.text('Movies'));
    await tap(tester, find.text('~90 min or less'));
    await tap(tester, find.text('Comedy'));
    await tap(tester, find.text('Create room'));
    expect(films.choices!.moodIds, ['35']);
    expect(films.choices!.shortRuntimeOnly, isTrue);
    expect(films.choices!.providerIds, isEmpty);
    expect(films.watched!(), {'movie_9'});
    expect(find.text('Movies · Comedy · ~90 min'), findsOneWidget);
    // None of it becomes this phone's own setting.
    expect(HiveService.getShortRuntimeOnly(), isFalse);
    expect(HiveService.getProfile().selectedMoodIds, isEmpty);
    await close(tester);
  });

  testWidgets('a guest hides what they have watched', (tester) async {
    smallPhone(tester);
    final host = TogetherRoomSession.host(
        connect: hub.connect,
        buildDeck: (_) async => [_film(1), _film(2)],
        code: 'ABCD');
    addTearDown(host.dispose);
    await host.start();
    await settle(tester);
    await tester.pumpWidget(phone(_Films(), watched: [_film(1)]));
    await settle(tester);
    await join(tester, 'ABCD');
    expect(find.text('Film 2'), findsWidgets);
    expect(find.text('Film 1'), findsNothing);
    await close(tester);
  });

  testWidgets('a guest who opens the room again carries on where they were',
      (tester) async {
    smallPhone(tester);
    final host = TogetherRoomSession.host(
        connect: hub.connect,
        buildDeck: (_) async => [_film(1), _film(2), _film(3)],
        code: 'ABCD');
    addTearDown(host.dispose);
    await host.start();
    await settle(tester);
    host.swipe(_film(1), liked: true);
    await tester.pumpWidget(phone(_Films(), key: const ValueKey(1)));
    await settle(tester);
    await join(tester, 'ABCD');
    await tap(tester, label('Like'));
    expect(find.byType(TogetherMatchSheet), findsOneWidget);

    // Closed, and opened again.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(phone(_Films(), key: const ValueKey(2)));
    await settle(tester);
    await join(tester, 'ABCD');
    expect(find.text('Film 2'), findsWidgets);
    expect(find.text('Film 1'), findsNothing);
    expect(find.byType(TogetherMatchSheet), findsNothing);
    expect(find.text('Matches (1)'), findsOneWidget);
    // Nothing from before can be taken back, and that does no harm.
    await tap(tester, label('Undo'));
    expect(find.text('Film 2'), findsWidgets);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('Back asks before leaving, and closing the screen ends the room',
      (tester) async {
    smallPhone(tester);
    await create(tester, _Films());
    final channel = hub.channels.single;

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Leave the room?'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    expect(channel.closed, isFalse);

    await tap(tester, label('Leave room'));
    await tap(tester, find.text('Leave for now'));
    expect(channel.closed, isTrue);
    expect(find.text('Create room'), findsOneWidget);
    // With no room to lose, Back goes straight out.
    await tap(tester, label('Back'));
    expect(find.text('Discover'), findsOneWidget);

    await close(tester);
    await create(tester, _Films());
    await close(tester);
    expect(hub.channels.last.closed, isTrue);
  });

  testWidgets('matches wait for details and Peek, several as one message',
      (tester) async {
    smallPhone(tester);
    final other = await inRoom(tester, _Films());
    Finder sheetFor(int id) => find.descendant(
        of: find.byType(TogetherMatchSheet), matching: find.text('Film $id'));
    await friendLikes(tester, other, 1);
    await tap(tester, label('Like'));
    expect(sheetFor(1), findsWidgets);
    await tap(tester, find.text('Keep swiping'));
    // The card after the one just swiped, as before the sheet.
    expect(label('Open Film 2'), findsOneWidget);

    // The friend likes film 2 while we are on the details of film 3.
    await tap(tester, label('Like'));
    await tap(tester, label('Open Film 3'));
    expect(find.text('Details of 3'), findsOneWidget);
    await friendLikes(tester, other, 2);
    expect(find.byType(TogetherMatchSheet), findsNothing);
    await tap(tester, find.byType(BackButton));
    expect(sheetFor(2), findsWidgets);
    await tap(tester, find.text('Keep swiping'));
    expect(label('Open Film 3'), findsOneWidget);

    // And film 3 while Peek covers the deck.
    await tap(tester, label('Like'));
    await tester.longPress(find.byType(CardSwiper));
    await settle(tester);
    expect(find.byType(QuickPeekSheet), findsOneWidget);
    await friendLikes(tester, other, 3);
    expect(find.byType(TogetherMatchSheet), findsNothing);
    Navigator.of(tester.element(find.byType(QuickPeekSheet))).pop();
    await settle(tester);
    expect(sheetFor(3), findsWidgets);
    await tap(tester, find.text('Keep swiping'));

    // Several while away: one message, not a sheet each.
    await tap(tester, label('Like'));
    await tap(tester, label('Like'));
    await tap(tester, label('Open Film 6'));
    await friendLikes(tester, other, 4);
    await friendLikes(tester, other, 5);
    await tap(tester, find.byType(BackButton));
    expect(find.byType(TogetherMatchSheet), findsNothing);
    expect(find.text('2 new matches'), findsOneWidget);
    await tap(tester, find.text('See matches'));
    expect(find.byType(TogetherMatchesSheet), findsOneWidget);

    // One from the list, its details and back: nothing old comes up.
    await tap(tester, find.text('Film 4').last);
    await tap(tester, find.text('View details'));
    expect(find.text('Details of 4'), findsOneWidget);
    await tap(tester, find.byType(BackButton));
    expect(find.byType(TogetherMatchSheet), findsNothing);
    expect(find.byType(TogetherNewMatchesSheet), findsNothing);
    expect(label('Open Film 6'), findsOneWidget);
    await close(tester);
  });

  testWidgets('matches that arrive while a sheet or the list is open',
      (tester) async {
    smallPhone(tester);
    final other = await inRoom(tester, _Films());
    for (var i = 0; i < 4; i++) {
      await tap(tester, label('Like'));
    }
    await friendLikes(tester, other, 1);
    expect(find.byType(TogetherMatchSheet), findsOneWidget);
    // Two more while it is open: one message after it, not two sheets.
    await friendLikes(tester, other, 2);
    await friendLikes(tester, other, 3);
    await tap(tester, find.text('Keep swiping'));
    expect(find.text('2 new matches'), findsOneWidget);
    await tap(tester, find.text('Keep swiping'));
    expect(find.byType(TogetherNewMatchesSheet), findsNothing);
    expect(find.byType(TogetherMatchSheet), findsNothing);

    // One while the list is open is seen there.
    await tap(tester, find.text('Matches (3)'));
    await friendLikes(tester, other, 4);
    await tester.tapAt(const Offset(10, 10));
    await settle(tester);
    expect(find.byType(TogetherMatchSheet), findsNothing);
    expect(find.byType(TogetherNewMatchesSheet), findsNothing);
    expect(find.text('Matches (4)'), findsOneWidget);

    // A lost connection brings nothing back.
    hub.channels.first.disconnect();
    await settle(tester);
    hub.channels.first.reconnect();
    await settle(tester);
    expect(find.byType(TogetherMatchSheet), findsNothing);
    expect(find.byType(TogetherNewMatchesSheet), findsNothing);
    await close(tester);
  });

  testWidgets('after the last card it says what the friend is doing',
      (tester) async {
    smallPhone(tester, size: const Size(320, 568), scale: 2);
    final other = await inRoom(
        tester,
        _Films([
          [_film(1), _film(2)]
        ]));
    await tap(tester, label('Skip'));
    await tap(tester, label('Skip'));
    expect(find.text('No more films'), findsOneWidget);
    expect(
        find.text('No match yet. Your friend is still swiping. Matches may '
            'still come.'),
        findsOneWidget);
    expect(find.text('Leave room'), findsNothing);

    hub.channels.last.disconnect();
    await settle(tester);
    expect(
        find.text('No match yet. Your friend is out of the room. Matches may '
            'still come when they are back.'),
        findsOneWidget);

    hub.channels.last.reconnect();
    await settle(tester);
    other.swipe(_film(1), liked: false);
    other.swipe(_film(2), liked: false);
    await settle(tester);
    expect(
        find.text('No match. A new room with other choices may find one. You '
            'have both finished.'),
        findsOneWidget);
    expect(find.text('Leave room'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('a guest back to six matches gets one message', (tester) async {
    smallPhone(tester);
    final host = TogetherRoomSession.host(
        connect: hub.connect,
        buildDeck: _Films().make((
          filter: MediaFilter.both,
          moodIds: const [],
          providerIds: const [],
          watchRegion: 'US',
          shortRuntimeOnly: false,
        ), () => {}),
        code: 'ABCD');
    await host.start();
    await tester.pumpWidget(phone(_Films()));
    await settle(tester);
    await join(tester, 'ABCD');
    for (var i = 0; i < 6; i++) {
      await tap(tester, label('Like'));
    }
    final mine = hub.channels.last;
    mine.disconnect();
    await settle(tester);
    for (var id = 1; id <= 6; id++) {
      host.swipe(_film(id), liked: true);
    }
    await settle(tester);
    mine.reconnect();
    await settle(tester);
    expect(find.text('6 new matches'), findsOneWidget);
    expect(find.byType(TogetherMatchSheet), findsNothing);
    await tap(tester, find.text('Keep swiping'));
    expect(find.byType(TogetherNewMatchesSheet), findsNothing);
    expect(find.byType(TogetherMatchSheet), findsNothing);
    expect(find.text('Matches (6)'), findsOneWidget);
    await close(tester);
    host.dispose();
    await tester.pump(kRepeatAfter);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('past matches: open, save all twice, pin, remove, at ${scale}x',
        (tester) async {
      smallPhone(tester, size: const Size(320, 568), scale: scale);
      await tester.pumpWidget(phone(_Films(), watched: [_film(3)]));
      await settle(tester);
      expect(find.text('Past matches'), findsNothing);
      await close(tester);

      await HiveService.savePastMatches(
          code: 'ABCD',
          host: 'HOST',
          people: 2,
          matches: [for (var id = 1; id <= 3; id++) (_film(id), null)]);
      await tester.pumpWidget(
          phone(_Films(), key: UniqueKey(), watched: [_film(3)]));
      await settle(tester);
      await tap(tester, find.text('Past matches'));
      expect(find.textContaining('2 people · 3 matches'), findsOneWidget);
      await tap(tester, find.text('Film 1, Film 2, Film 3'));

      // The list builds what is near the screen only, so scroll to each.
      Future<void> scrollTap(String text, [double by = 100]) async {
        // A poster without a picture shows the title too.
        final found = find.text(text);
        // `found.first` throws while nothing is built yet.
        for (var i = 0; i < 50 && found.evaluate().isEmpty; i++) {
          await tester.drag(find.byType(Scrollable).last, Offset(0, -by));
          await tester.pump();
        }
        await tester.ensureVisible(found.last);
        await tester.pump();
        await tester.tap(found.last);
        await settle(tester);
      }

      await scrollTap('Save all to Watchlist');
      expect(log, ['save 1', 'save 2']);
      expect(find.text('Saved 2 to your Watchlist'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await settle(tester);
      await scrollTap('Save all to Watchlist');
      expect(log, ['save 1', 'save 2']);
      expect(find.text('Nothing new to save'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await settle(tester);

      await scrollTap('Film 1', -100);
      expect(find.text('Details of 1'), findsOneWidget);
      await tap(tester, find.byType(BackButton));

      await scrollTap('Pin to keep');
      expect(HiveService.getPastMatches().single.pinned, isTrue);
      expect(find.text('Unpin'), findsOneWidget);

      await scrollTap('Remove');
      await tap(tester, find.text('Cancel'));
      expect(HiveService.getPastMatches(), hasLength(1));
      await tap(tester, find.text('Remove'));
      await tap(tester, find.text('Remove').last);
      expect(HiveService.getPastMatches(), isEmpty);
      expect(find.text('Nothing here'), findsOneWidget);
      await tap(tester, find.byTooltip('Back'));
      expect(find.text('Past matches'), findsNothing);
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  }

  testWidgets('Save all goes on after the page is left', (tester) async {
    smallPhone(tester);
    final server = _Watchlist.slow = Completer<void>();
    addTearDown(() => _Watchlist.slow = null);
    await HiveService.savePastMatches(
        code: 'ABCD',
        host: 'HOST',
        people: 2,
        matches: [for (var id = 1; id <= 3; id++) (_film(id), null)]);
    await tester.pumpWidget(phone(_Films()));
    await settle(tester);
    await tap(tester, find.text('Past matches'));
    await tap(tester, find.text('Film 1, Film 2, Film 3'));
    await tap(tester, find.text('Save all to Watchlist'));
    await tap(tester, find.byTooltip('Back'));
    expect(log, isEmpty);
    server.complete();
    await settle(tester);
    expect(log, ['save 1', 'save 2', 'save 3']);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('leave for now, come back, and end the room, at ${scale}x',
        (tester) async {
      smallPhone(tester, size: const Size(320, 568), scale: scale);
      final films = _Films();
      final other = await inRoom(tester, films);
      final code = other.code;

      final chosen = films.choices;
      films.onPage!(3); // as if it had read two pages

      await tap(tester, label('Leave room'));
      expect(find.text('End room for everyone'), findsOneWidget);
      await tap(tester, find.text('Cancel'));
      await tap(tester, label('Leave room'));
      await tap(tester, find.text('Leave for now'));
      expect(find.text('Back to room $code'), findsOneWidget);

      // A new room asks first.
      await tap(tester, find.text('Create room'));
      expect(find.text('Create a new room?'), findsOneWidget);
      await tap(tester, find.text('Cancel'));

      await tap(tester, find.text('Back to room $code'));
      expect(find.text('ROOM $code'), findsOneWidget);
      expect(find.text('2 in room'), findsOneWidget);
      expect(films.page, 3);
      expect('${films.choices}', '$chosen');

      await tap(tester, label('Leave room'));
      await tap(tester, find.text('End room for everyone'));
      expect(other.ended, isTrue);
      expect(find.text('Create room'), findsOneWidget);
      expect(find.text('Back to room $code'), findsNothing);
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  }

  testWidgets('with large text the room status is whole on a 320 phone',
      (tester) async {
    smallPhone(tester, size: const Size(320, 640), scale: 1.3);
    await inRoom(tester, _Films());
    hub.channels.first.disconnect();
    await settle(tester);
    final status = tester.renderObject<RenderParagraph>(find.text('Reconnecting…'));
    expect(status.didExceedMaxLines, isFalse);
    // One line, under the buttons.
    expect(status.size.height, lessThan(30));
    await close(tester);
  });

  testWidgets('a saved room can be ended from the first screen',
      (tester) async {
    final other = await inRoom(tester, _Films());
    await tap(tester, label('Leave room'));
    await tap(tester, find.text('Leave for now'));
    await tap(tester, find.text('End room'));
    await tap(tester, find.text('End room').last);
    expect(other.ended, isTrue);
    expect(find.text('End room'), findsNothing);
    await close(tester);
  });

  testWidgets('a guest is told the room ended, and leaves without a question',
      (tester) async {
    final host = TogetherRoomSession.host(
        connect: hub.connect,
        buildDeck: _Films().make((
          filter: MediaFilter.both,
          moodIds: const [],
          providerIds: const [],
          watchRegion: 'US',
          shortRuntimeOnly: false,
        ), () => {}),
        code: 'ABCD');
    await host.start();
    await tester.pumpWidget(phone(_Films()));
    await settle(tester);
    await join(tester, 'ABCD');
    await host.end();
    await settle(tester);
    expect(find.text('Room ended'), findsOneWidget);
    expect(find.text('Reconnecting…'), findsNothing);
    expect(label('Back'), findsOneWidget);
    await tap(tester, find.text('Back to lobby'));
    expect(find.text('Join room'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await close(tester);
    host.dispose();
  });

  /// Likes on screen and by the friend, so that films 1 and 2 are matches.
  Future<void> twoMatches(
      WidgetTester tester, TogetherRoomSession other) async {
    for (final id in [1, 2]) {
      await tap(tester, label('Like'));
      await friendLikes(tester, other, id);
      await tap(tester, find.text('Keep swiping'));
    }
  }

  for (final scale in [1.0, 2.0]) {
    testWidgets('Pick for us, tapped here and by the friend, at ${scale}x',
        (tester) async {
      smallPhone(tester, size: const Size(320, 568), scale: scale);
      final other = await inRoom(tester, _Films());
      await twoMatches(tester, other);

      await tap(tester, find.text('Matches (2)'));
      await tester.scrollUntilVisible(find.text('Pick for us'), 100,
          scrollable: find.byType(Scrollable).last);
      await tap(tester, find.text('Pick for us'));
      // The list has made way for the result.
      expect(find.text('PICK FOR US'), findsOneWidget);
      expect(find.text('Matches'), findsNothing);
      expect(other.newPick, isNotNull);
      expect(find.text(other.newPick!.title), findsWidgets);
      expect(tester.takeException(), isNull);
      other.sawPick();
      await tap(tester, find.text('Keep swiping'));
      expect(find.text('PICK FOR US'), findsNothing);

      // With the list open, the friend's tap closes it too.
      await tap(tester, find.text('Matches (2)'));
      other.pickForUs();
      await settle(tester);
      expect(find.text('PICK FOR US'), findsOneWidget);
      await tap(tester, find.text('View details'));
      expect(find.textContaining('Details of'), findsOneWidget);
      // One made while details are up waits for them to close.
      other.sawPick();
      other.pickForUs();
      await settle(tester);
      expect(find.text('PICK FOR US'), findsNothing);
      await tap(tester, find.byType(BackButton));
      expect(find.text('PICK FOR US'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  }

  testWidgets('the list says why there is no Pick for us', (tester) async {
    final other = await inRoom(tester, _Films());
    await twoMatches(tester, other);
    hub.channels.first.disconnect();
    await settle(tester);
    await tap(tester, find.text('Matches (2)'));
    expect(find.text('Pick for us'), findsNothing);
    expect(find.text('Reconnecting…'), findsWidgets);
    await close(tester);
  });

  /// A creator without a screen, and this phone as its guest with films 1 and
  /// 2 matched.
  Future<TogetherRoomSession> joinedWithTwo(WidgetTester tester) async {
    final host = TogetherRoomSession.host(
        connect: hub.connect,
        buildDeck: _Films().make((
          filter: MediaFilter.both,
          moodIds: const [],
          providerIds: const [],
          watchRegion: 'US',
          shortRuntimeOnly: false,
        ), () => {}),
        code: 'ABCD');
    addTearDown(host.dispose);
    await host.start();
    await tester.pumpWidget(phone(_Films()));
    await settle(tester);
    await join(tester, 'ABCD');
    for (final id in [1, 2]) {
      await friendLikes(tester, host, id);
      await tap(tester, label('Like'));
      await tap(tester, find.text('Keep swiping'));
    }
    return host;
  }

  testWidgets('closing the list takes the request back', (tester) async {
    final host = await joinedWithTwo(tester);
    await tap(tester, find.text('Matches (2)'));
    hub.lose = (to, event, body) => body.containsKey('ask');
    await tap(tester, find.text('Pick for us'));
    expect(find.text("Asking the creator's phone…"), findsOneWidget);
    await tester.tapAt(const Offset(10, 10)); // outside the list
    await settle(tester);
    expect(find.text('Matches'), findsNothing);

    hub.lose = null;
    final creator =
        hub.channels.firstWhere((c) => c.peerId == host.peerId);
    creator.disconnect();
    await settle(tester);
    creator.online = true;
    creator.onStatus?.call(true);
    await creator.track({'role': 'host'});
    await settle(tester);
    expect(host.newPick, isNull);
    expect(find.text('PICK FOR US'), findsNothing);
    await close(tester);
  });

  testWidgets('with the creator away the guest is told, and has no button',
      (tester) async {
    final host = await joinedWithTwo(tester);
    hub.channels.firstWhere((c) => c.peerId == host.peerId).disconnect();
    await settle(tester);
    await tap(tester, find.text('Matches (2)'));
    expect(find.textContaining('The creator is out of the room'),
        findsOneWidget);
    expect(find.text('Pick for us'), findsNothing);
    await close(tester);
  });

  testWidgets('an older app in the room is named as the reason',
      (tester) async {
    final code = await create(tester, _Films());
    final old = hub.connect(code, 'OLD') as FakeRoomChannel;
    old.online = true;
    await old.track({'role': 'guest'});
    await old.send('hello', {'peerId': 'OLD', 'role': 'guest', 'v': 2});
    await settle(tester);
    for (final _ in [1, 2]) {
      await tap(tester, label('Like'));
    }
    await old.send('state', {
      'peerId': 'OLD',
      'rev': 1,
      'likes': ['movie_1', 'movie_2'],
      'matches': <String>[],
      'left': 5,
    });
    await settle(tester);
    await tap(tester, find.text('See matches'));
    expect(find.textContaining('needs the latest Pickd'), findsOneWidget);
    expect(find.text('Pick for us'), findsNothing);
    await close(tester);
  });

  testWidgets('a dropped connection keeps the deck, and Undo still works',
      (tester) async {
    smallPhone(tester);
    await inRoom(tester, _Films());
    await tap(tester, label('Skip'));
    await hub.channels.last.close(); // the friend goes
    await settle(tester);
    hub.channels.first.disconnect();
    await settle(tester);
    hub.channels.first.reconnect();
    await settle(tester);
    await tap(tester, label('Undo'));
    expect(label('Open Film 1'), findsOneWidget);
    await close(tester);
  });

  testWidgets('only Save to Watchlist touches the lists, out of Watched first',
      (tester) async {
    smallPhone(tester);
    await HiveService.clearSwipeHistory();
    // The host may watch a title after the deck was built.
    final other = await inRoom(tester, _Films(), watched: [_film(1)]);
    await friendLikes(tester, other, 1);
    await tap(tester, label('Like'));
    await tap(tester, find.text('Keep swiping'));
    await tap(tester, label('Skip'));
    await tap(tester, label('Undo'));
    expect(log, isEmpty);
    expect(HiveService.getSwipedKeys(), isEmpty);

    await tap(tester, find.text('Matches (1)'));
    await tap(tester, find.text('Film 1').last);
    await tap(tester, find.text('Save to Watchlist'));
    expect(log, ['unwatch movie_1', 'save 1']);
    expect(find.text('In your Watchlist'), findsOneWidget);
    await close(tester);
  });

  testWidgets('two phones: create, join, swipe and match', (tester) async {
    smallPhone(tester, size: const Size(720, 800));
    const hostKey = Key('host');
    const guestKey = Key('guest');
    Widget half(Widget child) => Expanded(
          child: MediaQuery(
            data: const MediaQueryData(size: Size(360, 800)),
            child: ClipRect(child: child),
          ),
        );
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Row(children: [
        half(phone(_Films(), key: hostKey)),
        half(phone(_Films(), key: guestKey)),
      ]),
    ));
    await settle(tester);
    Finder host(Finder f) =>
        find.descendant(of: find.byKey(hostKey), matching: f);
    Finder guest(Finder f) =>
        find.descendant(of: find.byKey(guestKey), matching: f);

    await tap(tester, host(find.text('Create room')));
    final code = hub.channels.single.code;
    await tap(tester, guest(find.text('Join')));
    await tester.enterText(guest(find.byType(TextField)), code.toLowerCase());
    await tap(tester, guest(find.text('Join room')));
    expect(host(find.text('2 in room')), findsOneWidget);
    expect(guest(find.text('2 in room')), findsOneWidget);

    // By their text: with two apps side by side, one's route barrier hides the
    // other's semantics.
    await tap(tester, host(find.text('Like')));
    await tap(tester, guest(find.text('Skip')));
    await tap(tester, guest(find.text('Undo')));
    expect(find.byType(TogetherMatchSheet), findsNothing);
    await tap(tester, guest(find.text('Like')));
    expect(host(find.byType(TogetherMatchSheet)), findsOneWidget);
    expect(guest(find.byType(TogetherMatchSheet)), findsOneWidget);
    await tap(tester, host(find.text('Keep swiping')));
    await tap(tester, guest(find.text('Keep swiping')));
    expect(host(find.text('Matches (1)')), findsOneWidget);
    expect(guest(find.text('Matches (1)')), findsOneWidget);
    expect(host(find.text('Film 2')), findsWidgets);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  group('held swipes in a room', () {
    /// What this phone last told the room it likes, in order.
    List<String> liked() => [
          for (final (peer, event, body) in hub.sent)
            if (event == 'state' && peer == hub.channels.first.peerId)
              (body['likes'] as List).join(' '),
        ].last.split(' ').where((k) => k.isNotEmpty).toList();

    /// A press that does not wait for the card to land.
    Future<void> press(WidgetTester tester, String name) async {
      await tester.tap(label(name));
      await tester.pump(const Duration(milliseconds: 30));
    }

    /// Held presses take off one after another, each needing its own frames.
    Future<void> land(WidgetTester tester) async {
      await tester.pumpAndSettle();
      await settle(tester);
    }

    testWidgets('two quick swipes send two likes in order', (tester) async {
      smallPhone(tester);
      await inRoom(tester, _Films());
      for (var i = 0; i < 2; i++) {
        final finger = await tester
            .startGesture(tester.getCenter(find.byType(CardSwiper)));
        for (var step = 0; step < 4; step++) {
          await finger.moveBy(const Offset(50, 0));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await finger.up();
        await tester.pump(const Duration(milliseconds: 16));
      }
      await land(tester);
      expect(liked(), ['movie_1', 'movie_2']);
      await close(tester);
    });

    testWidgets('Undo straight after a swipe takes back that film',
        (tester) async {
      smallPhone(tester);
      await inRoom(tester, _Films());
      await press(tester, 'Like');
      await settle(tester);
      await press(tester, 'Like');
      await press(tester, 'Undo');
      await land(tester);
      expect(liked(), ['movie_1']);
      expect(find.byKey(const ValueKey('movie_2')), findsOneWidget);
      await close(tester);
    });

    testWidgets('a deck that grows while a card is moving stays in step',
        (tester) async {
      smallPhone(tester);
      final films = _Films([
        [_film(1), _film(2)],
        [_film(3), _film(4)],
      ])
        ..gate = Completer<void>();
      await inRoom(tester, films);
      await press(tester, 'Like');
      films.gate!.complete();
      await press(tester, 'Like');
      await press(tester, 'Like');
      await land(tester);
      expect(liked(), ['movie_1', 'movie_2', 'movie_3']);
      expect(find.byKey(const ValueKey('movie_4')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester);
    });

    testWidgets('the last card still ends the deck once', (tester) async {
      smallPhone(tester);
      await inRoom(
          tester,
          _Films([
            [_film(1), _film(2)]
          ]));
      await press(tester, 'Like');
      await press(tester, 'Like');
      await press(tester, 'Like');
      await land(tester);
      expect(liked(), ['movie_1', 'movie_2']);
      expect(find.text('No more films'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  });

  group('a group on screen', () {
    /// Another phone. All of them share one box, which is emptied first.
    Future<TogetherRoomSession> person(WidgetTester tester, String code) async {
      await Hive.box<String>('appPrefs').clear();
      return friend(tester, code: code);
    }

    /// A room of [size] made on screen, with [others] friends in it.
    Future<List<TogetherRoomSession>> groupRoom(
        WidgetTester tester, int size, int others) async {
      await tester.pumpWidget(phone(_Films()));
      await settle(tester);
      await tap(tester, find.text('$size'));
      await tap(tester, find.text('Create room'));
      final code = hub.channels.last.code;
      return [
        for (var i = 0; i < others; i++) await person(tester, code),
      ];
    }

    for (final (size, scale) in [
      (const Size(320, 568), 2.0),
      (const Size(412, 915), 1.0),
    ]) {
      testWidgets('closest pick, then a full match, at $size', (tester) async {
        smallPhone(tester, size: size, scale: scale);
        final [b, c] = await groupRoom(tester, 3, 2);
        expect(find.text('3 of 3 in room'), findsOneWidget);

        await tap(tester, label('Like'));
        await friendLikes(tester, b, 1);
        expect(find.text("TONIGHT'S PICK"), findsNothing);
        await tap(tester, find.text('Matches (0)'));
        expect(find.text('Closest picks'), findsOneWidget);
        expect(find.text('2 of 3 want this'), findsOneWidget);

        // The open list follows the room.
        await friendLikes(tester, c, 1);
        expect(find.text('Closest picks'), findsNothing);
        expect(find.text('3 of 3 here'), findsOneWidget);
        await tester.tapAt(const Offset(10, 10));
        await settle(tester);

        // The list showed it, so no sheet follows.
        expect(find.text("TONIGHT'S PICK"), findsNothing);
        expect(find.text('Matches (1)'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await close(tester);
      });
    }

    testWidgets('the waiting screen names the size', (tester) async {
      smallPhone(tester, size: const Size(320, 568), scale: 2);
      await groupRoom(tester, 6, 0);
      expect(find.text('Waiting for friends…'), findsOneWidget);
      expect(find.textContaining('Room for 6.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester);
    });

    testWidgets('a room of six counts up and a seventh is refused',
        (tester) async {
      smallPhone(tester);
      await groupRoom(tester, 6, 5);
      expect(find.text('6 of 6 in room'), findsOneWidget);
      final late = await person(tester, hub.channels.first.code);
      expect(late.isFull, isTrue);
      expect(late.size, 6);
      await close(tester);
    });

    testWidgets('the deck can end on closest picks only', (tester) async {
      smallPhone(tester);
      await tester.pumpWidget(phone(_Films([
        [_film(1)]
      ])));
      await settle(tester);
      await tap(tester, find.text('3'));
      await tap(tester, find.text('Create room'));
      final code = hub.channels.last.code;
      final b = await person(tester, code);
      await person(tester, code);
      await friendLikes(tester, b, 1);
      await tap(tester, label('Like'));
      // One friend has not finished the one card.
      expect(
          find.text('Nothing everyone likes yet. See what most of you want. '
              'A friend is still swiping. Matches may still come.'),
          findsOneWidget);
      await tap(tester, find.text('See closest picks'));
      await tap(tester, find.text('Film 1').last);
      expect(find.text('CLOSEST PICK'), findsOneWidget);
      expect(find.text('2 of 3 want this'), findsOneWidget);
      await close(tester);
    });

    testWidgets('a guest sees the match of two when the third has gone',
        (tester) async {
      smallPhone(tester);
      final host = TogetherRoomSession.host(
          connect: hub.connect,
          buildDeck: _Films().make((
            filter: MediaFilter.both,
            moodIds: const [],
            providerIds: const [],
            watchRegion: 'US',
            shortRuntimeOnly: false,
          ), () => {}),
          size: 3,
          code: 'ABCD');
      await host.start();
      await tester.pumpWidget(phone(_Films()));
      await settle(tester);
      await join(tester, 'ABCD');
      final third = await person(tester, 'ABCD');
      host.swipe(_film(1), liked: true);
      await settle(tester);
      await tap(tester, label('Like'));
      expect(find.text("TONIGHT'S PICK"), findsNothing);

      hub.channels.lastWhere((c) => c.peerId == third.peerId).disconnect();
      await tester.pump(kAwayWait);
      await settle(tester);
      expect(find.text("TONIGHT'S PICK"), findsOneWidget);
      expect(find.text('2 of 2 here'), findsOneWidget);
      await close(tester);
      host.dispose(); // its wait for the third is a timer
    });

    testWidgets('a guest sees the creator drop out, and a full room of three',
        (tester) async {
      smallPhone(tester);
      final host = TogetherRoomSession.host(
          connect: hub.connect,
          buildDeck: _Films().make((
            filter: MediaFilter.both,
            moodIds: const [],
            providerIds: const [],
            watchRegion: 'US',
            shortRuntimeOnly: false,
          ), () => {}),
          size: 3,
          code: 'ABCD');
      await host.start();
      await tester.pumpWidget(phone(_Films()));
      await settle(tester);
      await join(tester, 'ABCD');
      expect(find.text('2 of 3 in room'), findsOneWidget);
      (hub.channels.first).disconnect();
      await settle(tester);
      expect(find.text('Creator away'), findsOneWidget);
      await close(tester);

      hub.channels.first.reconnect();
      await settle(tester);
      await person(tester, 'ABCD');
      await person(tester, 'ABCD');
      await Hive.box<String>('appPrefs').clear();
      await tester.pumpWidget(phone(_Films(), key: UniqueKey()));
      await settle(tester);
      await join(tester, 'ABCD');
      expect(find.text('Room is full (3/3)'), findsOneWidget);
      expect(find.text('This room is for 3 and every place is taken.'),
          findsOneWidget);
      await close(tester);
      host.dispose(); // its wait for the guests must end with the test
    });
  });
}
