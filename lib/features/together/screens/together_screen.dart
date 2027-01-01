import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_card_swiper/flutter_card_swiper.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_theme.dart';
import '../../../core/config/mood_config.dart';
import '../../../core/models/media_item.dart';
import '../../../core/services/discovery_service.dart';
import '../../../core/services/hive_service.dart';
import '../../../core/services/invite_link.dart';
import '../../../core/services/saved_room.dart';
import '../../../core/services/tmdb_service.dart';
import '../../../core/services/together_room_service.dart';
import '../../../core/widgets/cinema_surface.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/custom_snackbar.dart';
import '../../../core/widgets/media_deck.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/state_message.dart';
import '../../watchlist/providers/watched_vault_provider.dart';
import '../widgets/invite_qr.dart';
import '../widgets/together_match_sheet.dart';
import 'past_matches_screen.dart';

/// What the host picked in the lobby.
typedef RoomChoices = ({
  MediaFilter filter,
  List<String> moodIds,
  List<int> providerIds,
  String watchRegion,
  bool shortRuntimeOnly,
});

/// The host's deck: only the room's choices, never this phone's swipes,
/// favourites or saved filters. [watched] titles are left out.
RoomDeckBuilder roomDeckBuilder(
    RoomChoices choices, Set<String> Function() watched,
    {int page = 1, void Function(int next)? onPage}) {
  return (shownKeys) async {
    final seen = watched();
    // As Discover's loadMore: an empty page is not yet the end.
    while (page <= 10) {
      final cards = await DiscoveryService.buildDeck(
        tasteSeedMovieIds: const [],
        tasteSeedTvIds: const [],
        moodIds: choices.moodIds,
        filter: choices.filter,
        page: page,
        seenKeys: seen,
        excludeKeys: shownKeys,
        history: const [],
        providerIds: choices.providerIds,
        watchRegion: choices.watchRegion,
        shortRuntimeOnly: choices.shortRuntimeOnly,
      );
      final fresh =
          cards.where((c) => !shownKeys.contains(c.mediaKey)).toList();
      // An empty list ends the room, so a lost connection must not look like one.
      if (fresh.isEmpty && !await TmdbService.isReachable()) {
        throw StateError('TMDB cannot be reached');
      }
      page++; // not inside the call: a null onPage would skip it
      onPage?.call(page);
      if (fresh.isNotEmpty) return fresh;
    }
    return const [];
  };
}

final roomChannelProvider = Provider<RoomChannelFactory>((ref) =>
    (code, peerId) =>
        SupabaseRoomChannel(Supabase.instance.client, code, peerId));

final roomDeckProvider = Provider((ref) => roomDeckBuilder);

/// How long a guest waits before being told that nobody is in the room.
const kRoomSearchTime = Duration(seconds: 10);

/// How a creator leaves a room with films: it can come back to it, or not.
enum _Leaving { forNow, forGood }

/// Pick Together: one screen from lobby to deck, so the connection never moves.
class TogetherScreen extends ConsumerStatefulWidget {
  const TogetherScreen({super.key});

  @override
  ConsumerState<TogetherScreen> createState() => _TogetherScreenState();
}

class _TogetherScreenState extends ConsumerState<TogetherScreen> {
  TogetherRoomSession? _room;

  // The creator's room to come back to, read once and again when it may have
  // changed: a read decodes every film in it.
  late SavedRoom? _saved = SavedRoom.read();

  // The lobby. Choices start from this phone's, and are never written back.
  bool _joining = false;
  int _size = 2;
  MediaFilter _filter = MediaFilter.both;
  late final Set<String> _moods = {
    for (final genre in kGenres)
      if (HiveService.getProfile().selectedMoodIds.contains('${genre.id}'))
        '${genre.id}',
  };
  late final List<int> _providers = HiveService.getStreamingProviderIds();
  late bool _myServices = _providers.isNotEmpty;
  late bool _shortOnly = HiveService.getShortRuntimeOnly();
  final String _region = HiveService.getWatchRegion();
  final _code = TextEditingController();
  String? _codeError;

  Timer? _searchTimer;
  bool _searchedLong = false;

  bool _sheetOpen = false;
  BuildContext? _list; // the match list's, while it is up
  String? _askedCode; // while the question about it is up

