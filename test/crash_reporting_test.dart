import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pickd/core/services/crash_reporting.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

const _url = 'https://www.omdbapi.com/?apikey=FAKEKEY123&t=FAKESEARCH#FAKEFRAG';
const _clean = 'https://www.omdbapi.com/';
const _email = 'someone@example.com';
const _account = '0b7e6c1a-9f3d-4c55-8a1e-2d9b6f4e7a10';

/// What would leave the phone, as text.
String _sent(SentryEvent? event) => jsonEncode(event!.toJson());

void _expectClean(String json) {
  for (final secret in [
    'FAKEKEY123',
    'FAKESEARCH',
    'FAKEFRAG',
    'FAKEHEADER',
    'FAKECOOKIE',
    'FAKEUSER',
    _email,
    _account,
  ]) {
    expect(json, isNot(contains(secret)));
  }
}

/// Reads as an error from a package the app does not import directly.
class _Offline {
  const _Offline(this.text);
  final String text;
  @override
  String toString() => text;
}

class _Unprintable {
  @override
  String toString() => throw StateError('no');
}

void main() {
  SentryEvent? scrub(SentryEvent event) => scrubEvent(event, Hint());

  test('scrubs every place an address or identity can sit', () {
    const text = 'GET $_url failed for $_email ($_account)';
    final event = SentryEvent(
      message: SentryMessage(text, template: text, params: [text]),
      exceptions: [
        SentryException(
          type: 'DioException',
          value: text,
          mechanism: Mechanism(type: 'generic', data: {'detail': text}),
        ),
      ],
      request: SentryRequest(
        url: _url,
        queryString: 'apikey=FAKEKEY123',
        fragment: 'FAKEFRAG',
        cookies: 'session=FAKECOOKIE',
        headers: {'Authorization': 'Bearer FAKEHEADER'},
        data: {'from': _url},
      ),
      breadcrumbs: [
        Breadcrumb(message: text, data: {'url': _url, 'http.query': 'FAKESEARCH'}),
      ],
      // ignore: deprecated_member_use
      extra: {
        'link': 'io.supabase.pickd://reset-password#access_token=FAKEKEY123',
        'path': '/search/movie?query=FAKESEARCH',
        'nested': [
          {'again': _url},
        ],
      },
      tags: {'where': _url},
      user: SentryUser(id: 'FAKEUSER', email: _email),
    )
      ..contexts['flutter_error_details'] = {'information': text}
      ..contexts['device'] = SentryDevice.fromJson({'id': 'FAKEUSER'});

    final sent = scrub(event);

    _expectClean(_sent(sent));
    expect(sent!.user, isNull);
    expect(sent.request!.url, _clean);
    expect(sent.request!.headers, isEmpty);
    expect(sent.exceptions!.single.value, 'GET $_clean failed for [email] ([id])');
    expect(sent.eventId, event.eventId);
  });

  test('a Pick Together room code does not leave the phone', () {
    const text = 'channel realtime:pickd-room:K7QM timed out';
    final sent = scrub(SentryEvent(
      exceptions: [SentryException(type: 'Exception', value: text)],
      breadcrumbs: [Breadcrumb(message: text, data: {'topic': text})],
    ));

    expect(_sent(sent), isNot(contains('K7QM')));
    expect(sent!.exceptions!.single.value,
        'channel realtime:pickd-room:[code] timed out');
  });

  test('keeps what is needed to read a stack trace', () {
    const release = 'com.pickd.pickd@2.0.0+3'; // looks like an email
    const library = '/data/app/~~a1==/com.pickd.pickd-b2==/base.apk';
    final event = SentryEvent(
      release: release,
      exceptions: [
        SentryException(
          type: 'StateError',
          value: 'Bad state: broken?',
          stackTrace: SentryStackTrace(
            frames: [
              SentryStackFrame(
                fileName: 'main.dart',
                absPath: 'package:pickd/main.dart',
                package: library,
                instructionAddr: '0x7a1b2c3d',
                lineNo: 7,
              ),
            ],
          ),
        ),
      ],
      debugMeta: DebugMeta(
        images: [DebugImage(type: 'elf', debugId: _account)],
      ),
    );

    final sent = scrub(event)!;

    expect(sent.exceptions!.single.value, 'Bad state: broken?');
    expect(sent.release, release);
    final frame = sent.exceptions!.single.stackTrace!.frames.single;
    expect(frame.lineNo, 7);
    expect(frame.absPath, 'package:pickd/main.dart');
    expect(frame.package, library);
    expect(frame.instructionAddr, '0x7a1b2c3d');
    expect(sent.debugMeta!.images.single.debugId, _account);
  });

  test('scrubs a breadcrumb as it is recorded', () {
    final crumb = scrubBreadcrumb(
      Breadcrumb(message: 'opened $_url', data: {'url': _url}),
      Hint(),
    );

    _expectClean(jsonEncode(crumb!.toJson()));
    expect(crumb.data!['url'], _clean);

    // No key=value, so only the rule for whole addresses catches these.
    final bare = scrubBreadcrumb(
      Breadcrumb(message: '$_clean?FAKESEARCH and $_clean#FAKEFRAG'),
      Hint(),
    );
    expect(bare!.message, '$_clean and $_clean');
  });

  test('drops the event when scrubbing fails', () {
    // ignore: deprecated_member_use
    final event = SentryEvent(extra: {'odd': _Unprintable()});

    expect(scrub(event), isNull);
  });

  test('does not report being offline', () {
    final options = RequestOptions(path: _url);
    for (final error in <Object>[
      DioException.connectionError(requestOptions: options, reason: 'down'),
      DioException(requestOptions: options, type: DioExceptionType.receiveTimeout),
      DioException(
        requestOptions: options,
        error: TimeoutException('slow'),
      ),
      TimeoutException('slow'),
      // A Pick Together room losing its connection.
      const WebSocketException('down'),
      const _Offline('WebSocketChannelException: down'),
    ]) {
      expect(scrub(SentryEvent(throwable: error)), isNull, reason: '$error');
    }

    expect(scrub(SentryEvent(throwable: StateError('real'))), isNotNull);
  });

  test('turns off everything but crashes', () {
    final options = SentryFlutterOptions();
    configureCrashReporting(options, 'https://k@example.invalid/1');

    expect(options.sendDefaultPii, isFalse);
    expect(options.isTracingEnabled(), isFalse);
    expect(options.enableAutoSessionTracking, isFalse);
    expect(options.enableAutoPerformanceTracing, isFalse);
    expect(options.enableUserInteractionTracing, isFalse);
    expect(options.enableUserInteractionBreadcrumbs, isFalse);
    expect(options.enableAutoNativeBreadcrumbs, isFalse);
    expect(options.enablePrintBreadcrumbs, isFalse);
    expect(options.attachScreenshot, isFalse);
    expect(options.attachViewHierarchy, isFalse);
    expect(options.replay.sessionSampleRate, isNull);
    expect(options.replay.onErrorSampleRate, isNull);
    expect(options.captureFailedRequests, isFalse);
    expect(options.anrEnabled, isTrue);
    expect(options.enableNativeCrashHandling, isTrue);
    expect(options.beforeSend, scrubEvent);
    expect(options.beforeBreadcrumb, scrubBreadcrumb);
  });

  group('start-up', () {
    late bool ran;
    setUp(() => ran = false);

    Future<void> boot({
      String dsn = 'https://k@example.invalid/1',
      bool debug = false,
      required SentryStarter init,
      Future<void> Function()? services,
    }) =>
        startUp(
          services ?? () async {},
          () => ran = true,
          dsn: dsn,
          debug: debug,
          init: init,
        );

    test('leaves Sentry out without an address or in a debug build', () async {
      var inits = 0;
      Future<void> init(FlutterOptionsConfiguration _) async => inits++;

      await boot(dsn: '', init: init);
      await boot(debug: true, init: init);

      expect(inits, 0);
      expect(ran, isTrue);
    });

    test('runs the app when Sentry fails to start', () async {
      var inits = 0;
      await boot(init: (_) async {
        inits++;
        throw StateError('no Sentry');
      });

      expect(inits, 1);
      expect(ran, isTrue);
    });

    testWidgets('runs the app when Sentry never answers', (tester) async {
      unawaited(boot(init: (_) => Completer<void>().future));
      await tester.pump(const Duration(seconds: 3));

      expect(ran, isTrue);
    });

    test('a start-up error waits until Sentry is listening', () async {
      final listening = Completer<void>();
      var surfaced = false;

      final done = boot(
        init: (_) => listening.future,
        services: () async => throw StateError('no storage'),
      ).catchError((_) {
        surfaced = true;
      });
      await pumpEventQueue();
      expect(surfaced, isFalse);

      listening.complete();
      await done;
      expect(surfaced, isTrue);
      expect(ran, isFalse);
    });
  });
}
