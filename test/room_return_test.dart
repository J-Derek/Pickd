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
    dir = Directory.systemTemp.createTempSync('pickd_return');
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

  Future<TogetherRoomSession> host({int size = 2, Duration? repeat}) =>
      started(TogetherRoomSession.host(
          connect: hub.connect,
          buildDeck: films,
          code: 'ABCD',
          size: size,
          label: 'Films',
          choices: _choices,
          repeatAfter: repeat ?? kRepeatAfter,
          nextPage: () => 2));

  Future<TogetherRoomSession> resume() {
    final saved = SavedRoom.read()!;
    return started(TogetherRoomSession.resume(
        connect: hub.connect,
        buildDeck: films,
        saved: saved,
        nextPage: () => saved.page));
  }

  Future<TogetherRoomSession> guest() => started(
      TogetherRoomSession.guest(connect: hub.connect, code: 'ABCD'));

  /// The app closed: the phone is gone, its record stays.
  Future<void> closeApp(TogetherRoomSession s) async {
    sessions.remove(s);
    s.dispose();
    await settle();
  }

  Future<void> swipeTo(TogetherRoomSession s, int count,
      {Set<int> like = const {}}) async {
    for (var i = 0; i < count; i++) {
      final card = s.cards[s.cards.length - s.left];
      s.swipe(card, liked: like.contains(card.id));
      await settle();
    }
  }

  List<int> ids(List<MediaItem> items) => [for (final i in items) i.id];

  Map<String, dynamic> record() =>
      jsonDecode(HiveService.getHostRoom()!) as Map<String, dynamic>;

  Iterable<String> sentBy(String peer, [int from = 0]) => [
        for (final (who, event, _) in hub.sent.skip(from))
          if (who == peer) event
      ];

  test('a room opened again is where it was', () async {
    final h = await host();
    final g = await guest();
    await swipeTo(h, 3, like: {1, 3});
    await swipeTo(g, 2, like: {1});
    h.sawMatches(h.matches);
    await closeApp(h);
    expect(g.partnerHere, isFalse);

    // Given while the creator is away.
    await swipeTo(g, 1, like: {3});
    final back = await resume();
    expect([back.code, back.peerId], ['ABCD', h.peerId]);
    expect(ids(back.cards), ids(h.cards));
    expect(back.left, 17);
    expect(ids(back.matches), [1, 3]);
    expect(ids(back.newMatches), [3]);
    expect(ids(g.matches), [1, 3]);
    expect([g.partnerHere, back.partnerHere], [true, true]);
    expect(HiveService.getPastMatches().single.matches, hasLength(2));
  });

  test('a guest that restarted gets its place back', () async {
    final h = await host();
    final g = await guest();
    await swipeTo(h, 2, like: {2});
    await swipeTo(g, 2, like: {2});
    await closeApp(h);
    await closeApp(g);
    final g2 = await guest();
    final back = await resume();
    expect(g2.peerId, g.peerId);
    expect(g2.left, 18);
    expect(ids(g2.matches), [2]);
    expect(ids(back.matches), [2]);
  });

  test('a group keeps its seats, likes and matches', () async {
    final h = await host(size: 3);
    final a = await guest();
    // The box is shared here: without these the next guest is another phone.
    await Hive.box<String>('appPrefs').deleteAll([
      for (final slot in ['lastRoom', 'pendingRoom']) ...[
        '${slot}Code',
        '${slot}PeerId'
      ]
    ]);
    final b = TogetherRoomSession.guest(connect: hub.connect, code: 'ABCD');
    // Its own ID, as it is another phone.
    await started(b);
    await swipeTo(h, 2, like: {1, 2});
    await swipeTo(a, 2, like: {1});
    await swipeTo(b, 2, like: {1});
    await closeApp(h);
    await swipeTo(a, 1, like: {3});
    final back = await resume();
    expect([back.size, back.allSeated], [3, true]);
    expect(ids(back.matches), [1]);
    expect(back.matchedBy('movie_1'), 3);
    await swipeTo(back, 1, like: {3});
    await swipeTo(b, 1, like: {3});
    expect(ids(back.matches), [1, 3]);
    expect(ids(a.matches), [1, 3]);

    final late = hub.connect('ABCD', 'LATE') as FakeRoomChannel;
    late.online = true;
    final got = <Map<String, dynamic>>[];
    late.onMessage = (event, body) {
      if (event == 'deck') got.add(body);
    };
    await late.send('hello', {'peerId': 'LATE', 'role': 'guest', 'v': 2});
    await settle();
    expect(got.last['guestIds'], isNot(contains('LATE')));
  });

  test('a restarted guest of a group gets its likes back from the creator',
      () async {
    const slots = [
      'lastRoomCode',
      'lastRoomPeerId',
      'pendingRoomCode',
      'pendingRoomPeerId'
    ];
    final box = Hive.box<String>('appPrefs');
    final h = await host(size: 3);
    final a = await guest();
    await box.deleteAll(slots);
    final b = await guest();
    await swipeTo(h, 2);
    await swipeTo(a, 2);
    await swipeTo(b, 3, like: {3});
    await closeApp(h);
    await closeApp(b);
    // The box still holds b's seat, and b's own progress is taken away.
    await box.delete('lastRoomProgress');

    final b2 = await guest();
    expect(b2.peerId, b.peerId);
    final back = await resume();
    await swipeTo(back, 1, like: {3});
    await swipeTo(a, 1, like: {3});
    expect(ids(back.matches), [3]);
    expect(ids(b2.matches), [3]);
  });

  test('a third phone of two is still refused after a return', () async {
    final h = await host();
    await guest();
    await closeApp(h);
    await resume();
    await Hive.box<String>('appPrefs').delete('pendingRoomPeerId');
    await Hive.box<String>('appPrefs').delete('lastRoomPeerId');
    expect((await guest()).isFull, isTrue);
  });

  test('a swipe made while sends are held goes with the first state', () async {
    final h = await host();
    final g = await guest();
    await swipeTo(g, 2, like: {1, 2});
    await closeApp(h);

    hub.holdPresence = true;
    final mark = hub.sent.length;
    final back = await resume();
    await swipeTo(back, 1, like: {1}); // makes a match
    await swipeTo(back, 1, like: {2});
    expect(sentBy(h.peerId, mark), isEmpty);
    expect(ids(back.matches), [1, 2]);
    expect(g.matches, isEmpty);

    hub.holdPresence = false;
    hub.syncPresence('ABCD');
    await settle();
    expect(sentBy(h.peerId, mark).take(3), ['hello', 'deck', 'state']);
    final first = hub.sent
        .skip(mark)
        .firstWhere((m) => m.$1 == h.peerId && m.$2 == 'state');
    expect(first.$3['likes'], ['movie_1', 'movie_2']);
    expect(ids(g.matches), [1, 2]);
  });

  test("the creator's own old connection is not another room", () async {
    final h = await host();
    final g = await guest();
    // Force-stopped: the server still holds the old connection under its ID.
    final old = hub.channels.firstWhere((c) => c.peerId == h.peerId);
    sessions.remove(h);
    final back = await resume();
    expect(back.codeTaken, isFalse);
    expect(back.partnerHere, isTrue);

    old.disconnect();
    await settle();
    expect(back.codeTaken, isFalse);
    expect([g.hostHere, g.partnerHere, back.partnerHere], [true, true, true]);
    expect([back.hasPartner, back.here], [true, 2]);
  });

  test('another room under the code is left alone, and the record kept',
      () async {
    final h = await host();
    await closeApp(h);
    final other = hub.connect('ABCD', 'OTHER') as FakeRoomChannel;
    other.online = true;
    await other.track({'role': 'host'});
    // Everything but the counter of what was said.
    Map<String, dynamic> kept() => record()..remove('rev');
    final before = kept();
    final mark = hub.sent.length;

    final back = await resume();
    expect(back.codeTaken, isTrue);
    expect(back.code, 'ABCD');
    expect(sentBy(h.peerId, mark), isEmpty);
    await closeApp(back);
    expect(kept(), before);
    await endSavedRoom(hub.connect, SavedRoom.read()!);
    expect(hub.sent.skip(mark).where((m) => m.$2 == 'end'), isEmpty);
  });

  test('guests are not told of a rev older than they have seen', () async {
    final h = await host(repeat: const Duration(milliseconds: 20));
    await guest();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await settle();
    final last = hub.sent
        .lastWhere((m) => m.$1 == h.peerId && m.$2 == 'state')
        .$3['rev'] as int;
    expect(record()['rev'], last, reason: 'the repeat is saved too');
    await closeApp(h);

    // As a clock set back sees it: the saved one is ahead.
    final ahead = last + 1000000;
    await HiveService.setHostRoom(jsonEncode(record()..['rev'] = ahead));
    final mark = hub.sent.length;
    await resume();
    final state = hub.sent.skip(mark).firstWhere((m) => m.$2 == 'state');
    expect(state.$3['rev'], greaterThan(ahead));
  });

  test('a room can be opened again for 24 hours', () async {
    await closeApp(await host());
    final at = SavedRoom.read()!.at;
    SavedRoom? after(int hours) =>
        SavedRoom.read(now: at.add(Duration(hours: hours)));
    expect(after(23), isNotNull);
    expect(after(25), isNull);
    expect(after(-48), isNotNull, reason: 'saved in the future');
    expect(HiveService.getHostRoom(), isNotNull, reason: 'age erases nothing');
  });

  test('a damaged record is dropped, not resumed', () async {
    final h = await host(size: 3);
    await guest();
    await swipeTo(h, 1, like: {1});
    await closeApp(h);
    final good = HiveService.getHostRoom()!;
    final cards = HiveService.getHostRoomCards()!;
    final damage = <String, void Function(Map<String, dynamic>)>{
      'a match with no card': (r) => r['matches'] = [
            ['movie_999', 2]
          ],
      'a match with no count': (r) => r['matches'] = [
            ['movie_1', null]
          ],
      'a like with no card': (r) =>
          r['likes'] = {(r['seats'] as List).first: ['movie_999']},
      'a like by nobody': (r) => r['likes'] = {'NOBODY': <String>[]},
      'a swipe with no card': (r) => r['swiped'] = {'movie_999': true},
      'a seen match with no card': (r) => r['seen'] = ['movie_999'],
      'too many seats': (r) => r['seats'] = ['a', 'b', 'c'],
      'a size that is text': (r) => r['size'] = '3',
      'another code': (r) => r['code'] = 'WXYZ',
      'choices gone': (r) => r.remove('choices'),
    };
    for (final MapEntry(key: name, value: change) in damage.entries) {
      await HiveService.setHostRoom(good);
      await HiveService.setHostRoomCards(cards);
      expect(SavedRoom.read(), isNotNull);
      final room = jsonDecode(good) as Map<String, dynamic>;
      change(room);
      await HiveService.setHostRoom(jsonEncode(room));
      expect(SavedRoom.read(), isNull, reason: name);
      expect(HiveService.getHostRoom(), isNull, reason: name);
    }
    await HiveService.setHostRoom(good);
    expect(SavedRoom.read(), isNull, reason: 'no cards');
    await HiveService.setHostRoom('{');
    await HiveService.setHostRoomCards(cards);
    expect(SavedRoom.read(), isNull);
    final fresh = await host();
    expect(SavedRoom.read()!.peerId, fresh.peerId);
  });

  test('ending tells the guest, and nothing writes the room again', () async {
    final h = await host(repeat: const Duration(milliseconds: 20));
    final g = await guest();
    await swipeTo(h, 1, like: {1});
    await swipeTo(g, 1, like: {1});
    await h.end();
    await settle();
    expect(g.ended, isTrue);
    expect(ids(g.matches), [1]);
    expect(HiveService.getHostRoom(), isNull);
    h.swipe(h.cards.last, liked: true);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    await closeApp(h);
    expect(HiveService.getHostRoom(), isNull);
    expect(HiveService.getHostRoomCards(), isNull);
  });

  test('a send that hangs cannot bring an ended room back', () async {
    final h = await host();
    await guest();
    hub.hang = true;
    final ending = h.end(limit: const Duration(milliseconds: 50));
    await settle();
    expect(HiveService.getHostRoom(), isNull, reason: 'deleted before sending');
    await ending;
    await closeApp(h);
    expect(HiveService.getHostRoom(), isNull);
  });

  test('only the known creator can end a room, and a lost end is harmless',
      () async {
    final h = await host();
    final g = await guest();
    final stranger = hub.connect('ABCD', 'STRANGER') as FakeRoomChannel;
    stranger.online = true;
    await stranger.send('end', {'peerId': 'STRANGER'});
    await settle();
    expect(g.ended, isFalse);

    hub.lose = (to, event, body) => event == 'end';
    await h.end();
    await settle();
    expect(g.ended, isFalse);
    expect(g.partnerHere, isFalse);
  });

  test('a saved room that is not open can be ended', () async {
    final h = await host();
    final g = await guest();
    await closeApp(h);
    await endSavedRoom(hub.connect, SavedRoom.read()!);
    await settle();
    expect(g.ended, isTrue);
    expect(SavedRoom.read(), isNull);
  });

  test('a phone from before beta 7 carries on after a return', () async {
    final h = await host();
    final old = hub.connect('ABCD', 'OLD') as FakeRoomChannel;
    old.online = true;
    final got = <String>[];
    old.onMessage = (event, body) => got.add(event);
    await old.send('hello', {'peerId': 'OLD', 'role': 'guest'});
    await settle();
    await closeApp(h);
    got.clear();
    await resume();
    expect(got.take(3), ['hello', 'deck', 'state']);
    expect(record()['seats'], ['OLD']);
  });

  test('a new code taken before presence keeps a record that reads', () async {
    final other = hub.connect('ABCD', 'OTHER') as FakeRoomChannel;
    other.online = true;
    await other.track({'role': 'host'});
    hub.holdPresence = true;
    final h = await host(); // films are built and saved under ABCD
    hub.holdPresence = false;
    hub.syncPresence('ABCD');
    await settle();
    expect(h.code, isNot('ABCD'));
    expect(SavedRoom.read()!.code, h.code);
  });
}