  @override
  void dispose() {
    _searchTimer?.cancel();
    _room?.dispose();
    _code.dispose();
    super.dispose();
  }

  // ─── Room ────────────────────────────────────────────────────

  Set<String> _watched() => {
        for (final item in ref.read(watchedVaultProvider)) item.mediaKey,
        for (final row in HiveService.getSwipeHistoryList())
          if (row['action'] == 'watched') '${row['mediaType']}_${row['id']}',
      };

  String _label() {
    return [
      switch (_filter) {
        MediaFilter.both => 'Films and TV',
        MediaFilter.moviesOnly => 'Movies',
        MediaFilter.tvOnly => 'TV',
      },
      if (_moods.isNotEmpty)
        _moods.map((id) => kGenreLabels[int.parse(id)]).join(', '),
      if (_shortOnly) '~90 min',
      if (_myServices) 'My services',
    ].join(' · ');
  }

  /// [page] is where a room opened again had got to.
  (RoomDeckBuilder, int Function()) _builder(RoomChoices choices,
      [int page = 1]) {
    var next = page;
    final build = ref.read(roomDeckProvider)(choices, _watched,
        page: page, onPage: (n) => next = n);
    return (build, () => next);
  }

  Future<void> _create() async {
    final saved = _saved;
    if (saved != null) {
      final replace = await confirm(
        context,
        title: 'Create a new room?',
        message: 'Room ${saved.code} cannot be opened again after that.',
        action: 'Create',
      );
      if (!replace || !mounted) return;
      await HiveService.clearHostRoom();
      if (!mounted) return;
      _saved = null;
    }
    final choices = (
      filter: _filter,
      moodIds: _moods.toList(),
      providerIds: _myServices ? _providers : const <int>[],
      watchRegion: _region,
      shortRuntimeOnly: _shortOnly,
    );
    final (build, nextPage) = _builder(choices);
    _enter(TogetherRoomSession.host(
      connect: ref.read(roomChannelProvider),
      buildDeck: build,
      label: _label(),
      size: _size,
      choices: {
        'filter': choices.filter.name,
        'moodIds': choices.moodIds,
        'providerIds': choices.providerIds,
        'watchRegion': choices.watchRegion,
        'shortRuntimeOnly': choices.shortRuntimeOnly,
      },
      nextPage: nextPage,
    ));
  }

  void _resume(SavedRoom saved) {
    final c = saved.choices;
    final (build, nextPage) = _builder((
      filter: MediaFilter.values.byName(c['filter'] as String),
      moodIds: (c['moodIds'] as List).cast<String>(),
      providerIds: (c['providerIds'] as List).cast<int>(),
      watchRegion: c['watchRegion'] as String,
      shortRuntimeOnly: c['shortRuntimeOnly'] as bool,
    ), saved.page);
    _enter(TogetherRoomSession.resume(
      connect: ref.read(roomChannelProvider),
      buildDeck: build,
      saved: saved,
      nextPage: nextPage,
    ));
  }

  Future<void> _endSaved(SavedRoom saved) async {
    final end = await confirm(
      context,
      title: 'End room ${saved.code}?',
      message: 'It cannot be opened again. Anyone still in it is told.',
      action: 'End room',
    );
    if (!end || !mounted) return;
    // The record goes at once; telling the others can take a moment.
    unawaited(endSavedRoom(ref.read(roomChannelProvider), saved));
    setState(() => _saved = null);
  }

  void _join() {
    final code = parseRoomCode(_code.text);
    if (code == null) {
      setState(() => _codeError = 'A room code is 4 letters or numbers.');
      return;
    }
    FocusScope.of(context).unfocus();
    _codeError = null;
    _searchTimer =
        Timer(kRoomSearchTime, () => setState(() => _searchedLong = true));
    _enter(TogetherRoomSession.guest(
      connect: ref.read(roomChannelProvider),
      code: code,
      hidden: _watched(),
    ));
  }

  void _enter(TogetherRoomSession room) {
    room.addListener(() => setState(() {}));
    setState(() => _room = room);
    unawaited(room.start());
  }

