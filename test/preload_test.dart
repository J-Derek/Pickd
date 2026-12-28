import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pickd/core/config/app_theme.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/widgets/media_deck.dart';

MediaItem _film(int id) => MediaItem.movie(MovieModel(
      id: id,
      title: 'Film $id',
      overview: '',
      posterPath: '/$id.jpg',
      voteAverage: 7,
      popularity: 0,
      genreIds: const [18],
      releaseDate: '2020-01-01',
    ));

void main() {
  testWidgets('posters after the cards in the deck are asked for early',
      (tester) async {
    tester.view.physicalSize = const Size(720, 1612);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final items = [for (var i = 1; i <= 6; i++) _film(i)];
    final cache = PaintingBinding.instance.imageCache;
    Future<bool> asked(MediaItem item) async => cache.containsKey(
        await CachedNetworkImageProvider(item.posterUrl)
            .obtainKey(ImageConfiguration.empty));

    // The front card's picture is in, as the rest wait for it.
    await tester.runAsync(() async {
      final image = await createTestImage(width: 10, height: 15);
      cache.putIfAbsent(
          await CachedNetworkImageProvider(items.first.posterUrl)
              .obtainKey(ImageConfiguration.empty),
          () => OneFrameImageStreamCompleter(
              Future.value(ImageInfo(image: image))));
    });
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(
            body: MediaDeck(
          header: const SizedBox(height: 48),
          items: items,
          onSwipe: (_, __) {},
          onUndo: (_, __) {},
          end: const Text('end'),
        ))));
    await tester.pump();
    await tester.pump();

    // Cards 1 and 2 are built by the deck; 3 and 4 only load because of this.
    expect(await asked(items[2]), isTrue);
    expect(await asked(items[3]), isTrue);
    expect(await asked(items[4]), isFalse);
  });
}
