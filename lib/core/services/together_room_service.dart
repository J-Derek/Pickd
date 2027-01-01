/// Pick Together: two to six phones swipe one deck in a live room.
/// The protocol is described in docs/pick-together-plan.md, sections 2 to 5
/// and "Groups". A room of two works as it did before groups.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/media_item.dart';
import 'hive_service.dart';
import 'saved_room.dart';

// ─── Room codes ────────────────────────────────────────────────

/// No 0, O, 1, I or L, which are easy to misread.
const kRoomAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
const kRoomCodeLength = 4;

final _random = Random.secure();

String _randomText(int length) => [
      for (var i = 0; i < length; i++)
        kRoomAlphabet[_random.nextInt(kRoomAlphabet.length)],
    ].join();

String newRoomCode() => _randomText(kRoomCodeLength);

/// A typed code made ready to join, or null when it cannot be a room code.
String? parseRoomCode(String input) {
  final code = input.trim().toUpperCase();
  final valid = code.length == kRoomCodeLength &&
      code.split('').every(kRoomAlphabet.contains);
  return valid ? code : null;
}

// ─── Match engine ──────────────────────────────────────────────

/// Works out the matches from both people's likes. Pure Dart.
///
/// The methods that can add a match return true when one was added.
class TogetherMatchTracker {
  final Set<String> myLikes = {};
  Set<String> partnerLikes = {};
  Set<String> _partnerMatches = {};
  final Set<String> _deck = {};
  final List<String> _matches = [];
  int _partnerRev = 0;

  /// In the order they happened. A match is never taken back.
  List<String> get matches => List.unmodifiable(_matches);

  /// Only titles in the deck can match, so a partner's list is kept and looked
  /// at again as the deck grows.
  bool addToDeck(Iterable<String> keys) {
    _deck.addAll(keys);
    return _settle();
  }

  bool like(String key) {
    myLikes.add(key);
    return _settle();
  }

  void unlike(String key) => myLikes.remove(key);

  /// A creator's room opened again: its matches in the order they happened.
  void restore(Iterable<String> deck, Set<String> likes, Set<String> partner,
      Iterable<String> matches) {
    _deck.addAll(deck);
    myLikes.addAll(likes);
    partnerLikes = partner;
    _matches.addAll(matches);
  }

  bool isOld(int rev) => rev < _partnerRev;

  /// The partner's whole picture. One older than the last is ignored.
  bool partnerState(int rev, Set<String> likes, Set<String> matches) {
    if (isOld(rev)) return false;
    _partnerRev = rev;
    partnerLikes = likes;
    _partnerMatches = matches;
    return _settle();
  }

  bool _settle() {
    final before = _matches.length;
    for (final key in [
      ...myLikes.where(partnerLikes.contains),
      ..._partnerMatches,
    ]) {
      if (_deck.contains(key) && !_matches.contains(key)) _matches.add(key);
    }
    return _matches.length > before;
  }
}

// ─── Groups ────────────────────────────────────────────────────

/// The largest room.
const kMaxRoomSize = 6;

/// How long someone who is gone still counts.
const kAwayWait = Duration(seconds: 30);

/// Works out, on the host's phone, what a room of three or more agrees on.
/// Pure Dart.
class TogetherGroupTally {
  final Map<String, Set<String>> _likes = {};
  final Map<String, int> _revs = {};

  /// Everyone counted liked these, with how many that was. Never taken back.
  final Map<String, int> matches = {};

  /// Most of those counted like these. It changes both ways.
  Map<String, int> closest = {};

  /// One person's whole list. False, and ignored, when older than the last.
  bool update(String peer, int rev, Set<String> likes) {
    if (rev < (_revs[peer] ?? 0)) return false;
    _revs[peer] = rev;
    _likes[peer] = likes;
    return true;
  }

  Set<String> likesOf(String peer) => _likes[peer] ?? const {};

  /// Looks again at [deck] for the people counted now: the host, whose likes
  /// are [hostLikes], and [guests]. [full] once every place has been taken.
  /// True when anything changed.
  bool settle(
      Iterable<String> guests, Set<String> hostLikes, Iterable<String> deck,
      {bool full = false}) {
    final people = [
      hostLikes,
      for (final g in guests) _likes[g] ?? const <String>{},
    ];
    var changed = false;
    final near = <String, int>{};
    for (final key in deck) {
      if (matches.containsKey(key)) continue;
      final count = people.where((likes) => likes.contains(key)).length;
      // With places empty, two early arrivals do not decide for the rest.
      // Once all were taken, whoever still counts decides, but never one alone.
      if (count == people.length && count >= (full ? 2 : 3)) {
        matches[key] = count;
        changed = true;
      } else if (count >= 2 && count * 2 > people.length) {
        near[key] = count;
      }
    }
    if (!mapEquals(near, closest)) changed = true;
    closest = near;
    return changed;
  }
}

// ─── Channel ───────────────────────────────────────────────────

/// The little of a Realtime channel that a room needs, so tests can fake it.
abstract class RoomChannel {
  /// [onStatus] is true every time the channel is subscribed, also after a
  /// reconnect. [onPresence] gives the role of everyone tracked, by peer ID.
  void open({
    required void Function(String event, Map<String, dynamic> body) onMessage,
    required void Function(bool subscribed) onStatus,
    required void Function(Map<String, String> roles) onPresence,
  });

  Future<void> send(String event, Map<String, dynamic> body);

  Future<void> track(Map<String, dynamic> body);

  Future<void> close();
}

typedef RoomChannelFactory = RoomChannel Function(String code, String peerId);

/// What one phone knows of the others' cards: how many are still swiping, how
/// many left the room with cards to go, and whether all have finished.
typedef RoomOthers = ({int swiping, int away, bool allDone});

/// The same for a group by peer ID, as the creator sends it, so that each phone
/// can leave itself out.
typedef _GroupCards = ({List<String> swiping, List<String> away, bool allDone});

