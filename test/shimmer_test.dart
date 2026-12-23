import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pickd/core/widgets/shimmer_card.dart';

void main() {
  testWidgets('loading cards shimmer without a mask layer each',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Column(children: [
      for (var i = 0; i < 4; i++)
        const SizedBox(width: 100, height: 100, child: ShimmerCard()),
    ])));
    await tester.pump(const Duration(milliseconds: 400));

    final layers = <Layer>[];
    void walk(Layer layer) {
      layers.add(layer);
      if (layer is ContainerLayer) {
        for (var c = layer.firstChild; c != null; c = c.nextSibling) {
          walk(c);
        }
      }
    }

    walk(RendererBinding.instance.renderViews.first.debugLayer!);
    expect(layers.whereType<ShaderMaskLayer>(), isEmpty);
    // The light keeps moving.
    expect(tester.binding.hasScheduledFrame, isTrue);
  });
}
