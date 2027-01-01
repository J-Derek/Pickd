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
    await HiveService.clearPastMatches();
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

  group('a message that never arrives', () {
    const short = Duration(milliseconds: 100);
    Future<void> quiet() async {
      await Future<void>.delayed(short * 4);
      await settle();
    }

    /// A creator and [size] - 1 guests, each with the short waits.
    Future<List<TogetherRoomSession>> quick(int size) async {
      final people = [
        TogetherRoomSession.host(
            connect: hub.connect,
            buildDeck: builder.call,
            code: 'ABCD',
            size: size,
            catchUpWait: short,
            repeatAfter: short)
      ];
      sessions.add(people.first);
      await people.first.start();
      await settle();
      for (var i = 1; i < size; i++) {
        await Hive.box<String>('appPrefs').clear();
        final g = TogetherRoomSession.guest(
            connect: hub.connect,
            code: 'ABCD',
            catchUpWait: short,
            repeatAfter: short);
        sessions.add(g);
        people.add(g);
        await g.start();
        await settle();
      }
      return people;
    }

    /// Loses the next [event] that would reach [to].
    void loseOne(TogetherRoomSession to, String event) {
      var lost = false;
      hub.lose = (peer, e, _) {
        if (lost || peer != to.peerId || e != event) return false;
        return lost = true;
      };
    }

    Future<void> likeFilm(TogetherRoomSession s, int id) async {
      s.swipe(s.cards.firstWhere((c) => c.id == id), liked: true);
      await settle();
    }

    for (final size in [2, 3]) {
      test('room of $size: a lost batch of films is asked for', () async {
        final people = await quick(size);
        loseOne(people.last, 'deck');
        await swipeTo(people.first, 15);
        expect(people.last.cards, hasLength(20));
        await quiet();
        expect(people.last.cards, hasLength(40));
      });

      test('room of $size: a lost last like still matches', () async {
        final people = await quick(size);
        for (final p in people.take(size - 1)) {
          await likeFilm(p, 1);
        }
        loseOne(people.first, 'state');
        await likeFilm(people.last, 1);
        expect(people.first.matches, isEmpty);
        await quiet();
        for (final p in people) {
          expect(keys(p.matches), ['movie_1']);
        }
      });

      test('room of $size: lost news of a match still arrives', () async {
        final people = await quick(size);
        for (final p in people.skip(1)) {
          await likeFilm(p, 1);
        }
        loseOne(people.last, 'state');
        await likeFilm(people.first, 1);
        await quiet();
        for (final p in people) {
          expect(keys(p.matches), ['movie_1']);
        }
      });
    }

    test('a creator back in a full room of six is sent no hellos, sends no films',
        () async {
      final people = await quick(6);
      channelOf(people.first).disconnect();
      await settle();
      hub.sent.clear();
      channelOf(people.first).reconnect();
      await settle();
      expect([for (final m in hub.sent) if (m.$2 == 'hello') m.$1],
          [people.first.peerId]);
      expect(hub.sent.where((m) => m.$2 == 'deck'), isEmpty);
      expect([for (final p in people) p.here], everyElement(6));
    });

    test('films built while the creator was away are sent once on return',
        () async {
      final people = await quick(3);
      channelOf(people.first).disconnect();
      await settle();
      await swipeTo(people.first, 15);
      hub.sent.clear();
      channelOf(people.first).reconnect();
      await quiet();
      expect(hub.sent.where((m) => m.$2 == 'deck'), hasLength(1));
      expect([for (final p in people) p.cards.length], everyElement(40));
    });

    test('a batch no guest got is asked for by one of them only', () async {
      final people = await quick(6);
      final missed = <String>{};
      hub.lose = (to, event, _) => event == 'deck' && missed.add(to);
      hub.sent.clear();
      await swipeTo(people.first, 15);
      expect(missed, hasLength(5));
      await Future<void>.delayed(short * 8);
      await settle();
      expect([for (final p in people) p.cards.length], everyElement(40));
      expect(hub.sent.where((m) => m.$2 == 'hello'), hasLength(1));
    });

    test('a quiet room stops sending', () async {
      final people = await quick(6);
      await likeFilm(people[1], 1);
      await quiet();
      final sent = hub.sent.length;
      await quiet();
      expect(hub.sent.length, sent);
    });
  });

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
          card({
            'id': 8,
            'genreIds': ['18']
          }),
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
        {
          'likes': ['movie_1', 'film_2']
        },
        {
          'matches': [1]
        },
        {'matches': List.filled(101, 'movie_1')},
      ]) {
        await say(other, 'state', {...good, ...bad});
        expect(h.matches, isEmpty, reason: '$bad');
      }
      // A match for a title that is not in the deck is not taken.
      await say(other, 'state', {
        ...good,
        'likes': [],
        'matches': ['movie_999']
      });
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

  group('the group tally', () {
    test('with places empty, everyone must like it and there must be three',
        () {
      final t = TogetherGroupTally();
      t.update('b', 1, {'movie_1', 'movie_2'});
      t.settle(['b'], {'movie_1'}, ['movie_1', 'movie_2']);
      expect(t.matches, isEmpty);
      t.update('c', 1, {'movie_1'});
      t.settle(['b', 'c'], {'movie_1'}, ['movie_1', 'movie_2']);
      expect(t.matches, {'movie_1': 3});
    });

    test('once every place was taken, two are enough but one is not', () {
      final t = TogetherGroupTally();
      t.update('b', 1, {'movie_1'});
      t.settle([], {'movie_1'}, ['movie_1'], full: true);
      expect(t.matches, isEmpty);
      t.settle(['b'], {'movie_1'}, ['movie_1'], full: true);
      expect(t.matches, {'movie_1': 2});
      expect(t.closest, isEmpty);
    });

    test('closest picks are more than half, and go both ways', () {
      final t = TogetherGroupTally();
      final deck = ['movie_1', 'movie_2'];
      t.update('b', 1, {'movie_1', 'movie_2'});
      t.update('c', 1, {});
      t.update('d', 1, {'movie_2'});
      t.settle(['b', 'c', 'd'], {'movie_1', 'movie_2'}, deck);
      // Two of four is not most.
      expect(t.closest, {'movie_2': 3});
      t.update('d', 2, {});
      expect(t.settle(['b', 'c', 'd'], {'movie_1', 'movie_2'}, deck), isTrue);
      expect(t.closest, isEmpty);
    });

    test('an older list is ignored and a shown match is kept', () {
      final t = TogetherGroupTally();
      t.update('b', 5, {'movie_1'});
      t.update('c', 5, {'movie_1'});
      t.settle(['b', 'c'], {'movie_1'}, ['movie_1']);
      expect(t.update('b', 4, {}), isFalse);
      t.update('b', 6, {});
      t.settle(['b'], {}, ['movie_1']);
      expect(t.matches, {'movie_1': 3});
    });
  });

  group('rooms of three or more', () {
    Future<TogetherRoomSession> groupHost(int size,
        {Duration awayWait = kAwayWait}) async {
      final s = TogetherRoomSession.host(
          connect: hub.connect,
          buildDeck: builder.call,
          code: 'ABCD',
          size: size,
          awayWait: awayWait);
      sessions.add(s);
      await s.start();
      await settle();
      return s;
    }

    /// Another phone. All of them share one test box, which is emptied first.
    Future<TogetherRoomSession> person() async {
      await Hive.box<String>('appPrefs').clear();
      return guest();
    }

    Future<List<TogetherRoomSession>> room(int size,
        {Duration awayWait = kAwayWait}) async {
      final people = [await groupHost(size, awayWait: awayWait)];
      for (var i = 1; i < size; i++) {
        people.add(await person());
      }
      expect({for (final p in people) p.peerId}, hasLength(size));
      return people;
    }

    Future<void> like(TogetherRoomSession s, int id) async {
      s.swipe(s.cards.firstWhere((c) => c.id == id), liked: true);
      await settle();
    }

    Future<void> drop(TogetherRoomSession s) async {
      channelOf(s).disconnect();
      await settle();
    }

    const wait = Duration(milliseconds: 200);
    Future<void> waitOut() async {
      await Future<void>.delayed(wait * 2);
      await settle();
    }

    for (final size in [3, 6]) {
      test('a room of $size matches only when everyone likes it', () async {
        final people = await room(size);
        for (final p in people) {
          expect(p.size, size);
          expect(p.here, size);
          expect(p.hasDeck, isTrue);
        }
        expect(people.first.allSeated, isTrue);
        for (final p in people.take(size - 1)) {
          await like(p, 1);
        }
        for (final p in people) {
          expect(p.matches, isEmpty);
          expect(keys([for (final c in p.closest) c.$1]), ['movie_1']);
          expect(p.closest.single.$2, size - 1);
          expect(p.counted, size);
        }
        await like(people.last, 1);
        for (final p in people) {
          expect(keys(p.matches), ['movie_1']);
          expect(p.matchedBy('movie_1'), size);
          expect(p.closest, isEmpty);
        }
      });
    }

    test('every phone lists the closest picks in the same order', () async {
      hub.reorder = true;
      final people = await room(6);
      for (final id in [3, 1, 2]) {
        for (final p in people.take(4)) {
          await like(p, id);
        }
      }
      for (final p in people) {
        expect(keys([for (final c in p.closest) c.$1]),
            ['movie_1', 'movie_2', 'movie_3']);
      }
    });

    test('a phone that returns lists the matches in the order they happened',
        () async {
      final people = await room(3);
      for (final id in [2, 1]) {
        for (final p in people) {
          await like(p, id);
        }
      }
      hub.reorder = true;
      final id = people[2].peerId;
      people[2].dispose();
      sessions.remove(people[2]);
      await Hive.box<String>('appPrefs').clear();
      await HiveService.setLastRoom('ABCD', id, joined: false);
      final back = await guest();
      expect(back.peerId, id);
      expect(keys(back.matches), ['movie_2', 'movie_1']);
    });

    test('empty places do not block, but two people are not a full match',
        () async {
      final a = await groupHost(6);
      final b = await person();
      await like(a, 1);
      await like(b, 1);
      expect(a.matches, isEmpty);
      expect(a.counted, 2);
      final c = await person();
      await like(c, 1);
      for (final p in [a, b, c]) {
        expect(keys(p.matches), ['movie_1']);
        expect(p.matchedBy('movie_1'), 3);
      }
    });

    test('two who want the last place at once: one gets it', () async {
      final a = await groupHost(3);
      await person();
      await Hive.box<String>('appPrefs').clear();
      final late = [
        for (var i = 0; i < 2; i++)
          TogetherRoomSession.guest(connect: hub.connect, code: 'ABCD')
      ];
      sessions.addAll(late);
      await Future.wait([for (final s in late) s.start()]);
      await settle();
      expect(late.first.peerId, isNot(late.last.peerId));
      expect([for (final s in late) s.isFull]..sort((x, y) => x ? 1 : -1),
          [false, true]);
      expect(late.firstWhere((s) => !s.isFull).hasDeck, isTrue);
      expect(a.here, 3);
    });

    test('a fourth phone in a full room of three is told it is full', () async {
      await room(3);
      final d = await person();
      expect(d.isFull, isTrue);
      expect(d.size, 3);
    });

    test('someone gone stops counting after the wait, not before', () async {
      final people = await room(4, awayWait: wait);
      final [a, b, c, d] = people;
      for (final p in [a, b, c]) {
        await like(p, 1);
      }
      expect(a.matches, isEmpty);
      await drop(d);
      expect(a.here, 3);
      expect(a.matches, isEmpty);
      expect(a.counted, 4);
      await waitOut();
      for (final p in [a, b, c]) {
        expect(keys(p.matches), ['movie_1']);
        expect(p.matchedBy('movie_1'), 3);
        expect(p.counted, 3);
      }
    });

    test('back within the wait, they never stop counting', () async {
      final [a, b, c, d] = await room(4, awayWait: wait);
      for (final p in [a, b, c]) {
        await like(p, 1);
      }
      await drop(d);
      channelOf(d).reconnect();
      await settle();
      await waitOut();
      expect(a.matches, isEmpty);
      expect(a.counted, 4);
    });

    test('back after it, they count again and a shown match stays', () async {
      final [a, b, c, d] = await room(4, awayWait: wait);
      for (final p in [a, b, c]) {
        await like(p, 1);
      }
      await drop(d);
      await waitOut();
      channelOf(d).reconnect();
      await settle();
      expect(a.counted, 4);
      expect(keys(d.matches), ['movie_1']);
      expect(d.matchedBy('movie_1'), 3);
      for (final p in [a, b, c]) {
        await like(p, 2);
      }
      expect(keys(a.matches), ['movie_1']);
      await like(d, 2);
      expect(keys(a.matches), ['movie_1', 'movie_2']);
      expect(a.matchedBy('movie_2'), 4);
    });

    test('a full room of three with one gone matches after the wait', () async {
      final [a, b, c] = await room(3, awayWait: wait);
      await like(a, 1);
      await like(b, 1);
      await drop(c);
      expect(a.matches, isEmpty);
      expect(a.counted, 3);
      await waitOut();
      for (final p in [a, b]) {
        expect(keys(p.matches), ['movie_1']);
        expect(p.matchedBy('movie_1'), 2);
        expect(p.counted, 2);
        expect(p.closest, isEmpty);
      }
    });

    test('within the wait, two of a full three are not a match', () async {
      final [a, b, c] = await room(3, awayWait: wait);
      await like(a, 1);
      await like(b, 1);
      await drop(c);
      channelOf(c).reconnect();
      await settle();
      await waitOut();
      expect(a.matches, isEmpty);
      expect(a.counted, 3);
    });

    test('a room of three that never filled needs three', () async {
      final a = await groupHost(3, awayWait: wait);
      final b = await person();
      await like(a, 1);
      await like(b, 1);
      await waitOut();
      expect(a.matches, isEmpty);
      expect(b.matches, isEmpty);
    });

    test('a room of six can end with two, but one alone matches nothing',
        () async {
      final people = await room(6, awayWait: wait);
      final [a, b, ...others] = people;
      await like(a, 1);
      await like(b, 1);
      for (final p in others) {
        await drop(p);
      }
      expect(a.matches, isEmpty);
      await waitOut();
      for (final p in [a, b]) {
        expect(keys(p.matches), ['movie_1']);
        expect(p.matchedBy('movie_1'), 2);
      }
      await drop(b);
      await waitOut();
      await like(a, 2);
      expect(keys(a.matches), ['movie_1']);
      expect(a.counted, 1);
    });

    test('back after a match of two, they count for the films after', () async {
      final [a, b, c] = await room(3, awayWait: wait);
      await like(a, 1);
      await like(b, 1);
      await drop(c);
      await waitOut();
      channelOf(c).reconnect();
      await settle();
      expect(a.counted, 3);
      expect(c.matchedBy('movie_1'), 2);
      await like(a, 2);
      await like(b, 2);
      expect(keys(a.matches), ['movie_1']);
      await like(c, 2);
      expect(keys(a.matches), ['movie_1', 'movie_2']);
      expect(a.matchedBy('movie_2'), 3);
    });

    test('leaving for good keeps the place for that phone only', () async {
      await groupHost(3);
      await person();
      await Hive.box<String>('appPrefs').clear();
      final c = await guest();
      final saved = c.peerId;
      c.dispose();
      sessions.remove(c);
      await settle();
      final stranger = await person();
      expect(stranger.isFull, isTrue);
      await Hive.box<String>('appPrefs').clear();
      await HiveService.setLastRoom('ABCD', saved);
      final back = await guest();
      expect(back.peerId, saved);
      expect(back.isFull, isFalse);
      expect(back.hasDeck, isTrue);
    });

    /// The same person, with their app started again.
    Future<TogetherRoomSession> restart(TogetherRoomSession s) async {
      final saved = s.peerId;
      s.dispose();
      sessions.remove(s);
      await settle();
      await Hive.box<String>('appPrefs').clear();
      await HiveService.setLastRoom('ABCD', saved);
      return guest();
    }

    test('a returning phone keeps what it had liked', () async {
      final [a, b, c] = await room(3);
      await like(c, 1);
      final again = await restart(c);
      // Another like does not wipe the old one.
      await like(again, 2);
      await like(a, 1);
      await like(b, 1);
      expect(keys(a.matches), ['movie_1']);
      expect(keys(again.matches), ['movie_1']);
    });

    test('and skipping the film this time takes the like back', () async {
      final [a, b, c] = await room(3);
      await like(c, 1);
      // A phone that also lost its place is shown the film again.
      await Hive.box<String>('appPrefs').delete('lastRoomProgress');
      final again = await restart(c);
      await swipeTo(again, 1);
      await like(a, 1);
      await like(b, 1);
      expect(a.matches, isEmpty);
    });

    test('the creator leaving keeps matches and marks no one full', () async {
      final [a, b, c] = await room(3);
      for (final p in [a, b, c]) {
        await like(p, 1);
      }
      a.dispose();
      sessions.remove(a);
      await settle();
      for (final p in [b, c]) {
        expect(p.hostHere, isFalse);
        expect(p.isFull, isFalse);
        expect(p.here, 2);
        expect(keys(p.matches), ['movie_1']);
      }
    });

    test('the creator losing signal ends nothing, and no one is dropped',
        () async {
      final [a, b, c] = await room(3, awayWait: wait);
      await drop(a);
      await waitOut();
      expect(b.hostHere, isFalse);
      expect(b.isFull, isFalse);
      expect(b.here, 2);
      channelOf(a).reconnect();
      await settle();
      await waitOut();
      expect(a.counted, 3);
      for (final p in [a, b, c]) {
        await like(p, 1);
      }
      expect(keys(b.matches), ['movie_1']);
    });

    test('more cards come when any one phone runs low', () async {
      final [_, b, _] = await room(3);
      await swipeTo(b, 15);
      expect(builder.calls, 2);
    });

    test('an app from before groups gets no place and is told it is full',
        () async {
      final a = await groupHost(3);
      final old = await stranger();
      await say(old, 'hello', {'peerId': 'STRANGER', 'role': 'guest'});
      final (_, _, deck) = hub.sent.lastWhere((m) => m.$2 == 'deck');
      expect(deck['guestId'], 'group');
      expect(deck['guestIds'], isEmpty);
      expect(a.hasPartner, isFalse);
    });
  });

  test('a deck that names no size is a room of two', () async {
    final b = await guest();
    final host = await stranger();
    await say(host, 'deck', {
      'peerId': 'STRANGER',
      'guestId': b.peerId,
      'label': '',
      'end': false,
      'cards': [HiveService.cardToJson(_card(1))],
    });
    expect(b.size, 2);
    expect(b.hasDeck, isTrue);
  });

  group('closed and opened again', () {
    Future<TogetherRoomSession> reopen(TogetherRoomSession s) {
      channelOf(s).disconnect(); // force-stopped
      s.dispose();
      sessions.remove(s);
      return guest();
    }

    int front(TogetherRoomSession s) => s.cards[s.cards.length - s.left].id;

    test('a guest carries on, and an earlier like can still match', () async {
      final h = await host();
      final g = await guest();
      await swipeTo(g, 3, like: {1});

      final back = await reopen(g);
      expect(front(back), 4);
      // Only now does the host like it.
      await swipeTo(h, 1, like: {1});
      expect(keys(h.matches), ['movie_1']);
      expect(keys(back.matches), ['movie_1']);
    });

    test('matches seen stay listed, and only new ones are still to show',
        () async {
      final h = await host();
      final g = await guest();
      await swipeTo(h, 2, like: {1, 2});
      await swipeTo(g, 1, like: {1});
      g.sawMatches(g.newMatches);
      await swipeTo(g, 1, like: {2});

      final back = await reopen(g);
      expect(keys(back.matches), ['movie_1', 'movie_2']);
      expect(keys(back.newMatches), ['movie_2']);
    });

    test('Undo steps back a film, also in what is remembered', () async {
      await host();
      final g = await guest();
      await swipeTo(g, 3);
      final back = await reopen(g);
      final card = back.cards[3];
      back.swipe(card, liked: true);
      back.undo(card);
      await settle();
      expect(front(back), 4);
      expect(front(await reopen(back)), 4);
    });

    test('the same code with another room behind it starts fresh', () async {
      final h = await host();
      final g = await guest();
      await swipeTo(g, 3, like: {1});
      g.sawMatches(g.matches);
      h.dispose();
      sessions.remove(h);
      channelOf(g).disconnect();
      g.dispose();
      sessions.remove(g);
      await settle();

      builder.next = 1; // the same films again
      final other = await host();
      final back = await guest();
      expect(front(back), 1);
      await swipeTo(other, 1, like: {1});
      expect(back.matches, isEmpty);
    });

    test('a guest of a group carries on too', () async {
      await HiveService.setLastRoom('ABCD', 'x', joined: false);
      final h = TogetherRoomSession.host(
          connect: hub.connect, buildDeck: builder.call, code: 'ABCD', size: 3);
      sessions.add(h);
      await h.start();
      await settle();
      final g = await guest();
      await swipeTo(g, 3, like: {2});
      final back = await reopen(g);
      expect(back.peerId, g.peerId);
      expect(front(back), 4);
    });
  });

  group('after the last card', () {
    const done = (swiping: 0, away: 0, allDone: true);
    const one = (swiping: 1, away: 0, allDone: false);
    const gone = (swiping: 0, away: 1, allDone: false);
    const unknown = (swiping: 0, away: 0, allDone: false);

    /// A room of [size] for one batch, so the deck ends after 20 cards.
    Future<List<TogetherRoomSession>> room(int size,
        {Duration awayWait = kAwayWait,
        Duration repeatAfter = kRepeatAfter}) async {
      var built = false;
      final h = TogetherRoomSession.host(
          connect: hub.connect,
          buildDeck: (shown) async {
            if (built) return [];
            built = true;
            return [for (var id = 1; id <= 20; id++) _card(id)];
          },
          code: 'ABCD',
          size: size,
          awayWait: awayWait,
          repeatAfter: repeatAfter);
      sessions.add(h);
      await h.start();
      await settle();
      final people = [h];
      for (var i = 1; i < size; i++) {
        await Hive.box<String>('appPrefs').clear();
        final g = TogetherRoomSession.guest(
            connect: hub.connect, code: 'ABCD', repeatAfter: repeatAfter);
        sessions.add(g);
        await g.start();
        await settle();
        people.add(g);
      }
      return people;
    }

    /// A phone as beta 6 sends: no 'v', and nothing when it finishes.
    Future<void> oldState(FakeRoomChannel from, {int left = 5}) =>
        say(from, 'state', {
          'peerId': from.peerId,
          'rev': DateTime.now().millisecondsSinceEpoch + 100000,
          'likes': <String>[],
          'matches': <String>[],
          'left': left,
        });

    test('in a room of two each is told when the other finishes', () async {
      final [h, g] = await room(2);
      expect(h.others, one);
      expect(g.others, one);

      var heard = 0;
      h.addListener(() => heard++);
      hub.sent.clear();
      await swipeTo(g, 20); // all skipped
      expect(h.others, done);
      expect(heard, greaterThan(0));
      expect(g.others, one);
      // Said at five left and at none, and not for the cards in between.
      expect([
        for (final m in hub.sent)
          if (m.$1 == g.peerId) m.$3['left']
      ], [
        5,
        0
      ]);

      await swipeTo(h, 20);
      expect(g.others, done);
    });

    test('Undo after the last card is said too', () async {
      final [h, g] = await room(2);
      await swipeTo(g, 20);
      g.undo(g.cards.last);
      await settle();
      expect(h.others, one);
    });

    test('a friend who left with cards to go is away, one who finished is done',
        () async {
      final [h, g] = await room(2);
      channelOf(g).disconnect();
      await settle();
      expect(h.others, gone);
      channelOf(g).reconnect();
      await settle();
      await swipeTo(g, 20);
      channelOf(g).disconnect();
      await settle();
      expect(h.others, done);
    });

    test('a lost last word is made good by the repeat', () async {
      const short = Duration(milliseconds: 100);
      final [h, g] = await room(2, repeatAfter: short);
      await swipeTo(g, 19);
      var lost = false;
      hub.lose = (to, event, body) {
        if (lost || to != h.peerId || body['left'] != 0) return false;
        return lost = true;
      };
      await swipeTo(g, 1);
      expect(h.others, one);
      await Future<void>.delayed(short * 4);
      await settle();
      expect(h.others, done);
    });

    test('a group counts who is still swiping, and guests hear it', () async {
      final [h, a, b] = await room(3);
      expect(a.others.swiping, 2); // itself left out
      await swipeTo(a, 20);
      // Each counts the others, never itself.
      expect(h.others.swiping, 1);
      expect(b.others.swiping, 1);
      expect(a.others.swiping, 2);

      hub.reorder = true;
      hub.sent.clear();
      await swipeTo(h, 20);
      expect(a.others, (swiping: 1, away: 0, allDone: false));
      await swipeTo(b, 20);
      expect(h.others, done);
      expect(a.others, done);
      expect(b.others, done);

      // Nothing changed, nothing sent.
      final sent = hub.sent.length;
      await settle();
      expect(hub.sent.length, sent);
    });

    test('in a group, someone who leaves is away and then no longer counted',
        () async {
      const wait = Duration(milliseconds: 200);
      final [h, a, b] = await room(3, awayWait: wait);
      await swipeTo(h, 20);
      await swipeTo(a, 20);
      channelOf(b).disconnect();
      await settle();
      expect(h.others, gone);
      expect(a.others, gone);
      await Future<void>.delayed(wait * 2);
      await settle();
      expect(h.others, done);
      expect(a.others, done);
    });

    test('a room with a place never taken can still be all done', () async {
      final h = TogetherRoomSession.host(
          connect: hub.connect,
          buildDeck: (shown) async => shown.isEmpty ? [_card(1)] : [],
          code: 'ABCD',
          size: 3);
      sessions.add(h);
      await h.start();
      await settle();
      final only = await guest();
      await swipeTo(h, 1);
      await swipeTo(only, 1);
      expect(h.others, done);
      expect(only.others, done);
    });

    test('a lost answer does not leave a guest counting itself', () async {
      final [h, a, b] = await room(3);
      await swipeTo(h, 20);
      await swipeTo(a, 20);
      // The creator's answer to b's last card never arrives.
      hub.lose = (to, event, _) => to == b.peerId && event == 'state';
      await swipeTo(b, 20);
      expect(b.others.swiping, 0);
      expect(b.others.away, 0);
    });

    test('a creator that reconnects calls nobody away who is there', () async {
      final [h, a, b] = await room(3);
      await swipeTo(h, 20);
      channelOf(h).disconnect();
      await settle();
      hub.sent.clear();
      channelOf(h).reconnect();
      await settle();
      final states = [
        for (final m in hub.sent)
          if (m.$1 == h.peerId && m.$2 == 'state') m.$3['group'] as Map
      ];
      expect(states, isNotEmpty);
      expect([for (final g in states) g['away']], everyElement(isEmpty));
      expect(a.others.away, 0);
      expect(b.others.swiping, 1);
    });

    test('a beta 6 creator of a group is said nothing of', () async {
      final old = await stranger();
      old.role = 'host';
      final g = await guest();
      await say(old, 'deck', {
        'peerId': 'STRANGER',
        'guestId': 'group',
        'size': 3,
        'guestIds': [g.peerId],
        'label': '',
        'end': true,
        'cards': [HiveService.cardToJson(_card(1))],
      });
      await say(old, 'state', {
        'peerId': 'STRANGER',
        'rev': DateTime.now().millisecondsSinceEpoch + 100000,
        'likes': <String>[],
        'matches': <String>[],
        'left': 1,
        'group': {'of': 2, 'full': {}, 'closest': {}},
      });
      expect(g.isGroup, isTrue);
      expect(g.others, unknown);
    });

    test('a beta 6 guest is said nothing of', () async {
      final h = await host();
      final old = await stranger();
      await say(old, 'hello', {'peerId': 'STRANGER', 'role': 'guest', 'v': 2});
      old.role = 'guest';
      hub.syncPresence('ABCD');
      await settle();
      await oldState(old);
      expect(h.others, unknown);
      old.disconnect();
      await settle();
      expect(h.others, unknown);
    });

    test('a beta 6 creator is said nothing of', () async {
      final old = await stranger();
      old.role = 'host';
      final g = await guest();
      await say(old, 'deck', {
        'peerId': 'STRANGER',
        'guestId': g.peerId,
        'size': 2,
        'guestIds': [g.peerId],
        'label': '',
        'end': true,
        'cards': [HiveService.cardToJson(_card(1))],
      });
      await oldState(old);
      expect(g.others, unknown);
    });

    test('a beta 6 guest in a group keeps it from being all done', () async {
      final [h, a] = (await room(2));
      // A room of three with one newer guest and one older.
      h.dispose();
      a.dispose();
      sessions.clear();
      hub = FakeHub();
      final big = TogetherRoomSession.host(
          connect: hub.connect,
          buildDeck: builder.call,
          code: 'ABCD',
          size: 3);
      sessions.add(big);
      await big.start();
      await settle();
      await Hive.box<String>('appPrefs').clear();
      final newer = await guest();
      final old = await stranger();
      await say(old, 'hello', {'peerId': 'STRANGER', 'role': 'guest', 'v': 2});
      old.role = 'guest';
      hub.syncPresence('ABCD');
      await settle();
      await oldState(old);
      expect(big.others, (swiping: 1, away: 0, allDone: false));
      await swipeTo(newer, 20);
      await swipeTo(big, 20);
      expect(big.others.allDone, isFalse);
    });
  });

  group('past matches', () {
    PastRoom kept() => HiveService.getPastMatches().single;

    test('both phones of a room keep one entry, at every match', () async {
      final h = await host();
      final g = await guest();
      await swipeTo(h, 2, like: {1, 2});
      expect(HiveService.getPastMatches(), isEmpty);
      await swipeTo(g, 1, like: {1});
      expect([kept().code, kept().host, kept().people], ['ABCD', h.peerId, 2]);
      expect([for (final (m, _) in kept().matches) m.mediaKey], ['movie_1']);
      await swipeTo(g, 1, like: {2});
      expect([for (final (m, n) in kept().matches) (m.mediaKey, n)],
          [('movie_1', null), ('movie_2', null)]);
    });

    // All phones share one box here, so the creator is not a session.
    for (final size in [2, 3]) {
      test('a guest keeps its own, room of $size', () async {
        final creator = await stranger();
        creator.role = 'host';
        final g = await guest();
        await say(creator, 'deck', {
          'peerId': 'STRANGER',
          'guestId': size == 2 ? g.peerId : 'group',
          'size': size,
          'guestIds': [g.peerId],
          'label': '',
          'end': true,
          'cards': [
            for (var id = 1; id <= 3; id++) HiveService.cardToJson(_card(id))
          ],
        });
        await say(creator, 'state', {
          'peerId': 'STRANGER',
          'rev': DateTime.now().millisecondsSinceEpoch + 100000,
          'likes': <String>[],
          'matches': ['movie_3', 'movie_1'],
          'left': 0,
          if (size > 2)
            'group': {
              'of': 2,
              'full': {'movie_1': 2, 'movie_3': 3},
              'closest': {},
            },
        });
        expect(kept().host, 'STRANGER');
        expect([
          for (final (m, n) in kept().matches) (m.mediaKey, n)
        ], [
          ('movie_3', size > 2 ? 3 : null),
          ('movie_1', size > 2 ? 2 : null),
        ]);
      });
    }

    test('a group keeps how many wanted each', () async {
      final h = TogetherRoomSession.host(
          connect: hub.connect,
          buildDeck: builder.call,
          code: 'ABCD',
          size: 3);
      sessions.add(h);
      await h.start();
      await settle();
      final a = await guest();
      await Hive.box<String>('appPrefs').clear();
      final b = await guest();
      for (final p in [h, a, b]) {
        await swipeTo(p, 1, like: {1});
      }
      expect(kept().people, 3);
      expect(kept().matches.single.$2, 3);
    });
  });

  group('a guest who has watched some of the films', () {
    Future<TogetherRoomSession> reopen(
        TogetherRoomSession s, Set<String> hidden) async {
      channelOf(s).disconnect();
      s.dispose();
      sessions.remove(s);
      return guest(hidden: hidden);
    }

    int front(TogetherRoomSession s) => s.cards[s.cards.length - s.left].id;

    test('counts as not liking them, also in the closest picks', () async {
      final h = TogetherRoomSession.host(
          connect: hub.connect, buildDeck: builder.call, code: 'ABCD', size: 3);
      sessions.add(h);
      await h.start();
      await settle();
      final a = await guest(hidden: {'movie_1'});
      await Hive.box<String>('appPrefs').clear();
      final b = await guest();
      expect((a.cards.first.id, b.cards.first.id), (2, 1));

      await swipeTo(h, 2, like: {1, 2});
      await swipeTo(b, 2, like: {1, 2});
      await swipeTo(a, 1, like: {2});
      for (final p in [h, a, b]) {
        expect(keys(p.matches), ['movie_2']);
        expect([for (final (c, n) in p.closest) (c.id, n)], [(1, 2)]);
      }
    });

    test('Undo never brings one up', () async {
      await host();
      final g = await guest(hidden: {'movie_2'});
      await swipeTo(g, 2, like: {3});
      g.undo(g.cards[1]);
      await settle();
      expect(front(g), 3);
      g.undo(g.cards[0]);
      expect(front(g), 1);
    });

    test('comes back to the same place, also after watching more', () async {
      await host();
      final g = await guest(hidden: {'movie_2'});
      await swipeTo(g, 2);
      final back = await reopen(g, {'movie_2'});
      expect(front(back), 4);
      expect(front(await reopen(back, {'movie_1', 'movie_2'})), 4);
    });

    test('a whole batch watched brings the next one', () async {
      builder.batch = 6;
      final h = await host();
      final g = await guest(
          hidden: {for (var id = 1; id <= 6; id++) 'movie_$id'});
      expect(h.cards.length, greaterThan(6));
      expect(front(g), 7);
    });

    test('everything watched ends the room for them', () async {
      var built = false;
      final h = await host(build: (_) async {
        if (built) return [];
        built = true;
        return [_card(1), _card(2)];
      });
      final g = await guest(hidden: {'movie_1', 'movie_2'});
      expect((g.atEnd, g.cards.length, g.left), (true, 0, 0));
      expect(h.cards.length, 2);
    });
  });
}