const _GroupCards _noCards = (swiping: [], away: [], allDone: false);

const _events = ['hello', 'deck', 'state', 'end'];

class SupabaseRoomChannel implements RoomChannel {
  final SupabaseClient _client;
  final RealtimeChannel _channel;

  SupabaseRoomChannel(SupabaseClient client, String code, String peerId)
      : _client = client,
        _channel = client.channel(
          'pickd-room:$code',
          opts: RealtimeChannelConfig(key: peerId, enabled: true, self: false),
        );

  @override
  void open({
    required void Function(String event, Map<String, dynamic> body) onMessage,
    required void Function(bool subscribed) onStatus,
    required void Function(Map<String, String> roles) onPresence,
  }) {
    for (final event in _events) {
      _channel.onBroadcast(
        event: event,
        callback: (message) {
          // A message sent over REST can arrive wrapped in 'payload'.
          final inner = message['payload'];
          onMessage(
              event, inner is Map ? Map<String, dynamic>.from(inner) : message);
        },
      );
    }
    _channel.onPresenceSync((_) {
      onPresence({
        for (final entry in _channel.presenceState())
          if (entry.presences.isNotEmpty)
            entry.key: '${entry.presences.last.payload['role']}',
      });
    });
    _channel.subscribe(
        (status, _) => onStatus(status == RealtimeSubscribeStatus.subscribed));
  }

  // `async` so each is a real Future<void>: an error handler on the library's
  // own future would have to return its response type.
  @override
  Future<void> send(String event, Map<String, dynamic> body) async {
    await _channel.sendBroadcastMessage(event: event, payload: body);
  }

  @override
  Future<void> track(Map<String, dynamic> body) async {
    await _channel.track(body);
  }

  @override
  Future<void> close() async {
    await _client.removeChannel(_channel);
  }
}

// ─── Session ───────────────────────────────────────────────────

/// Builds the host's next cards, leaving out [shownKeys]. It must throw when
/// TMDB cannot be reached: an empty list means there is nothing more, so it has
/// to try later pages first, as Discover's loadMore does.
typedef RoomDeckBuilder = Future<List<MediaItem>> Function(
    Set<String> shownKeys);

const _maxCards = 100;
const _lowCards = 5;
const _overviewLength = 180;
const _labelLength = 80;
final _mediaKey = RegExp(r'^(movie|tv)_[0-9]{1,10}$');

/// How long a guest waits for films the creator has and it does not.
const kCatchUpWait = Duration(seconds: 2);

/// A phone's last picture is sent once more after this long with nothing new to
/// say, in case a message was lost.
const kRepeatAfter = Duration(seconds: 8);

/// How long a room being ended waits for its last word to leave.
const kEndWait = Duration(seconds: 2);

/// How long ending a room that is not open waits to get into it: on mobile data
/// the connection alone can take seconds, and nobody is kept waiting for it.
const kEndReach = Duration(seconds: 10);

/// Ends a saved room that is not open. Its record goes first, so nothing can
/// bring it back; then whoever is still there is told.
Future<void> endSavedRoom(RoomChannelFactory connect, SavedRoom saved,
    {Duration limit = kEndWait,
    Duration reach = kEndReach}) async {
  await HiveService.clearHostRoom();
  final channel = connect(saved.code, saved.peerId);
  final present = Completer<Map<String, String>>();
  try {
    channel.open(
      onMessage: (_, __) {},
      onStatus: (_) {},
      onPresence: (roles) {
        if (!present.isCompleted) present.complete(roles);
      },
    );
    final roles = await present.future.timeout(reach);
    // Another room may have taken the code: its people are not ours.
    final taken = roles.entries
        .any((e) => e.key != saved.peerId && e.value == 'host');
    if (!taken) {
      await channel.send('end', {'peerId': saved.peerId}).timeout(limit);
    }
  } catch (e) {
    debugPrint('Room end: $e');
  } finally {
    channel.close().catchError((Object e) => debugPrint('Room close: $e'));
  }
}

/// One phone's side of a room. It notifies when anything on screen may change.
class TogetherRoomSession extends ChangeNotifier {
  final RoomChannelFactory _connect;
  final RoomDeckBuilder? _buildDeck; // the host's only
  final Set<String> _hidden; // titles this phone has watched
  final String peerId;
  String _code;
  bool _newCode; // a host's code that no other host has been ruled out for

  final _tracker = TogetherMatchTracker();
  final List<MediaItem> _deck = [];
  final Set<String> _deckKeys = {};
  Map<String, String> _roles = {};
  // Arrived before the first deck, by sender.
  final Map<String, Map<String, dynamic>> _heldStates = {};
  RoomChannel? _channel;
  String? _partnerId; // on a guest: the host
  int _size;
  List<String> _seats = []; // the guests with a place, in the order they came
  final Map<String, int> _lefts = {}; // cards left, by guest
  // Whether each of the others has finished its cards. Apps before beta 7 do
  // not say when they finish, so they are never in here.
  final Map<String, bool> _done = {};
  bool _saidDone = false; // what this phone last said of itself
  _GroupCards? _told; // the creator's of a group: what it last sent
  _GroupCards _hostCards = _noCards; // a group guest's
  final _tally = TogetherGroupTally(); // the host's, in a group
  Map<String, int> _groupMatches = {};
  Map<String, int> _closest = {};
  final Set<String> _stopped = {}; // gone too long to count
  final Map<String, Timer> _leaving = {};
  final Duration _awayWait;
  final Duration catchUpWait, repeatAfter;
  int _swiped = 0;
  int _kept = 0; // matches written to the past matches
  // What a guest keeps, to carry on after the app was closed: the cards it
  // swiped, liked or not, and the matches it has popped up.
  final Map<String, bool> _swipedCards = {};
  final Set<String> _seenMatches = {};
  int _rev = 0;
  // "Pick for us": the creator's last choice and its number, the last one this
  // phone has shown, and, on a guest, the number it knew when it asked.
  int _pickNumber = 0, _pickSeen = 0;
  String? _pickKey;
  int? _asking;
  bool _hostDecides = false; // a guest's: what the creator last said
  Timer? _repeat;
  bool _unsent = false; // the host's: films no one has been sent
  // A guest's: how many films the last deck brought, how many the creator has
  // said it holds, and how many this phone has already asked about.
  int _received = 0, _offered = 0, _askedFor = 0;
  Timer? _catchUp;
  bool _subscribed = false;
  bool _hasDeck = false;
  bool _end = false;
  bool _building = false;
  bool _buildFailed = false;
  bool _full = false;
  bool _disposed = false;
  // A creator's room that can be opened again. Without choices nothing is kept.
  final Map<String, dynamic>? _choices;
  final int Function()? _nextPage;
  final Map<String, int> _versions = {}; // each seat's, from its hello
  DateTime _savedAt = DateTime.now();
  // A creator back in its room says and hears nothing until it knows that the
  // code is still its own.
  bool _held = false;
  bool _taken = false;
  bool _ended = false;

