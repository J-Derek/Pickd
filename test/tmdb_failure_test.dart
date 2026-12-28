import 'package:flutter_test/flutter_test.dart';
import 'package:pickd/core/services/tmdb_service.dart';

void main() {
  // The test environment has no network, so every request fails here.
  testWidgets('a failed search throws when asked, and reads as empty otherwise',
      (tester) async {
    await tester.runAsync(() async {
      await expectLater(
        TmdbService.searchMulti('pickd', failOnError: true),
        throwsA(anything),
      );
      expect(await TmdbService.searchMulti('pickd'), isEmpty);
    });
  });
}
