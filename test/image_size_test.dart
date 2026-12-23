import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/widgets/poster.dart';

final _film = MediaItem.movie(MovieModel(
  id: 1,
  title: 'Film',
  overview: '',
  posterPath: '/p.jpg',
  voteAverage: 7,
  popularity: 0,
  genreIds: const [18],
  releaseDate: '2020-01-01',
));

void main() {
  test('a wide picture is downloaded no bigger than needed', () {
    const url = 'https://image.tmdb.org/t/p/original/b.jpg';
    expect(sizedBackdrop(url, 720), contains('/w780/'));
    expect(sizedBackdrop(url, 1024), contains('/w1280/'));
    expect(sizedBackdrop(url, 1800), url);
  });

  Future<CachedNetworkImage> pump(
      WidgetTester tester, Widget child, double width) async {
    tester.view.physicalSize = const Size(720, 1612);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
        MaterialApp(home: Center(child: SizedBox(width: width, child: child))));
    return tester.widget(find.byType(CachedNetworkImage));
  }

  testWidgets('a small poster is decoded at the size it is shown',
      (tester) async {
    final image = await pump(tester, Poster(_film), 92);
    expect(image.memCacheWidth, 184);
    expect(image.imageUrl, endsWith('/w500/p.jpg'));
  });

  testWidgets('a large poster keeps one decode size', (tester) async {
    final image = await pump(tester, Poster(_film), 320);
    expect(image.memCacheWidth, isNull);
  });

  testWidgets('a grid poster downloads the smaller size when it is enough',
      (tester) async {
    var image = await pump(tester, PosterButton(_film, onTap: () {}), 110);
    expect(image.memCacheWidth, 220);
    expect(image.imageUrl, endsWith('/w342/p.jpg'));

    image = await pump(tester, PosterButton(_film, onTap: () {}), 200);
    expect(image.imageUrl, endsWith('/w500/p.jpg'));
  });
}