  /// What the host chose, shown to both.
  String label;

  TogetherRoomSession.host({
    required RoomChannelFactory connect,
    required RoomDeckBuilder buildDeck,
    this.label = '',
    String? code,
    int size = 2,
    Duration awayWait = kAwayWait,
    this.catchUpWait = kCatchUpWait,
    this.repeatAfter = kRepeatAfter,
    Map<String, dynamic>? choices,
    int Function()? nextPage,
  })  : assert(size >= 2 && size <= kMaxRoomSize),
        _choices = choices,
        _nextPage = nextPage,
        _size = size,
        _awayWait = awayWait,
        _connect = connect,
        _buildDeck = buildDeck,
        _hidden = const {},
        _code = code ?? newRoomCode(),
        _newCode = true,
        peerId = _randomText(16);

  /// The creator's room of [saved], with the same code and ID.
  TogetherRoomSession.resume({
    required RoomChannelFactory connect,
    required RoomDeckBuilder buildDeck,
    required SavedRoom saved,
    int Function()? nextPage,
    Duration awayWait = kAwayWait,
    this.catchUpWait = kCatchUpWait,
    this.repeatAfter = kRepeatAfter,
  })  : _choices = saved.choices,
        _nextPage = nextPage,
        _size = saved.size,
        _awayWait = awayWait,
        _connect = connect,
        _buildDeck = buildDeck,
        _hidden = const {},
        _code = saved.code,
        _newCode = false,
        label = saved.label,
        peerId = saved.peerId {
    _held = true;
    _unsent = true;
    _hasDeck = true;
    _end = saved.end;
    _rev = saved.rev;
    _savedAt = saved.at;
    _addCards(saved.cards);
    _seats = [...saved.seats];
    _versions.addAll(saved.versions);
    _swipedCards.addAll(saved.swiped);
    _seenMatches.addAll(saved.seen);
    _pickNumber = saved.pick?.$1 ?? 0;
    _pickKey = saved.pick?.$2;
    _pickSeen = saved.pickSeen;
    _swiped = cards
        .takeWhile((c) => _swipedCards.containsKey(c.mediaKey))
        .length;
    final mine = {
      for (final e in _swipedCards.entries)
        if (e.value) e.key
    };
    if (isGroup) {
      _tracker.myLikes.addAll(mine);
      for (final e in saved.likes.entries) {
        _tally.update(e.key, 0, e.value);
      }
      for (final (key, count) in saved.matches) {
        _tally.matches[key] = count!;
      }
      _settleGroup();
    } else {
      _tracker.restore(_deckKeys, mine, saved.likes.values.firstOrNull ?? {},
          [for (final (key, _) in saved.matches) key]);
    }
    // The past matches have these, unless they were removed there.
    _kept = saved.matches.length;
  }

  /// A guest who joins the last room again is the same person.
  TogetherRoomSession.guest({
    required RoomChannelFactory connect,
    required String code,
    Set<String> hidden = const {},
    this.catchUpWait = kCatchUpWait,
    this.repeatAfter = kRepeatAfter,
  })  : _choices = null,
        _nextPage = null,
        _size = 2,
        _awayWait = kAwayWait,
        _connect = connect,
        _buildDeck = null,
        _hidden = hidden,
        _code = code,
        _newCode = false,
        label = '',
        peerId = _returningPeerId(code) ?? _randomText(16);

  static String? _returningPeerId(String code) {
    for (final joined in [true, false]) {
      final room = HiveService.getLastRoom(joined: joined);
      if (room?.code == code) return room!.peerId;
    }
    return null;
  }

  bool get isHost => _buildDeck != null;
  String get code => _code;
  bool get connected => _subscribed;

  /// False until the first cards arrive or are built.
  bool get hasDeck => _hasDeck;

  /// No more cards will be added.
  bool get atEnd => _end;

  /// The host's last build failed. [retry] asks again.
  bool get buildFailed => _buildFailed;

  /// Someone else has the guest seat. The session has left the room.
  bool get isFull => _full;

  /// A returning creator found another room under its code, and left it alone.
  bool get codeTaken => _taken;

  /// The creator ended the room.
  bool get ended => _ended;

  bool get hasPartner => isHost ? _seats.isNotEmpty : _partnerId != null;

  /// How many people the room is for. A guest learns it with the films.
  int get size => _size;
  bool get isGroup => _size > 2;

  /// Every place is taken.
  bool get allSeated => _seats.length == _size - 1;

  /// How many of the room's people are connected, this phone included.
  int get here => !_subscribed
      ? 0
      : [
          isHost ? peerId : _partnerId,
          ..._seats,
        ].where((id) => id == peerId || _roles.containsKey(id)).length;

  /// A host is in the room, though its films may not be here yet.
  bool get hostHere => _roles.containsValue('host');
  bool get partnerHere =>
      isHost ? _seats.any(_roles.containsKey) : _roles.containsKey(_partnerId);

