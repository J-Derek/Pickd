import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/models/tv_model.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/services/update_service.dart';
import 'package:pickd/core/widgets/quick_peek_sheet.dart';
import 'package:pickd/core/widgets/update_dialog.dart';

class _MockAdapter implements HttpClientAdapter {
  final Map<String, dynamic> body;
  _MockAdapter(this.body);

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }
}

MediaItem _movie(int id, String title) => MediaItem.movie(MovieModel(
      id: id,
      title: title,
      overview: 'A sharp thriller overview for $title.',
      posterPath: '/p$id.jpg',
      voteAverage: 7.8,
      popularity: 12,
      genreIds: const [53],
      releaseDate: '2024-05-01',
    ));

MediaItem _tv(int id, String title) => MediaItem.tv(TvModel(
      id: id,
      name: title,
      overview: 'A gripping series overview.',
      posterPath: '/t$id.jpg',
      voteAverage: 8.2,
      popularity: 15,
      genreIds: const [18],
      firstAirDate: '2023-03-10',
    ));

void main() {
  group('isNewerVersion', () {
    test('compares semantic versions with or without v prefix', () {
      expect(isNewerVersion('2.1.0', '2.0.0'), isTrue);
      expect(isNewerVersion('v2.0.1', '2.0.0'), isTrue);
      expect(isNewerVersion('v2.0.0', '2.0.0'), isFalse);
      expect(isNewerVersion('1.9.9', '2.0.0'), isFalse);
      expect(isNewerVersion('2.0.1', '2.0.0+2'), isTrue);
    });
  });

  group('UpdateService and cached deck', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('pickd_update_test');
      Hive.init(tempDir.path);
      await Hive.openBox<String>('appPrefs');
    });

    tearDown(() async {
      await Hive.close();
      await tempDir.delete(recursive: true);
    });

    test('picks the APK asset URL when a newer release exists', () async {
      final dio = Dio()
        ..httpClientAdapter = _MockAdapter({
          'tag_name': 'v2.1.0',
          'html_url': 'https://github.com/J-Derek/Pickd/releases/tag/v2.1.0',
          'body': 'New offline deck and quick peek.',
          'assets': [
            {
              'name': 'pickd-2.1.0.apk',
              'browser_download_url':
                  'https://github.com/J-Derek/Pickd/releases/download/v2.1.0/pickd-2.1.0.apk',
            },
          ],
        });

      final info = await UpdateService.checkForUpdate(
        dio: dio,
        currentVersion: '2.0.0',
        force: true,
      );
      expect(info, isNotNull);
      expect(info!.version, '2.1.0');
      expect(info.downloadUrl, endsWith('.apk'));

      await HiveService.setDismissedUpdateVersion('2.1.0');
      final dismissed = await UpdateService.checkForUpdate(
        dio: dio,
        currentVersion: '2.0.0',
      );
      expect(dismissed, isNull);
    });

    test('returns null when already up to date', () async {
      final dio = Dio()
        ..httpClientAdapter = _MockAdapter({
          'tag_name': 'v2.0.0',
          'html_url': 'https://github.com/J-Derek/Pickd/releases/tag/v2.0.0',
          'assets': const [],
        });

      final info = await UpdateService.checkForUpdate(
        dio: dio,
        currentVersion: '2.0.0',
        force: true,
      );
      expect(info, isNull);
    });

    test('saveCachedDeck caps at 25 and round-trips movies and TV', () async {
      final items = [
        for (var i = 0; i < 20; i++) _movie(i + 1, 'Movie ${i + 1}'),
        for (var i = 0; i < 10; i++) _tv(100 + i, 'Show $i'),
      ];
      await HiveService.saveCachedDeck(items);
      final loaded = HiveService.getCachedDeck();
      expect(loaded, hasLength(25));
      expect(loaded.first.title, 'Movie 1');
      expect(loaded.last.isTv, isTrue);
    });
  });

  testWidgets('QuickPeekSheet renders title, overview, and Open details',
      (tester) async {
    final item = _movie(42, 'Heat');
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.theme,
      home: Scaffold(body: QuickPeekSheet(item: item)),
    ));
    await tester.pumpAndSettle();

    expect(find.text('QUICK PEEK'), findsOneWidget);
    expect(find.text('Heat'), findsOneWidget);
    expect(find.text('A sharp thriller overview for Heat.'), findsOneWidget);
    expect(find.text('Open details'), findsOneWidget);
  });

  testWidgets('UpdateDialog renders version, notes, and actions',
      (tester) async {
    const info = AppUpdateInfo(
      version: '2.1.0',
      downloadUrl:
          'https://github.com/J-Derek/Pickd/releases/download/v2.1.0/pickd.apk',
      notes: 'Offline deck and in-app updates.',
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.theme,
      home: const Scaffold(body: UpdateDialog(info: info)),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Update available (2.1.0)'), findsOneWidget);
    expect(find.text('Offline deck and in-app updates.'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
    expect(find.text('Update now'), findsOneWidget);
  });
}
