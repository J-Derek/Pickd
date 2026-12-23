/// Pick Together: two phones swipe one deck in a live room.
/// The protocol is described in docs/pick-together-plan.md, sections 2 to 5.
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/media_item.dart';
import 'hive_service.dart';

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

const _events = ['hello', 'deck', 'state'];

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
          onMessage(event,
              inner is Map ? Map<String, dynamic>.from(inner) : message);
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
    _channel.subscribe((status, _) =>
        onStatus(status == RealtimeSubscribeStatus.subscribed));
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
  Map<String, dynamic>? _heldState; // arrived before the first deck
  RoomChannel? _channel;
  String? _partnerId;
  int? _partnerLeft;
  int _swiped = 0;
  int _rev = 0;
  bool _subscribed = false;
  bool _hasDeck = false;
  bool _end = false;
  bool _building = false;
  bool _buildFailed = false;
  bool _full = false;
  bool _disposed = false;

  /// What the host chose, shown to both.
  String label;

  TogetherRoomSession.host({
    required RoomChannelFactory connect,
    required RoomDeckBuilder buildDeck,
    this.label = '',
    String? code,
  })  : _connect = connect,
        _buildDeck = buildDeck,
        _hidden = const {},
        _code = code ?? newRoomCode(),
        _newCode = true,
        peerId = _randomText(16);

  /// A guest who joins the last room again is the same person.
  TogetherRoomSession.guest({
    required RoomChannelFactory connect,
    required String code,
    Set<String> hidden = const {},
  })  : _connect = connect,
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

  bool get hasPartner => _partnerId != null;

  /// A host is in the room, though its films may not be here yet.
  bool get hostHere => _roles.containsValue('host');
  bool get partnerHere => _roles.containsKey(_partnerId);

  /// The cards for this phone. The list only ever grows at the end.
  List<MediaItem> get cards =>
      [for (final c in _deck) if (!_hidden.contains(c.mediaKey)) c];

  int get left => max(0, cards.length - _swiped);

  List<MediaItem> get matches {
    final byKey = {for (final c in _deck) c.mediaKey: c};
    return [for (final key in _tracker.matches) byKey[key]!];
  }

  Future<void> start() async {
    _open();
    if (isHost) {
      await _build();
    } else {
      // Noted from the start: the host gives the seat on the first hello.
      await HiveService.setLastRoom(_code, peerId, joined: false);
    }
  }

  Future<void> retry() => _build();

  void swipe(MediaItem card, {required bool liked}) {
    _swiped++;
    if (liked) _tracker.like(card.mediaKey);
    if (liked || left == _lowCards) _sendState();
    _maybeBuild();
    _changed();
  }

  void undo(MediaItem card) {
    if (_swiped == 0) return;
    _swiped--;
    final wasLiked = _tracker.myLikes.contains(card.mediaKey);
    _tracker.unlike(card.mediaKey);
    if (wasLiked) _sendState();
    _changed();
  }

  @override
  void dispose() {
    _disposed = true;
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
      _channel
          ?.track({'role': _role})
          .catchError((Object e) => debugPrint('Room track: $e'));
      _sendHello();
      _sendState();
    } else {
      _roles = {};
    }
    _changed();
  }

  void _onPresence(Map<String, String> roles) {
    _roles = roles;
    if (_newCode) {
      _newCode = false;
      final taken =
          roles.entries.any((e) => e.key != peerId && e.value == 'host');
      if (taken) {
        _close();
        _code = newRoomCode();
        _newCode = true;
        _partnerId = null;
        _partnerLeft = null;
        _open();
      }
    }
    _changed();
  }

  // ─── Sending ─────────────────────────────────────────────────

  void _send(String event, Map<String, dynamic> body) {
    // While not subscribed, the next `subscribed` sends the picture again.
    if (!_subscribed) return;
    _channel
        ?.send(event, body)
        .catchError((Object e) => debugPrint('Room send: $e'));
  }

  void _sendHello() => _send('hello', {'peerId': peerId, 'role': _role});

  void _sendState() {
    // Before the first deck there is nothing to say, and 0 left would ask
    // the host for more.
    if (!_hasDeck) return;
    _rev = max(DateTime.now().millisecondsSinceEpoch, _rev + 1);
    _send('state', {
      'peerId': peerId,
      'rev': _rev,
      'likes': _tracker.myLikes.toList(),
      'matches': _tracker.matches,
      'left': min(left, _maxCards),
    });
  }

  void _sendDeck() {
    if (!_hasDeck || _partnerId == null) return;
    _send('deck', {
      'peerId': peerId,
      'guestId': _partnerId,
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
    if (!_isId(from) || from == peerId) return;
    switch (event) {
      case 'hello':
        _onHello(from as String, body['role']);
      case 'deck':
        if (!isHost) _onDeck(from as String, body);
      case 'state':
        _onState(from as String, body);
    }
  }

  static bool _isId(Object? value) =>
      value is String && value.isNotEmpty && value.length <= 64;

  void _onHello(String from, Object? role) {
    if (isHost) {
      if (role != 'guest') return;
      _partnerId ??= from;
      // A third phone gets the deck too: it names who has the seat.
      _sendDeck();
      if (from == _partnerId) _sendState();
    } else {
      if (role != 'host' || (_partnerId != null && from != _partnerId)) return;
      // The host may have missed everything while away. The host never answers
      // a hello with a hello, so this cannot loop.
      _sendHello();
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
    if (!_isId(guestId) ||
        newLabel is! String ||
        newLabel.length > 2 * _labelLength ||
        end is! bool ||
        list is! List ||
        list.length > _maxCards) {
      return;
    }
    if (guestId != peerId) {
      _full = true;
      _close();
      _changed();
      return;
    }
    _partnerId = from;
    label = newLabel;
    final first = !_hasDeck;
    // Only now has joining succeeded.
    if (first) unawaited(HiveService.setLastRoom(_code, peerId));
    final added = _addCards(list.map(_parseCard).whereType<MediaItem>());
    _hasDeck = true;
    _end = end;
    var matched = _tracker.addToDeck(_deckKeys);
    final held = _heldState;
    _heldState = null;
    if (held != null && held['peerId'] == from) {
      matched = _applyState(held) || matched;
    }
    // New cards may all be hidden here, so the host is told if few are left.
    if (matched || ((first || added) && !_end && left <= _lowCards)) {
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
    if (!isHost && !_hasDeck) {
      _heldState = body;
      return;
    }
    if (from != _partnerId) return;
    if (_applyState(body)) _sendState();
    _maybeBuild();
    _changed();
  }

  /// [body] has been checked by [_onState].
  bool _applyState(Map<String, dynamic> body) {
    if (_tracker.isOld(body['rev'] as int)) return false;
    _partnerLeft = body['left'] as int;
    return _tracker.partnerState(
      body['rev'] as int,
      _parseKeys(body['likes'])!,
      _parseKeys(body['matches'])!,
    );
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
    final low = left <= _lowCards || (_partnerLeft ?? _maxCards) <= _lowCards;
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
      _partnerLeft = null;
      _tracker.addToDeck(_deckKeys);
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
    if (!_disposed) notifyListeners();
  }
}