  /// The cards for this phone. The list only ever grows at the end.
  List<MediaItem> get cards => [
        for (final c in _deck)
          if (!_hidden.contains(c.mediaKey)) c
      ];

  int get left => max(0, cards.length - _swiped);

  /// The others in the room. Nothing is claimed of a phone that does not say.
  RoomOthers get others {
    if (isGroup) {
      final cards = isHost ? _groupCards() : _hostCards;
      return (
        swiping: cards.swiping.where((id) => id != peerId).length,
        away: cards.away.where((id) => id != peerId).length,
        allDone: cards.allDone,
      );
    }
    final id = isHost ? _seats.firstOrNull : _partnerId;
    final done = _done[id];
    final here = _roles.containsKey(id);
    return (
      swiping: done == false && here ? 1 : 0,
      away: done == false && !here ? 1 : 0,
      allDone: done == true,
    );
  }

  /// The creator's picture of a group. Someone who stopped counting is left
  /// out.
  _GroupCards _groupCards() {
    // Just reconnected, before presence: nobody can be told apart from gone.
    if (_roles.isEmpty) return _told ?? _noCards;
    final swiping = [if (left > 0) peerId];
    final away = <String>[];
    var unknown = false;
    for (final seat in _seats) {
      if (_stopped.contains(seat)) continue;
      final done = _done[seat];
      if (done == null) {
        unknown = true;
      } else if (!done) {
        (_roles.containsKey(seat) ? swiping : away).add(seat);
      }
    }
    return (
      swiping: swiping,
      away: away,
      allDone: !unknown && swiping.isEmpty && away.isEmpty,
    );
  }

  /// A creator of a group speaks up when this changed, and only then.
  void _tellCards() {
    final told = _told;
    final now = _groupCards();
    if (isHost &&
        isGroup &&
        (told == null ||
            !listEquals(now.swiping, told.swiping) ||
            !listEquals(now.away, told.away) ||
            now.allDone != told.allDone)) {
      _sendState();
    }
  }

  List<MediaItem> get matches {
    final byKey = {for (final c in _deck) c.mediaKey: c};
    final keys = isGroup ? _groupMatches.keys : _tracker.matches;
    return [for (final key in keys) byKey[key]!];
  }

  /// The matches this phone has not been shown yet. The order of [matches] can
  /// differ after a return, so they go by title.
  List<MediaItem> get newMatches => [
        for (final match in matches)
          if (!_seenMatches.contains(match.mediaKey)) match
      ];

  void sawMatches(Iterable<MediaItem> shown) {
    final before = _seenMatches.length;
    _seenMatches.addAll([for (final match in shown) match.mediaKey]);
    if (_seenMatches.length > before) _saveProgress();
  }

  // ─── Pick for us ─────────────────────────────────────────────

  /// Every phone that counts can be told a pick: apps before `v` 3 cannot.
  /// Someone who stopped counting is left out, which only a group has.
  bool get canDecide => isHost
      ? _seats
          .where((s) => !_stopped.contains(s))
          .every((s) => (_versions[s] ?? 0) >= 3)
      : _hostDecides;

  /// A guest has asked and not heard back.
  bool get asking => _asking != null;

  /// The pick this phone has not shown, once it has that match.
  MediaItem? get newPick => _pickNumber <= _pickSeen
      ? null
      : matches.where((m) => m.mediaKey == _pickKey).firstOrNull;

  void sawPick() {
    _pickSeen = _pickNumber;
    _saveProgress();
  }

  /// One match for everyone. The creator's phone chooses; a guest's only asks,
  /// in its state, so that a lost request is sent again.
  void pickForUs() {
    // One this phone has not shown yet is answer enough.
    if (newPick != null) return;
    if (isHost) {
      if (!_choose(0)) return;
    } else {
      if (!_subscribed || !partnerHere || !canDecide || matches.length < 2) {
        return;
      }
      _asking = _pickNumber;
    }
    _sendState();
    _changed();
  }

  /// A guest no longer waiting: its request is not to be carried out later.
  void stopAsking() => _asking = null;

  /// The creator's. The number grows like `rev`, past what [asked] knew, so a
  /// choice lost with the app is not numbered the same twice.
  bool _choose(int asked) {
    final found = matches;
    if (_held || !_subscribed || !canDecide || found.length < 2) return false;
    final others = [
      for (final m in found)
        if (m.mediaKey != _pickKey) m.mediaKey
    ];
    _pickKey = others[_random.nextInt(others.length)];
    _pickNumber = max(DateTime.now().millisecondsSinceEpoch,
        max(_pickNumber, asked) + 1);
    return true;
  }

  /// The creator's: a guest's request. True when that guest needs a state:
  /// after a new choice, or because it missed the last one.
  bool _answer(Object? asked) {
    if (asked is! int || asked < 0) return false;
    if (asked >= _pickNumber) _choose(asked);
    return true;
  }

  /// A guest's: what the creator's state says of picking.
  void _hearPick(Map<String, dynamic> body) {
    _hostDecides = body['decide'] == true;
    final pick = body['pick'];
    if (pick is Map) {
      final n = pick['n'];
      final key = pick['key'];
      if (n is int &&
          n > _pickNumber &&
          key is String &&
          _mediaKey.hasMatch(key)) {
        _pickNumber = n;
        _pickKey = key;
        if (n > (_asking ?? n)) _asking = null;
      }
    }
    if (!_hostDecides) _asking = null;
  }

  /// In a group, how many wanted the title [key] when it matched.
  int? matchedBy(String key) => _groupMatches[key];

  /// In a group, the titles most people want, most wanted first, then in the
  /// deck's order: the order a map arrives in differs from phone to phone.
  List<(MediaItem, int)> get closest => [
        for (var n = kMaxRoomSize; n > 0; n--)
          for (final card in _deck)
            if (_closest[card.mediaKey] == n &&
                !_groupMatches.containsKey(card.mediaKey))
              (card, n),
      ];

