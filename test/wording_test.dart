import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// One name for one thing: "Seen it" is the action, "Watched" the state,
/// "More like this" the feature and "Full screen" two words.
void main() {
  test('the old names are gone from the app', () {
    final old = RegExp(
        r"'[^'\n]*(mark(ed)? (as )?(watched|seen)|spin(ning)? (a )?deck|"
        r"fullscreen|MORE LIKE')[^'\n]*'",
        caseSensitive: false);
    final found = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File && file.path.endsWith('.dart'))
          for (final line in file.readAsLinesSync())
            if (!line.startsWith('import') && old.hasMatch(line))
              '${file.path}: ${line.trim()}',
    ];
    expect(found, isEmpty);
  });
}
