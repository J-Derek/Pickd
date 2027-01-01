import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/services/saved_room.dart';
import 'package:pickd/core/services/together_room_service.dart';

import 'support/fake_room.dart';

MediaItem _card(int id) => MediaItem.movie(MovieModel(
      id: id,
      title: 'Film $id',
      overview: 'o',
      voteAverage: 7,
      popularity: 1,
      genreIds: const [18],
    ));

const _choices = {
  'filter': 'both',
  'moodIds': <String>[],
  'providerIds': <int>[],
  'watchRegion': 'KE',
  'shortRuntimeOnly': false,
};

void main() {
  late Directory dir;
  late FakeHub hub;
  final sessions = <TogetherRoomSession>[];

  setUpAll(() async {
    dir = Directory.systemTemp.createTempSync('pickd_pick');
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
  });
  tearDown(() {
    for (final s in sessions) {
      s.dispose();
    }
    sessions.clear();
  });

  Future<void> settle() => pumpEventQueue(times: 200);

  Future<List<MediaItem>> films(Set<String> shown) async =>
      shown.isEmpty ? [for (var id = 1; id <= 20; id++) _card(id)] : const [];

  Future<TogetherRoomSession> started(TogetherRoomSession s) async {
    sessions.add(s);
    await s.start();
    await settle();
    return s;
  }

  Future<TogetherRoomSession> host({int size = 2, Duration? wait}) =>
      started(TogetherRoomSession.host(
          connect: hub.connect,
          buildDeck: films,
          code: 'ABCD',
          size: size,
          awayWait: wait ?? kAwayWait,
          choices: _choices));

  /// A guest on a phone of its own: the one box here forgets the last one.
  Future<TogetherRoomSession> guest() async {
    await Hive.box<String>('appPrefs').deleteAll([
      'lastRoomCode',
      'lastRoomPeerId',
      'pendingRoomCode',
      'pendingRoomPeerId'
    ]);
    return started(
        TogetherRoomSession.guest(connect: hub.connect, code: 'ABCD'));
  }

  Future<void> swipeTo(TogetherRoomSession s, int count,
      {Set<int> like = const {}}) async {
    for (var i = 0; i < count; i++) {
      final card = s.cards[s.cards.length - s.left];
      s.swipe(card, liked: like.contains(card.id));
      await settle();
    }
  }

  Future<void> ask(TogetherRoomSession s) async {
    s.pickForUs();
    await settle();
  }

  /// A room where [likes] films are matches.
  Future<List<TogetherRoomSession>> room(int size,
      {int likes = 2, Duration? wait}) async {
    final people = [await host(size: size, wait: wait)];
    for (var i = 1; i < size; i++) {
      people.add(await guest());
    }
    final like = {for (var id = 1; id <= likes; id++) id};
    for (final p in people) {
      await swipeTo(p, likes, like: like);
    }
    return people;
  }

  /// The one pick every phone has not seen yet.
  String pickOf(List<TogetherRoomSession> people) {
    final picks = {for (final p in people) p.newPick?.mediaKey};
    expect(picks, hasLength(1));
    expect(picks.single, isNotNull);
    return picks.single!;
  }

  void seeIt(List<TogetherRoomSession> people) {
    for (final p in people) {
      p.sawPick();
    }
  }

  Map<String, dynamic> record() =>
      jsonDecode(HiveService.getHostRoom()!) as Map<String, dynamic>;

  int number() => (record()['pick'] as Map)['n'] as int;

  /// The last state [peer] sent, sent again, as a late or repeated one is.
  Future<void> again(String peer) async {
    final (_, event, body) =
        hub.sent.lastWhere((m) => m.$1 == peer && m.$2 == 'state');
    final from = hub.channels.lastWhere((c) => c.peerId == peer);
    await from.send(event, body);
    await settle();
  }

  /// A phone that is not a session: an app of another version.
  Future<FakeRoomChannel> old(Object? v) async {
    final c = hub.connect('ABCD', 'OLD') as FakeRoomChannel;
    c.online = true;
    await c.track({'role': 'guest'});
    await c.send(
        'hello', {'peerId': 'OLD', 'role': 'guest', if (v != null) 'v': v});
    await settle();
    return c;
  }

  for (final size in [2, 3]) {
    group('a room of $size', () {
      test('one film for every phone, whoever taps', () async {
        final people = await room(size);
        await ask(people.first);
        pickOf(people);
        final first = number();
        seeIt(people);

        // The same states again open nothing.
        for (final p in people) {
          await again(p.peerId);
        }
        expect([for (final p in people) p.newPick], everyElement(isNull));
        expect(number(), first);

        await ask(people.last);
        pickOf(people);
        expect(people.last.asking, isFalse);
        expect(number(), greaterThan(first));
        final second = number();
        // The request that was answered, arriving late.
        final asked = hub.sent.lastWhere((m) =>
            m.$1 == people.last.peerId && m.$3.containsKey('ask'));
        await hub.channels
            .lastWhere((c) => c.peerId == people.last.peerId)
            .send('state', asked.$3);
        await settle();
        expect(number(), second);
      });

      test('two taps at once give one result', () async {
        final people = await room(size);
        people.first.pickForUs();
        people.last.pickForUs();
        await settle();
        pickOf(people);
        final picks = {
          for (final (_, event, body) in hub.sent)
            if (event == 'state' && body['pick'] != null)
              (body['pick'] as Map)['n']
        };
        expect(picks, hasLength(1));
      });

      test('a state with a new match and a request brings both', () async {
        final people = await room(size);
        final asker = people.last;
        for (final p in people.take(size - 1)) {
          await swipeTo(p, 1, like: {3});
        }
        hub.lose = (to, event, body) => body['peerId'] == asker.peerId;
        await swipeTo(asker, 1, like: {3});
        expect(people.first.matches, hasLength(2));
        hub.lose = null;
        await ask(asker);
        expect(people.first.matches, hasLength(3));
        pickOf(people);
      });

      test('a lost result is sent again to the phone that asks', () async {
        final people = await room(size);
        final asker = people.last;
        hub.lose = (to, event, body) =>
            to == asker.peerId && body.containsKey('pick');
        await ask(asker);
        final first = number();
        expect(asker.newPick, isNull);
        expect(asker.asking, isTrue);

        hub.lose = null;
        await ask(asker);
        expect(number(), first, reason: 'nothing is chosen again');
        pickOf(people);
        expect(asker.asking, isFalse);
      });
    });
  }

  for (final size in [2, 3]) {
    test('a pick without its card waits for the deck, room of $size',
        () async {
      final c = hub.connect('ABCD', 'HOST') as FakeRoomChannel;
      c.online = true;
      await c.track({'role': 'host'});
      final g = await guest();
      Future<void> deck(int films) async {
        await c.send('deck', {
          'peerId': 'HOST',
          'guestId': size == 2 ? g.peerId : 'group',
          'size': size,
          'guestIds': [g.peerId],
          'label': '',
          'end': false,
          'cards': [
            for (var id = 1; id <= films; id++)
              HiveService.cardToJson(_card(id))
          ],
        });
        await settle();
      }

      Future<void> state(int rev) async {
        const keys = ['movie_1', 'movie_2', 'movie_3'];
        await c.send('state', {
          'peerId': 'HOST',
          'rev': rev,
          'likes': keys,
          'matches': keys,
          'left': 0,
          'decide': true,
          'pick': {'n': 5, 'key': 'movie_3'},
          if (size > 2)
            'group': {
              'of': 2,
              'full': {for (final k in keys) k: 2},
              'closest': {},
            },
        });
        await settle();
      }

      await deck(2);
      for (final card in g.cards) {
        g.swipe(card, liked: true);
      }
      await state(1);
      expect(g.matches, hasLength(2));
      expect(g.newPick, isNull);
      await deck(3);
      await state(2);
      expect(g.newPick?.mediaKey, 'movie_3');
      g.sawPick();
      await state(3);
      expect(g.newPick, isNull);
    });
  }

  test('a tap while a pick is unshown asks for nothing', () async {
    final [h, g] = await room(2);
    await ask(h);
    final first = number();
    await ask(g);
    expect(g.asking, isFalse);
    expect(number(), first);
  });

  test('nothing from one match', () async {
    final people = await room(2, likes: 1);
    await ask(people.first);
    await ask(people.last);
    expect([for (final p in people) p.newPick], everyElement(isNull));
    expect(people.last.asking, isFalse);
  });

  test('with the creator away nothing is asked or chosen', () async {
    final [h, g] = await room(2);
    final mine = hub.channels.firstWhere((c) => c.peerId == h.peerId);
    mine.disconnect();
    await settle();
    final mark = hub.sent.length;
    await ask(g);
    expect(g.asking, isFalse);
    await ask(h); // and its own phone, without a connection
    expect(h.newPick, isNull);
    expect(hub.sent.skip(mark).where((m) => m.$3.containsKey('ask')), isEmpty);
  });

  for (final waiting in [true, false]) {
    test(
        'a request is carried out on the return only while waited for: $waiting',
        () async {
      final [h, g] = await room(2);
      final mine = hub.channels.firstWhere((c) => c.peerId == h.peerId);
      hub.lose = (to, event, body) => body.containsKey('ask');
      await ask(g);
      mine.disconnect();
      await settle();
      if (!waiting) g.stopAsking(); // the list was closed
      hub.lose = null;
      mine.online = true;
      mine.onStatus?.call(true);
      await mine.track({'role': 'host'});
      await settle();
      expect(h.newPick, waiting ? isNotNull : isNull);
      expect(g.newPick?.mediaKey, h.newPick?.mediaKey);
    });
  }

  for (final v in [2, null]) {
    test('an older app in the room (v $v) turns it off for everyone', () async {
      final h = await host();
      await old(v);
      expect(h.canDecide, isFalse);
      final state =
          hub.sent.lastWhere((m) => m.$1 == h.peerId && m.$2 == 'state');
      expect(state.$3['decide'], false);
      await swipeTo(h, 2, like: {1, 2});
      await ask(h);
      expect(h.newPick, isNull);
    });
  }

  test('an older app that stopped counting no longer holds a group up',
      () async {
    const wait = Duration(milliseconds: 100);
    final h = await host(size: 3, wait: wait);
    final g = await guest();
    final c = await old(2);
    expect([h.canDecide, g.canDecide], [false, false]);

    c.disconnect();
    await Future<void>.delayed(wait * 3);
    await settle();
    expect([h.canDecide, g.canDecide], [true, true]);

    c.online = true;
    await c.track({'role': 'guest'});
    await settle();
    expect([h.canDecide, g.canDecide], [false, false]);
  });

  test('a creator that does not say, as before this, shows as not ready',
      () async {
    final c = hub.connect('ABCD', 'OLDHOST') as FakeRoomChannel;
    c.online = true;
    await c.track({'role': 'host'});
    final g = await guest();
    await c.send('deck', {
      'peerId': 'OLDHOST',
      'guestId': g.peerId,
      'size': 2,
      'guestIds': [g.peerId],
      'label': '',
      'end': true,
      'cards': [
        for (var id = 1; id <= 3; id++) HiveService.cardToJson(_card(id))
      ],
    });
    await c.send('state', {
      'peerId': 'OLDHOST',
      'rev': 1,
      'likes': ['movie_1', 'movie_2'],
      'matches': <String>[],
      'left': 1,
    });
    await settle();
    await swipeTo(g, 2, like: {1, 2});
    expect(g.matches, hasLength(2));
    expect(g.canDecide, isFalse);
  });

  test('a room opened again keeps its pick, and picks on', () async {
    final [h, g] = await room(2);
    await ask(h);
    seeIt([h, g]);
    final first = number();
    sessions.remove(h);
    h.dispose();
    await settle();

    final back = await started(TogetherRoomSession.resume(
        connect: hub.connect, buildDeck: films, saved: SavedRoom.read()!));
    expect(back.canDecide, isTrue);
    expect([back.newPick, g.newPick], [null, null]);
    await ask(g);
    pickOf([back, g]);
    expect(number(), greaterThan(first));
  });

  test('a record lagging behind what was asked still picks', () async {
    final [h, g] = await room(2);
    await ask(h);
    seeIt([h, g]);
    final first = number();
    // As a force-stop that lost the pick: the creator knows none.
    sessions.remove(h);
    h.dispose();
    await settle();
    final saved = record()
      ..remove('pick')
      ..remove('pickSeen');
    await HiveService.setHostRoom(jsonEncode(saved));
    final back = await started(TogetherRoomSession.resume(
        connect: hub.connect, buildDeck: films, saved: SavedRoom.read()!));
    await ask(g);
    pickOf([back, g]);
    expect(number(), greaterThan(first));
  });

  test('a record from before this reads, a damaged pick does not', () async {
    final [h, _] = await room(2);
    expect(SavedRoom.read()!.pick, isNull);
    await ask(h);
    expect(SavedRoom.read()!.pick, isNotNull);
    final good = record();
    // A film of the deck that is no match.
    good['pick'] = {'n': 5, 'key': 'movie_9'};
    await HiveService.setHostRoom(jsonEncode(good));
    expect(SavedRoom.read(), isNull);
  });

  test('a restarted guest is shown a pick once', () async {
    final [h, g] = await room(2);
    await ask(h);
    seeIt([h, g]);
    sessions.remove(g);
    g.dispose();
    await settle();
    final g2 = await started(
        TogetherRoomSession.guest(connect: hub.connect, code: 'ABCD'));
    expect(g2.matches, hasLength(2));
    expect(g2.newPick, isNull);

    // One it was not there for, it is shown.
    sessions.remove(g2);
    g2.dispose();
    await settle();
    await ask(h);
    final g3 = await started(
        TogetherRoomSession.guest(connect: hub.connect, code: 'ABCD'));
    expect(g3.newPick?.mediaKey, h.newPick?.mediaKey);
    expect(g3.newPick, isNotNull);
  });
}
