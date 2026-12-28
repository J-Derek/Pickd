// Compares the old deck builder with the current one on real TMDB films.
// Run it with run.ps1 in this folder. It is not part of `flutter test`.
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
 V('H2 mind-bending thriller', true, ['Memento|2000','Fight Club|1999','Shutter Island|2010'],
  ['Se7en|1995','Inception|2010','Gone Girl|2014','The Prestige|2006','Prisoners|2013','Donnie Darko|2001','Black Swan|2010','The Sixth Sense|1999'],
  ['The Notebook|2004','Minions|2015','Grown Ups|2010','Mamma Mia!|2008','Frozen|2013','Pitch Perfect|2012'],
  ['Mulholland Drive|2001','Oldboy|2003','Enemy|2013','Coherence|2013','Predestination|2014','Identity|2003']),
 V('H2 taste moved to crime', true, ['Interstellar|2014','Avatar|2009','Dune|2021','The Matrix|1999','Star Trek|2009'],
  ['Heat|1995','Sicario|2015','Prisoners|2013','Nightcrawler|2014','Zodiac|2007','Gone Girl|2014','No Country for Old Men|2007','Drive|2011'],
  ['Minions|2015','The Notebook|2004','Mamma Mia!|2008','Frozen|2013','Grown Ups|2010','Barbie|2023'],
  ['The Departed|2006','Mystic River|2003','Collateral|2004','Memories of Murder|2003','Hell or High Water|2016','Goodfellas|1990']),
 V('H2 niche indie drama', true, ['Parasite|2019','Moonlight|2016','Past Lives|2023'],
  ['Manchester by the Sea|2016','Portrait of a Lady on Fire|2019','Aftersun|2022','The Florida Project|2017','Minari|2020','Drive My Car|2021','Anatomy of a Fall|2023','Lady Bird|2017'],
  ['Avengers: Endgame|2019','Transformers|2007','Fast & Furious|2009','The Avengers|2012','Jurassic World|2015','Venom|2018'],
  ['The Banshees of Inisherin|2022','Tar|2022','Nomadland|2020','Room|2015','A Separation|2011','Shoplifters|2018']),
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
    final out = StringBuffer();
    final sum = <String, List<double>>{};
    for (final v in vs.where((v) => v.hidden == showHidden)) {
      final fav = await all(v.fav), like = await all(v.like), skip = await all(v.skip), held = await all(v.held);
      final hk = held.map((m) => m.id).toSet();
      await Hive.box<String>('swipeHistoryV2').clear();
      final pr = HiveService.getProfile()..tasteSeedMovieIds = [for (final f in fav) f.id];
      await HiveService.saveProfile(pr);
      for (final m in skip) { await HiveService.addToSwipeHistory(MediaItem.movie(m), 'skip'); }
      for (final m in like) { await HiveService.addToSwipeHistory(MediaItem.movie(m), 'save'); }
      final favs = [for (final f in fav) f.id];
      final seen = {...HiveService.getSwipedKeys(), for (final f in favs) 'movie_$f'};
      // Independent measure: how many of the 11 liked films' TMDB lists hold the title.
      final lists = <Set<int>>[];
      lists.addAll(await Future.wait([for (final f in [...fav, ...like]) () async { final r = await Future.wait([for (final p in [1, 2]) TmdbService.getRecommendations(f.id, page: p)]); return {for (final l in r) for (final m in l) m.id}; }()]));
      void row(String e, double h20, double h40, double ag, String note) { out.writeln('${v.n} | $e | held@20 ${h20.toStringAsFixed(1)} | held@40 ${h40.toStringAsFixed(1)} of ${hk.length} | liked films agreeing ${ag.toStringAsFixed(2)} | $note'); (sum[e] ??= [0, 0, 0]); sum[e]![0] += h20; sum[e]![1] += h40; sum[e]![2] += ag; }
      double agr(List<MediaItem> d) => d.isEmpty ? 0 : d.map((m) => lists.where((s) => s.contains(m.id)).length).reduce((a, b) => a + b) / d.length;
      double a = 0, b = 0, c = 0; List<MediaItem> o1 = [];
      for (var r = 0; r < 10; r++) {
        final d1 = await old.DiscoveryService.buildDeck(tasteSeedMovieIds: favs, tasteSeedTvIds: const [], moodIds: const [], seenKeys: seen);
        final d2 = await old.DiscoveryService.buildDeck(tasteSeedMovieIds: favs, tasteSeedTvIds: const [], moodIds: const [], seenKeys: seen, page: 2);
        final f = <String, MediaItem>{for (final m in [...d1, ...d2]) m.mediaKey: m}.values.toList();
        if (r == 0) o1 = d1;
        a += f.take(20).where((m) => hk.contains(m.id)).length; b += f.take(40).where((m) => hk.contains(m.id)).length; c += agr(f.take(20).toList());
      }
      row('old', a / 10, b / 10, c / 10, '');
      DiscoveryService.clearCache(); cache.calls = 0; final w = Stopwatch()..start();
      final n1 = await DiscoveryService.buildDeck(tasteSeedMovieIds: favs, tasteSeedTvIds: const [], moodIds: const [], seenKeys: seen);
      final calls = cache.calls; w.stop();
      final n2 = await DiscoveryService.buildDeck(tasteSeedMovieIds: favs, tasteSeedTvIds: const [], moodIds: const [], seenKeys: seen, page: 2, excludeKeys: {for (final m in n1) m.mediaKey});
      row('new', n1.where((m) => hk.contains(m.id)).length.toDouble(), [...n1, ...n2].where((m) => hk.contains(m.id)).length.toDouble(), agr(n1), 'calls $calls size ${n1.length}+${n2.length}');
      String t(List<MediaItem> d) => d.take(20).map((m) => '${hk.contains(m.id) ? '*' : ''}${m.title} (${m.year}, ${m.voteAverage.toStringAsFixed(1)})').join('; ');
      out..writeln('  OLD: ${t(o1)}')..writeln('  NEW: ${t(n1)}');
    }
    out.writeln('TOTAL $sum');
    print(out); cache.save();
    await Hive.close(); dir.deleteSync(recursive: true);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
