import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // The package's own fades run for 500 ms in and 1000 ms out.
  test('every loaded picture uses the short fade', () {
    var pictures = 0;
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final source = file.readAsStringSync();
      final built = RegExp(r'CachedNetworkImage\(').allMatches(source).length;
      for (final setting in [
        'fadeInDuration: kPictureFade',
        'fadeOutDuration: kPictureFade',
        'fadeOutCurve: Curves.easeIn',
      ]) {
        expect(setting.allMatches(source).length, built,
            reason: '${file.path}: $setting');
      }
      pictures += built;
    }
    expect(pictures, greaterThan(0));
  });
}
