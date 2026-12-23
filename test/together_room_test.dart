import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/services/together_room_service.dart';

import 'support/fake_room.dart';

MediaItem _card(int id, {String overview = 'o'}) => MediaItem.movie(MovieModel(
      id: id,
      title: 'Film $id',
      overview: overview,
      posterPath: '/p$id.jpg',
      voteAverage: 7,
      popularity: 1,
      genreIds: const [18],
    ));

/// Answers with the next 20 films, or the next queued answer.
class _Builder {
  int calls = 0;
  int next = 1;
  int batch = 20;
  bool fail = false;
  bool empty = false;

  Future<List<MediaItem>> call(Set<String> shown) async {
    calls++;
    if (fail) throw StateError('offline');
    if (empty) return [];
    final start = next;
    next += batch;
    return [for (var id = start; id < start + batch; id++) _card(id)];
  }
}

void main() {
  late Directory dir;
  late FakeHub hub;
  late _Builder builder;
  final sessions = <TogetherRoomSession>[];

  setUpAll(() async {
    dir = Directory.systemTemp.createTempSync('pickd_room');
    Hive.init(dir.path);
    Hive.registerAdapter(UserProfileModelAdapter());
    await HiveService.openBoxes();
  });

  tearDownAll(() async {
    await Hive.close();
    dir.deleteSync(recursive: true);
  });

  setUp(() async {
    await Hive.box<String>('appPrefs').clear();
    hub = FakeHub();
    builder = _Builder();
  });

  tearDown(() {
    for (final s in sessions) {
      s.dispose();
    }
    sessions.clear();
  });

  Future<void> settle() => pumpEventQueue(times: 200);

  Future<TogetherRoomSession> host({
    String code = 'ABCD',
    RoomDeckBuilder? build,
  }) async {
    final s = TogetherRoomSession.host(
        connect: hub.connect, buildDeck: build ?? builder.call, code: code);
    sessions.add(s);
    await s.start();
    await settle();
    return s;
  }

  Future<TogetherRoomSession> guest({Set<String> hidden = const {}}) async {
    final s = TogetherRoomSession.guest(
        connect: hub.connect, code: 'ABCD', hidden: hidden);
    sessions.add(s);
    await s.start();
    await settle();
    return s;
  }

  FakeRoomChannel channelOf(TogetherRoomSession s) =>
      hub.channels.lastWhere((c) => c.peerId == s.peerId);

  List<String> keys(List<MediaItem> items) =>
      [for (final i in items) i.mediaKey];

  /// Swipes the next card, liking it when it is one of [like].
  Future<void> swipeTo(TogetherRoomSession s, int count,
      {Set<int> like = const {}}) async {
    for (var i = 0; i < count; i++) {
      final card = s.cards[s.cards.length - s.left];
      s.swipe(card, liked: like.contains(card.id));
      await settle();
    }
  }

  Future<void> say(
      FakeRoomChannel from, String event, Map<String, dynamic> body) async {
    await from.send(event, body);
    await settle();
  }

  /// A phone that is in the room but is not a session.
  Future<FakeRoomChannel> stranger() async {
    final channel = hub.connect('ABCD', 'STRANGER') as FakeRoomChannel;
    channel.online = true;
    return channel;
  }

  group('codes', () {
    test('use the safe alphabet and four characters', () {
      expect(kRoomAlphabet, hasLength(31));
      for (final c in '0O1IL'.split('')) {
        expect(kRoomAlphabet, isNot(contains(c)));
      }
      for (var i = 0; i < 500; i++) {
        final code = newRoomCode();
        expect(code, hasLength(4));
        expect(parseRoomCode(code), code);
      }
    });

    test('typed codes are tidied and bad ones refused', () {
      expect(parseRoomCode(' ab2z '), 'AB2Z');
      for (final bad in ['', 'ABC', 'ABCDE', 'AB0D', 'ABOD', 'AB-D']) {
        expect(parseRoomCode(bad), isNull, reason: bad);
      }
    });
  });

  group('match engine', () {
    late TogetherMatchTracker t;
    setUp(() => t = TogetherMatchTracker()..addToDeck(['movie_1', 'movie_2']));

    test('matches whoever likes last, once', () {
      expect(t.partnerState(1, {'movie_1'}, {}), isFalse);
      expect(t.like('movie_1'), isTrue);
      expect(t.like('movie_2'), isFalse);
      expect(t.partnerState(2, {'movie_1', 'movie_2'}, {}), isTrue);
      expect(t.partnerState(2, {'movie_1', 'movie_2'}, {}), isFalse);
      expect(t.matches, ['movie_1', 'movie_2']);
    });

    test('an undo takes the like back but never the match', () {
      t.like('movie_1');
      t.unlike('movie_1');
      expect(t.partnerState(1, {'movie_1'}, {}), isFalse);
      // The partner matched as this phone undid: both keep the match.
      expect(t.partnerState(2, {'movie_1'}, {'movie_1'}), isTrue);
      expect(t.partnerState(3, {}, {}), isFalse);
      expect(t.matches, ['movie_1']);
    });

    test('an older state is ignored', () {
      t.partnerState(10, {}, {});
      t.like('movie_1');
      expect(t.partnerState(9, {'movie_1'}, {'movie_1'}), isFalse);
      expect(t.matches, isEmpty);
    });

    test('a title outside the deck waits until the deck has it', () {
      t.like('movie_3');
      expect(t.partnerState(1, {'movie_3'}, {'movie_4'}), isFalse);
      expect(t.addToDeck(['movie_3']), isTrue);
      expect(t.matches, ['movie_3']);
    });
  });

  group('two phones', () {
    test('get the same deck and match in both directions', () async {
      final h = await host();
      final g = await guest();
      expect(g.hasDeck, isTrue);
      expect(keys(g.cards), keys(h.cards));
      expect((h.partnerHere, g.partnerHere), (true, true));

      await swipeTo(h, 2, like: {2});
      await swipeTo(g, 3, like: {2, 3});
      await swipeTo(h, 1, like: {3});
      expect(keys(h.matches), ['movie_2', 'movie_3']);
      expect(keys(g.matches), ['movie_2', 'movie_3']);
    });

    test('long overviews are cut for the guest only', () async {
      final h = await host(build: (_) async => [_card(1, overview: 'x' * 500)]);
      final g = await guest();
      expect(g.cards.single.overview, hasLength(180));
      expect(h.cards.single.overview, hasLength(500));
    });

    test('a long label is cut, not refused', () async {
      final s = TogetherRoomSession.host(
          connect: hub.connect,
          buildDeck: builder.call,
          code: 'ABCD',
          label: '🎬' * 200);
      sessions.add(s);
      await s.start();
      await settle();
      final g = await guest();
      expect(g.label, '🎬' * 80);
      expect(g.cards, hasLength(20));
    });

    test('a like sent while the other is away matches after the reconnect',
        () async {
      final h = await host();
      final g = await guest();
      for (final away in [h, g]) {
        final here = identical(away, h) ? g : h;
        channelOf(away).disconnect();
        await settle();
        expect(here.partnerHere, isFalse);

        final card = here.cards[here.cards.length - here.left];
        here.swipe(card, liked: true);
        // The away phone liked it before leaving the deck screen.
        away.swipe(card, liked: true);
        await settle();
        expect(keys(here.matches), isNot(contains(card.mediaKey)));

        channelOf(away).reconnect();
        await settle();
        expect(keys(h.matches), contains(card.mediaKey));
        expect(keys(g.matches), contains(card.mediaKey));
      }
    });

    test('a guest who joins before the deck is ready gets it', () async {
      final cards = Completer<List<MediaItem>>();
      final s = TogetherRoomSession.host(
          connect: hub.connect, buildDeck: (_) => cards.future, code: 'ABCD');
      sessions.add(s);
      final started = s.start();
      await settle();
      final g = await guest();
      expect(g.hasDeck, isFalse);
      // No state before there is a deck: 0 left would ask for more.
      expect(hub.sent.where((m) => m.$2 == 'state'), isEmpty);

      cards.complete([_card(1)]);
      await started;
      await settle();
      expect(keys(g.cards), ['movie_1']);
    });

    test('a guest who joined while the host was away gets the deck', () async {
      final h = await host();
      channelOf(h).disconnect();
      final g = await guest();
      expect(g.hasDeck, isFalse);
      channelOf(h).reconnect();
      await settle();
      expect(g.cards, hasLength(20));
    });

    test('a third phone is refused and leaves', () async {
      final h = await host();
      final g = await guest();
      await Hive.box<String>('appPrefs').clear(); // another phone
      final third = await guest();
      expect(third.isFull, isTrue);
      expect(third.cards, isEmpty);
      expect(channelOf(third).closed, isTrue);
      expect((g.isFull, h.partnerHere), (false, true));
    });

    test('the same guest returns to their seat with the matches', () async {
      final h = await host();
      final g = await guest();
      await swipeTo(h, 1, like: {1});
      await swipeTo(g, 1, like: {1});
      final id = g.peerId;
      channelOf(g).disconnect(); // crashed

      final back = await guest();
      expect(back.peerId, id);
      expect(back.isFull, isFalse);
      expect(keys(back.matches), ['movie_1']);
      expect(HiveService.getLastRoom(), (code: 'ABCD', peerId: id));
    });

    test('watched titles are hidden on the guest phone only', () async {
      final h = await host();
      final g = await guest(hidden: {'movie_1'});
      expect(keys(g.cards).first, 'movie_2');
      expect((h.cards.length, g.cards.length), (20, 19));
    });

    test('dispose leaves the channel and ignores later calls', () async {
      final s = TogetherRoomSession.host(
          connect: hub.connect, buildDeck: builder.call, code: 'ABCD');
      await s.start();
      await settle();
      final channel = channelOf(s);
      s.dispose();
      expect(channel.closed, isTrue);
      channel.onStatus!(true);
      channel.onMessage!('hello', {'peerId': 'P', 'role': 'guest'});
    });
  });

  group('more cards', () {
    test('either person at 5 left brings the next 20', () async {
      final h = await host();
      final g = await guest();
      await swipeTo(g, 14);
      expect(builder.calls, 1);
      await swipeTo(g, 1);
      expect(builder.calls, 2);
      expect((h.cards.length, g.cards.length), (40, 40));
      await swipeTo(h, 15);
      expect(builder.calls, 2);
      await swipeTo(h, 20);
      expect(builder.calls, 3);
      expect(g.cards, hasLength(60));
    });

    test('a guest who runs low while offline still gets more', () async {
      await host();
      final g = await guest();
      channelOf(g).disconnect();
      await swipeTo(g, 17);
      expect(builder.calls, 1);
      channelOf(g).reconnect();
      await settle();
      expect(builder.calls, 2);
      expect(g.cards, hasLength(40));
    });

    test('a failed build can be tried again and is not the end', () async {
      builder.fail = true;
      final h = await host();
      expect((h.buildFailed, h.hasDeck, h.atEnd), (true, false, false));
      builder.fail = false;
      await h.retry();
      await settle();
      expect((h.buildFailed, h.cards.length), (false, 20));
    });

    test('nothing more ends the room for both', () async {
      final h = await host();
      final g = await guest();
      builder.empty = true;
      await swipeTo(h, 15);
      expect((h.atEnd, g.atEnd), (true, true));
      await swipeTo(h, 1);
      expect(builder.calls, 2);
    });

    test('a room stops at 100 cards', () async {
      builder.batch = 45;
      final h = await host();
      final g = await guest();
      await swipeTo(h, 40);
      await swipeTo(h, 45);
      expect((h.cards.length, g.cards.length), (100, 100));
      expect((h.atEnd, g.atEnd), (true, true));
      await swipeTo(h, 15);
      expect(builder.calls, 3);
    });
  });

  test('a host who finds another host on the code takes a new one', () async {
    final first = await host();
    final second = await host();
    expect(first.code, 'ABCD');
    expect(second.code, isNot('ABCD'));
    expect(parseRoomCode(second.code), second.code);
  });

  group('bad data', () {
    Map<String, dynamic> card(Map<String, dynamic> change) =>
        {...HiveService.cardToJson(_card(1)), ...change};

    test('a bad card is skipped and good ones are kept', () async {
      final g = await guest();
      final host = await stranger();
      await say(host, 'deck', {
        'peerId': 'STRANGER',
        'guestId': g.peerId,
        'label': 'Movies',
        'end': false,
        'cards': [
          'nonsense',
          card({'id': '2'}),
          card({'id': 2.5}),
          card({'id': -1}),
          card({'id': 3, 'mediaType': 'person'}),
          card({'id': 4, 'posterPath': 'https://example.com/a.jpg'}),
          card({'id': 5, 'backdropPath': 7}),
          card({'id': 6, 'title': 'x' * 301}),
          card({'id': 7, 'overview': 'x' * 361}),
          card({'id': 8, 'genreIds': ['18']}),
          card({'id': 9, 'voteAverage': 'high'}),
          card({'id': 10, 'year': null}),
          card({'id': 11}),
          card({'id': 11}),
        ],
      });
      expect(keys(g.cards), ['movie_11']);
      expect(g.label, 'Movies');
    });

    test('a bad deck is ignored', () async {
      final g = await guest();
      final host = await stranger();
      final good = <String, dynamic>{
        'peerId': 'STRANGER',
        'guestId': g.peerId,
        'label': 'Movies',
        'end': false,
        'cards': [card({})],
      };
      for (final bad in <Map<String, dynamic>>[
        {'peerId': 5},
        {'peerId': ''},
        {'peerId': 'x' * 65},
        {'guestId': null},
        {'label': 'x' * 161},
        {'end': 'no'},
        {'cards': {}},
        {'cards': List.filled(101, card({}))},
      ]) {
        await say(host, 'deck', {...good, ...bad});
        expect(g.hasDeck, isFalse, reason: '$bad');
        expect(g.isFull, isFalse, reason: '$bad');
      }
      await say(host, 'deck', good);
      expect(g.hasDeck, isTrue);
    });

    test('a bad or unknown state changes nothing', () async {
      final h = await host();
      final g = await guest();
      await swipeTo(h, 1, like: {1});
      final other = await stranger();
      final good = <String, dynamic>{
        'peerId': g.peerId,
        'rev': 1 << 50,
        'likes': ['movie_1'],
        'matches': <String>[],
        'left': 19,
      };
      for (final bad in <Map<String, dynamic>>[
        {'peerId': 'STRANGER'},
        {'rev': '1'},
        {'left': -1},
        {'left': 101},
        {'likes': 'movie_1'},
        {'likes': ['movie_1', 'film_2']},
        {'matches': [1]},
        {'matches': List.filled(101, 'movie_1')},
      ]) {
        await say(other, 'state', {...good, ...bad});
        expect(h.matches, isEmpty, reason: '$bad');
      }
      // A match for a title that is not in the deck is not taken.
      await say(other, 'state', {...good, 'likes': [], 'matches': ['movie_999']});
      expect(h.matches, isEmpty);
      await say(other, 'state', {...good, 'rev': (1 << 50) + 1});
      expect(keys(h.matches), ['movie_1']);
    });

    test('a state that arrives before its deck is kept', () async {
      final g = await guest();
      final host = await stranger();
      await say(host, 'state', {
        'peerId': 'STRANGER',
        'rev': 1,
        'likes': ['movie_1'],
        'matches': ['movie_1'],
        'left': 3,
      });
      await say(host, 'deck', {
        'peerId': 'STRANGER',
        'guestId': g.peerId,
        'label': '',
        'end': false,
        'cards': [card({})],
      });
      expect(keys(g.matches), ['movie_1']);
    });
  });

  group('the room a guest keeps', () {
    Future<TogetherRoomSession> join(String code) async {
      final s = TogetherRoomSession.guest(connect: hub.connect, code: code);
      sessions.add(s);
      await s.start();
      await settle();
      return s;
    }

    Future<void> leave(TogetherRoomSession s) async {
      sessions.remove(s);
      s.dispose();
      await settle();
    }

    test('a wrong code does not replace the room that worked', () async {
      await host();
      final first = await join('ABCD');
      final id = first.peerId;
      await leave(first);

      await leave(await join('WXYZ')); // nobody there
      expect(HiveService.getLastRoom(), (code: 'ABCD', peerId: id));

      final back = await join('ABCD');
      expect(back.peerId, id);
      expect(back.isFull, isFalse);
      expect(back.hasDeck, isTrue);
    });

    test('leaving before the films arrive still keeps the seat', () async {
      final films = Completer<List<MediaItem>>();
      final s = TogetherRoomSession.host(
          connect: hub.connect, buildDeck: (_) => films.future, code: 'ABCD');
      sessions.add(s);
      unawaited(s.start());
      await settle();
      final early = await join('ABCD');
      final id = early.peerId;
      expect(HiveService.getLastRoom(), isNull);
      await leave(early);

      films.complete([_card(1)]);
      await settle();
      final back = await join('ABCD');
      expect(back.peerId, id);
      expect(back.isFull, isFalse);
      expect(HiveService.getLastRoom(), (code: 'ABCD', peerId: id));
    });
  });
}
