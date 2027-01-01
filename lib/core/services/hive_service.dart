import 'dart:convert';
import 'dart:ui';
import 'package:hive_flutter/hive_flutter.dart';
import '../config/mood_config.dart';
import '../models/media_item.dart';
import '../models/movie_model.dart';
import '../models/tv_model.dart';

import '../models/user_profile_model.dart';

/// The matches of one room, as this phone keeps them. A code is used again, so
/// a room is told apart by it and its creator's ID. Each match has, in a group,
/// how many wanted it.
typedef PastRoom = ({
  String code,
  String host,
  int people,
  DateTime at, // of the room's last match
  bool pinned,
  List<(MediaItem, int?)> matches,
});

/// Manages all Hive boxes for Pickd.
class HiveService {
  static const _swipeHistoryBoxName = 'swipeHistoryV2';
  static const _userProfileBoxName = 'userProfile';
  static const _recentSearchesBoxName = 'recentSearches';
  static const _prefsBoxName = 'appPrefs';
  static const _pastBoxName = 'pastMatches';

  static Future<void> openBoxes() async {
    await Future.wait([
      Hive.openBox<UserProfileModel>(_userProfileBoxName),
      Hive.openBox<String>(_swipeHistoryBoxName),
      Hive.openBox<String>(_recentSearchesBoxName),
      Hive.openBox<String>(_prefsBoxName),
      Hive.openBox<String>(_pastBoxName),
    ]);
  }

  // ─── User Profile ─────────────────────────────────────────────
  static Box<UserProfileModel> get _profileBox =>
      Hive.box<UserProfileModel>(_userProfileBoxName);

  static UserProfileModel getProfile() {
    final existing = _profileBox.get('profile');
    if (existing != null) return existing;
    final fresh = UserProfileModel();
    _profileBox.put('profile', fresh);
    return fresh;
  }

  static Future<void> saveProfile(UserProfileModel profile) async {
    await _profileBox.put('profile', profile);
  }

  // ─── Swipe History (v2 with action) ─────────────────────────
  static Box<String> get _swipeHistoryBox => Hive.box<String>(_swipeHistoryBoxName);

  static Future<void> addToSwipeHistory(MediaItem item, String action, {double? rating, bool pendingSync = false}) async {
    final mediaType = item.isTv ? 'tv' : 'movie';
    final key = '${mediaType}_${item.id}';
    
    // Store JSON string containing action and basic info
    final Map<String, dynamic> payload = {
      'action': action,
      'timestamp': DateTime.now().toIso8601String(),
      'mediaType': mediaType,
      'id': item.id,
      'title': item.title,
      'posterPath': item.posterPath,
      'backdropPath': item.backdropPath,
      'overview': item.overview,
      'voteAverage': item.voteAverage,
      'popularity': item.popularity,
      'genreIds': item.genreIds,
      'year': item.year,
    };
    
    if (rating != null) payload['rating'] = rating;
    if (pendingSync) payload['pendingSync'] = true;
    
    await _swipeHistoryBox.put(key, jsonEncode(payload));
  }

  static Future<void> removeFromSwipeHistory(MediaItem item) async {
    final mediaType = item.isTv ? 'tv' : 'movie';
    final key = '${mediaType}_${item.id}';
    await _swipeHistoryBox.delete(key);
  }

  static Set<String> getSwipedKeys() {
    // keys are already formatted as "movie_123" or "tv_456"
    return _swipeHistoryBox.keys.cast<String>().toSet();
  }

  static Future<void> clearSwipeHistory() async {
    await _swipeHistoryBox.clear();
    _read.clear();
  }

  // Each entry as last read, so only new and changed ones are decoded again.
  // The stored text is compared, which covers every way the box gets written.
  static final _read = <String, (String, DateTime, Map<String, dynamic>)>{};

