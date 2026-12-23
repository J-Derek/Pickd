import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pickd/core/widgets/ambient_backdrop.dart';

/// Puts a plain picture in the image cache, so no network is needed.
Future<void> _seed(WidgetTester tester, String url) => tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawColor(Colors.teal, BlendMode.src);
      final image = await recorder.endRecording().toImage(64, 96);
      final key = await ResizeImage(CachedNetworkImageProvider(url), width: 64)
          .obtainKey(ImageConfiguration.empty);
      PaintingBinding.instance.imageCache.putIfAbsent(
          key,
          () => OneFrameImageStreamCompleter(
              Future.value(ImageInfo(image: image))));
    });

Future<void> _show(WidgetTester tester, String? url) async {
  await tester.pumpWidget(MaterialApp(home: AmbientBackdrop(imageUrl: url)));
  // Baking runs outside the test's fake clock.
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
  }
}

List<String> _layers() {
  final names = <String>[];
  void walk(Layer layer) {
    names.add('${layer.runtimeType}');
    if (layer is ContainerLayer) {
      for (var c = layer.firstChild; c != null; c = c.nextSibling) {
        walk(c);
      }
    }
  }

  walk(RendererBinding.instance.renderViews.first.debugLayer!);
  return names;
}

void main() {
  testWidgets('the glow is a baked picture: no live blur or mask',
      (tester) async {
    await _seed(tester, 'https://x.test/a.jpg');
    await _show(tester, 'https://x.test/a.jpg');
    await tester.pumpAndSettle();

    expect(find.byType(RawImage), findsOneWidget);
    expect(_layers(), isNot(contains('ImageFilterLayer')));
    expect(_layers(), isNot(contains('ShaderMaskLayer')));
  });

  testWidgets('a new poster cross-fades in, and no poster fades out',
      (tester) async {
    await _seed(tester, 'https://x.test/a.jpg');
    await _seed(tester, 'https://x.test/b.jpg');
    await _show(tester, 'https://x.test/a.jpg');
    await tester.pumpAndSettle();

    await _show(tester, 'https://x.test/b.jpg');
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(RawImage), findsNWidgets(2));
    await tester.pumpAndSettle();
    // The old glow is gone once the new one is in.
    expect(find.byType(RawImage), findsOneWidget);

    await _show(tester, null);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(RawImage), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(RawImage), findsNothing);
  });
}
