import 'package:flutter/widgets.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/env.dart';
import 'together_room_service.dart';

/// Pickd's own links: `io.supabase.pickd://join#CODE`, and with a site
/// `https://HOST/join#CODE`. The code sits behind `#`, so no server sees it,
/// and no link has a parameter that would pass for a sign-in.
bool isInviteLink(Uri uri, {String host = Env.inviteHost}) =>
    (uri.scheme == 'io.supabase.pickd' && uri.host == 'join') ||
    (host.isNotEmpty &&
        uri.scheme == 'https' &&
        uri.host == host.toLowerCase() &&
        (uri.path == '/join' || uri.path == '/join/'));

/// The room an invite link names, or null.
String? inviteCode(Uri uri, {String host = Env.inviteHost}) =>
    isInviteLink(uri, host: host) ? parseRoomCode(uri.fragment) : null;

/// The invite site's link to a room.
String inviteUrl(String code, String host) => 'https://$host/join#$code';

/// What "Copy invite" puts on the clipboard.
String inviteText(String code, {String host = Env.inviteHost}) => host.isEmpty
    ? 'Pick a film with me on Pickd. Open Pick together and join room $code.'
    : 'Pick a film with me on Pickd: ${inviteUrl(code, host)} (room $code).';

/// A room waiting for Pick together to open it, in memory only. It starts with
/// the link that opened Pickd, if that was an invite.
final inviteProvider = StateProvider<String?>((ref) {
  final opened = Uri.tryParse(WidgetsBinding.instance.platformDispatcher.defaultRouteName);
  return opened == null ? null : inviteCode(opened);
});
