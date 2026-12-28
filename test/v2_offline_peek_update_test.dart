import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/models/tv_model.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/discovery_service.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/services/player_controls.dart';
import 'package:pickd/core/services/supabase_auth_service.dart';
import 'package:pickd/core/services/tmdb_service.dart';
import 'package:pickd/core/services/update_service.dart';
import 'package:pickd/core/widgets/quick_peek_sheet.dart';
import 'package:pickd/core/widgets/update_dialog.dart';
import 'package:pickd/features/profile/screens/profile_screen.dart';
import 'package:pickd/features/swipe/providers/swipe_provider.dart';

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

class _FakeTmdbOffline implements HttpClientAdapter {
  bool offline = false;
  bool emptyTv = false;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (offline) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      );
    }
    final path = options.path;
    final Map<String, dynamic> body;
    if (path.contains('/tv')) {
      body = {'results': emptyTv ? const [] : const []};
    } else if (path == '/configuration') {
      body = {'images': {}};
    } else {
      body = {
        'results': [
          for (var i = 1; i <= 5; i++)
            {
              'id': i,
              'title': 'Film $i',
              'overview': 'Overview $i',
              'poster_path': '/f$i.jpg',
              'vote_average': 7.5,
              'popularity': 10.0,
              'genre_ids': [53],
              'release_date': '2024-01-01',
            },
        ],
      };
    }
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }
}

