import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/models/tv_model.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/player_controls.dart';
import 'package:pickd/core/services/supabase_auth_service.dart';
import 'package:pickd/core/services/tmdb_service.dart';
import 'package:pickd/features/detail/screens/movie_detail_screen.dart';
import 'package:pickd/features/detail/widgets/floating_trailer_player.dart';
import 'package:pickd/features/detail/widgets/trailer_fullscreen_dialog.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

import 'support/fake_webview.dart';

const _title = 'The Assassination of Jesse James by the Coward Robert Ford';

/// Details and one trailer, as TMDB sends them: no genre ids in the details.
class _Tmdb implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final Object? data = switch (options.path) {
      '/movie/1' => {
          'id': 1,
          'title': _title,
          'overview': '',
          'release_date': '2007-09-20',
          'vote_average': 7.1,
          'runtime': 160,
        },
      '/tv/2' => {
          'id': 2,
          'name': 'Show',
          'overview': '',
          'first_air_date': '2019-01-01',
          'vote_average': 8.0,
          'number_of_seasons': 3,
        },
      '/movie/1/videos' || '/tv/2/videos' => {
          'results': [
            {
              'key': 'abcdefghijk',
              'name': 'Trailer',
              'site': 'YouTube',
              'type': 'Trailer',
              'official': true,
            },
          ],
        },
      _ => null,
    };
    return ResponseBody.fromString(
      jsonEncode(data ?? {}),
      data == null ? 404 : 200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

final _film = MediaItem.movie(MovieModel(
  id: 1, title: _title, overview: '', voteAverage: 7.1, popularity: 0,
  genreIds: const [878, 18], releaseDate: '2007-09-20',
));

final _show = MediaItem.tv(TvModel(
  id: 2, name: 'Show', overview: '', voteAverage: 8, popularity: 0,
  genreIds: const [18], firstAirDate: '2019-01-01',
));

void main() {
  late FakeWebViews web;
  late List<List<String>> orientations;

  setUpAll(() => Hive.registerAdapter(UserProfileModelAdapter()));
  setUp(() async {
    await Hive.openBox<UserProfileModel>('userProfile', bytes: Uint8List(0));
    for (final box in ['swipeHistoryV2', 'recentSearches', 'appPrefs']) {
      await Hive.openBox<String>(box, bytes: Uint8List(0));
    }
    TmdbService.useClient(Dio()..httpClientAdapter = _Tmdb());
    WebViewPlatform.instance = web = FakeWebViews();
    rootBundle.clear(); // a page kept from an earlier test never arrives
    orientations = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemChrome.setPreferredOrientations') {
        orientations.add((call.arguments as List).cast<String>());
      }
      return null;
    });
  });
  tearDown(Hive.close);

  final player = find.descendant(
      of: find.byType(TrailerFullScreenDialog),
      matching: find.byType(YoutubePlayer));
  Rect video(WidgetTester tester) =>
      tester.getRect(find.byKey(fakeWebViewKey));

  /// The player keeps a spinner running, so the screen never settles.
  Future<void> later(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  void turn(WidgetTester tester, Size size) =>
      tester.view.physicalSize = size;

  /// Opens the trailer from the details page of [item] and goes full screen,
  /// turning the phone to [size].
  Future<void> goFull(WidgetTester tester, Size size,
      {MediaItem? item, double textScale = 1}) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final shown = item ?? _film;
    await tester.pumpWidget(ProviderScope(
      overrides: [currentUserProvider.overrideWithValue(null)],
      child: MaterialApp(
        theme: AppTheme.theme,
        home: MovieDetailScreen(movieId: shown.id, movieExtra: shown),
      ),
    ));
    await later(tester);
    await tester.ensureVisible(find.text('Play trailer'));
    await tester.tap(find.text('Play trailer'));
    await later(tester);
    // The player's page comes from a file, which takes real time.
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await later(tester);
    web.send({'StateChange': 1}); // playing
    await later(tester);
    // Only the trailer is under test: the page behind it is not laid out for
    // the wide letters of the test font.
    turn(tester, size.flipped);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    await later(tester);
    tester.takeException();
    await tester.pump(const Duration(seconds: 4)); // the controls fade out
    await later(tester);
    await tester.tap(find.byTooltip('Fullscreen'));
    turn(tester, size);
    await later(tester);
    expect(orientations.last.first, contains('landscape'));
  }

  /// Ends the test without the player's timers running on.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  final info = find.descendant(
      of: find.byType(TrailerFullScreenDialog), matching: find.text(_title));

  testWidgets('a tap in full screen shows the film beside the video',
      (tester) async {
    await goFull(tester, const Size(806, 360));
    final state = tester.state(player);
    expect(video(tester), const Rect.fromLTWH(83, 0, 640, 360));
    expect(info, findsNothing);

    await tester.tapAt(const Offset(300, 200));
    await later(tester);
    final small = video(tester);
    expect(small.width, inInclusiveRange(356, 639));
    expect(small.height, greaterThanOrEqualTo(200));
    for (final text in [_title, '7.1', '2007', '160 min', 'Sci-Fi, Drama']) {
      final found = find.descendant(
          of: find.byType(TrailerFullScreenDialog),
          matching: find.textContaining(text));
      expect(found, findsOneWidget, reason: text);
      expect(tester.getRect(found).overlaps(small), isFalse, reason: text);
    }

    // It goes by itself after a few seconds, or on a second tap.
    await tester.pump(const Duration(seconds: 5));
    await later(tester);
    expect(info, findsNothing);
    expect(video(tester).width, 640);
    await tester.tapAt(const Offset(300, 200));
    await later(tester);
    expect(info, findsOneWidget);
    await tester.tapAt(const Offset(200, 100));
    await later(tester);
    expect(info, findsNothing);
    expect(video(tester).width, 640);

    // The same player went through all of it, and its page loaded once.
    expect(tester.state(player), same(state));
    expect(web.loads, 1);
    expect(web.scripts.where((s) => s.contains('loadVideoById')).length, 1);
    await close(tester);
  });

  testWidgets("the player's own controls answer the same tap",
      (tester) async {
    await goFull(tester, const Size(806, 360));
    web.scripts.clear();
    await tester.tapAt(const Offset(403, 180)); // its pause button
    await later(tester);
    expect(web.scripts.single, contains('pauseVideo'));
    expect(info, findsOneWidget);
    // Its controls stay on the video, clear of the film info.
    final exit = tester.getRect(find.byIcon(Icons.fullscreen_exit_rounded));
    expect(video(tester).contains(exit.center), isTrue);
    await close(tester);
  });

  testWidgets('a show says how many seasons it has', (tester) async {
    await goFull(tester, const Size(806, 360), item: _show);
    await tester.tapAt(const Offset(300, 200));
    await later(tester);
    expect(
        find.descendant(
            of: find.byType(TrailerFullScreenDialog),
            matching: find.text('3 seasons')),
        findsOneWidget);
    await close(tester);
  });

  testWidgets('Back leaves the info and full screen, then closes the trailer',
      (tester) async {
    await goFull(tester, const Size(806, 360));
    await tester.tapAt(const Offset(300, 200));
    await later(tester);
    await tester.binding.handlePopRoute();
    turn(tester, const Size(360, 806));
    await later(tester);
    expect(orientations.last.first, contains('portrait'));
    expect(info, findsOneWidget); // the title above the video
    expect(find.byTooltip('Close trailer'), findsOneWidget);
    expect(video(tester).width, 360);
    expect(web.loads, 1);

    await tester.binding.handlePopRoute();
    await later(tester);
    expect(find.byType(TrailerFullScreenDialog), findsNothing);
    await close(tester);
  });

  testWidgets("the player's button leaves full screen, then the video pops out",
      (tester) async {
    await goFull(tester, const Size(806, 360));
    await tester.tap(find.byIcon(Icons.fullscreen_exit_rounded));
    turn(tester, const Size(360, 806));
    await later(tester);
    expect(orientations.last.first, contains('portrait'));
    await tester.tap(find.byTooltip('Keep playing while I browse'));
    await later(tester);
    tester.takeException(); // the package's controls overflow the mini player
    expect(find.byType(TrailerFullScreenDialog), findsNothing);
    expect(
        tester
            .widget<FloatingTrailerPlayer>(find.byType(FloatingTrailerPlayer))
            .startSeconds,
        12.5);
    await close(tester);
  });

  for (final size in const [Size(806, 360), Size(640, 360)]) {
    testWidgets('the info fits $size with 1.3x text', (tester) async {
      await goFull(tester, size, textScale: 1.3);
      await tester.tapAt(size.center(Offset.zero));
      await later(tester);
      expect(tester.takeException(), isNull);
      final small = video(tester);
      expect(small.width, greaterThanOrEqualTo(200));
      expect(small.height, greaterThanOrEqualTo(200));
      final text = tester.getRect(info);
      expect(text.overlaps(small), isFalse);
      expect((Offset.zero & size).contains(text.topLeft), isTrue);
      expect((Offset.zero & size).contains(text.bottomRight), isTrue);
      await close(tester);
    });
  }

  testWidgets('brightness and volume side strips stay outside the video',
      (tester) async {
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(PlayerControls.channel, (call) async {
      calls.add(call);
      if (call.method == 'getBrightness' || call.method == 'getVolume') {
        return 0.5;
      }
      return null;
    });
    addTearDown(
        () => messenger.setMockMethodCallHandler(PlayerControls.channel, null));

    await goFull(tester, const Size(806, 360));
    final v = video(tester);

    final bStrip = find.byKey(const Key('brightness_strip'));
    final vStrip = find.byKey(const Key('volume_strip'));
    expect(bStrip, findsOneWidget);
    expect(vStrip, findsOneWidget);

    final bRect = tester.getRect(bStrip);
    final vRect = tester.getRect(vStrip);
    expect(bRect.right, lessThanOrEqualTo(v.left));
    expect(vRect.left, greaterThanOrEqualTo(v.right));

    await tester.drag(bStrip, const Offset(0, -60));
    await later(tester);
    expect(calls.any((c) => c.method == 'setBrightness'), isTrue);

    await tester.drag(vStrip, const Offset(0, -60));
    await later(tester);
    expect(calls.any((c) => c.method == 'setVolume'), isTrue);

    await tester.binding.handlePopRoute();
    turn(tester, const Size(360, 806));
    await later(tester);
    expect(calls.any((c) => c.method == 'resetBrightness'), isTrue);

    await tester.binding.handlePopRoute();
    await later(tester);
    expect(calls.where((c) => c.method == 'resetBrightness').length,
        greaterThanOrEqualTo(2));
    await close(tester);
  });

  testWidgets('slides use real device levels before sending first change',
      (tester) async {
    final brightnessGate = Completer<double>();
    final volumeGate = Completer<double>();
    final setBrightness = <double>[];
    final setVolume = <double>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(PlayerControls.channel, (call) async {
      switch (call.method) {
        case 'getBrightness':
          return brightnessGate.future;
        case 'getVolume':
          return volumeGate.future;
        case 'setBrightness':
          setBrightness.add(((call.arguments as Map)['value'] as num).toDouble());
        case 'setVolume':
          setVolume.add(((call.arguments as Map)['value'] as num).toDouble());
      }
      return null;
    });
    addTearDown(
        () => messenger.setMockMethodCallHandler(PlayerControls.channel, null));

    await goFull(tester, const Size(806, 360));
    await tester.drag(find.byKey(const Key('brightness_strip')), const Offset(0, -30));
    await tester.pump();
    expect(setBrightness, isEmpty);
    brightnessGate.complete(0.8);
    await later(tester);
    expect(setBrightness, isNotEmpty);
    expect(setBrightness.first, greaterThan(0.8));

    await tester.drag(find.byKey(const Key('volume_strip')), const Offset(0, -30));
    await tester.pump();
    expect(setVolume, isEmpty);
    volumeGate.complete(0.2);
    await later(tester);
    expect(setVolume, isNotEmpty);
    expect(setVolume.first, inInclusiveRange(0.21, 0.45));

    await close(tester);
  });

  testWidgets('volume works while film info is showing and stays off the video',
      (tester) async {
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(PlayerControls.channel, (call) async {
      calls.add(call);
      if (call.method == 'getBrightness' || call.method == 'getVolume') {
        return 0.5;
      }
      return null;
    });
    addTearDown(
        () => messenger.setMockMethodCallHandler(PlayerControls.channel, null));

    await goFull(tester, const Size(806, 360));
    await tester.tapAt(const Offset(300, 200));
    await later(tester);
    expect(info, findsOneWidget);

    final vStrip = find.byKey(const Key('volume_strip'));
    expect(vStrip, findsOneWidget);
    expect(tester.getRect(vStrip).overlaps(video(tester)), isFalse);

    await tester.drag(vStrip, const Offset(0, -60));
    await later(tester);
    expect(calls.any((c) => c.method == 'setVolume'), isTrue);
    await close(tester);
  });

  testWidgets('brightness and volume expose screen reader actions',
      (tester) async {
    final handle = tester.ensureSemantics();
    final setBrightness = <double>[];
    final setVolume = <double>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(PlayerControls.channel, (call) async {
      switch (call.method) {
        case 'getBrightness':
          return 0.5;
        case 'getVolume':
          return 0.5;
        case 'setBrightness':
          setBrightness.add(((call.arguments as Map)['value'] as num).toDouble());
        case 'setVolume':
          setVolume.add(((call.arguments as Map)['value'] as num).toDouble());
      }
      return null;
    });
    addTearDown(
        () => messenger.setMockMethodCallHandler(PlayerControls.channel, null));

    await goFull(tester, const Size(806, 360));
    final bNode = tester.getSemantics(find.bySemanticsLabel('Brightness'));
    final vNode = tester.getSemantics(find.bySemanticsLabel('Volume'));

    bNode.owner!.performAction(bNode.id, SemanticsAction.increase);
    vNode.owner!.performAction(vNode.id, SemanticsAction.decrease);
    await later(tester);

    expect(setBrightness, isNotEmpty);
    expect(setBrightness.first, greaterThan(0.5));
    expect(setVolume, isNotEmpty);
    expect(setVolume.first, lessThan(0.5));
    await close(tester);
    handle.dispose();
  });

  testWidgets('late brightness reply after leaving full screen is ignored',
      (tester) async {
    final brightnessGate = Completer<double>();
    final setBrightness = <double>[];
    var resetCalled = false;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(PlayerControls.channel, (call) async {
      switch (call.method) {
        case 'getBrightness':
          return brightnessGate.future;
        case 'getVolume':
          return 0.5;
        case 'setBrightness':
          setBrightness
              .add(((call.arguments as Map)['value'] as num).toDouble());
        case 'resetBrightness':
          resetCalled = true;
      }
      return null;
    });
    addTearDown(
        () => messenger.setMockMethodCallHandler(PlayerControls.channel, null));

    await goFull(tester, const Size(806, 360));
    await tester.drag(
        find.byKey(const Key('brightness_strip')), const Offset(0, -40));
    await tester.pump();

    await tester.binding.handlePopRoute();
    turn(tester, const Size(360, 806));
    await later(tester);
    expect(resetCalled, isTrue);

    brightnessGate.complete(0.8);
    await later(tester);
    expect(setBrightness, isEmpty);
    await close(tester);
  });
}
