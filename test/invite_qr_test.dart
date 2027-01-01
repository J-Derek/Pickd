import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/features/together/widgets/invite_qr.dart';
import 'package:qr/qr.dart';

void main() {
  Future<void> show(WidgetTester tester, Widget child, {double width = 320}) {
    tester.view.physicalSize = Size(width, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(MaterialApp(
      theme: AppTheme.theme,
      home: Scaffold(
        body: Center(child: RepaintBoundary(child: child)),
      ),
    ));
  }

  testWidgets('draws the package\'s pattern of the link, with a quiet border',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, const InviteQr('5VVA', host: 'example.com'), width: 320);
    expect(
        find.bySemanticsLabel('QR code to join room 5 V V A'), findsOneWidget);

    final paint = find.descendant(
        of: find.byType(InviteQr), matching: find.byType(CustomPaint));
    expect(tester.getSize(paint), const Size.square(240));

    final boundary = tester.renderObject<RenderRepaintBoundary>(find
        .ancestor(
            of: find.byType(InviteQr), matching: find.byType(RepaintBoundary))
        .first);
    late ui.Image picture;
    late ByteData pixels;
    await tester.runAsync(() async {
      picture = await boundary.toImage();
      pixels = (await picture.toByteData())!;
    });
    // The tile sits under the 16 of space above it.
    final top = picture.height - 240;
    int red(double x, double y) =>
        pixels.getUint8(((top + y.floor()) * picture.width + x.floor()) * 4);

    final expected = QrImage(QrCode.fromData(
        data: 'https://example.com/join#5VVA',
        errorCorrectLevel: QrErrorCorrectLevel.M));
    final modules = expected.moduleCount + 8;
    final cell = 240 / modules;
    final wrong = <String>[];
    for (var row = 0; row < modules; row++) {
      for (var col = 0; col < modules; col++) {
        final inside =
            row >= 4 && col >= 4 && row < modules - 4 && col < modules - 4;
        final dark = inside && expected.isDark(row - 4, col - 4);
        // The corners of the tile are rounded off, well inside the border.
        final corner =
            (row < 2 || row > modules - 3) && (col < 2 || col > modules - 3);
        if (corner) continue;
        if ((red((col + .5) * cell, (row + .5) * cell) < 128) != dark) {
          wrong.add('$row,$col');
        }
      }
    }
    expect(wrong, isEmpty);
    picture.dispose();
    semantics.dispose();
  });

  testWidgets('fits a narrower space', (tester) async {
    await show(tester,
        const SizedBox(width: 200, child: InviteQr('5VVA', host: 'a.test')));
    expect(
        tester.getSize(find.descendant(
            of: find.byType(InviteQr), matching: find.byType(CustomPaint))),
        const Size.square(200));
  });

  testWidgets('shows nothing without a site', (tester) async {
    await show(tester, const InviteQr('5VVA'));
    expect(tester.getSize(find.byType(InviteQr)).height, 0);
    expect(
        find.descendant(
            of: find.byType(InviteQr), matching: find.byType(CustomPaint)),
        findsNothing);
  });
}
