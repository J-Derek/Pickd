import 'dart:async';
import 'dart:convert';
import 'dart:ui' show GestureSettings;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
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
  /// With a second video, the details page shows its row of clips.
  _Tmdb({this.clips = false});
  final bool clips;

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
            if (clips)
              {
                'key': 'lmnopqrstuv',
                'name': 'Teaser clip',
                'site': 'YouTube',
                'type': 'Teaser',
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

  /// The details page of [item], ready for its trailer to be opened.
  Future<void> openDetails(WidgetTester tester, {MediaItem? item}) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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
    orientations.clear();
  }

  /// The player's page comes from a file, which takes real time.
  Future<void> page(WidgetTester tester) async {
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await later(tester);
  }

  /// Turns the phone, leaving out what the page behind the trailer says: it is
  /// not laid out for the wide letters of the test font.
  Future<void> turned(WidgetTester tester, Size size) async {
    turn(tester, size);
    await later(tester);
    tester.takeException();
  }

  /// Opens the trailer, which goes full screen by itself, and turns the phone
  /// to [size] with the video playing.
  Future<void> goFull(WidgetTester tester, Size size,
      {MediaItem? item, double textScale = 1}) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openDetails(tester, item: item);
    await tester.tap(find.text('Play trailer'));
    await later(tester);
    await page(tester);
    web.send({'StateChange': 1}); // playing
    await later(tester);
    // The page behind lays out upright first. Nothing is swallowed after that,
    // so a fault in the full-screen layout still fails the test.
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    await turned(tester, size.flipped);
    turn(tester, size);
    await later(tester);
    await tester.pump(const Duration(seconds: 4)); // the controls fade out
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

  group('opening in full screen', () {
    const wide = Size(806, 360), upright = Size(360, 806);
    final closeButton = find.byTooltip('Close trailer');
    final smallWindow = find.byTooltip('Keep playing while I browse');
    final inYoutube = find.descendant(
        of: find.byType(TrailerFullScreenDialog),
        matching: find.text('Open in YouTube'));

    List<String> calls() {
      final calls = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(PlayerControls.channel, (call) async {
        calls.add(call.method);
        return call.method.startsWith('get') ? 0.5 : null;
      });
      addTearDown(() =>
          messenger.setMockMethodCallHandler(PlayerControls.channel, null));
      return calls;
    }

    void straightToLandscape() {
      expect(orientations, isNotEmpty);
      for (final asked in orientations) {
        expect(asked.first, contains('landscape'));
      }
      expect(closeButton, findsNothing);
    }

    String started() =>
        web.scripts.lastWhere((s) => s.contains('loadVideoById'));

    Future<FloatingTrailerPlayer> popOut(WidgetTester tester) async {
      await tester.tapAt(const Offset(300, 200));
      await later(tester);
      await tester.tap(smallWindow);
      await later(tester);
      await turned(tester, upright);
      await page(tester);
      return tester.widget(find.byType(FloatingTrailerPlayer));
    }

    testWidgets('the Trailer button, with no tap and no upright request',
        (tester) async {
      await openDetails(tester);
      await tester.tap(find.text('Play trailer'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      straightToLandscape();
      await close(tester);
    });

    testWidgets('a clip in the videos row', (tester) async {
      TmdbService.useClient(
          Dio()..httpClientAdapter = _Tmdb(clips: true));
      await openDetails(tester);
      final clip = find.text('Teaser clip');
      await tester.ensureVisible(clip);
      await later(tester);
      await tester.tap(clip);
      await later(tester);
      expect(find.byType(TrailerFullScreenDialog), findsOneWidget);
      straightToLandscape();
      await close(tester);
    });

    testWidgets("the floating window's Full screen keeps the place",
        (tester) async {
      await goFull(tester, wide);
      expect((await popOut(tester)).startSeconds, 12.5);
      orientations.clear();
      await tester.tap(find.byTooltip('Full screen'));
      await later(tester);
      await page(tester);
      tester.takeException(); // the package's controls overflow the mini player
      expect(find.byType(FloatingTrailerPlayer), findsNothing);
      straightToLandscape();
      expect(started(), contains('"startSeconds":12.5'));
      await close(tester);
    });

    testWidgets('the small window straight from full screen', (tester) async {
      final sent = calls();
      await goFull(tester, wide);
      sent.clear();
      await tester.tapAt(const Offset(300, 200));
      await later(tester);
      for (final button in [smallWindow, find.byTooltip('Exit full screen')]) {
        final rect = tester.getRect(button);
        expect(rect.overlaps(video(tester)), isFalse);
        expect(rect.shortestSide, 48);
      }
      // Nothing may go wrong while one player hands over to the other. The
      // window is too narrow for the package's controls, which is not new.
      final errors = <String>[];
      final report = FlutterError.onError;
      FlutterError.onError = (e) => errors.add(e.exceptionAsString());
      await tester.tap(smallWindow);
      await later(tester);
      FlutterError.onError = report;
      expect(errors.where((e) => !e.contains('overflowed')), isEmpty);
      await turned(tester, upright);
      expect(find.byType(TrailerFullScreenDialog), findsNothing);
      expect(orientations.last.first, contains('portrait'));
      expect(sent, contains('resetBrightness'));
      // The player in the window is on show, not hidden by the package.
      await page(tester);
      tester.takeException(); // the package's controls overflow the mini player
      final mini = find.descendant(
          of: find.byType(FloatingTrailerPlayer),
          matching: find.byType(YoutubePlayer));
      expect(mini, findsOneWidget);
      expect(
          find.ancestor(
              of: find.byKey(fakeWebViewKey),
              matching: find.byWidgetPredicate(
                  (w) => w is Opacity && w.opacity == 0)),
          findsNothing);
      await close(tester);
    });

    testWidgets('the info panel also leads to the upright view',
        (tester) async {
      await goFull(tester, wide);
      await tester.tapAt(const Offset(300, 200));
      await later(tester);
      await tester.tap(find.byTooltip('Exit full screen'));
      await turned(tester, upright);
      expect(orientations.last.first, contains('portrait'));
      expect(closeButton, findsOneWidget);
      await close(tester);
    });

    for (final (name, leave) in <(String, Future<void> Function(WidgetTester))>[
      ('Back', (t) async => t.binding.handlePopRoute()),
      (
        "the player's button",
        (t) => t.tap(find.byIcon(Icons.fullscreen_exit_rounded))
      ),
    ]) {
      testWidgets('after $name it stays upright until asked', (tester) async {
        await goFull(tester, wide);
        if (name != 'Back') {
          await tester.tapAt(const Offset(403, 30)); // show the controls
          await later(tester);
        }
        await leave(tester);
        await turned(tester, upright);
        orientations.clear();
        web.send({'StateChange': 2});
        web.send({'StateChange': 1});
        await later(tester);
        // Even held sideways.
        await turned(tester, wide);
        await turned(tester, upright);
        expect(orientations, isEmpty);
        expect(closeButton, findsOneWidget);
        expect(web.loads, 1);
        await tester.tap(find.byTooltip('Full screen'));
        await later(tester);
        expect(orientations.last.first, contains('landscape'));
        await close(tester);
      });
    }

    /// The upright view, with a button that can really be tapped.
    Future<void> uprightWithMessage(WidgetTester tester, String message) async {
      await turned(tester, upright);
      expect(orientations.last.first, contains('portrait'));
      expect(find.text(message), findsOneWidget);
      expect(inYoutube.hitTestable(), findsOneWidget);
      expect(find.byTooltip('Full screen'), findsNothing);
      expect(closeButton.hitTestable(), findsOneWidget);
    }

    testWidgets('a trailer that times out turns upright', (tester) async {
      final sent = calls();
      await openDetails(tester);
      await tester.tap(find.text('Play trailer'));
      await later(tester);
      await turned(tester, wide);
      sent.clear();
      await tester.pump(const Duration(seconds: 10));
      await uprightWithMessage(tester, "Couldn't load trailer in-app");
      expect(sent, contains('resetBrightness'));
      await close(tester);
    });

    testWidgets('a trailer refused at once turns upright', (tester) async {
      await openDetails(tester);
      await tester.tap(find.text('Play trailer'));
      await later(tester);
      await page(tester);
      web.send({'PlayerError': 150});
      await later(tester);
      await uprightWithMessage(tester, "Can't play this trailer in-app");
      await close(tester);
    });

    testWidgets('a trailer that fails while playing turns upright',
        (tester) async {
      await goFull(tester, wide);
      web.send({'PlayerError': 150});
      await later(tester);
      await uprightWithMessage(tester, "Can't play this trailer in-app");
      await close(tester);
    });

    testWidgets('the small window works before the trailer has loaded',
        (tester) async {
      await goFull(tester, wide);
      await popOut(tester);
      await tester.tap(find.byTooltip('Full screen'));
      await later(tester);
      web.time = 0; // what a player that is still loading would answer
      await turned(tester, wide);
      expect(find.text('Loading trailer...'), findsOneWidget);
      await tester.tap(smallWindow);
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

    testWidgets('while loading, the message is beside or under the video',
        (tester) async {
      for (final size in const [wide, Size(640, 360)]) {
        await openDetails(tester);
        await tester.tap(find.text('Play trailer'));
        await later(tester);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        // The side panel lays out cleanly; the page behind is not under test.
        final errors = <String>[];
        final report = FlutterError.onError;
        FlutterError.onError = (e) => errors.add(e.toString());
        turn(tester, size);
        await later(tester);
        FlutterError.onError = report;
        expect(
            errors.where((e) =>
                !e.contains('movie_detail_screen.dart') &&
                !e.contains('youtube_player_flutter')),
            isEmpty);
        // No web view yet, so the video's place comes from the player.
        final place = tester.getRect(player);
        expect(find.text('Loading trailer...'), findsOneWidget);
        expect(inYoutube.hitTestable(), findsOneWidget);
        expect(tester.getRect(inYoutube).overlaps(place), isFalse);
        expect(find.byTooltip('Exit full screen').hitTestable(), findsOneWidget);

        await tester.tap(find.byTooltip('Exit full screen'));
        turn(tester, upright);
        await later(tester);
        expect(orientations.last.first, contains('portrait'));
        expect(inYoutube.hitTestable(), findsOneWidget);
        expect(tester.getRect(inYoutube).top,
            greaterThanOrEqualTo(tester.getRect(player).bottom));
        await close(tester);
        tester.takeException();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
        tester.view.reset();
      }
    });
  });

  group('swipes in full screen', () {
    /// Every level sent to the phone, with both starting at half.
    List<(String, double)> levels([Future<double>? brightness]) {
      final sent = <(String, double)>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(PlayerControls.channel, (call) async {
        if (call.method == 'getBrightness') return await (brightness ?? Future.value(0.5));
        if (call.method == 'getVolume') return 0.5;
        if (call.method.startsWith('set')) {
          sent.add((
            call.method,
            ((call.arguments as Map)['value'] as num).toDouble()
          ));
        }
        return null;
      });
      addTearDown(() =>
          messenger.setMockMethodCallHandler(PlayerControls.channel, null));
      return sent;
    }

    // The video is 83..723 wide and the whole 360 high.
    const onLeft = Offset(250, 250), onRight = Offset(550, 250);

    Future<void> swipe(WidgetTester tester, Offset from, Offset by) async {
      await tester.dragFrom(from, by);
      await later(tester);
    }

    bool sought() => web.scripts.any((s) => s.contains('seekTo'));

    Iterable<Rect> meters(WidgetTester tester) => [
          for (final icon in [LucideIcons.sun, LucideIcons.volume2])
            for (final e in find.byIcon(icon).evaluate())
              tester.getRect(find.byWidget(e.widget)),
        ];

    testWidgets('each half of the video has its level, shown beside it',
        (tester) async {
      final sent = levels();
      await goFull(tester, const Size(806, 360));
      final v = video(tester);
      for (final (from, method, icon) in [
        (onLeft, 'setBrightness', LucideIcons.sun),
        (onRight, 'setVolume', LucideIcons.volume2),
      ]) {
        sent.clear();
        web.scripts.clear();
        // 20 to get going, then 117 of the 234 that make the whole range.
        final finger = await tester.startGesture(from);
        await finger.moveBy(const Offset(3, -20));
        await finger.moveBy(const Offset(4, -117));
        await later(tester);
        expect(sent.single.$1, method);
        expect(sent.single.$2, closeTo(1, 0.001));
        expect(find.byIcon(icon), findsOneWidget);
        expect(meters(tester).single.overlaps(v), isFalse);
        await finger.up();
        await later(tester);
        expect(info, findsNothing);
        expect(video(tester), v);
        expect(sought(), isFalse, reason: 'a swipe must not seek');
        await tester.pump(const Duration(seconds: 2));
      }
      await close(tester);
    });

    testWidgets('with the film info open, swipes on the video still work',
        (tester) async {
      final sent = levels();
      await goFull(tester, const Size(806, 360));
      await tester.tapAt(onLeft);
      await later(tester);
      final v = video(tester);
      final finger = await tester.startGesture(v.center + const Offset(60, 40));
      await finger.moveBy(const Offset(0, -20));
      await finger.moveBy(const Offset(0, -40));
      await later(tester);
      expect(sent.single.$1, 'setVolume');
      expect(meters(tester).single.overlaps(v), isFalse);
      await finger.up();
      // The meter takes the info's place for a moment.
      await later(tester);
      await later(tester);
      expect(info, findsOneWidget);
      await close(tester);
    });

    testWidgets('a swipe in a black bar changes its level once',
        (tester) async {
      final sent = levels();
      await goFull(tester, const Size(806, 360));
      for (final (x, method) in [(50.0, 'setBrightness'), (750.0, 'setVolume')]) {
        sent.clear();
        final finger = await tester.startGesture(Offset(x, 250));
        await finger.moveBy(const Offset(0, -20));
        await finger.moveBy(const Offset(0, -39));
        await finger.up();
        await later(tester);
        expect(sent.single.$1, method);
        expect(sent.single.$2, closeTo(0.5 + 39 / 234, 0.001));
      }
      await close(tester);
    });

    testWidgets('sideways drags seek and change no level', (tester) async {
      final sent = levels();
      await goFull(tester, const Size(806, 360));
      for (final by in const [Offset(120, 0), Offset(100, -80), Offset(-90, 120)]) {
        web.scripts.clear();
        await swipe(tester, onLeft, by);
        expect(sent, isEmpty, reason: '$by');
      }
      // Sideways first, then up: still a sideways drag.
      web.scripts.clear();
      final finger = await tester.startGesture(onRight);
      await finger.moveBy(const Offset(40, 0));
      await finger.moveBy(const Offset(0, -120));
      await finger.up();
      await later(tester);
      expect(sent, isEmpty);
      expect(sought(), isTrue);
      await close(tester);
    });

    testWidgets("with a phone's small touch slop, no finger does both",
        (tester) async {
      tester.view.gestureSettings =
          const GestureSettings(physicalTouchSlop: 8);
      final sent = levels();
      await goFull(tester, const Size(806, 360));

      Future<void> path(List<Offset> moves) async {
        sent.clear();
        web.scripts.clear();
        final finger = await tester.startGesture(onLeft);
        for (final move in moves) {
          await finger.moveBy(move);
        }
        await finger.up();
        await later(tester);
      }

      // Sideways first, then up: the seek's, not a level.
      await path(const [Offset(9, 0), Offset(0, -30), Offset(0, -60)]);
      expect(sent, isEmpty);
      expect(sought(), isTrue);
      // One slanted jump.
      await path(const [Offset(25, -60), Offset(0, -60)]);
      expect(sent, isEmpty);
      // Slanted at first, then straight up.
      await path(const [Offset(6, -10), Offset(0, -30), Offset(0, -60)]);
      expect(sent, isNotEmpty);
      expect(sought(), isFalse);
      // A short straight swipe starts as soon as the phone would see it.
      await path(const [Offset(0, -10), Offset(0, -20)]);
      expect(sent.single.$2, closeTo(0.5 + 20 / 234, 0.001));
      await close(tester);
    });

    testWidgets('a drag out and back again is not a tap', (tester) async {
      levels();
      await goFull(tester, const Size(806, 360));
      for (final out in const [Offset(0, -60), Offset(60, 0)]) {
        final finger = await tester.startGesture(onLeft);
        await finger.moveBy(out);
        await finger.moveBy(-out);
        await finger.up();
        await later(tester);
        expect(info, findsNothing, reason: '$out');
      }
      await close(tester);
    });

    testWidgets('a quick swipe down on the video stays in full screen',
        (tester) async {
      final sent = levels();
      await goFull(tester, const Size(806, 360));
      await tester.flingFrom(const Offset(550, 100), const Offset(0, 150), 1500);
      await later(tester);
      expect(find.byTooltip('Close trailer'), findsNothing);
      expect(orientations.last.first, contains('landscape'));
      expect(sent.last.$2, lessThan(0.5));
      await close(tester);
    });

    testWidgets('upright, a quick swipe up on the video enters full screen',
        (tester) async {
      levels();
      await goFull(tester, const Size(806, 360));
      await tester.binding.handlePopRoute();
      turn(tester, const Size(360, 806));
      await later(tester);
      expect(orientations.last.first, contains('portrait'));
      await tester.flingFrom(
          video(tester).center + const Offset(0, 40), const Offset(0, -90), 1500);
      turn(tester, const Size(806, 360));
      await later(tester);
      expect(orientations.last.first, contains('landscape'));
      await close(tester);
    });

    testWidgets('swipes from the top and bottom edges change nothing',
        (tester) async {
      final sent = levels();
      await goFull(tester, const Size(806, 360));
      await swipe(tester, const Offset(250, 10), const Offset(0, 150));
      await swipe(tester, const Offset(550, 350), const Offset(0, -150));
      await swipe(tester, const Offset(50, 350), const Offset(0, -150));
      expect(sent, isEmpty);
      expect(info, findsNothing);
      await close(tester);
    });

    testWidgets('a second finger ends the swipe', (tester) async {
      final gate = Completer<double>();
      final sent = levels(gate.future);
      await goFull(tester, const Size(806, 360));
      // Before the level is known, so nothing is left waiting either.
      final first = await tester.startGesture(onLeft, pointer: 1);
      await first.moveBy(const Offset(0, -60));
      await first.moveBy(const Offset(0, -30));
      final second = await tester.startGesture(onRight, pointer: 2);
      await second.moveBy(const Offset(0, -80));
      await first.moveBy(const Offset(0, -80));
      gate.complete(0.5);
      await later(tester);
      // A third finger starts nothing while the others are down.
      final third = await tester.startGesture(onLeft, pointer: 3);
      await third.moveBy(const Offset(0, -60));
      await third.moveBy(const Offset(0, -60));
      await third.up();
      await second.up();
      await first.up();
      await later(tester);
      expect(sent, isEmpty);
      expect(info, findsNothing);
      // The next single finger works again.
      await swipe(tester, onLeft, const Offset(0, -80));
      expect(sent, isNotEmpty);
      await close(tester);
    });

    testWidgets('with no room for a bar, swipes work and show nothing',
        (tester) async {
      final sent = levels();
      await goFull(tester, const Size(640, 360));
      expect(video(tester).width, 640);
      for (final (from, method) in [
        (onLeft, 'setBrightness'),
        (const Offset(450, 250), 'setVolume'),
      ]) {
        sent.clear();
        final finger = await tester.startGesture(from);
        await finger.moveBy(const Offset(0, -20));
        await finger.moveBy(const Offset(0, -40));
        await later(tester);
        expect(sent.single.$1, method);
        expect(meters(tester), isEmpty);
        await finger.up();
        await later(tester);
      }
      await close(tester);
    });

    testWidgets('a swipe ends when the trailer leaves full screen',
        (tester) async {
      final sent = levels();
      await goFull(tester, const Size(806, 360));
      final finger = await tester.startGesture(onLeft);
      await finger.moveBy(const Offset(0, -20));
      await finger.moveBy(const Offset(0, -40));
      await later(tester);
      expect(sent, hasLength(1));
      await tester.binding.handlePopRoute();
      turn(tester, const Size(360, 806));
      await later(tester);
      await finger.moveBy(const Offset(0, -80));
      await finger.up();
      await later(tester);
      expect(sent, hasLength(1));
      await close(tester);
    });

    testWidgets('a swipe ends when the app goes to the background',
        (tester) async {
      final sent = levels();
      await goFull(tester, const Size(806, 360));
      final finger = await tester.startGesture(onLeft);
      await finger.moveBy(const Offset(0, -20));
      await finger.moveBy(const Offset(0, -40));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await finger.moveBy(const Offset(0, -80));
      await finger.up();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await later(tester);
      expect(sent, hasLength(1));
      await close(tester);
    });
  });
}
