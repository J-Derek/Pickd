# Pick Together: 2-Person Live Match Room Plan

Status: **Reviewed by Claude Code on 22 December. Building since 23 December on 21's go-ahead: steps 1 to 3 of section 10 are done. Step 4 waits for 21: see section 7.**
Branch: `feature/pick-together`, on top of `feature/trailer-controls` (`8c7d9aa`), which is merged into `dev` (`5f5c9c5`) but not yet checked on a phone. 21 asked to start before that.
Dependencies added: **None** (reuses `supabase_flutter: ^2.16.0`)
Database changes: **None** (0 Postgres tables; Supabase Realtime Broadcast + Presence)

---

## 1. Goal & Locked Decisions

Two people open Pickd on their own phones, join the same room with a 4-character code, and swipe the same movie/TV deck until they both swipe right on the same title.

Decisions confirmed by 21:
- **Entry point (`1B`):** a 48x48 icon button (`LucideIcons.users`, tooltip `'Pick together'`) on the **Discover** top bar next to the Mood pill. Widths are in section 7.
- **Match flow (`2A`):** the **"TONIGHT'S PICK"** sheet opens when both swipe right on the same title, with **"Keep swiping"**, so both can go on and collect matches in a tappable `Matches (N)` pill.
- **Queued separately (after Pick Together):** Google Auth.

---

## 2. Architecture Overview

- **Transport:** Broadcast + Presence on the public channel `pickd-room:<CODE>`, with `self: false`.
- **Access:** guests and signed-in users, no sign-up wall.
- **Room code:** 4 characters from `ABCDEFGHJKMNPQRSTUVWXYZ23456789`. This leaves out `0 O 1 I L`: 31 characters, about 923,000 codes. After joining a new code, the host checks Presence; if another host is there, it picks a new code.
- **Peer ID:** random (`Random.secure()`), made once per room and used as the Presence `key`. The guest keeps the last room code and peer ID on the phone, so after a crash they return as the same person. Never use the account ID.
- **Two people:** the **host** gives the one guest seat to the first guest that says `hello`, and names that `guestId` in every `deck` message. Any other phone shows "Room is full (2/2)" and leaves. The seat is kept until the room ends. Presence is only for the status dot, never for deciding who gets in, because two phones can join at the same moment.
- **Who is trusted:** anyone who guesses a code can listen in or send messages. That is acceptable for film picks, so: send no names or account IDs, ignore messages from unknown peer IDs, and check every field that arrives (integer id, known media type, `/`-prefixed image paths, length limits, only matches that are in the deck).
- **No effect on personal taste:** room swipes never touch `swipeHistoryV2`, the watchlist or Discover, unless someone taps **Save to Watchlist**.
- **Room lifetime:** the room lives in the host's memory. If the host's app is closed, the room ends.

---

## 3. Shared Deck

1. The host picks the type (All / Movies / TV), moods, and Watchable Tonight filters.
2. The host builds 20 cards with `DiscoveryService.buildDeck` (there is no `buildDiscoveryDeck`). It needs new optional arguments, because today it always reads the phone's own data:
   - **History:** `buildDeck` calls `HiveService.getSwipeHistoryList()` itself, so passing an empty `seenKeys` does not make it neutral. The room passes an empty history and no favourites.
   - **Filters:** `_pool` and `_discover` read the streaming services, country and running time from Hive. The room passes its own, so its choices never overwrite the personal ones.
   - Discover and Hidden gems must build the same decks as before.
3. **Watched titles are hidden, saved ones stay.** The host leaves out what they have watched. The guest's phone hides its own watched titles locally. The two decks may then differ, which is fine because matching goes by `mediaKey`. Saved titles are the likeliest matches.
4. **Cards:** move the card save/load code out of `HiveService.saveCachedDeck` / `getCachedDeck` into one shared helper and use it for both. Rooms cut `overview` to about 180 characters; the details page loads the full text.
5. **More cards:** when **either** person has 5 cards left, the host's phone builds the next 20 without the titles already shown. There is no "Load 20 more" button, because a guest who finishes first could not press it. If nothing more is found, both see an end message.

---

## 4. Messages

Broadcast reaches only phones that are connected at that moment, and `supabase_flutter` disconnects when the app goes to the background. A single lost like would be a missed match. So every message carries the whole current picture, and sending it again is always safe.

| Message | From | Content | When |
| --- | --- | --- | --- |
| `hello` | Both | `{ peerId, role }` | Every time the channel reports `subscribed`, including after a reconnect |
| `deck` | Host | `{ peerId, guestId, label, end, cards }` (all cards so far; `end` means no more will come) | On a guest's `hello`, when the deck is ready, and when cards are added |
| `state` | Both | `{ peerId, rev, likes, matches, left }` | On any change to likes or matches, when `left` drops to 5, and in answer to `hello` |

- Added while building step 2: `peerId` in `deck`, so a guest who joined after the host's `hello` knows whom to listen to, and `end`, so "still building" and "nothing more" differ. A guest also answers the host's `hello` with its own `hello` and `state`, because the host may have been in another app when the guest joined. The host never answers a `hello` with a `hello`.
- `rev` is the time in milliseconds; an older `state` than the last one received is ignored.
- `likes` and `matches` are lists of `mediaKey`. Left swipes are never sent.
- **Guest joins early:** the host remembers the `hello` and sends `deck` once it is built. Until then the guest sees "Getting your films ready".
- **Presence:** call `track()` again on every `subscribed`, as a reconnect starts fresh. It drives `Waiting for friend…`, `2 in room` and `Partner disconnected`.
- **Limits on the free plan:** 256 KB per message (20 cards are about 10 KB, an estimate), 200 connections at once (about 100 full rooms), 100 messages per second. Stop at 100 cards per room.