class _FailingAdapter implements HttpClientAdapter {
  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    throw DioException.connectionError(
      requestOptions: options,
      reason: 'offline',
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

    test('distinguishes failed check from up-to-date and keeps auto-check silent',
        () async {
      final failingDio = Dio()..httpClientAdapter = _FailingAdapter();
      final failed = await UpdateService.checkForUpdateResult(
        dio: failingDio,
        currentVersion: '2.0.0',
        force: true,
      );
      expect(failed.status, UpdateCheckStatus.failed);
      expect(failed.info, isNull);

      final silent = await UpdateService.checkForUpdate(
        dio: failingDio,
        currentVersion: '2.0.0',
        force: true,
      );
      expect(silent, isNull);

      final upToDateDio = Dio()
        ..httpClientAdapter = _MockAdapter({
          'tag_name': 'v2.0.0',
          'assets': const [],
        });
      final upToDate = await UpdateService.checkForUpdateResult(
        dio: upToDateDio,
        currentVersion: '2.0.0',
        force: true,
      );
      expect(upToDate.status, UpdateCheckStatus.upToDate);
      expect(upToDate.info, isNull);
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

  group('Offline deck fallback filtering', () {
    late Directory tempDir;
    late _FakeTmdbOffline tmdb;

    setUpAll(() {
      try {
        Hive.registerAdapter(UserProfileModelAdapter());
      } catch (_) {}
    });

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('pickd_offline_deck_');
      Hive.init(tempDir.path);
      await Hive.openBox<UserProfileModel>('userProfile');
      await Hive.openBox<String>('swipeHistoryV2');
      await Hive.openBox<String>('recentSearches');
      await Hive.openBox<String>('appPrefs');
      DiscoveryService.clearCache();
      tmdb = _FakeTmdbOffline();
      TmdbService.useClient(Dio()..httpClientAdapter = tmdb);
    });

    tearDown(() async {
      await Hive.close();
      await tempDir.delete(recursive: true);
    });

    test('online empty TV deck does not fall back to cached movies', () async {
      final container = ProviderContainer(overrides: [
        currentUserProvider.overrideWithValue(null),
      ]);
      addTearDown(container.dispose);

      // Load All -> caches movies.
      await container
          .read(swipeDeckProvider.notifier)
          .loadDeck(filter: MediaFilter.both);
      expect(container.read(swipeDeckProvider).deck, isNotEmpty);

      // Switch to TV only while online with empty TV results.
      tmdb.emptyTv = true;
      await container
          .read(swipeDeckProvider.notifier)
          .loadDeck(filter: MediaFilter.tvOnly);
      expect(container.read(swipeDeckProvider).deck, isEmpty);
    });

    test('offline with same choices shows cached deck minus swiped titles',
        () async {
      final container = ProviderContainer(overrides: [
        currentUserProvider.overrideWithValue(null),
      ]);
      addTearDown(container.dispose);

      await container
          .read(swipeDeckProvider.notifier)
          .loadDeck(filter: MediaFilter.both);
      final cached = container.read(swipeDeckProvider).deck;
      expect(cached.length, 5);

      // Mark first movie swiped and go offline.
      await Hive.box<String>('swipeHistoryV2')
          .put(cached.first.mediaKey, jsonEncode({'id': cached.first.id}));
      tmdb.offline = true;
      DiscoveryService.clearCache();

      await container
          .read(swipeDeckProvider.notifier)
          .loadDeck(filter: MediaFilter.both);
      final offlineDeck = container.read(swipeDeckProvider).deck;
      expect(offlineDeck.length, 4);
      expect(offlineDeck.any((m) => m.mediaKey == cached.first.mediaKey),
          isFalse);
    });

    test('offline with different choices does not show cached deck', () async {
      final container = ProviderContainer(overrides: [
        currentUserProvider.overrideWithValue(null),
      ]);
      addTearDown(container.dispose);

      await container
          .read(swipeDeckProvider.notifier)
          .loadDeck(filter: MediaFilter.both);
      expect(container.read(swipeDeckProvider).deck, isNotEmpty);

      tmdb.offline = true;
      DiscoveryService.clearCache();
      await container
          .read(swipeDeckProvider.notifier)
          .loadDeck(filter: MediaFilter.tvOnly);
      expect(container.read(swipeDeckProvider).deck, isEmpty);
    });
  });

  group('ProfileScreen Check for updates feedback', () {
    setUpAll(() {
      try {
        Hive.registerAdapter(UserProfileModelAdapter());
      } catch (_) {}
    });

    setUp(() async {
      await Hive.openBox<UserProfileModel>('userProfile', bytes: Uint8List(0));
      await Hive.openBox<String>('swipeHistoryV2', bytes: Uint8List(0));
      await Hive.openBox<String>('recentSearches', bytes: Uint8List(0));
      await Hive.openBox<String>('appPrefs', bytes: Uint8List(0));
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PlayerControls.channel, (call) async {
        if (call.method == 'getAppVersion') return '2.0.0';
        return null;
      });
    });

    tearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PlayerControls.channel, null);
      UpdateService.useClient(null);
      await Hive.close();
    });

    testWidgets('shows error snackbar when update check fails', (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      UpdateService.useClient(Dio()..httpClientAdapter = _FailingAdapter());
      await tester.pumpWidget(ProviderScope(
        overrides: [currentUserProvider.overrideWithValue(null)],
        child: MaterialApp(
          theme: AppTheme.theme,
          home: const ProfileScreen(),
        ),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Check for updates'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(
        find.text(
            'Could not check for updates. Check your connection and try again.'),
        findsOneWidget,
      );
      expect(find.text('Pickd is up to date'), findsNothing);
    });

    testWidgets('shows up-to-date snackbar when release matches version',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      UpdateService.useClient(Dio()
        ..httpClientAdapter = _MockAdapter({
          'tag_name': 'v2.0.0',
          'assets': const [],
        }));
      await tester.pumpWidget(ProviderScope(
        overrides: [currentUserProvider.overrideWithValue(null)],
        child: MaterialApp(
          theme: AppTheme.theme,
          home: const ProfileScreen(),
        ),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Check for updates'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Pickd is up to date'), findsOneWidget);
    });
  });

  group('UpdateDialog permission and download safety', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('pickd_upd_dlg_');
    });

    tearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PlayerControls.channel, null);
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    testWidgets('does not download when install permission is not granted',
        (tester) async {
      var downloads = 0;
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PlayerControls.channel, (call) async {
        calls.add(call.method);
        if (call.method == 'canRequestPackageInstalls') return false;
        return null;
      });
      final dio = Dio()
        ..httpClientAdapter = _CountingAdapter(() {
          downloads++;
          return ResponseBody.fromString('apk', 200);
        });
      const info = AppUpdateInfo(
        version: '2.1.0',
        downloadUrl: 'https://example.com/pickd.apk',
      );
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(body: UpdateDialog(info: info, dio: dio)),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Update now'));
      await tester.pumpAndSettle();

      expect(downloads, 0);
      expect(calls, contains('openInstallPermissionSettings'));
      expect(
        find.text(
            'Enable "Install unknown apps" for Pickd, then tap Update now again.'),
        findsOneWidget,
      );
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('downloads once and hands file to installer when permitted',
        (tester) async {
      var downloads = 0;
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PlayerControls.channel, (call) async {
        calls.add(call);
        if (call.method == 'canRequestPackageInstalls') return true;
        if (call.method == 'getCacheDir') return tempDir.path;
        if (call.method == 'installApk') return 'started';
        return null;
      });
      const info = AppUpdateInfo(
        version: '2.1.0',
        downloadUrl: 'https://example.com/pickd.apk',
      );
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(
          body: UpdateDialog(
            info: info,
            downloader: (url, savePath, token, onProgress) async {
              downloads++;
              onProgress(4, 4);
            },
          ),
        ),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Update now'));
      await tester.pumpAndSettle();

      expect(downloads, 1);
      final installCall = calls.singleWhere((c) => c.method == 'installApk');
      expect(
        (installCall.arguments as Map)['path'],
        '${tempDir.path}/pickd-update.apk',
      );
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets(
        'closing dialog mid-download cancels it and reopening never overlaps',
        (tester) async {
      var active = 0;
      var maxConcurrent = 0;
      var attempt = 0;
      var firstCancelled = false;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PlayerControls.channel, (call) async {
        if (call.method == 'canRequestPackageInstalls') return true;
        if (call.method == 'getCacheDir') return tempDir.path;
        if (call.method == 'installApk') return 'started';
        return null;
      });

      Future<void> fakeDownload(
        String url,
        String savePath,
        CancelToken token,
        ProgressCallback onProgress,
      ) async {
        attempt++;
        active++;
        if (active > maxConcurrent) maxConcurrent = active;
        try {
          if (attempt == 1) {
            await token.whenCancel;
            firstCancelled = true;
            throw DioException.requestCancelled(
              requestOptions: RequestOptions(path: url),
              reason: 'cancelled',
            );
          }
          onProgress(1, 1);
        } finally {
          active--;
        }
      }

      const info = AppUpdateInfo(
        version: '2.1.0',
        downloadUrl: 'https://example.com/pickd.apk',
      );
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(
          body: UpdateDialog(
            key: const ValueKey(1),
            info: info,
            downloader: fakeDownload,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Update now'));
      await tester.pump();

      // Replace dialog to simulate closing and reopening mid-download.
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(
          body: UpdateDialog(
            key: const ValueKey(2),
            info: info,
            downloader: fakeDownload,
          ),
        ),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Update now'));
      await tester.pumpAndSettle();

      expect(firstCancelled, isTrue);
      expect(maxConcurrent, 1);
      expect(attempt, 2);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    for (final MapEntry(key: name, value: dismiss)
        in <String, Future<void> Function(WidgetTester)>{
      'tapping outside': (tester) => tester.tapAt(const Offset(5, 5)),
      'back button': (tester) => tester.binding.handlePopRoute(),
    }.entries) {
      testWidgets(
          '$name during download does not close dialog, Cancel button cancels and closes',
          (tester) async {
        var cancelled = false;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(PlayerControls.channel, (call) async {
          if (call.method == 'canRequestPackageInstalls') return true;
          if (call.method == 'getCacheDir') return tempDir.path;
          return null;
        });

        const info = AppUpdateInfo(
          version: '2.1.0',
          downloadUrl: 'https://example.com/pickd.apk',
        );
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.theme,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showUpdateDialog(
                  context,
                  info,
                  downloader: (url, savePath, token, onProgress) async {
                    await token.whenCancel;
                    cancelled = true;
                    throw DioException.requestCancelled(
                      requestOptions: RequestOptions(path: url),
                      reason: 'cancelled',
                    );
                  },
                ),
                child: const Text('Open update'),
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open update'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Update now'));
        await tester.pump();
        expect(find.text('Cancel'), findsOneWidget); // download has started

        // Dismiss attempt: must stay open and not cancel.
        await dismiss(tester);
        // Run out any closing animation before checking.
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        expect(find.byType(UpdateDialog), findsOneWidget);
        expect(cancelled, isFalse);

        // Tap Cancel button: must cancel download and close dialog.
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(cancelled, isTrue);
        expect(find.byType(UpdateDialog), findsNothing);
      }, variant: TargetPlatformVariant.only(TargetPlatform.android));
    }
  });
}

class _CountingAdapter implements HttpClientAdapter {
  final ResponseBody Function() onFetch;
  _CountingAdapter(this.onFetch);

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      onFetch();
}