  /// In a group, how many people the counts are out of.
  int get counted => _counted;
  int _counted = 0;

  Future<void> start() async {
    _open();
    if (isHost) {
      // A room opened again has its films, and builds once it may send.
      if (!_hasDeck) await _build();
    } else {
      // Noted from the start: the host gives the seat on the first hello.
      await HiveService.setLastRoom(_code, peerId, joined: false);
    }
  }

  Future<void> retry() => _build();

  /// The creator's: ends the room for everyone. The record goes first, so a
  /// send that hangs or an app closed meanwhile cannot bring the room back.
  Future<void> end({Duration limit = kEndWait}) async {
    if (!isHost || _ended) return;
    _ended = true;
    _repeat?.cancel();
    _forgetLeaving();
    await HiveService.clearHostRoom();
    final channel = _channel;
    if (channel != null && _subscribed && !_held && !_taken) {
      try {
        await channel.send('end', {'peerId': peerId}).timeout(limit);
      } catch (e) {
        debugPrint('Room end: $e');
      }
    }
    _close();
    _changed();
  }

  /// Nothing is written once the room is ended or left to another, or this
  /// phone is done with it.
  bool get _keepsRoom =>
      isHost && _choices != null && _hasDeck && !_ended && !_taken && !_disposed;

  void _saveRoom() {
    if (!_keepsRoom) return;
    // The time stays while it is not known that the room is still ours.
    if (!_held) _savedAt = DateTime.now();
    unawaited(HiveService.setHostRoom(jsonEncode({
      'code': _code,
      'peerId': peerId,
      'label': label,
      'size': _size,
      'choices': _choices,
      'savedAt': _savedAt.toIso8601String(),
      'end': _end,
      'page': _nextPage?.call() ?? 1,
      'rev': _rev,
      'seats': _seats,
      'versions': _versions,
      'swiped': _swipedCards,
      'seen': _seenMatches.toList(),
      if (_pickNumber > 0) 'pick': {'n': _pickNumber, 'key': _pickKey},
      'pickSeen': _pickSeen,
      'likes': {
        for (final seat in _seats)
          seat: (isGroup ? _tally.likesOf(seat) : _tracker.partnerLikes)
              .where(_deckKeys.contains)
              .toList(),
      },
      'matches': isGroup
          ? [for (final e in _groupMatches.entries) [e.key, e.value]]
          : [for (final key in _tracker.matches) [key, null]],
    })));
  }

  void _saveCards() {
    if (!_keepsRoom) return;
    unawaited(HiveService.setHostRoomCards(jsonEncode({
      'code': _code,
      'peerId': peerId,
      'cards': [for (final card in _deck) HiveService.cardToJson(card)],
    })));
  }

  void swipe(MediaItem card, {required bool liked}) {
    _swiped++;
    // Skipping a film liked before this phone started again takes it back.
    final changed = liked || _tracker.myLikes.contains(card.mediaKey);
    liked ? _tracker.like(card.mediaKey) : _tracker.unlike(card.mediaKey);
    _swipedCards[card.mediaKey] = liked;
    _saveProgress();
    if (changed) _settleGroup();
    if (changed || left == _lowCards || (left == 0) != _saidDone) {
      _sendState();
    }
    _maybeBuild();
    _changed();
  }

  void undo(MediaItem card) {
    if (_swiped == 0) return;
    _swiped--;
    final wasLiked = _tracker.myLikes.contains(card.mediaKey);
    _tracker.unlike(card.mediaKey);
    _swipedCards.remove(card.mediaKey);
    _saveProgress();
    if (wasLiked) _settleGroup();
    // Also to say that this phone is swiping again.
    if (wasLiked || (left == 0) != _saidDone) _sendState();
    _changed();
  }

  /// The room is told apart by its code and its host, whose ID is new for
  /// every room.
  void _saveProgress() {
    // A creator's goes into its room's record.
    if (isHost) return _saveRoom();
    if (!_hasDeck) return;
    unawaited(HiveService.setRoomProgress({
      'code': _code,
      'peerId': peerId,
      'host': _partnerId,
      'swiped': _swipedCards,
      'seen': _seenMatches.toList(),
      'pickSeen': _pickSeen,
    }));
  }

  /// Carries on where this phone left the room of [host]. Its own likes are
  /// the newest there are: the host of a room of two does not send them back.
  bool _restoreProgress(String host) {
    final saved = HiveService.getRoomProgress();
    if (saved == null ||
        saved['code'] != _code ||
        saved['peerId'] != peerId ||
        saved['host'] != host) {
      return false;
    }
    _swipedCards.addAll(Map<String, bool>.from(saved['swiped'] as Map));
    _seenMatches.addAll((saved['seen'] as List).cast<String>());
    _pickSeen = saved['pickSeen'] as int? ?? 0;
    _tracker.myLikes
      ..clear()
      ..addAll([
        for (final entry in _swipedCards.entries)
          if (entry.value) entry.key
      ]);
    _swiped = cards
        .takeWhile((c) => _swipedCards.containsKey(c.mediaKey))
        .length;
    return true;
  }

  @override
  void dispose() {
    // The time a room left for now is counted from. Nothing, once it is ended.
    _saveRoom();
    _disposed = true;
    _forgetLeaving();
    _close();
    super.dispose();
  }

  // ─── Channel ─────────────────────────────────────────────────

  void _open() {
    final channel = _channel = _connect(_code, peerId);
    // A closed channel can still call back, so only the current one counts.
    channel.open(
      onMessage: (event, body) {
        if (identical(channel, _channel)) _onMessage(event, body);
      },
      onStatus: (subscribed) {
        if (identical(channel, _channel)) _onStatus(subscribed);
      },
      onPresence: (roles) {
        if (identical(channel, _channel)) _onPresence(roles);
      },
    );
  }

