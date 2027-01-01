import 'dart:math';

import 'package:flutter/material.dart';
import 'package:qr/qr.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/config/env.dart';
import '../../../core/services/invite_link.dart';

/// The invite link for a friend's own camera. Nothing without a site, as there
/// is no link then.
class InviteQr extends StatelessWidget {
  final String code;
  final String host;

  const InviteQr(this.code, {super.key, this.host = Env.inviteHost});

  @override
  Widget build(BuildContext context) {
    if (host.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: LayoutBuilder(
        builder: (_, box) => Semantics(
          image: true,
          label: 'QR code to join room ${code.split('').join(' ')}',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
            child: SizedBox.square(
              dimension: min(box.maxWidth, 240),
              child: CustomPaint(painter: _QrPainter(inviteUrl(code, host))),
            ),
          ),
        ),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  /// The blank border a scanner needs, in modules.
  static const _quiet = 4;

  final String link;

  _QrPainter(this.link);

  // Dark on light, or cameras fail.
  @override
  void paint(Canvas canvas, Size size) {
    final image = QrImage(
        QrCode.fromData(data: link, errorCorrectLevel: QrErrorCorrectLevel.M));
    canvas.drawRect(Offset.zero & size, Paint()..color = AppTheme.textPrimary);
    final cell = size.width / (image.moduleCount + 2 * _quiet);
    final dark = Path();
    for (var row = 0; row < image.moduleCount; row++) {
      for (var col = 0; col < image.moduleCount; col++) {
        if (image.isDark(row, col)) {
          dark.addRect(Rect.fromLTWH(
              (col + _quiet) * cell, (row + _quiet) * cell, cell, cell));
        }
      }
    }
    // One path without smoothing, so no light seams show between modules.
    canvas.drawPath(
        dark,
        Paint()
          ..color = AppTheme.bgPrimary
          ..isAntiAlias = false);
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.link != link;
}