  void _leaveRoom() {
    _searchTimer?.cancel();
    _room?.dispose();
    setState(() {
      _room = null;
      _saved = SavedRoom.read();
      _searchedLong = false;
    });
  }

  bool get _notFound {
    final room = _room!;
    return !room.isHost && _searchedLong && !room.hasDeck && !room.hostHere;
  }

  /// Whether Back has a room to lose.
  bool get _inRoom {
    final room = _room;
    return room != null &&
        !room.isFull &&
        !room.ended &&
        !room.codeTaken &&
        !_notFound;
  }

  Future<void> _askToLeave() async {
    final room = _room!;
    // Without films there is nothing to come back to.
    if (room.isHost && room.hasDeck) return _askCreator(room);
    final leave = await confirm(
      context,
      title: 'Leave the room?',
      message: room.isHost
          ? 'The room ends and its matches are cleared.'
          : 'You can come back with the same code.',
      action: 'Leave',
    );
    if (leave && mounted && identical(room, _room)) _leaveRoom();
  }

  Future<void> _askCreator(TogetherRoomSession room) async {
    final choice = await showDialog<_Leaving>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave the room?'),
        content: const Text('Leave for now and you can open it again for 24 '
            'hours, with the same code.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppTheme.error),
            onPressed: () => Navigator.of(context).pop(_Leaving.forGood),
            child: const Text('End room for everyone'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(_Leaving.forNow),
            child: const Text('Leave for now'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted || !identical(room, _room)) return;
    if (choice == _Leaving.forGood) await room.end();
    if (mounted && identical(room, _room)) _leaveRoom();
  }

  Future<void> _openPastMatches() async {
    await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const PastMatchesScreen()));
    if (mounted) setState(() {});
  }

  void _back() {
    if (_inRoom) {
      _askToLeave();
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go('/swipe');
    }
  }

  /// Joins the room an invite named, asking before one in use is left.
  Future<void> _openInvite() async {
    final code = ref.read(inviteProvider);
    if (!mounted || code == null) return;
    // One question at a time: another code waits for the answer to this one.
    if (_askedCode != null && _askedCode != code) return;
    ref.read(inviteProvider.notifier).state = null;
    if (_askedCode != null) return;
    if (_inRoom) {
      // The same link again.
      if (_room!.code == code) return;
      _askedCode = code;
      final join = await confirm(
        context,
        title: 'Join room $code?',
        message: _room!.isHost && _room!.hasDeck
            ? 'You can open your room again for 24 hours.'
            : 'You leave the room you are in.',
        action: 'Join',
      );
      _askedCode = null;
      if (!mounted) return;
      if (!join) return setState(() {});
    }
    // Whatever is open over the room closes.
    final own = ModalRoute.of(context);
    Navigator.of(context).popUntil((route) => route == own);
    _leaveRoom();
    _joining = true;
    _code.text = code;
    _join();
  }

  // ─── Matches ─────────────────────────────────────────────────

  /// Shows what is new, only while the deck is on top: details, Peek and
  /// dialogs hold it until they close. One match gets its own sheet, several
  /// one message, so a phone that catches up is not buried in sheets.
  Future<void> _showNextMatch() async {
    final room = _room;
    if (!mounted || room == null) return;
    // The list makes way for a pick. Only on top, or a tap on a row at the
    // same moment would close the screen.
    final list = _list;
    if (list != null &&
        list.mounted &&
        room.newPick != null &&
        (ModalRoute.of(list)?.isCurrent ?? false)) {
      _list = null;
      Navigator.of(list).pop();
      return;
    }
    if (_sheetOpen || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final pick = room.newPick;
    if (pick != null) {
      room.sawPick();
      room.sawMatches([pick]);
      HapticFeedback.heavyImpact();
      await _duringSheet(() => _openMatch(pick, kicker: 'PICK FOR US'));
      return;
    }
    final fresh = room.newMatches;
    if (fresh.isEmpty) return;
    room.sawMatches(fresh);
    HapticFeedback.heavyImpact();
    await _duringSheet(() async {
      if (fresh.length == 1) return _openMatch(fresh.single);
      final see = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => TogetherNewMatchesSheet(count: fresh.length),
      );
      if (see == true && mounted) await _showMatches();
    });
  }