  void _close() {
    _repeat?.cancel();
    _catchUp?.cancel();
    _catchUp = null;
    final channel = _channel;
    _channel = null;
    _subscribed = false;
    _roles = {};
    channel?.close().catchError((Object e) => debugPrint('Room close: $e'));
  }

  String get _role => isHost ? 'host' : 'guest';

  void _onStatus(bool subscribed) {
    _subscribed = subscribed;
    if (subscribed) {
      _channel?.track({'role': _role}).catchError(
          (Object e) => debugPrint('Room track: $e'));
      _sendHello();
      if (_unsent) _sendDeck();
      _sendState();
    } else {
      _roles = {};
      _repeat?.cancel();
      // Without a connection nobody can be told apart from gone.
      _forgetLeaving();
    }
    _changed();
  }

  void _forgetLeaving() {
    for (final timer in _leaving.values) {
      timer.cancel();
    }
    _leaving.clear();
  }

  /// The host's: starts and stops the wait for anyone who is not there.
  void _watchSeats() {
    if (!isHost || !isGroup || !_subscribed) return;
    var back = false;
    for (final seat in _seats) {
      if (_roles.containsKey(seat)) {
        _leaving.remove(seat)?.cancel();
        back = _stopped.remove(seat) || back;
      } else if (!_stopped.contains(seat)) {
        _leaving[seat] ??= Timer(_awayWait, () {
          _leaving.remove(seat);
          _stopped.add(seat);
          _lefts.remove(seat);
          _settleGroup();
          _sendState();
          _maybeBuild();
          _changed();
        });
      }
    }
    if (back) {
      _settleGroup();
      _sendState();
    }
  }

  /// The host's: works the group's results out again. True when they changed.
  bool _settleGroup() {
    if (!isHost || !isGroup) return false;
    final counting = _seats.where((s) => !_stopped.contains(s)).toList();
    final changed =
        _tally.settle(counting, _tracker.myLikes, _deckKeys, full: allSeated) ||
            _counted != counting.length + 1;
    _counted = counting.length + 1;
    _groupMatches = Map.of(_tally.matches);
    _closest = _tally.closest;
    return changed;
  }

  void _onPresence(Map<String, String> roles) {
    _roles = roles;
    if (_held) return _decide(roles);
    if (_newCode) {
      _newCode = false;
      final taken =
          roles.entries.any((e) => e.key != peerId && e.value == 'host');
      if (taken) {
        _close();
        _code = newRoomCode();
        _newCode = true;
        _seats = [];
        _lefts.clear();
        _done.clear();
        _stopped.clear();
        _forgetLeaving();
        _saveCards(); // films built before presence were saved under the old one
        _open();
      }
    }
    _watchSeats();
    // Someone gone is no longer swiping.
    _tellCards();
    _changed();
  }

  /// The first presence of a returning creator. Its own ID may still be there
  /// from before the app was closed, and is not another room.
  void _decide(Map<String, String> roles) {
    if (roles.entries.any((e) => e.key != peerId && e.value == 'host')) {
      _taken = true;
      _close();
      _changed();
      return;
    }
    _held = false;
    // Films before the state, so that matches have their cards.
    _sendHello();
    _sendDeck();
    _sendState();
    _watchSeats();
    _maybeBuild();
    _changed();
  }

  // ─── Sending ─────────────────────────────────────────────────

  void _send(String event, Map<String, dynamic> body) {
    // While not subscribed, the next `subscribed` sends the picture again. A
    // held creator sends it once it may: everything goes through here.
    if (!_subscribed || _held || _ended) return;
    _channel
        ?.send(event, body)
        .catchError((Object e) => debugPrint('Room send: $e'));
  }

  // `v` 2 is the first app that knows rooms of more than two, 3 the first that
  // can be told a pick.
  void _sendHello() =>
      _send('hello', {'peerId': peerId, 'role': _role, 'v': 3});

  /// Once more after a quiet spell, unless this already is that once: nothing
  /// says whether a message arrived. An unchanged picture is never answered.
  void _sendState({bool repeat = false}) {
    // Before the first deck there is nothing to say, and 0 left would ask
    // the host for more.
    if (!_hasDeck) return;
    _rev = max(DateTime.now().millisecondsSinceEpoch, _rev + 1);
    _saidDone = left == 0;
    final swipers = isGroup && isHost ? _told = _groupCards() : null;
    _send('state', {
      'peerId': peerId,
      'rev': _rev,
      'likes': _tracker.myLikes.toList(),
      'matches': isGroup ? _groupMatches.keys.toList() : _tracker.matches,
      'left': min(left, _maxCards),
      // 3 says that this phone sends a state when it finishes its cards.
      'v': 3,
      // So that a guest can tell it has missed films. Older apps skip it.
      if (isHost) 'cards': _deck.length,
      if (isHost) 'decide': canDecide,
      if (isHost && _pickNumber > 0)
        'pick': {'n': _pickNumber, 'key': _pickKey},
      if (!isHost && _asking != null) 'ask': _asking,
      if (isGroup && isHost)
        'group': {
          'of': _counted,
          'full': _groupMatches,
          'closest': _closest,
          'swiping': swipers!.swiping,
          'away': swipers.away,
          'allDone': swipers.allDone,
        },
    });
    _repeat?.cancel();
    if (!repeat && _subscribed) {
      _repeat = Timer(repeatAfter, () => _sendState(repeat: true));
    }
    // Every other send is followed by a save. A `rev` saved too low would have
    // guests ignore a creator whose clock was set back.
    if (repeat && isHost) _saveRoom();
  }

  /// A guest's: the creator holds [cards] films. A batch still on its way gets
  /// a moment, then one hello brings the whole deck again. The answer goes to
  /// the whole room, so the guests wait their turn: seat by seat.
  void _missing(int cards) {
    _offered = cards;
    if (cards <= _received || cards <= _askedFor) return;
    _catchUp ??= Timer(catchUpWait * (1 + max(0, _seats.indexOf(peerId))), () {
      _catchUp = null;
      if (_offered <= _received) return;
      _askedFor = _offered;
      _sendHello();
    });
  }

