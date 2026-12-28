import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // Only a check of the build file: what ends up in the APK needs a real build.
  test('the release APK leaves out the emulator code and keeps both ARM', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    final block = gradle.substring(gradle.indexOf('androidComponents'));
    expect(block, contains('withBuildType("release")'));
    expect(block, contains('"**/x86_64/**"'));
    expect(block, isNot(contains('arm')));
  });
}