  Future<void> _duringSheet(Future<void> Function() show) async {
    _sheetOpen = true;
    await show();
    _sheetOpen = false;
    if (mounted) setState(() {});
  }

  /// In a group, how many want [item].
  String? _wanted(MediaItem item) {
    final room = _room!;
    if (!room.isGroup) return null;
    final all = room.matchedBy(item.mediaKey);
    if (all != null) return '$all of $all here';
    for (final (close, count) in room.closest) {
      if (close.mediaKey == item.mediaKey) {
        return '$count of ${room.counted} want this';
      }
    }
    return null;
  }

  Future<void> _openMatch(MediaItem item, {String? kicker}) async {
    final room = _room!;
    final wanted = _wanted(item);
    final closest = room.isGroup && room.matchedBy(item.mediaKey) == null;
    final details = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => TogetherMatchSheet(
          item: item,
          kicker: kicker ?? (closest ? 'CLOSEST PICK' : "TONIGHT'S PICK"),
          wanted: wanted),
    );
    if (details == true && mounted) {
      await context.push('/movie/${item.id}', extra: item);
    }
  }

  Future<void> _openMatches() => _duringSheet(_showMatches);

  /// The list. All it showed counts as seen, also what came while it was open.
  Future<void> _showMatches() async {
    final room = _room!;
    room.sawMatches(room.matches);
    final item = await showModalBottomSheet<MediaItem>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) {
        _list = context;
        return TogetherMatchesSheet(room: room);
      },
    );
    _list = null;
    room.stopAsking();
    if (!mounted || !identical(room, _room)) return;
    room.sawMatches(room.matches);
    if (item != null) await _openMatch(item);
  }

  // ─── Screens ─────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    // Loads the watched list before a room is made or joined, without
    // rebuilding the screen when it changes.
    ref.watch(watchedVaultProvider.select((_) => null));
    // Reading the route rebuilds this screen when it comes back to the top.
    ModalRoute.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => _showNextMatch());
    // As the Join button, an invite waits for the watched list.
    if (ref.watch(inviteProvider) != null &&
        !ref.watch(isWatchedLoadingProvider)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openInvite());
    }
    return PopScope(
      canPop: !_inRoom,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _askToLeave();
      },
      child: Scaffold(body: _body()),
    );
  }

  Widget _body() {
    final room = _room;
    if (room == null) return _page(_lobby());
    // The creator's own, while its last word leaves.
    if (room.ended && room.isHost) {
      return _page(const StateMessage(
        title: 'Ending the room',
        message: 'One moment.',
      ));
    }
    if (room.ended) {
      final found = room.matches.length;
      return _page(Semantics(
        liveRegion: true,
        child: StateMessage(
          title: 'Room ended',
          message: [
            'The creator ended the room.',
            if (found > 0) 'You matched on $found.',
          ].join(' '),
          actionLabel: found > 0 ? 'See matches' : 'Back to lobby',
          onAction: found > 0 ? _openMatches : _leaveRoom,
        ),
      ));
    }
    if (room.codeTaken) {
      final past = HiveService.getPastMatches().isNotEmpty;
      return _page(StateMessage(
        title: 'Code ${room.code} is in use',
        message: 'Another room has this code now. Yours is still saved, so you '
            'can try again later.',
        actionLabel: past ? 'Past matches' : 'Back to lobby',
        onAction: past ? _openPastMatches : _leaveRoom,
      ));
    }
    if (room.isFull) {
      return _page(StateMessage(
        title: 'Room is full (${room.size}/${room.size})',
        message: 'This room is for ${room.size} and every place is taken.',
        actionLabel: 'Back to lobby',
        onAction: _leaveRoom,
      ));
    }
    if (_notFound) {
      return _page(StateMessage(
        title: room.connected ? 'No room found' : 'Could not connect',
        message: room.connected
            ? 'Nobody is in room ${room.code} right now. Check the code, or ask '
                'your friend to open Pickd.'
            : 'Check your connection and try again.',
        actionLabel: 'Try again',
        onAction: _leaveRoom,
      ));
    }
    if (!room.hasDeck && room.buildFailed) {
      return _page(StateMessage(
        title: 'Films did not load',
        message: 'Check your connection and try again.',
        actionLabel: 'Try again',
        onAction: room.retry,
      ));
    }
    if (room.atEnd && room.cards.isEmpty) {
      return _page(StateMessage(
        title: 'No films to show',
        message: 'Nothing new fits these choices. Try a room with others.',
        actionLabel: 'Back to lobby',
        onAction: _leaveRoom,
      ));
    }
    if (room.isHost && !room.hasPartner) return _page(_waiting(room));
    if (!room.hasDeck) {
      return _page(room.hostHere
          ? const StateMessage(
              title: 'Getting your films ready',
              message: 'You are in. This takes a few seconds.',
            )
          : StateMessage(
              title: 'Looking for the room',
              message: 'Joining room ${room.code}.',
            ));
    }
    return MediaDeck(
      header: _deckHeader(room),
      items: room.cards,
      startIndex: room.cards.length - room.left,
      likeWording: true,
      hint: 'Swipe right to like, left to skip. Tap for details.',
      onSwipe: (item, direction) =>
          room.swipe(item, liked: direction == CardSwiperDirection.right),
      onUndo: (item, _) => room.undo(item),
      end: _deckEnd(room),
    );
  }

  Widget _deckEnd(TogetherRoomSession room) {
    if (room.buildFailed) {
      return StateMessage(
        title: 'Could not get more films',
        message: 'Check your connection and try again.',
        actionLabel: 'Try again',
        onAction: room.retry,
      );
    }
    if (!room.atEnd) {
      return StateMessage(
        title: 'Getting more films',
        // Our own connection first, as in the header.
        message: !room.connected
            ? 'Reconnecting. They arrive when you are back online.'
            : room.partnerHere || room.isHost
                ? 'Hang on a moment.'
                : "They come from ${room.isGroup ? "the creator's" : "your friend's"} "
                    'phone, which is away.',
      );
    }
    final found = room.matches.length;
    final near = found == 0 && room.closest.isNotEmpty;
    final (others, more) = _others(room);
    final result = found > 0
        ? 'You matched on $found.'
        : near
            ? 'Nothing everyone likes yet. See what most of you want.'
            : more
                ? 'No match yet.'
                : room.others.allDone
                    ? 'No match. A new room with other choices may find one.'
                    : 'No match so far.';
    // While more may come, leaving is not what to offer. Back still leaves.
    final action = found > 0
        ? 'See matches'
        : near
            ? 'See closest picks'
            : more
                ? null
                : 'Leave room';
    return Semantics(
      liveRegion: true,
      child: StateMessage(
        title: 'No more films',
        message: [result, if (others != null) others].join(' '),
        actionLabel: action,
        onAction: found > 0 || near ? _openMatches : _askToLeave,
      ),
    );
  }

  /// After the last card: what to say of the others, and whether matches may
  /// still come. Nothing is said of a phone that does not tell.
  (String?, bool) _others(TogetherRoomSession room) {
    // Without a connection nothing is known.
    if (!room.connected) return (null, false);
    if (!room.isHost && !room.hostHere && room.isGroup) {
      return ('The creator is out of the room.', false);
    }
    final (:swiping, :away, :allDone) = room.others;
    if (swiping > 0) {
      final who = !room.isGroup
          ? 'Your friend is'
          : swiping == 1
              ? 'A friend is'
              : '$swiping friends are';
      return ('$who still swiping. Matches may still come.', true);
    }
    if (away > 0) {
      final who = room.isGroup ? 'Someone' : 'Your friend';
      return (
        '$who is out of the room. Matches may still come when they are back.',
        true
      );
    }
    if (allDone) {
      return (
        room.isGroup ? 'Everyone here has finished.' : 'You have both finished.',
        false
      );
    }
    if (!room.isGroup && !room.partnerHere) {
      return ('Your friend is out of the room.', false);
    }
    return (null, false);
  }

  Widget _backButton() {
    final label = _inRoom ? 'Leave room' : 'Back';
    return Semantics(
      button: true,
      label: label,
      onTap: _back,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: BouncyTap(
          onTap: _back,
          child: const CinemaSurface(
            radius: AppTheme.radiusSmall,
            child: SizedBox(
              width: 46,
              height: 46,
              child: Icon(LucideIcons.chevronLeft, size: 20),
            ),
          ),
        ),
      ),
    );
  }

  /// Every state but the deck: a title row above [child].
  Widget _page(Widget child) {
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppTheme.gutter, 8, AppTheme.gutter, 6),
            child: Row(
              children: [
                _backButton(),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('Pick together', style: AppTheme.title(30)),
                ),
              ],
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }

  Widget _lobby() {
    // A watched list still loading would let watched titles into the deck.
    final ready = !ref.watch(isWatchedLoadingProvider);
    final saved = _saved;
    final outlined = OutlinedButton.styleFrom(
      foregroundColor: AppTheme.textPrimary,
      minimumSize: const Size(64, 48),
      side: const BorderSide(color: AppTheme.lineStrong),
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
          child: SlidingSegmentedPill<bool>(
            items: const [(false, 'Create'), (true, 'Join')],
            selected: _joining,
            onSelected: (v) => setState(() => _joining = v),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(AppTheme.gutter),
            children: [
              if (saved != null) ...[
                OutlinedButton.icon(
                  style: outlined,
                  onPressed: ready ? () => _resume(saved) : null,
                  icon: const Icon(LucideIcons.doorOpen, size: 16),
                  label: Text('Back to room ${saved.code}'),
                ),
                TextButton(
                  onPressed: () => _endSaved(saved),
                  child: const Text('End room'),
                ),
                const SizedBox(height: 8),
              ],
              if (HiveService.getPastMatches().isNotEmpty) ...[
                OutlinedButton.icon(
                  style: outlined,
                  onPressed: _openPastMatches,
                  icon: const Icon(LucideIcons.history, size: 16),
                  label: const Text('Past matches'),
                ),
                const SizedBox(height: 16),
              ],
              ...(_joining ? _joinForm(ready) : _createForm()),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
              AppTheme.gutter, 8, AppTheme.gutter, 16),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: !ready
                  ? null
                  : _joining
                      ? _join
                      : _create,
              child: Text(_joining ? 'Join room' : 'Create room'),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _createForm() {
    Widget kicker(String text) => Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 8),
          child: Text(text, style: AppTheme.kicker()),
        );
    return [
      Text(
        _size == 2
            ? 'Two phones, one deck. When you both like a title, that is the pick.'
            : 'One deck for everyone. When everyone likes a title, that is the '
                'pick.',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
      kicker('PEOPLE'),
      SlidingSegmentedPill<int>(
        items: [for (var n = 2; n <= kMaxRoomSize; n++) (n, '$n')],
        selected: _size,
        onSelected: (v) => setState(() => _size = v),
      ),
      kicker('SHOW'),
      SlidingSegmentedPill<MediaFilter>(
        items: const [
          (MediaFilter.both, 'All'),
          (MediaFilter.moviesOnly, 'Movies'),
          (MediaFilter.tvOnly, 'TV'),
        ],
        selected: _filter,
        onSelected: (v) => setState(() => _filter = v),
      ),
      kicker('WATCHABLE TONIGHT'),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          FilterChip(
            label: const Text('~90 min or less'),
            selected: _shortOnly,
            onSelected: (v) => setState(() => _shortOnly = v),
          ),
          if (_providers.isNotEmpty)
            FilterChip(
              label: Text('My services (${_providers.length})'),
              selected: _myServices,
              onSelected: (v) => setState(() => _myServices = v),
            ),
        ],
      ),
      const SizedBox(height: 6),
      Text(
        'Follows your country ($_region), also for your '
        '${_size == 2 ? 'friend' : 'friends'}.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      kicker('MOOD'),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final genre in kGenres)
            FilterChip(
              label: Text(genre.label),
              selected: _moods.contains('${genre.id}'),
              onSelected: (v) => setState(() =>
                  v ? _moods.add('${genre.id}') : _moods.remove('${genre.id}')),
            ),
        ],
      ),
    ];
  }

  List<Widget> _joinForm(bool ready) {
    return [
      Text(
        'Type the code from your friend.',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _code,
        textCapitalization: TextCapitalization.characters,
        autocorrect: false,
        textAlign: TextAlign.center,
        style: AppTheme.title(40),
        inputFormatters: [LengthLimitingTextInputFormatter(kRoomCodeLength)],
        decoration: InputDecoration(
          labelText: 'Room code',
          errorText: _codeError,
          errorMaxLines: 2,
        ),
        onSubmitted: ready ? (_) => _join() : null,
      ),
    ];
  }

  Widget _waiting(TogetherRoomSession room) {
    final body = Theme.of(context).textTheme.bodyMedium;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppTheme.gutter),
        child: Column(
          children: [
            CinemaSurface(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
              child: Column(
                children: [
                  Text('ROOM CODE', style: AppTheme.kicker()),
                  const SizedBox(height: 8),
                  Text(
                    room.code,
                    semanticsLabel:
                        'Room code ${room.code.split('').join(' ')}',
                    style: AppTheme.title(72, color: AppTheme.pick),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () async {
                await Clipboard.setData(
                    ClipboardData(text: inviteText(room.code)));
                if (mounted) {
                  showCustomSnackBar(context,
                      message: 'Invite copied', isSuccess: true);
                }
              },
              icon: const Icon(LucideIcons.copy, size: 16),
              label: const Text('Copy invite'),
            ),
            InviteQr(room.code),
            const SizedBox(height: 24),
            Semantics(
              liveRegion: true,
              child: Column(
                children: [
                  Text(
                    !room.connected
                        ? 'Connecting…'
                        : room.isGroup
                            ? 'Waiting for friends…'
                            : 'Waiting for friend…',
                    textAlign: TextAlign.center,
                    style: AppTheme.title(30),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    [
                      if (room.isGroup) 'Room for ${room.size}.',
                      room.hasDeck
                          ? 'Your films are ready.'
                          : 'Getting your films ready.',
                    ].join(' '),
                    textAlign: TextAlign.center,
                    style: body,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(room.label, textAlign: TextAlign.center, style: body),
          ],
        ),
      ),
    );
  }

  (String, Color) _groupStatus(TogetherRoomSession room) {
    if (!room.isHost && !room.hostHere) {
      return ('Creator away', AppTheme.love);
    }
    return (
      '${room.here} of ${room.size} in room',
      room.here > 1 ? AppTheme.pick : AppTheme.textMuted,
    );
  }

  Widget _deckHeader(TogetherRoomSession room) {
    // Our own connection first: without it we cannot know about the friend.
    final (status, color) = !room.connected
        ? ('Reconnecting…', AppTheme.textMuted)
        : room.isGroup
            ? _groupStatus(room)
            : room.partnerHere
                ? ('2 in room', AppTheme.pick)
                : room.hasPartner
                    ? ('Partner disconnected', AppTheme.love)
                    : ('Waiting for friend…', AppTheme.textMuted);
    final count = room.matches.length;
    // Large text leaves no room for the status between the two buttons: it
    // gets a line of its own under them.
    final tight = MediaQuery.sizeOf(context).width /
            MediaQuery.textScalerOf(context).scale(1) <
        320;
    final code = Text('ROOM ${room.code}', style: AppTheme.kicker());
    final line = Row(
      children: [
        Icon(Icons.circle, size: 8, color: color),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            status,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.text(13, weight: 600),
          ),
        ),
      ],
    );
    final matches = BouncyTap(
      onTap: _openMatches,
      child: CinemaSurface(
        radius: 24,
        borderColor: count > 0 ? AppTheme.pick : AppTheme.line,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: SizedBox(
          height: 46,
          child: Center(
            widthFactor: 1,
            child:
                Text('Matches ($count)', style: AppTheme.text(13, weight: 700)),
          ),
        ),
      ),
    );
    final header = Padding(
      padding:
          const EdgeInsets.fromLTRB(AppTheme.gutter, 8, AppTheme.gutter, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _backButton(),
              const SizedBox(width: 10),
              Expanded(
                child: tight
                    ? FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: code,
                      )
                    : Semantics(
                        liveRegion: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [code, const SizedBox(height: 2), line],
                        ),
                      ),
              ),
              const SizedBox(width: 8),
              matches,
            ],
          ),
          if (tight) ...[
            const SizedBox(height: 4),
            Semantics(liveRegion: true, child: line),
          ],
        ],
      ),
    );
    // Very large text would push the film and the buttons off a small phone.
    return MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: header);
  }
}
