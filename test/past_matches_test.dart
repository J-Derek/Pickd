import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/hive_service.dart';

MediaItem _film(int id) => MediaItem.movie(MovieModel(
      id: id,
      title: 'Film $id',
      overview: 'o',
      voteAverage: 7,
      popularity: 1,
      genreIds: const [18],
    ));

void main() {
  late Directory dir;
  final day = DateTime(2027, 1, 1);

  setUpAll(() async {
    dir = Directory.systemTemp.createTempSync('pickd_past');
    Hive.init(dir.path);
    Hive.registerAdapter(UserProfileModelAdapter());
    await HiveService.openBoxes();
  });
  tearDownAll(() async {
    await Hive.close();
    dir.deleteSync(recursive: true);
  });
  setUp(HiveService.clearPastMatches);

  Future<void> save(List<int> ids,
          {String code = 'ABCD',
          String host = 'HOST',
          int people = 2,
          int? count,
          DateTime? now}) =>
      HiveService.savePastMatches(
          code: code,
          host: host,
          people: people,
          matches: [for (final id in ids) (_film(id), count)],
          now: now ?? day);

  List<PastRoom> at(int days) =>
      HiveService.getPastMatches(now: day.add(Duration(days: days)));
  List<int> ids(PastRoom room) => [for (final (m, _) in room.matches) m.id];

  test('a match that arrives twice is kept once, in the order of matching',
      () async {
    await save([2, 1]);
    // The same again, in another order, moves nothing.
    await save([1, 2], now: day.add(const Duration(days: 9)));
    expect(ids(at(0).single), [2, 1]);
    expect(at(0).single.at, day);
    await save([1, 3], now: day.add(const Duration(days: 10)));
    expect(ids(at(10).single), [2, 1, 3]);
    expect(at(10).single.at, day.add(const Duration(days: 10)));
  });

  test('two rooms with the same code stay apart, latest first', () async {
    await save([1]);
    await save([2],
        host: 'OTHER',
        people: 3,
        count: 2,
        now: day.add(const Duration(days: 1)));
    final [later, first] = at(1);
    expect([later.host, later.people, later.matches.single.$2], ['OTHER', 3, 2]);
    expect([first.host, ids(first)], ['HOST', [1]]);
  });

  test('gone 30 days after the last match, unless pinned', () async {
    await save([1]);
    await save([2], host: 'KEPT');
    await HiveService.setPastMatchesPinned('ABCD', 'KEPT', true);
    expect(at(30), hasLength(2));
    expect(at(31).single.host, 'KEPT');
    expect(at(400).single.host, 'KEPT');
  });

  test('a clock set wrong loses nothing', () async {
    await save([1]);
    expect(at(-400), hasLength(1), reason: 'the room is in the future');
    expect(at(400), isEmpty);
    expect(at(1), hasLength(1), reason: 'and it is back with the clock');
    // A match while the clock is behind does not age the room.
    await save([2], now: day.subtract(const Duration(days: 90)));
    expect(at(1).single.at, day);
  });

  test('only the newest 50 unpinned rooms are stored', () async {
    await save([1], host: 'PINNED', now: day.subtract(const Duration(days: 1)));
    await HiveService.setPastMatchesPinned('ABCD', 'PINNED', true);
    for (var i = 0; i < 55; i++) {
      await save([1], host: 'H$i', now: day.add(Duration(minutes: i)));
    }
    final hosts = [for (final r in at(0)) r.host];
    expect(hosts, hasLength(51));
    expect(hosts, contains('PINNED'));
    expect(hosts, isNot(contains('H4')));
    expect(hosts, contains('H5'));

    // With the clock set back, the room just saved is still not the oldest.
    await save([1], host: 'NOW', now: day.subtract(const Duration(days: 20)));
    expect([for (final r in at(0)) r.host], contains('NOW'));
    expect([for (final r in at(0)) r.host], isNot(contains('H5')));
  });

  test('remove takes one, clear takes all, signing out takes none', () async {
    await save([1]);
    await save([1], host: 'OTHER');
    await HiveService.clearAllUserData();
    expect(at(0), hasLength(2));
    await HiveService.removePastMatches('ABCD', 'OTHER');
    expect(at(0).single.host, 'HOST');
    await HiveService.setPastMatchesPinned('ABCD', 'HOST', true);
    await HiveService.clearPastMatches();
    expect(at(0), isEmpty);
  });
}