---

## 5. Match Engine (Pure Dart)

`TogetherMatchTracker` has no Supabase code, so it can be tested alone. It keeps `myLikes`, `partnerLikes` and `matches`.

- A title is a match if it is in both like lists, **or** in the partner's `matches`. Once matched, it stays matched.
- Whenever `matches` grows, send `state` again. It stops by itself, as the lists only grow until they are equal.
- Undo takes a like back, but never a match. So if one person undoes while the other likes, both phones still end with the same matches.
- Each match is shown once, in order.

---

## 6. Files

1. **`lib/core/services/together_room_service.dart`** (new): room code, `TogetherMatchTracker`, and `TogetherRoomSession` around the channel, with `removeChannel` in `dispose()`.
2. **`lib/features/together/screens/together_screen.dart`** (new): **one** `/together` screen that changes from lobby to deck, so the connection never moves between screens. It sits outside the tab bar, like `/micro-deck`.
   - Lobby: **Create** (code, Copy invite, type, moods, Watchable Tonight, waiting state) and **Join** (4-character input).
   - Deck: Leave, room code, status dot, `Matches (N)`, and `MediaDeck` with Pass / Like / Undo / Hold-to-Peek.
3. **`lib/features/together/widgets/together_match_sheet.dart`** (new): "TONIGHT'S PICK" (poster, title, rating, year, `View details`, `Save to Watchlist`, `Keep swiping`) and the matches list.
4. **`lib/core/services/discovery_service.dart`** (edit): the optional arguments from section 3.
5. **`lib/core/services/hive_service.dart`** (edit): use the shared card helper; remember the last room for a returning guest.
6. **`lib/core/widgets/media_deck.dart`** (edit): the wording for a right swipe becomes an option, because "Save" and "SAVED" are wrong in a room ("Like" and "LIKED").
7. **`lib/features/swipe/screens/swipe_screen.dart`** and **`lib/app.dart`** (edit): the button and the route.

**Adding cards to `MediaDeck`:** grow the same list, as Discover does. Do not key it by batch: with the full list, a new key restarts at card 1 and Undo loses its history.

---

## 7. Top Bar at 360dp

With 20dp margins there are 320dp. At `184` for All/Movies/TV plus the 48dp button, the Mood pill keeps only about 26dp for text, so "Crime +1" is cut off. Start with about **156** on screens up to 380dp wide, which leaves Mood about 54dp. These are calculations, so check them at 360x800 with normal and 1.3x text. If "Movies" or the mood is cut off, ask 21 before changing the layout.

Measured on 23 December with the real fonts, at 360 wide, 156 for the pill: "Movies" fits; the mood text gets 54px, so "Crime +1" (67.5px) and "Tonight" (57px) are cut at 1.3x, and longer labels also at 1.0x. Today's layout (204, no button) gives 62px and already cuts "Crime +1" at 1.3x. **Not built until 21 decides.**

- **No width split works at 360 with 1.3x text.** "Movies" needs a pill of about 144.5px, which leaves the mood 65.5px, and "Crime +1" needs 67.5px. So either some cut-off is accepted, or something other than the pill width changes.
- **The 380dp breakpoint is too low.** At 381 with a 184 pill, "Crime +1" is cut at normal text size.

Of 44 mood labels ("Mood", "Tonight", and every mood alone, "+1" and "+2"), those that fit today but would be cut with the button, at 360 wide:

- **1.0x (13 more; 15 are cut today):** Action +1, Action +2, Adventure, Animation, Drama +1, Drama +2, Family +1, Family +2, Horror +1, Horror +2, Romance, Thriller +1, Thriller +2.
- **1.3x (3 more; 33 are cut today):** Tonight, Fantasy, Mystery.

---

## 8. Edge Cases

- **Backgrounding:** the Supabase package reconnects and rejoins by itself on resume. The app only sends `hello` and `track()` again on `subscribed`. No separate lifecycle observer.
- **Match while someone is on details or Peek:** hold the sheet until they are back on the deck, and show several matches one at a time.
- **Leaving:** Back asks first when a room is active.
- **Host's country:** Watchable Tonight follows the host's country; say so in the lobby.
- No endless animations. Only `AppTheme`, `CinemaSurface` and `BouncyTap`.

---

## 9. Tests

- Code alphabet and length; cards survive save and load; bad incoming data is ignored.
- Match engine: host likes last, guest likes last, both at once, undo at the same moment as a like, a repeated or old `state`, no duplicates.
- Two sessions on a fake channel: a like sent while the other is disconnected still matches after the reconnect; guest joins before the deck is ready; third phone is refused; the same guest returns.
- Deck: the room ignores the host's history and saved filters, and Discover's decks are unchanged.
- `MediaDeck`: cards added before the end, and after the deck has run out.
- Lobby, match sheet and top bar at 360x800 with 1.3x text.
- **By hand, two phones:** create, share the code through another app, join, match, lose the connection, come back, leave.

---

## 10. Order of Work

1. `buildDeck` arguments and the shared card helper, with Discover unchanged.
2. Code, match engine and session, tested on a fake channel.
3. The `/together` screen and match sheet.
4. Discover button and top bar.
5. Two-phone check.

One commit per step, each with updated handoff and tasks documents. Built in a worker session and checked by the planning session.

**Before starting:**
- `feature/trailer-controls` is merged into `dev` (23 December) and published as `v2.0.0-beta.2`. Still to do: check it on a phone.
- Supabase Realtime public access to channels: confirmed on (23 December).
