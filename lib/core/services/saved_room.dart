/// A creator's room as its phone keeps it, to come back to: see
/// docs/room-return-design.md.
library;

import 'dart:convert';

import '../models/media_item.dart';
import 'hive_service.dart';

/// How long a room can be opened again.
const kRoomReturnTime = Duration(hours: 24);

final _mediaKey = RegExp(r'^(movie|tv)_[0-9]{1,10}$');

class SavedRoom {
  final String code, peerId, label;
  final int size, page, rev;
  final bool end;
  final DateTime at; // when the creator was last in the room
  final Map<String, dynamic> choices;
  final List<MediaItem> cards;
  final List<String> seats;
  final Map<String, int> versions; // from each seat's hello
  final Map<String, bool> swiped; // the creator's own, liked or not
  final Set<String> seen; // matches already shown
  final Map<String, Set<String>> likes; // by seat
  final List<(String, int?)> matches; // in order, with the count in a group
  final (int, String)? pick; // the last "Pick for us": its number and film
  final int pickSeen;

  SavedRoom._({
    required this.code,
    required this.peerId,
    required this.label,
    required this.size,
    required this.page,
    required this.rev,
    required this.end,
    required this.at,
    required this.choices,
    required this.cards,
    required this.seats,
    required this.versions,
    required this.swiped,
    required this.seen,
    required this.likes,
    required this.matches,
    required this.pick,
    required this.pickSeen,
  });

  /// The room to offer, or null. A damaged record is dropped: half a room
  /// would be worse than none. One saved in the future counts as fresh.
  static SavedRoom? read({DateTime? now}) {
    final progress = HiveService.getHostRoom();
    if (progress == null) return null;
    final SavedRoom room;
    try {
      room = _parse(progress, HiveService.getHostRoomCards()!);
    } catch (_) {
      HiveService.clearHostRoom();
      return null;
    }
    final age = (now ?? DateTime.now()).difference(room.at);
    return age > kRoomReturnTime ? null : room;
  }

  static void _check(bool ok) {
    if (!ok) throw const FormatException('a damaged room');
  }

  static bool _isId(Object? value) =>
      value is String && value.isNotEmpty && value.length <= 64;

  static SavedRoom _parse(String progress, String stored) {
    final room = jsonDecode(progress) as Map<String, dynamic>;
    final deck = jsonDecode(stored) as Map<String, dynamic>;
    final code = room['code'] as String;
    final peerId = room['peerId'] as String;
    _check(code.isNotEmpty && _isId(peerId));
    _check(deck['code'] == code && deck['peerId'] == peerId);

    final cards = <MediaItem>[];
    final keys = <String>{};
    for (final card in deck['cards'] as List) {
      final map = card as Map<String, dynamic>;
      _check(map['mediaType'] == 'movie' || map['mediaType'] == 'tv');
      final item = HiveService.cardFromJson(map);
      _check(_mediaKey.hasMatch(item.mediaKey) && keys.add(item.mediaKey));
      cards.add(item);
    }
    _check(cards.isNotEmpty);

    /// Only keys of cards in the deck.
    String key(Object? value) {
      _check(value is String && keys.contains(value));
      return value as String;
    }

    final size = room['size'] as int;
    _check(size >= 2 && size <= 6);
    final seats = (room['seats'] as List).cast<String>().toList();
    _check(seats.length < size &&
        seats.toSet().length == seats.length &&
        seats.every(_isId) &&
        !seats.contains(peerId));
    final versions = Map<String, int>.from(room['versions'] as Map);
    final likes = {
      for (final e in (room['likes'] as Map<String, dynamic>).entries)
        e.key: {for (final k in e.value as List) key(k)},
    };
    _check(likes.keys.every(seats.contains));
    final matches = <(String, int?)>[];
    for (final pair in room['matches'] as List) {
      final [k, count] = pair as List;
      _check(size == 2
          ? count == null
          : count is int && count > 0 && count <= size);
      matches.add((key(k), count as int?));
    }
    // Neither is in a record from before "Pick for us".
    (int, String)? pick;
    if (room['pick'] case final Object saved) {
      final map = saved as Map<String, dynamic>;
      pick = (map['n'] as int, map['key'] as String);
      _check(pick.$1 > 0 && matches.any((m) => m.$1 == pick!.$2));
    }
    final pickSeen = room['pickSeen'] as int? ?? 0;
    _check(pickSeen >= 0);
    final choices = room['choices'] as Map<String, dynamic>;
    _check(const ['both', 'moviesOnly', 'tvOnly'].contains(choices['filter']));
    (choices['moodIds'] as List).cast<String>().toList();
    (choices['providerIds'] as List).cast<int>().toList();
    _check(choices['watchRegion'] is String &&
        choices['shortRuntimeOnly'] is bool);
    final page = room['page'] as int;
    _check(page >= 1);

    return SavedRoom._(
      code: code,
      peerId: peerId,
      label: room['label'] as String,
      size: size,
      page: page,
      rev: room['rev'] as int,
      end: room['end'] as bool,
      at: DateTime.parse(room['savedAt'] as String),
      choices: choices,
      cards: cards,
      seats: seats,
      versions: versions,
      swiped: {
        for (final e in (room['swiped'] as Map<String, dynamic>).entries)
          key(e.key): e.value as bool,
      },
      seen: {for (final k in room['seen'] as List) key(k)},
      likes: likes,
      matches: matches,
      pick: pick,
      pickSeen: pickSeen,
    );
  }
}
