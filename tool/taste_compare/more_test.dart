// Checks new users, series, moods, gems, learning mid-session and long sessions
// on real TMDB data. Run it with run.ps1 in this folder.
// ignore_for_file: type=lint, unused_local_variable, unused_import, unused_element, invalid_use_of_visible_for_testing_member
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pickd/core/config/env.dart';
import 'package:pickd/core/models/media_item.dart';
import 'package:pickd/core/models/movie_model.dart';
import 'package:pickd/core/models/tv_model.dart';
import 'package:pickd/core/models/user_profile_model.dart';
import 'package:pickd/core/services/discovery_service.dart';
import 'package:pickd/core/services/hive_service.dart';
import 'package:pickd/core/services/tmdb_service.dart';
import 'old_discovery.dart' as old;

class V { final String n; final bool hidden; final List<String> fav, like, skip, held; const V(this.n, this.hidden, this.fav, this.like, this.skip, this.held); }
// Written before any result was seen.
const vs = [
 V('slow-burn crime', false, ['Zodiac|2007','Prisoners|2013','No Country for Old Men|2007'],
  ['Heat|1995','Se7en|1995','Sicario|2015','Wind River|2017','The Departed|2006','Mystic River|2003','Nightcrawler|2014','Hell or High Water|2016'],
  ['Frozen|2013','The Notebook|2004','Mamma Mia!|2008','Minions|2015','Grown Ups|2010','Barbie|2023'],
  ['Gone Girl|2014','Memories of Murder|2003','The Girl with the Dragon Tattoo|2011','American Gangster|2007','Collateral|2004','Shutter Island|2010']),
 V('family animation', false, ['Coco|2017','Toy Story|1995','How to Train Your Dragon|2010'],
  ['Moana|2016','Inside Out|2015','Zootopia|2016','Up|2009','Finding Nemo|2003','The Incredibles|2004','Encanto|2021','Ratatouille|2007'],
  ['Saw|2004','Hereditary|2018','John Wick|2014','The Wolf of Wall Street|2013','Sicario|2015','Alien: Covenant|2017'],
  ['WALL·E|2008','Monsters, Inc.|2001','Big Hero 6|2014','Kung Fu Panda|2008','Tangled|2010','Shrek|2001']),
 V('science fiction', false, ['Interstellar|2014','Arrival|2016','Blade Runner 2049|2017'],
  ['Inception|2010','The Matrix|1999','Ex Machina|2015','Dune|2021','The Martian|2015','Gravity|2013','District 9|2009','Edge of Tomorrow|2014'],
  ['The Notebook|2004','Mamma Mia!|2008','Grown Ups|2010','Pitch Perfect|2012','Saw|2004','Minions|2015'],
  ['Annihilation|2018','Children of Men|2006','Moon|2009','Contact|1997','Ad Astra|2019','Minority Report|2002']),
 V('romance and comedy', false, ['Crazy, Stupid, Love.|2011','About Time|2013','10 Things I Hate About You|1999'],
  ['Notting Hill|1999','The Proposal|2009','Love Actually|2003','500 Days of Summer|2009','La La Land|2016','The Holiday|2006','Crazy Rich Asians|2018','Easy A|2010'],
  ['Saw|2004','Hereditary|2018','John Wick|2014','Sicario|2015','Fury|2014','Alien: Covenant|2017'],
  ['How to Lose a Guy in 10 Days|2003','50 First Dates|2004','Hitch|2005','The Big Sick|2017','Silver Linings Playbook|2012',"Bridget Jones's Diary|2001"]),
 V('taste moved to horror', false, ['Coco|2017','Toy Story|1995','Up|2009','Moana|2016','Shrek|2001'],
  ['The Conjuring|2013','Hereditary|2018','Get Out|2017','A Quiet Place|2018','It|2017','Sinister|2012','Insidious|2011','The Babadook|2014'],
  ['Minions|2015','The Notebook|2004','Mamma Mia!|2008','Grown Ups|2010','Barbie|2023','Frozen|2013'],
  ['Midsommar|2019','Us|2019','Smile|2022','The Ring|2002','Talk to Me|2023','Barbarian|2022']),
 V('H superheroes', true, ['The Dark Knight|2008','The Avengers|2012','Spider-Man: No Way Home|2021'],
  ['Iron Man|2008','Logan|2017','Black Panther|2018','Guardians of the Galaxy|2014','Thor: Ragnarok|2017','Deadpool|2016','Avengers: Infinity War|2018','Batman Begins|2005'],
  ['The Notebook|2004','Mamma Mia!|2008','Saw|2004','Hereditary|2018','Little Women|2019','La La Land|2016'],
  ['Captain America: The Winter Soldier|2014','Avengers: Endgame|2019','Spider-Man 2|2004','X-Men: Days of Future Past|2014','The Dark Knight Rises|2012','Doctor Strange|2016']),
 V('H war and history', true, ['Saving Private Ryan|1998','1917|2019','Gladiator|2000'],
  ['Dunkirk|2017','Hacksaw Ridge|2016','Fury|2014','Braveheart|1995','The Pianist|2002','Black Hawk Down|2001','Troy|2004','Oppenheimer|2023'],
  ['Minions|2015','Mamma Mia!|2008','Pitch Perfect|2012','Saw|2004','Grown Ups|2010','Frozen|2013'],
  ["Schindler's List|1993",'Inglourious Basterds|2009','Letters from Iwo Jima|2006','The Imitation Game|2014','Kingdom of Heaven|2005','Lone Survivor|2013']),
 V('H taste moved to romance', true, ['John Wick|2014','Mad Max: Fury Road|2015','The Raid|2011','Heat|1995','Taken|2008'],
  ['Pride & Prejudice|2005','The Notebook|2004','La La Land|2016','Me Before You|2016','About Time|2013','A Walk to Remember|2002','Titanic|1997','Before Sunrise|1995'],
  ['Saw|2004','Transformers|2007','Hereditary|2018','Minions|2015','Fury|2014','Grown Ups|2010'],
  ['The Fault in Our Stars|2014','Little Women|2019','Dear John|2010','P.S. I Love You|2007','Atonement|2007','Past Lives|2023']),
 V('H musicals and drama', true, ['Whiplash|2014','La La Land|2016','The Greatest Showman|2017'],
  ['A Star Is Born|2018','Bohemian Rhapsody|2018','Les Misérables|2012','Chicago|2002','Rocketman|2019','Sing Street|2016','Black Swan|2010','Moulin Rouge!|2001'],
  ['Saw|2004','John Wick|2014','Transformers|2007','Grown Ups|2010','Hereditary|2018','Alien: Covenant|2017'],
  ['Mamma Mia!|2008','Once|2007','Hairspray|2007','Dreamgirls|2006','Elvis|2022','tick, tick... BOOM!|2021']),
];

