import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/models/tv_model.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/utils/tv_commitment.dart';
import 'package:pickd/features/watchlist/widgets/roulette_sheet.dart';

MediaItem _movie(int id, String title) => MediaItem.movie(MovieModel(
      id: id,
      title: title,
      overview: '',
      posterPath: '/p$id.jpg',
      voteAverage: 7.5,
      popularity: 10,
      genreIds: const [28],
      releaseDate: '2024-01-01',
    ));

MediaItem _tv({
  required int id,
  required String status,
  required int episodes,
  List<int> runtimes = const [45],
}) =>
    MediaItem.tv(TvModel(
      id: id,
      name: 'Show $id',
      overview: '',
      posterPath: '/t$id.jpg',
      voteAverage: 8.0,
      popularity: 10,
      genreIds: const [18],
      firstAirDate: '2020-01-01',
      status: status,
      numberOfEpisodes: episodes,
      episodeRunTime: runtimes,
    ));

void main() {
  group('tvCommitmentFor', () {
    test('returns null for movies', () {
      expect(tvCommitmentFor(_movie(1, 'Dune')), isNull);
    });

    test('flags canceled shows with warning', () {
      final info = tvCommitmentFor(
        _tv(id: 10, status: 'Canceled', episodes: 10, runtimes: [50]),
      );
      expect(info, isNotNull);
      expect(info!.isWarning, isTrue);
      expect(info.label, 'Heads up: Canceled');
      expect(info.detail, contains('10 eps'));
    });

    test('labels short series as weekend binge and long series as long haul',
        () {
      final shortInfo = tvCommitmentFor(
        _tv(id: 11, status: 'Ended', episodes: 8, runtimes: [45]),
      );
      expect(shortInfo!.isWarning, isFalse);
      expect(shortInfo.label, 'Weekend binge');
      expect(shortInfo.detail, contains('Ended'));

      final longInfo = tvCommitmentFor(
        _tv(id: 12, status: 'Returning Series', episodes: 60, runtimes: [50]),
      );
      expect(longInfo!.label, 'Long haul');
      expect(longInfo.detail, contains('Returning'));
    });
  });

  group('Roulette', () {
    test('pickRouletteItem avoids exclude when pool has 2+ items', () {
      final a = _movie(1, 'Alpha');
      final b = _movie(2, 'Beta');
      for (var i = 0; i < 10; i++) {
        final pick = pickRouletteItem([a, b], exclude: a, random: Random(i));
        expect(pick.mediaKey, b.mediaKey);
      }
    });

    testWidgets('RouletteSheet enforces 1-reroll cap', (tester) async {
      final items = [_movie(1, 'Alpha'), _movie(2, 'Beta')];
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(body: RouletteSheet(items: items)),
      ));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Reroll (1 left)'), findsOneWidget);
      await tester.tap(find.text('Reroll (1 left)'));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Final pick for tonight'), findsOneWidget);
    });
  });

  group('HiveService Watchable Tonight prefs', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('pickd_prefs_test');
      Hive.init(tempDir.path);
      await Hive.openBox<String>('appPrefs');
    });

    tearDown(() async {
      await Hive.close();
      await tempDir.delete(recursive: true);
    });

    test('round-trips streamingProviderIds and shortRuntimeOnly', () async {
      expect(HiveService.getStreamingProviderIds(), isEmpty);
      expect(HiveService.getShortRuntimeOnly(), isFalse);

      await HiveService.setStreamingProviderIds([8, 337]);
      await HiveService.setShortRuntimeOnly(true);

      expect(HiveService.getStreamingProviderIds(), [8, 337]);
      expect(HiveService.getShortRuntimeOnly(), isTrue);
    });

    test('the country starts from the phone, else the United States', () async {
      String on(Locale phone) => HiveService.getWatchRegion(phone: phone);
      expect(on(const Locale('en', 'KE')), 'KE');
      expect(on(const Locale('en')), 'US');
      expect(on(const Locale('es', '419')), 'US');
      await HiveService.setWatchRegion('GB');
      expect(on(const Locale('en', 'KE')), 'GB');
    });
  });
}