  /// Newest first. The rows are copies.
  static List<Map<String, dynamic>> getSwipeHistoryList() {
    final box = _swipeHistoryBox;
    final dated = <(DateTime, Map<String, dynamic>)>[];
    for (final key in box.keys.cast<String>()) {
      final value = box.get(key)!;
      var entry = _read[key];
      if (entry == null || entry.$1 != value) {
        try {
          final row = jsonDecode(value) as Map<String, dynamic>;
          // Each date is read once: inside the sort it was read about 20,000
          // times for 1,000 swipes, which took longer than all the rest.
          final time = DateTime.tryParse(row['timestamp'] ?? '') ??
              DateTime.fromMillisecondsSinceEpoch(0);
          entry = _read[key] = (value, time, row);
        } catch (e) {
          // ignore malformed entries
          continue;
        }
      }
      dated.add((entry.$2, entry.$3));
    }
    dated.sort((a, b) => b.$1.compareTo(a.$1));
    return [for (final (_, row) in dated) {...row}];
  }

  /// Whether [mediaKey] was swiped or saved on this phone as a title to watch.
  static bool isSavedInHistory(String mediaKey) {
    final value = _swipeHistoryBox.get(mediaKey);
    if (value == null) return false;
    try {
      final action = (jsonDecode(value) as Map<String, dynamic>)['action'];
      return action == 'save' || action == 'heart';
    } catch (_) {
      return false;
    }
  }

  /// The same for a title marked as seen.
  static bool isWatchedInHistory(String mediaKey) {
    final value = _swipeHistoryBox.get(mediaKey);
    if (value == null) return false;
    try {
      return (jsonDecode(value) as Map<String, dynamic>)['action'] == 'watched';
    } catch (_) {
      return false;
    }
  }
  static List<Map<String, dynamic>> getPendingSyncSwipes() {
    final List<Map<String, dynamic>> results = [];
    for (final key in _swipeHistoryBox.keys) {
      final value = _swipeHistoryBox.get(key);
      if (value != null) {
        try {
          final map = jsonDecode(value) as Map<String, dynamic>;
          if (map['pendingSync'] == true) {
            map['_key'] = key;
            results.add(map);
          }
        } catch (e) {
          // ignore
        }
      }
    }
    return results;
  }

  static Future<void> markSynced(String key) async {
    final value = _swipeHistoryBox.get(key);
    if (value != null) {
      try {
        final map = jsonDecode(value) as Map<String, dynamic>;
        map.remove('pendingSync');
        await _swipeHistoryBox.put(key, jsonEncode(map));
      } catch (e) {
        // ignore
      }
    }
  }

  // ─── Recent Searches ──────────────────────────────────────────
  static Box<String> get _recentSearchesBox => Hive.box<String>(_recentSearchesBoxName);

  static List<String> getRecentSearches() {
    return _recentSearchesBox.values.toList().reversed.toList();
  }

  static Future<void> addRecentSearch(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;

    // Remove duplicates
    final existingKey = _recentSearchesBox.keys.firstWhere(
      (k) => _recentSearchesBox.get(k)?.toLowerCase() == q.toLowerCase(),
      orElse: () => null,
    );
    if (existingKey != null) {
      await _recentSearchesBox.delete(existingKey);
    }

    // Keep history at 10 items max
    if (_recentSearchesBox.length >= 10) {
      await _recentSearchesBox.deleteAt(0);
    }

    // Add new search (keys can just be timestamps to preserve order)
    final key = DateTime.now().millisecondsSinceEpoch.toString();
    await _recentSearchesBox.put(key, q);
  }

  static Future<void> removeRecentSearch(String query) async {
    final key = _recentSearchesBox.keys.firstWhere(
      (k) => _recentSearchesBox.get(k) == query,
      orElse: () => null,
    );
    if (key != null) {
      await _recentSearchesBox.delete(key);
    }
  }

  static Future<void> clearRecentSearches() async {
    await _recentSearchesBox.clear();
  }

  /// [userId] is the account signing out, whose reset must be remembered.
  static Future<void> clearAllUserData({String? userId}) async {
    await _profileBox.clear();
    await _swipeHistoryBox.clear();
    _read.clear();
    // Intentionally leaving recent searches since they are app-wide, 
    // or we can clear them too if required. We will clear them.
    await _recentSearchesBox.clear();
    if (Hive.isBoxOpen(_prefsBoxName)) {
      // Each account's reset stays, or its older likes would count again.
      final resetAt = userId == null ? null : getTasteResetAt(userId);
      if (resetAt != null) await setTasteResetAt(userId, resetAt);
      final box = Hive.box<String>(_prefsBoxName);
      await box.deleteAll([
        for (final key in box.keys)
          if (!'$key'.startsWith('tasteResetAt_')) key,
      ]);
    }
  }

