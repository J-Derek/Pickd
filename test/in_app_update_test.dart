import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/services/player_controls.dart';
import 'package:pickd/core/services/supabase_auth_service.dart';
import 'package:pickd/core/services/update_service.dart';
import 'package:pickd/core/widgets/update_dialog.dart';
import 'package:pickd/features/profile/screens/profile_screen.dart';

void main() {
  group('beta versions', () {
    test('the beta number counts and the full release is newest', () {
      expect(isNewerVersion('v2.0.0-beta.7', '2.0.0-beta.6'), isTrue);
      expect(isNewerVersion('2.0.0-beta.10', '2.0.0-beta.9'), isTrue);
      expect(isNewerVersion('2.0.0-beta.6', '2.0.0-beta.6'), isFalse);
      expect(isNewerVersion('2.0.0-beta.5', '2.0.0-beta.6'), isFalse);
      expect(isNewerVersion('v2.0.0', '2.0.0-beta.9'), isTrue);
      expect(isNewerVersion('2.0.0-beta.9', '2.0.0'), isFalse);
      expect(isNewerVersion('2.0.1-beta.1', '2.0.0'), isTrue);
    });

    test('a beta pubspec version names the build it is', () {
      final version = RegExp(r'^version: (\S+)', multiLine: true)
          .firstMatch(File('pubspec.yaml').readAsStringSync())!
          .group(1)!;
      final beta = RegExp(r'-beta\.(\d+)\+(\d+)$').firstMatch(version);
      if (beta != null) expect(beta.group(1), beta.group(2));
    });
  });

  group('the beta switch', () {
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
    });

    tearDown(Hive.close);

    Future<(UpdateCheckResult, String)> check(Object body,
        {String installed = '2.0.0-beta.6'}) async {
      var path = '';
      final result = await UpdateService.checkForUpdateResult(
        dio: Dio()..httpClientAdapter = _Json(body, (uri) => path = uri.path),
        currentVersion: installed,
        force: true,
      );
      return (result, path);
    }

    test('off by default, asks only for the latest full release', () async {
      expect(HiveService.getBetaUpdates(), isFalse);
      final (result, path) = await check(_release('v1.0.0'));
      expect(path, endsWith('/releases/latest'));
      expect(result.status, UpdateCheckStatus.upToDate);
    });

    test('on, takes the highest version that has an APK', () async {
      await HiveService.setBetaUpdates(true);
      final (result, path) = await check([
        _release('v1.0.0'),
        _release('v2.0.0-beta.7'),
        _release('v2.0.0-beta.8', digest: 'sha256:ABC', size: 5),
        _release('v2.0.0-beta.9', draft: true),
        _release('v2.0.0-beta.11', apk: false),
      ]);
      expect(path, endsWith('/releases'));
      expect(result.info!.version, '2.0.0-beta.8');
      expect(result.info!.size, 5);
      expect(result.info!.sha256, 'abc');
    });

    test('on, with nothing newer, is up to date', () async {
      await HiveService.setBetaUpdates(true);
      final (result, _) = await check([_release('v2.0.0-beta.6')]);
      expect(result.status, UpdateCheckStatus.upToDate);
    });

    test('a release without a digest has no hash to check', () async {
      final (result, _) = await check(_release('v2.0.0', size: 7));
      expect(result.info!.size, 7);
      expect(result.info!.sha256, isNull);
    });

    testWidgets('the Profile switch saves the choice', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [currentUserProvider.overrideWithValue(null)],
        child: MaterialApp(theme: AppTheme.theme, home: const ProfileScreen()),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Beta updates'));
      await tester.pumpAndSettle();
      expect(HiveService.getBetaUpdates(), isTrue);
      expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
          isTrue);
    });
  });

  group('checking and installing the download', () {
    late Directory dir;
    late List<String> calls;
    late List<String> installs;
    var hash = 'abc';
    var downloads = 0;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('pickd_install_');
      calls = [];
      installs = ['started'];
      hash = 'abc';
      downloads = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PlayerControls.channel, (call) async {
        calls.add(call.method);
        return switch (call.method) {
          'canRequestPackageInstalls' => true,
          'getCacheDir' => dir.path,
          'sha256' => hash,
          'installApk' => installs.removeAt(0),
          _ => null,
        };
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PlayerControls.channel, null);
      dir.deleteSync(recursive: true);
    });

    File apk() => File('${dir.path}/pickd-update.apk');

    Future<void> update(WidgetTester tester,
        {int? size = 3, String? sha256 = 'abc', bool offline = false}) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(
          body: UpdateDialog(
            info: AppUpdateInfo(
              version: '2.0.0-beta.8',
              downloadUrl: 'https://example.com/pickd.apk',
              size: size,
              sha256: sha256,
            ),
            downloader: (url, path, token, onProgress) async {
              downloads++;
              if (offline) throw const SocketException('offline');
              File(path).writeAsStringSync('apk');
            },
          ),
        ),
      ));
      await tester.tap(find.text('Update now'));
      await tester.pumpAndSettle();
    }

    const android = TargetPlatform.android;
    final onAndroid = TargetPlatformVariant.only(android);
    const damaged =
        'The download was damaged, so it was deleted and not installed.';

    testWidgets('a matching download is installed', (tester) async {
      await update(tester);
      expect(calls, containsAllInOrder(['sha256', 'installApk']));
    }, variant: onAndroid);

    testWidgets('without a digest the size alone is checked', (tester) async {
      await update(tester, sha256: null);
      expect(calls, isNot(contains('sha256')));
      expect(calls, contains('installApk'));
    }, variant: onAndroid);

    for (final (name, size, reported) in [
      ('wrong size', 4, 'abc'),
      ('wrong hash', 3, 'def'),
    ]) {
      testWidgets('$name: deleted, not installed, can retry', (tester) async {
        hash = reported;
        await update(tester, size: size);
        expect(find.text(damaged), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);
        expect(apk().existsSync(), isFalse);
        expect(calls, isNot(contains('installApk')));
      }, variant: onAndroid);
    }

    testWidgets('a failed download says so and can be retried', (tester) async {
      await update(tester, offline: true);
      expect(find.text('The download failed. Check your connection.'),
          findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(downloads, 2);
    }, variant: onAndroid);

    for (final (status, message) in [
      ('cancelled', 'The install was cancelled.'),
      ('failed', 'Android could not install the update.'),
      ('error', 'Android could not install the update.'),
    ]) {
      testWidgets('$status install: retry reuses the download', (tester) async {
        installs = [status, 'started'];
        await update(tester);
        expect(find.text(message), findsOneWidget);
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();
        expect(downloads, 1);
        expect(calls.where((c) => c == 'installApk'), hasLength(2));
        // The installer screen still has to read it.
        await tester.pumpWidget(const SizedBox());
        expect(apk().existsSync(), isTrue);
      }, variant: onAndroid);
    }

    for (final status in ['cancelled', 'failed', 'permission_needed']) {
      testWidgets('closing after $status deletes the download', (tester) async {
        installs = [status];
        await update(tester);
        expect(apk().existsSync(), isTrue);
        await tester.pumpWidget(const SizedBox());
        expect(apk().existsSync(), isFalse);
      }, variant: onAndroid);
    }
  });
}

Map<String, dynamic> _release(String tag,
        {bool draft = false, bool apk = true, String? digest, int? size}) =>
    {
      'tag_name': tag,
      'draft': draft,
      'assets': [
        if (apk)
          {
            'name': 'pickd.apk',
            'browser_download_url': 'https://example.com/$tag.apk',
            'digest': digest,
            'size': size,
          },
      ],
    };

class _Json implements HttpClientAdapter {
  _Json(this.body, this.onRequest);
  final Object body;
  final void Function(Uri) onRequest;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    onRequest(options.uri);
    return ResponseBody.fromString(jsonEncode(body), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }
}