  void _sendDeck() {
    // In a group also with no one seated: an older app must hear it is full.
    if (!_hasDeck || (!isGroup && _seats.isEmpty)) return;
    _unsent = !_subscribed || _held;
    _send('deck', {
      'peerId': peerId,
      // An app from before groups reads only this, and 'group' is nobody, so
      // it leaves a bigger room with its "full" message.
      'guestId': isGroup ? 'group' : _seats.first,
      'size': _size,
      'guestIds': _seats,
      // So a phone that starts again gets back what it had liked.
      if (isGroup)
        'likes': {
          for (final seat in _seats) seat: _tally.likesOf(seat).toList(),
        },
      'label': String.fromCharCodes(label.runes.take(_labelLength)),
      'end': _end,
      'cards': [
        for (final card in _deck)
          {
            ...HiveService.cardToJson(card),
            'overview':
                String.fromCharCodes(card.overview.runes.take(_overviewLength)),
          },
      ],
    });
  }

  // ─── Receiving (nothing from outside is trusted) ─────────────

  void _onMessage(String event, Map<String, dynamic> body) {
    final from = body['peerId'];
    if (!_isId(from) || from == peerId || _held || _ended) return;
    switch (event) {
      case 'end':
        // Only from the creator this phone knows.
        if (!isHost && from == _partnerId) {
          _ended = true;
          _close();
          _changed();
        }
      case 'hello':
        _onHello(from as String, body['role'], body['v']);
      case 'deck':
        if (!isHost) _onDeck(from as String, body);
      case 'state':
        _onState(from as String, body);
    }
  }

  static bool _isId(Object? value) =>
      value is String && value.isNotEmpty && value.length <= 64;

  void _onHello(String from, Object? role, Object? version) {
    if (isHost) {
      if (role != 'guest') return;
      // The host hears one hello at a time, so the last place goes to one.
      // An app from before groups never gets a place in one.
      final knows = !isGroup || (version is int && version >= 2);
      if (knows && !_seats.contains(from) && _seats.length < _size - 1) {
        _seats.add(from);
      }
      if (_seats.contains(from)) {
        _versions[from] = version is int ? version : 1;
      }
      _watchSeats();
      _settleGroup();
      // A phone with no place gets the deck too: it names who has one.
      _sendDeck();
      if (_seats.contains(from) || isGroup) _sendState();
    } else {
      if (role != 'host' || (_partnerId != null && from != _partnerId)) return;
      // The host may have missed everything while away. The host never answers
      // a hello with a hello, so this cannot loop. In a group the state is
      // enough: a hello from each guest would bring the films once per guest,
      // more than the server takes in a second.
      if (!(isGroup && _hasDeck)) _sendHello();
      _sendState();
      return;
    }
    _changed();
  }

  void _onDeck(String from, Map<String, dynamic> body) {
    if (_partnerId != null && from != _partnerId) return;
    final guestId = body['guestId'];
    final newLabel = body['label'];
    final end = body['end'];
    final list = body['cards'];
    // Neither is sent by an app from before groups.
    final size = body['size'] ?? 2;
    final seats = body['guestIds'] ?? [guestId];
    if (!_isId(guestId) ||
        size is! int ||
        size < 2 ||
        size > kMaxRoomSize ||
        seats is! List ||
        seats.length >= kMaxRoomSize ||
        !seats.every(_isId) ||
        newLabel is! String ||
        newLabel.length > 2 * _labelLength ||
        end is! bool ||
        list is! List ||
        list.length > _maxCards) {
      return;
    }
    final seated = size == 2 ? guestId == peerId : seats.contains(peerId);
    if (!seated) {
      _size = size;
      // With places still free, the host has just not heard this phone yet.
      if (size > 2 && seats.length < size - 1) return;
      _full = true;
      _close();
      _changed();
      return;
    }
    _partnerId = from;
    _size = size;
    _seats = size == 2 ? [peerId] : seats.cast<String>().toList();
    label = newLabel;
    final first = !_hasDeck;
    final likes = body['likes'];
    if (first && size > 2 && likes is Map) {
      _tracker.myLikes.addAll(_parseKeys(likes[peerId]) ?? const {});
    }
    // Only now has joining succeeded.
    if (first) unawaited(HiveService.setLastRoom(_code, peerId));
    final added = _addCards(list.map(_parseCard).whereType<MediaItem>());
    // Counted as sent: a card refused here is not one that went missing.
    _received = list.length;
    if (first) _restoreProgress(from);
    _hasDeck = true;
    _end = end;
    if (first) _saveProgress();
    var matched = _tracker.addToDeck(_deckKeys);
    final held = _heldStates[from];
    _heldStates.clear();
    if (held != null) matched = _applyState(held) || matched;
    // New cards may all be hidden here, so the host is told if few are left.
    // A return says again what it likes, in case the last word never left, and
    // a first deck says that this phone has cards to swipe.
    if (matched ||
        first ||
        (left == 0) != _saidDone ||
        (added && !_end && left <= _lowCards)) {
      _sendState();
    }
    _changed();
  }

  void _onState(String from, Map<String, dynamic> body) {
    final rev = body['rev'];
    final left = body['left'];
    if (rev is! int ||
        left is! int ||
        left < 0 ||
        left > _maxCards ||
        _parseKeys(body['likes']) == null ||
        _parseKeys(body['matches']) == null) {
      return;
    }
    final cards = body['cards'];
    if (!isHost &&
        cards is int &&
        cards <= _maxCards &&
        (_partnerId == null || from == _partnerId)) {
      _missing(cards);
    }
    if (!isHost && !_hasDeck) {
      if (_heldStates.length < kMaxRoomSize || _heldStates.containsKey(from)) {
        _heldStates[from] = body;
      }
      return;
    }
    if (isHost ? !_seats.contains(from) : from != _partnerId) return;
    if (_applyState(body)) {
      _sendState();
    } else {
      _tellCards();
    }
    _maybeBuild();
    _changed();
  }