  /// Delete account: everything on this phone, also what sign-out keeps.
  static Future<void> deleteAllData() async {
    await clearAllUserData();
    await clearPastMatches();
    if (Hive.isBoxOpen(_prefsBoxName)) {
      await Hive.box<String>(_prefsBoxName).clear();
    }
    // Boxes of early releases, which may still be on disk.
    for (final name in ['swipeHistory', 'watchlist', 'watched', 'tvWatchlist']) {
      try {
        await Hive.deleteBoxFromDisk(name);
      } catch (_) {}
    }
  }

  // ─── Reset recommendations ───────────────────────────────────
  /// When Reset recommendations was last pressed on this phone: by a guest, or
  /// by the account [userId]. The later of the two counts, so a guest's reset
  /// follows them into their account.
  static DateTime? getTasteResetAt([String? userId]) {
    if (!Hive.isBoxOpen(_prefsBoxName)) return null;
    final box = Hive.box<String>(_prefsBoxName);
    DateTime? at(String key) => DateTime.tryParse(box.get(key) ?? '');
    final guest = at('tasteResetAt');
    final account = userId == null ? null : at('tasteResetAt_$userId');
    if (guest == null) return account;
    return account != null && account.isAfter(guest) ? account : guest;
  }

  /// A null [userId] is a guest.
  static Future<void> setTasteResetAt(String? userId, DateTime time) async {
    if (!Hive.isBoxOpen(_prefsBoxName)) return;
    await Hive.box<String>(_prefsBoxName).put(
        userId == null ? 'tasteResetAt' : 'tasteResetAt_$userId',
        time.toUtc().toIso8601String());
  }

  /// Reset: forgets what was skipped. Saved and watched titles stay.
  static Future<void> removeSkips() async {
    await _swipeHistoryBox.deleteAll([
      for (final key in _swipeHistoryBox.keys)
        if (_isSkip(_swipeHistoryBox.get(key)!)) key,
    ]);
  }

  static bool _isSkip(String value) {
    try {
      return (jsonDecode(value) as Map<String, dynamic>)['action'] == 'skip';
    } catch (_) {
      return false;
    }
  }

