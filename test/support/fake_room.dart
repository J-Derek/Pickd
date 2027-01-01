import 'dart:async';
import 'dart:convert';

import 'package:pickd/core/services/together_room_service.dart';

Object? _turned(Object? value) => switch (value) {
      Map<String, dynamic>() => <String, dynamic>{
          for (final k in value.keys.toList().reversed) k: _turned(value[k]),
        },
      List() => [for (final v in value) _turned(v)],
      _ => value,
    };

/// Stands in for Realtime. Messages go through JSON, arrive later, never come
/// back to their sender and are lost on a phone that is not connected.
class FakeHub {
  final List<FakeRoomChannel> channels = [];

  /// Everything sent, also what nobody received.
  final List<(String, String, Map<String, dynamic>)> sent = [];

  /// Hands every map over with its keys turned round: a server that decodes and
  /// encodes again owes nobody the order they were sent in.
  bool reorder = false;

  /// A message one phone never gets, though it stays connected.
  bool Function(String to, String event, Map<String, dynamic> body)? lose;

  /// Presence is not told to anyone until this is off and [syncPresence] runs.
  bool holdPresence = false;

  /// A send goes out, and the phone never hears that it did.
  bool hang = false;

  RoomChannel connect(String code, String peerId) {
    final channel = FakeRoomChannel(this, code, peerId);
    channels.add(channel);
    return channel;
  }

  Iterable<FakeRoomChannel> inRoom(String code) =>
      channels.where((c) => c.code == code && c.online);

  void syncPresence(String code) {
    if (holdPresence) return;
    final roles = {
      for (final c in inRoom(code))
        if (c.role != null) c.peerId: c.role!,
    };
    for (final c in inRoom(code)) {
      scheduleMicrotask(() => c.onPresence?.call(roles));
    }
  }
}

class FakeRoomChannel implements RoomChannel {
  final FakeHub hub;
  final String code;
  final String peerId;
  bool online = false;
  bool closed = false;
  String? role;
  void Function(String, Map<String, dynamic>)? onMessage;
  void Function(bool)? onStatus;
  void Function(Map<String, String>)? onPresence;

  FakeRoomChannel(this.hub, this.code, this.peerId);

  @override
  void open({
    required void Function(String event, Map<String, dynamic> body) onMessage,
    required void Function(bool subscribed) onStatus,
    required void Function(Map<String, String> roles) onPresence,
  }) {
    this.onMessage = onMessage;
    this.onStatus = onStatus;
    this.onPresence = onPresence;
    reconnect();
  }

  void reconnect() => scheduleMicrotask(() {
        if (closed) return;
        online = true;
        onStatus?.call(true);
        hub.syncPresence(code);
      });

  void disconnect() {
    online = false;
    role = null;
    onStatus?.call(false);
    hub.syncPresence(code);
  }

  @override
  Future<void> send(String event, Map<String, dynamic> body) async {
    if (hub.hang) {
      hub.sent.add((peerId, event, body));
      return Completer<void>().future;
    }
    final wire = jsonEncode(body);
    hub.sent.add((peerId, event, jsonDecode(wire) as Map<String, dynamic>));
    if (!online) return;
    for (final c in hub.inRoom(code)) {
      if (identical(c, this)) continue;
      scheduleMicrotask(() {
        if (!c.online) return;
        var got = jsonDecode(wire) as Map<String, dynamic>;
        if (hub.lose?.call(c.peerId, event, got) ?? false) return;
        if (hub.reorder) got = _turned(got) as Map<String, dynamic>;
        c.onMessage?.call(event, got);
      });
    }
  }

  @override
  Future<void> track(Map<String, dynamic> body) async {
    if (!online) return;
    role = body['role'] as String;
    hub.syncPresence(code);
  }

  @override
  Future<void> close() async {
    closed = true;
    disconnect();
  }
}