  /// [body] has been checked by [_onState]. True when there is something new
  /// to tell the others.
  bool _applyState(Map<String, dynamic> body) {
    final from = body['peerId'] as String;
    final rev = body['rev'] as int;
    final likes = _parseKeys(body['likes'])!;
    void noteDone() {
      final version = body['v'];
      if (version is int && version >= 3) {
        _done[from] = body['left'] == 0;
      } else {
        _done.remove(from);
      }
    }

    if (isGroup && isHost) {
      if (!_tally.update(from, rev, likes)) return false;
      _lefts[from] = body['left'] as int;
      noteDone();
      // Both always run: one state can bring a match and a request.
      final changed = _settleGroup();
      final asked = _answer(body['ask']);
      return changed || asked;
    }
    if (_tracker.isOld(rev)) return false;
    if (!isHost) _hearPick(body);
    if (isGroup) {
      // A guest only shows what the host worked out, and never answers it.
      final group = body['group'];
      if (group is! Map) return false;
      final of = group['of'];
      final full = _parseCounts(group['full']);
      final near = _parseCounts(group['closest']);
      if (of is! int || full == null || near == null) return false;
      _tracker.partnerState(rev, const {}, const {});
      _counted = of;
      // The order comes from the list: a map's is lost on the way.
      for (final key in _parseKeys(body['matches'])!) {
        final count = full[key];
        if (count != null && _deckKeys.contains(key)) {
          _groupMatches.putIfAbsent(key, () => count);
        }
      }
      _closest = near;
      // A creator before beta 7 sends none of these.
      final swiping = _parseIds(group['swiping']);
      final away = _parseIds(group['away']);
      _hostCards = swiping != null && away != null
          ? (swiping: swiping, away: away, allDone: group['allDone'] == true)
          : _noCards;
      return false;
    }
    _lefts[from] = body['left'] as int;
    noteDone();
    final matched =
        _tracker.partnerState(rev, likes, _parseKeys(body['matches'])!);
    final asked = isHost && _answer(body['ask']);
    return matched || asked;
  }

  static Map<String, int>? _parseCounts(Object? value) {
    if (value is! Map || value.length > _maxCards) return null;
    final ok = value.entries.every((e) =>
        e.key is String &&
        _mediaKey.hasMatch(e.key as String) &&
        e.value is int &&
        (e.value as int) > 0 &&
        (e.value as int) <= kMaxRoomSize);
    return ok ? Map<String, int>.from(value) : null;
  }

  static List<String>? _parseIds(Object? value) {
    if (value is! List || value.length > kMaxRoomSize) return null;
    return value.every(_isId) ? value.cast<String>().toList() : null;
  }

  static Set<String>? _parseKeys(Object? value) {
    if (value is! List || value.length > _maxCards) return null;
    if (!value.every((k) => k is String && _mediaKey.hasMatch(k))) return null;
    return value.cast<String>().toSet();
  }

  static MediaItem? _parseCard(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    bool text(Object? v, int max) => v is String && v.length <= max;
    bool path(Object? v) =>
        v == null || (v is String && v.startsWith('/') && v.length <= 100);
    bool number(Object? v) => v == null || (v is num && v >= 0);
    final id = value['id'];
    final genres = value['genreIds'];
    final year = value['year'];
    final valid = id is int &&
        id > 0 &&
        id <= 9999999999 &&
        (value['mediaType'] == 'movie' || value['mediaType'] == 'tv') &&
        text(value['title'], 300) &&
        text(value['overview'], 2 * _overviewLength) &&
        path(value['posterPath']) &&
        path(value['backdropPath']) &&
        number(value['voteAverage']) &&
        number(value['popularity']) &&
        genres is List &&
        genres.length <= 20 &&
        genres.every((g) => g is int) &&
        year is int &&
        year >= 0 &&
        year <= 3000;
    return valid ? HiveService.cardFromJson(value) : null;
  }

  // ─── Deck ────────────────────────────────────────────────────

  bool _addCards(Iterable<MediaItem> cards) {
    final before = _deck.length;
    for (final card in cards) {
      if (_deck.length >= _maxCards) break;
      if (_deckKeys.add(card.mediaKey)) _deck.add(card);
    }
    return _deck.length > before;
  }

  void _maybeBuild() {
    final low = left <= _lowCards || _lefts.values.any((n) => n <= _lowCards);
    if (isHost && _hasDeck && !_end && low) _build();
  }

  Future<void> _build() async {
    if (!isHost || _building || _end || _disposed) return;
    _building = true;
    _buildFailed = false;
    _changed();
    var added = false;
    try {
      final cards = await _buildDeck!(Set.of(_deckKeys));
      if (_disposed) return;
      added = _addCards(cards);
      _hasDeck = true;
      _end = !added || _deck.length >= _maxCards;
      // What the partner had left was counted against the shorter deck.
      _lefts.clear();
      _tracker.addToDeck(_deckKeys);
      _settleGroup();
      _saveCards();
      _sendDeck();
      _sendState();
    } catch (e) {
      debugPrint('Room deck build failed: $e');
      _buildFailed = true;
    } finally {
      _building = false;
    }
    // A short batch can still leave the host low.
    if (added) _maybeBuild();
    _changed();
  }

  void _changed() {
    _keepMatches();
    _saveRoom();
    if (!_disposed) notifyListeners();
  }

  /// At every new match, not at the end: a crash then loses nothing.
  void _keepMatches() {
    final count = isGroup ? _groupMatches.length : _tracker.matches.length;
    final host = isHost ? peerId : _partnerId;
    if (count == _kept || host == null) return;
    _kept = count;
    unawaited(HiveService.savePastMatches(
      code: _code,
      host: host,
      people: _seats.length + 1,
      matches: [for (final m in matches) (m, matchedBy(m.mediaKey))],
    ));
  }
}