  // ─── Watchable Tonight Preferences ───────────────────────────
  /// Shops chosen before they were left out of the list are dropped here.
  static List<int> getStreamingProviderIds() {
    if (!Hive.isBoxOpen(_prefsBoxName)) return const [];
    final raw = Hive.box<String>(_prefsBoxName).get('streamingProviderIds');
    if (raw == null || raw.isEmpty) return const [];
    try {
      return [
        for (final id in jsonDecode(raw) as List)
          if (!kShopProviders.contains(id)) (id as num).toInt(),
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> setStreamingProviderIds(List<int> ids) async {
    if (!Hive.isBoxOpen(_prefsBoxName)) return;
    await Hive.box<String>(_prefsBoxName)
        .put('streamingProviderIds', jsonEncode(ids));
  }

  static bool getShortRuntimeOnly() {
    if (!Hive.isBoxOpen(_prefsBoxName)) return false;
    return Hive.box<String>(_prefsBoxName).get('shortRuntimeOnly') == 'true';
  }

  static Future<void> setShortRuntimeOnly(bool value) async {
    if (!Hive.isBoxOpen(_prefsBoxName)) return;
    await Hive.box<String>(_prefsBoxName)
        .put('shortRuntimeOnly', value ? 'true' : 'false');
  }

  static bool get tonightFilterActive =>
      getStreamingProviderIds().isNotEmpty || getShortRuntimeOnly();

  /// The country for streaming services: the chosen one, else the one in the
  /// phone's own language settings, else the United States.
  static String getWatchRegion({Locale? phone}) {
    final saved = Hive.isBoxOpen(_prefsBoxName)
        ? Hive.box<String>(_prefsBoxName).get('watchRegion')
        : null;
    if (saved != null) return saved;
    final country = (phone ?? PlatformDispatcher.instance.locale).countryCode;
    // A locale can also carry a number for a wider area, such as 419.
    return country?.length == 2 ? country!.toUpperCase() : 'US';
  }

  static Future<void> setWatchRegion(String code) async {
    if (!Hive.isBoxOpen(_prefsBoxName)) return;
    await Hive.box<String>(_prefsBoxName).put('watchRegion', code);
  }

  // ─── Pick Together ───────────────────────────────────────────
  /// The last room joined as a guest, so a return is as the same person.
  /// With [joined] false, the room a guest is still trying to get into. It is
  /// kept apart so a wrong code never replaces the room that worked.
  static ({String code, String peerId})? getLastRoom({bool joined = true}) {
    if (!Hive.isBoxOpen(_prefsBoxName)) return null;
    final box = Hive.box<String>(_prefsBoxName);
    final slot = joined ? 'lastRoom' : 'pendingRoom';
    final code = box.get('${slot}Code');
    final peerId = box.get('${slot}PeerId');
    if (code == null || peerId == null) return null;
    return (code: code, peerId: peerId);
  }

  static Future<void> setLastRoom(String code, String peerId,
      {bool joined = true}) async {
    if (!Hive.isBoxOpen(_prefsBoxName)) return;
    final slot = joined ? 'lastRoom' : 'pendingRoom';
    await Hive.box<String>(_prefsBoxName)
        .putAll({'${slot}Code': code, '${slot}PeerId': peerId});
  }

  /// How far a guest got in the last room: see [TogetherRoomSession].
  static Map<String, dynamic>? getRoomProgress() {
    if (!Hive.isBoxOpen(_prefsBoxName)) return null;
    final saved = Hive.box<String>(_prefsBoxName).get('lastRoomProgress');
    return saved == null ? null : jsonDecode(saved) as Map<String, dynamic>;
  }

  static Future<void> setRoomProgress(Map<String, dynamic> progress) async {
    if (!Hive.isBoxOpen(_prefsBoxName)) return;
    await Hive.box<String>(_prefsBoxName)
        .put('lastRoomProgress', jsonEncode(progress));
  }

  // ─── Past matches ─────────────────────────────────────────────
  // A box of their own, so signing out keeps them.
  static const _pastDays = 30;
  static const _pastMost = 50; // unpinned rooms stored

  static List<Map<String, dynamic>> _pastRows() {
    if (!Hive.isBoxOpen(_pastBoxName)) return [];
    try {
      final raw = Hive.box<String>(_pastBoxName).get('rooms');
      return [
        for (final row in jsonDecode(raw ?? '[]') as List)
          row as Map<String, dynamic>
      ];
    } catch (_) {
      return [];
    }
  }

  static Future<void> _putPastRows(List<Map<String, dynamic>> rows) async {
    if (!Hive.isBoxOpen(_pastBoxName)) return;
    await Hive.box<String>(_pastBoxName).put('rooms', jsonEncode(rows));
  }

  static DateTime _pastAt(Map<String, dynamic> row) =>
      DateTime.tryParse(row['at'] as String? ?? '') ?? DateTime.now();

  static bool _isRoom(Map<String, dynamic> row, String code, String host) =>
      row['code'] == code && row['host'] == host;

  /// The rooms to show, the latest first. An unpinned one is gone 30 days after
  /// its last match. It is hidden, not erased: a phone whose clock is wrong for
  /// a while must not lose it.
  static List<PastRoom> getPastMatches({DateTime? now}) {
    final oldest = (now ?? DateTime.now())
        .subtract(const Duration(days: _pastDays));
    final rooms = <PastRoom>[];
    for (final row in _pastRows()) {
      final at = _pastAt(row);
      final pinned = row['pinned'] == true;
      if (!pinned && at.isBefore(oldest)) continue;
      try {
        rooms.add((
          code: row['code'] as String,
          host: row['host'] as String,
          people: row['people'] as int,
          at: at,
          pinned: pinned,
          matches: [
            for (final card in row['matches'] as List)
              (
                cardFromJson(card as Map<String, dynamic>),
                card['count'] as int?
              ),
          ],
        ));
      } catch (_) {
        // ignore a malformed room
      }
    }
    return rooms..sort((a, b) => b.at.compareTo(a.at));
  }

  /// Adds what is new in [matches] to the room's entry, after what it has. Only
  /// a new match moves its date, so a room met again does not start over.
  static Future<void> savePastMatches({
    required String code,
    required String host,
    required int people,
    required List<(MediaItem, int?)> matches,
    DateTime? now,
  }) async {
    final rows = _pastRows();
    var row = rows.where((r) => _isRoom(r, code, host)).firstOrNull;
    final cards = <Map<String, dynamic>>[
      for (final card in (row?['matches'] as List? ?? const []))
        card as Map<String, dynamic>
    ];
    final have = {for (final c in cards) '${c['mediaType']}_${c['id']}'};
    final fresh = [
      for (final (item, count) in matches)
        if (have.add(item.mediaKey))
          {...cardToJson(item), if (count != null) 'count': count},
    ];
    if (fresh.isEmpty) return;
    var at = now ?? DateTime.now();
    if (row == null) {
      row = {'code': code, 'host': host, 'people': people};
    } else {
      rows.remove(row);
      // A clock set back must not make the room look older.
      if (_pastAt(row).isAfter(at)) at = _pastAt(row);
      if (people > (row['people'] as int? ?? 0)) row['people'] = people;
    }
    row['at'] = at.toIso8601String();
    row['matches'] = [...cards, ...fresh];

    // Kept in the order the rooms last matched, so that no clock decides which
    // unpinned ones make room.
    rows.add(row);
    final loose = rows.where((r) => r['pinned'] != true).toList();
    if (loose.length > _pastMost) {
      rows.removeWhere(
          loose.take(loose.length - _pastMost).toSet().contains);
    }
    await _putPastRows(rows);
  }

  static Future<void> setPastMatchesPinned(
      String code, String host, bool pinned) async {
    final rows = _pastRows();
    for (final row in rows) {
      if (_isRoom(row, code, host)) row['pinned'] = pinned;
    }
    await _putPastRows(rows);
  }

  static Future<void> removePastMatches(String code, String host) async {
    await _putPastRows(
        _pastRows()..removeWhere((r) => _isRoom(r, code, host)));
  }

  /// Every one, pinned too: for deleting the account.
  static Future<void> clearPastMatches() async {
    if (Hive.isBoxOpen(_pastBoxName)) {
      await Hive.box<String>(_pastBoxName).clear();
    }
  }

  // ─── A creator's room, to come back to ───────────────────────
  // Two records, so that a swipe does not encode the films again. Both are in
  // the preferences, so signing out ends the room.
  static String? _pref(String key) =>
      Hive.isBoxOpen(_prefsBoxName)
          ? Hive.box<String>(_prefsBoxName).get(key)
          : null;

  static Future<void> _setPref(String key, String value) async {
    if (!Hive.isBoxOpen(_prefsBoxName)) return;
    await Hive.box<String>(_prefsBoxName).put(key, value);
  }

  static String? getHostRoom() => _pref('hostRoom');
  static String? getHostRoomCards() => _pref('hostRoomCards');
  static Future<void> setHostRoom(String room) => _setPref('hostRoom', room);
  static Future<void> setHostRoomCards(String cards) =>
      _setPref('hostRoomCards', cards);

  static Future<void> clearHostRoom() async {
    if (!Hive.isBoxOpen(_prefsBoxName)) return;
    await Hive.box<String>(_prefsBoxName)
        .deleteAll(['hostRoom', 'hostRoomCards']);
  }

  // ─── Update Checker Preferences ──────────────────────────────
  static bool get isPrefsOpen => Hive.isBoxOpen(_prefsBoxName);

  static bool getBetaUpdates() {
    if (!Hive.isBoxOpen(_prefsBoxName)) return false;
    return Hive.box<String>(_prefsBoxName).get('betaUpdates') == 'true';
  }

  static Future<void> setBetaUpdates(bool value) async {
    if (!Hive.isBoxOpen(_prefsBoxName)) return;
    await Hive.box<String>(_prefsBoxName)
        .put('betaUpdates', value ? 'true' : 'false');
  }

  static DateTime? getLastUpdateCheckAt() {
    if (!Hive.isBoxOpen(_prefsBoxName)) return null;
    final raw = Hive.box<String>(_prefsBoxName).get('lastUpdateCheckAt');
    return raw == null ? null : DateTime.tryParse(raw);
  }

  static Future<void> setLastUpdateCheckAt(DateTime time) async {
    if (!Hive.isBoxOpen(_prefsBoxName)) return;
    await Hive.box<String>(_prefsBoxName)
        .put('lastUpdateCheckAt', time.toIso8601String());
  }

  static String? getDismissedUpdateVersion() {
    if (!Hive.isBoxOpen(_prefsBoxName)) return null;
    return Hive.box<String>(_prefsBoxName).get('dismissedUpdateVersion');
  }

  static Future<void> setDismissedUpdateVersion(String version) async {
    if (!Hive.isBoxOpen(_prefsBoxName)) return;
    await Hive.box<String>(_prefsBoxName)
        .put('dismissedUpdateVersion', version);
  }

  // ─── Offline Deck Pre-Cache (up to 25 cards) ─────────────────
  static String deckCacheKey({
    required String filter,
    required List<String> moodIds,
    required List<int> providerIds,
    required String watchRegion,
    required bool shortRuntimeOnly,
    required bool allowOldMovies,
  }) {
    final sortedMoods = [...moodIds]..sort();
    final sortedProviders = [...providerIds]..sort();
    return jsonEncode({
      'filter': filter,
      'moodIds': sortedMoods,
      'providerIds': sortedProviders,
      'watchRegion': watchRegion,
      'shortRuntimeOnly': shortRuntimeOnly,
      'allowOldMovies': allowOldMovies,
    });
  }

  /// A card as plain JSON: the offline deck and Pick Together rooms use it.
  static Map<String, dynamic> cardToJson(MediaItem item) => {
        'id': item.id,
        'mediaType': item.isTv ? 'tv' : 'movie',
        'title': item.title,
        'overview': item.overview,
        'posterPath': item.posterPath,
        'backdropPath': item.backdropPath,
        'voteAverage': item.voteAverage,
        'popularity': item.popularity,
        'genreIds': item.genreIds,
        'year': item.year,
      };

  /// Throws on a wrong type, so check data from outside before calling this.
  static MediaItem cardFromJson(Map<String, dynamic> entry) {
    final id = (entry['id'] as num).toInt();
    final title = entry['title'] as String? ?? '';
    final overview = entry['overview'] as String? ?? '';
    final posterPath = entry['posterPath'] as String?;
    final backdropPath = entry['backdropPath'] as String?;
    final voteAverage = (entry['voteAverage'] as num?)?.toDouble() ?? 0.0;
    final popularity = (entry['popularity'] as num?)?.toDouble() ?? 0.0;
    final genreIds = (entry['genreIds'] as List? ?? const [])
        .map((e) => (e as num).toInt())
        .toList();
    final date =
        (entry['year'] as num? ?? 0) > 0 ? '${entry['year']}-01-01' : '';
    return entry['mediaType'] == 'tv'
        ? MediaItem.tv(TvModel(
            id: id,
            name: title,
            overview: overview,
            posterPath: posterPath,
            backdropPath: backdropPath,
            voteAverage: voteAverage,
            popularity: popularity,
            genreIds: genreIds,
            firstAirDate: date,
          ))
        : MediaItem.movie(MovieModel(
            id: id,
            title: title,
            overview: overview,
            posterPath: posterPath,
            backdropPath: backdropPath,
            voteAverage: voteAverage,
            popularity: popularity,
            genreIds: genreIds,
            releaseDate: date,
          ));
  }

  static Future<void> saveCachedDeck(
    List<MediaItem> items, {
    String? cacheKey,
  }) async {
    if (!Hive.isBoxOpen(_prefsBoxName)) return;
    final payload = [for (final item in items.take(25)) cardToJson(item)];
    await Hive.box<String>(_prefsBoxName).put(
      'cachedDeck',
      jsonEncode({'key': cacheKey, 'items': payload}),
    );
  }

  static List<MediaItem> getCachedDeck({String? cacheKey}) {
    if (!Hive.isBoxOpen(_prefsBoxName)) return const [];
    final raw = Hive.box<String>(_prefsBoxName).get('cachedDeck');
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      final List list;
      if (decoded is Map<String, dynamic>) {
        if (cacheKey != null && decoded['key'] != cacheKey) {
          return const [];
        }
        list = decoded['items'] as List? ?? const [];
      } else if (decoded is List && cacheKey == null) {
        list = decoded;
      } else {
        return const [];
      }
      return [
        for (final entry in list)
          if (entry is Map<String, dynamic>) cardFromJson(entry),
      ];
    } catch (_) {
      return const [];
    }
  }
}