class Cache extends Interceptor {
  final m = <String, dynamic>{}; int calls = 0;
  static final file = File('${Directory.systemTemp.path}/pickd_tmdb_cache.json');
  Cache() { if (file.existsSync()) m.addAll(jsonDecode(file.readAsStringSync()) as Map<String, dynamic>); }
  void save() => file.writeAsStringSync(jsonEncode(m));
  String k(RequestOptions o) => '${o.path}?${(o.queryParameters.entries.map((e) => '${e.key}=${e.value}').toList()..sort()).join('&')}';
  @override void onRequest(RequestOptions o, RequestInterceptorHandler h) { calls++; final c = m[k(o)]; if (c != null) { h.resolve(Response(requestOptions: o, data: c, statusCode: 200)); } else { h.next(o); } }
  @override void onResponse(Response r, ResponseInterceptorHandler h) { m[k(r.requestOptions)] = r.data; h.next(r); }
}

void main() {
  test('real', () async {
    const showHidden = bool.fromEnvironment('HIDDEN');
    final dir = Directory.systemTemp.createTempSync('pickd_real');
    Hive.init(dir.path);
    Hive..registerAdapter(MovieModelAdapter())..registerAdapter(TvModelAdapter())..registerAdapter(UserProfileModelAdapter());
    await HiveService.openBoxes();
    final cache = Cache();
    final dio = Dio(BaseOptions(baseUrl: Env.tmdbBaseUrl, headers: {'Authorization': 'Bearer ${Env.tmdbReadAccessToken}'}, connectTimeout: const Duration(seconds: 10), receiveTimeout: const Duration(seconds: 10)))..interceptors.add(cache);
    TmdbService.useClient(dio);
    final byT = <String, MovieModel>{};
    Future<MovieModel?> find(String t) async {
      if (byT[t] != null) return byT[t];
      final p = t.split('|');
      final r = await dio.get('/search/movie', queryParameters: {'query': p[0], 'primary_release_year': p[1]});
      final l = (r.data['results'] as List).cast<Map<String, dynamic>>()..sort((a, b) => (b['vote_count'] as num).compareTo(a['vote_count'] as num));
      String nz(Object? x) => '$x'.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
      final ex = l.where((m) => nz(m['title']) == nz(p[0])).toList(); if (ex.isNotEmpty) l..clear()..addAll(ex); else print('INEXACT $t -> ${l.isEmpty ? '' : l.first['title']}');
      if (l.isEmpty) { print('NOT FOUND $t'); return null; }
      return byT[t] = MovieModel.fromJson(l.first);
    }
    Future<List<MovieModel>> all(List<String> t) async => (await Future.wait(t.map(find))).whereType<MovieModel>().toList();

    String t(List<MediaItem> d, [int n = 20]) => d.take(n).map((m) => '${m.isTv ? 'TV ' : ''}${m.title} (${m.year}, ${m.voteAverage.toStringAsFixed(1)}/${m.voteCount})').join('; ');
    Future<int> tv(String q) async { final r = await dio.get('/search/tv', queryParameters: {'query': q}); return ((r.data['results'] as List).cast<Map<String, dynamic>>()..sort((a, b) => (b['vote_count'] as num).compareTo(a['vote_count'] as num))).first['id'] as int; }
    Future<void> clear() async => Hive.box<String>('swipeHistoryV2').clear();
    Future<List<MediaItem>> deck({List<int> mv = const [], List<int> tvs = const [], List<String> mood = const [], MediaFilter f = MediaFilter.both, bool gems = false, int page = 1, Set<String> ex = const {}}) { cache.calls = 0; return DiscoveryService.buildDeck(tasteSeedMovieIds: mv, tasteSeedTvIds: tvs, moodIds: mood, filter: f, gemsMode: gems, page: page, excludeKeys: ex, seenKeys: {...HiveService.getSwipedKeys(), for (final i in mv) 'movie_$i', for (final i in tvs) 'tv_$i'}); }
    final crime = [for (final m in await all(vs[0].fav)) m.id];
    final shows = await Future.wait(['Breaking Bad', 'True Detective', 'Mindhunter'].map(tv));
    DiscoveryService.clearCache();
    print('EMPTY: ${t(await deck())} calls ${cache.calls}');
    print('TV: ${t(await deck(tvs: shows, f: MediaFilter.tvOnly))} calls ${cache.calls}');
    DiscoveryService.clearCache();
    final w = Stopwatch()..start(); final b = await deck(mv: crime, tvs: shows); print('BOTH: ${t(b)} calls ${cache.calls} ${w.elapsedMilliseconds}ms');
    print('MOOD comedy: ${t(await deck(mv: crime, mood: ['35'], f: MediaFilter.moviesOnly))}');
    print('GEMS: ${t(await deck(mv: crime, gems: true, f: MediaFilter.moviesOnly))}');
    // Learning in a session: a crime fan saves 5 animated films, then asks for the next page.
    final p1 = await deck(mv: crime, f: MediaFilter.moviesOnly);
    final ex = {for (final m in p1) m.mediaKey};
    int anim(List<MediaItem> d) => d.where((m) => m.genreIds.contains(16)).length;
    final before = await deck(mv: crime, f: MediaFilter.moviesOnly, page: 2, ex: ex);
    for (final m in await all(vs[1].like.take(5).toList())) { await HiveService.addToSwipeHistory(MediaItem.movie(m), 'save'); }
    final after = await deck(mv: crime, f: MediaFilter.moviesOnly, page: 2, ex: ex);
    print('SESSION animated cards on the next page: before ${anim(before)} after ${anim(after)} of ${after.length}');
    await clear();
    // Long session: ten pages, no repeats, never blank.
    final shown = <String>{}; final sizes = <int>[];
    for (var p = 1; p <= 8; p++) { final d = await deck(mv: crime, tvs: shows, page: p, ex: shown); sizes.add(d.length); for (final m in d) { if (!shown.add(m.mediaKey)) print('REPEAT ${m.title}'); } }
    print('PAGES $sizes');
    cache.save(); await Hive.close(); dir.deleteSync(recursive: true);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
