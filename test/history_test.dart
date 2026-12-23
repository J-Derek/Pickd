import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/services/hive_service.dart';

void main() {
  setUp(() => Hive.openBox<String>('swipeHistoryV2', bytes: Uint8List(0)));
  tearDown(Hive.close);

  Future<void> add(int id, String action, String? time) =>
      Hive.box<String>('swipeHistoryV2').put(
          'movie_$id',
          jsonEncode({
            'action': action,
            'mediaType': 'movie',
            'id': id,
            'timestamp': time,
          }));

  test('history is newest first, with undated rows last', () async {
    await add(1, 'skip', '2026-01-01T10:00:00.000');
    await add(2, 'save', '2026-01-02T10:00:00.000');
    await add(3, 'watched', null);
    await add(4, 'heart', '2026-01-01T10:00:00.000500');

    expect([for (final r in HiveService.getSwipeHistoryList()) r['id']],
        [2, 4, 1, 3]);
  });

  test('one title can be checked without reading the rest', () async {
    await add(1, 'save', null);
    await add(2, 'watched', null);
    await add(3, 'skip', null);

    expect(HiveService.isSavedInHistory('movie_1'), isTrue);
    expect(HiveService.isSavedInHistory('movie_2'), isFalse);
    expect(HiveService.isSavedInHistory('movie_3'), isFalse);
    expect(HiveService.isSavedInHistory('movie_9'), isFalse);
    expect(HiveService.isWatchedInHistory('movie_2'), isTrue);
    expect(HiveService.isWatchedInHistory('movie_1'), isFalse);
  });
}
