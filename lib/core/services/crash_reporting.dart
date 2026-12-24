import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../config/env.dart';

// Crash reports only. Everything else the SDK can collect is turned off here.

typedef SentryStarter = Future<void> Function(FlutterOptionsConfiguration);

/// Starts crash reporting beside [services], then calls [run].
///
/// Both are awaited together, so a failure in [services] surfaces only once
/// Sentry is listening for it.
Future<void> startUp(
  Future<void> Function() services,
  VoidCallback run, {
  String dsn = Env.sentryDsn,
  bool debug = kDebugMode,
  SentryStarter init = SentryFlutter.init,
}) async {
  await Future.wait([
    startCrashReporting(dsn: dsn, debug: debug, init: init),
    services(),
  ]);
  run();
}

/// Never throws: without Sentry the app runs as before.
Future<void> startCrashReporting({
  required String dsn,
  required bool debug,
  SentryStarter init = SentryFlutter.init,
}) async {
  if (dsn.isEmpty || debug) return;
  try {
    await init((options) => configureCrashReporting(options, dsn))
        .timeout(const Duration(seconds: 2));
  } catch (e) {
    debugPrint('Crash reporting did not start: ${e.runtimeType}');
  }
}

void configureCrashReporting(SentryFlutterOptions options, String dsn) {
  options
    ..dsn = dsn
    ..debug = false
    ..sendDefaultPii = false
    ..sendClientReports = false
    ..enableAutoSessionTracking = false
    // Tracing is off while tracesSampleRate stays unset.
    ..enableAutoPerformanceTracing = false
    ..enableUserInteractionTracing = false
    ..enableFramesTracking = false
    ..enableNativeTraceSync = false
    ..attachScreenshot = false
    ..attachViewHierarchy = false
    ..enableUserInteractionBreadcrumbs = false
    ..enableAutoNativeBreadcrumbs = false
    ..enablePrintBreadcrumbs = false
    ..recordHttpBreadcrumbs = false
    ..captureFailedRequests = false
    ..captureNativeFailedRequests = false
    ..beforeSendLog = ((log, hint) => null)
    ..beforeSendMetric = ((metric, hint) => null)
    ..beforeSend = scrubEvent
    ..beforeBreadcrumb = scrubBreadcrumb;
  options.tracePropagationTargets.clear();
}

SentryEvent? scrubEvent(SentryEvent event, Hint hint) {
  try {
    if (_isOffline(event.throwable)) return null;
    final json = event.toJson()
      ..remove('user')
      ..remove('server_name');
    // The Android SDK copies its installation ID here.
    (json['contexts']?['device'] as Map?)?.remove('id');
    // Debug IDs look like account IDs and are needed to read stack traces.
    final debugMeta = json.remove('debug_meta');
    // name@version reads as an email address.
    final release = json.remove('release');
    return SentryEvent.fromJson({
      ..._scrubMap(json),
      if (release != null) 'release': release,
      if (debugMeta != null) 'debug_meta': debugMeta,
    });
  } catch (_) {
    return null;
  }
}

Breadcrumb? scrubBreadcrumb(Breadcrumb? crumb, Hint hint) {
  if (crumb == null) return null;
  try {
    return Breadcrumb.fromJson(_scrubMap(crumb.toJson()));
  } catch (_) {
    return null;
  }
}

/// Being offline is expected and would use up the monthly error allowance.
bool _isOffline(Object? error) {
  if (error == null) return false;
  if (error is DioException) {
    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.connectionError ||
      DioExceptionType.cancel =>
        true,
      _ => _isOffline(error.error),
    };
  }
  // By text, because dart:io would break the web build.
  return _offlineText.hasMatch(error.toString());
}

final _offlineText = RegExp(
  r'^(SocketException|HandshakeException|HttpException|TimeoutException|'
  r'ClientException|AuthRetryableFetchException|WebSocketException|'
  r'WebSocketChannelException)\b',
);

final _secrets = [
  // Any address: drop from the first ? or # on.
  (RegExp(r'([a-z][a-z0-9+.\-]*://[^\s"<>?#]*)[?#][^\s"<>]*',
      caseSensitive: false), r'$1'),
  // A query or fragment on a path with no scheme.
  (RegExp(r'[?#][\w.\[\]%\-]+=[^\s"<>]*'), ''),
  (RegExp(r'[\w.+\-]+@[\w\-]+(\.[\w\-]+)+'), '[email]'),
  (RegExp(
      r'\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b',
      caseSensitive: false), '[id]'),
  // A Pick Together room code, which would let a stranger join.
  (RegExp(r'pickd-room:\w+'), 'pickd-room:[code]'),
];

final _droppedKey = RegExp(
  r'^(headers|cookies|query_string|fragment|http\.query|http\.fragment)$',
  caseSensitive: false,
);

Map<String, dynamic> _scrubMap(Map<dynamic, dynamic> map) => {
      for (final entry in map.entries)
        if (!_droppedKey.hasMatch('${entry.key}'))
          _scrubText('${entry.key}'): _scrub(entry.value),
    };

Object? _scrub(Object? value) => switch (value) {
      null || num() || bool() => value,
      Map() => _scrubMap(value),
      Iterable() => [for (final item in value) _scrub(item)],
      _ => _scrubText(value.toString()),
    };

String _scrubText(String text) {
  for (final (pattern, replacement) in _secrets) {
    text = text.replaceAllMapped(
      pattern,
      (match) => replacement == r'$1' ? match[1]! : replacement,
    );
  }
  return text;
}
