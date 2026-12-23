// ignore_for_file: depend_on_referenced_packages
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

export 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart'
    show WebViewPlatform;

/// Stands in for Android's web view, so tests can open the trailer player.
class FakeWebViews extends WebViewPlatform {
  /// How often a trailer page was loaded: more than once means it restarted.
  int loads = 0;

  /// The position the player reports.
  double time = 12.5;

  /// The JavaScript sent to the player.
  final List<String> scripts = [];

  void Function(Map<String, Object?> event)? _send;

  /// Passes an event on as the YouTube page would, such as StateChange.
  void send(Map<String, Object?> event) => _send!(event);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
          PlatformNavigationDelegateCreationParams params) =>
      _Delegate();

  @override
  PlatformWebViewController createPlatformWebViewController(
          PlatformWebViewControllerCreationParams params) =>
      _Controller(this);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
          PlatformWebViewWidgetCreationParams params) =>
      _View(params);
}

/// The place of the web view on the screen.
const fakeWebViewKey = ValueKey('fake web view');

class _Delegate
    with MockPlatformInterfaceMixin
    implements PlatformNavigationDelegate {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _Controller
    with MockPlatformInterfaceMixin
    implements PlatformWebViewController {
  _Controller(this._views);
  final FakeWebViews _views;

  @override
  Future<void> addJavaScriptChannel(JavaScriptChannelParams params) async {
    _views._send = (event) => params.onMessageReceived(JavaScriptMessage(
        message: jsonEncode({'playerId': params.name, ...event})));
  }

  @override
  Future<void> loadHtmlString(String html, {String? baseUrl}) async {
    _views.loads++;
    _views.send({'Ready': null});
  }

  @override
  Future<void> runJavaScript(String javaScript) async =>
      _views.scripts.add(javaScript);

  @override
  Future<Object> runJavaScriptReturningResult(String javaScript) async =>
      switch (javaScript) {
        _ when javaScript.contains('getCurrentTime') => _views.time,
        _ when javaScript.contains('getDuration') => 100,
        _ when javaScript.contains('getVideoData') =>
          '{"video_id": "abcdefghijk", "author": "", "title": ""}',
        _ => '',
      };

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _View extends PlatformWebViewWidget {
  _View(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) =>
      const ColoredBox(key: fakeWebViewKey, color: Colors.black);
}
