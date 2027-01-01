# Item 10 design: leave for now, or end the room

Against `together_room_service.dart` and `together_screen.dart` on `release/beta-7`. Not built. For review.

## What the creator's phone saves

One record, key `hostRoom` in `appPrefs` (sign-out and account deletion clear it, which ends the room). Only the creator writes it. Guests keep `lastRoomProgress` as today.

| Saved | From |
|---|---|
| `code`, `peerId`, `size`, `label`, choices, `savedAt` | set at creation, `savedAt` on every write |
| cards (`cardToJson`, full overview), `_end`, next page | `_build` |
| `_seats`, and each seat's version from its `hello` | `_onHello` |
| own swipes, skips too (`_swipedCards`), `_seenMatches` | `swipe`, `undo`, `sawMatches` |
| every seat's likes (`_tally.likesOf`, or `partnerLikes` for two) | `_applyState` |
| matches in order, with group counts (`_tracker` or `_tally.matches`) | whenever they grow |
| `_rev` | `_sendState` itself, repeats included: the repeat timer calls it without `_changed()`, and a saved value that lags would be ignored by guests when the clock is set back |

Two records, so that a swipe does not encode 100 films on the phone:

- `hostRoomCards`: code, `peerId` and the cards. Written only when the deck grows, before `_sendDeck`.
- `hostRoom`: everything else, a few KB. Written from `_changed()` (host only, not awaited) and for `_rev` from `_sendState`.

A room is resumed only when code and `peerId` are the same in both. A write lost to a force-stop costs at most the last swipe. The page is a variable inside `roomDeckBuilder`, so the builder gets a starting page and reports the next one. Item 8 will add the last decision and its number.

## Starting again

Pick Together's first screen shows **Back to room ABCD** while the record is under 24 hours old (counted from `savedAt`; a time in the future also counts as fresh). Creating a new room replaces it. **End room** deletes it.

A third constructor, `TogetherRoomSession.resume(record)`:

- same `code` and `peerId`, `_newCode = false`, so `_onPresence` can never pick another code or clear the seats;
- restores everything above; `_swiped` is worked out as `_restoreProgress` does; tracker or tally is filled and `_settleGroup()` run; `_unsent = true`, so the films go once;
- **sends nothing until the first presence**. The gate is in `_send`, as a swipe, a guest's hello or a build send too, not only `_onStatus`. If another room holds the code, a guest just joining it has no `_partnerId` yet and would take our deck;
- `start()` does not call `_build()` for a resumed room that has films, unless few are left and `_end` is false (`_maybeBuild`).

**Code taken:** if that first presence holds a `host` with another ID, close, delete nothing, and say "Code ABCD is in use by another room", with a way to Past matches. The record stays until it expires, so a later try can work.

Not saved, and why:

| Field | After the return |
|---|---|
| `_done` | empty: the end screen says nothing of a guest until its state arrives |
| `_told` | null: the first state after presence computes it |
| `_stopped` | empty: everyone counts again, and `_watchSeats` starts the 30 s wait for the absent |
| `_lefts` | empty: filled by the guests' states; until then only the creator's own cards ask for more |
| `_partnerRev`, tally revs | 0: the guests' next states are accepted |

## What goes to guests, in order

1. `track` as host (presence: guests drop "Creator away" or "Partner disconnected").
2. First presence received, no other host: `hello`, then `deck` (seats, cards, `end`, and for groups every seat's likes), then `state` (likes, matches, `left`, `rev`, group results). Deck before state, as `_build` does, so matches always have their cards.
3. Guests answer a hello with their state (a room of two also with a hello, which brings the deck again, as today). That returns the likes they gave while the creator was away.

`_rev` is restored, so `max(now, _rev + 1)` stays above what guests have seen even with a clock set back.

## A beta 6 guest

Leave for now: sees "Partner disconnected" (two) or "Creator away" (group), as today, and carries on when the creator returns, because the ID is the same. If it restarted its app meanwhile, it restores its own progress by host ID. Nothing new is asked of it.

End room: it does not get the message and sees the same as today's Leave, with its matches still listed.

## The end message

New broadcast event `end`, body `{peerId}`. The creator awaits the send, then closes and deletes the record. A new guest acts only when `peerId == _partnerId`: it closes its channel and shows "The creator ended the room" above its matches until it leaves. A guest still without films ignores it.

**End from the first screen** (a saved room, not open): nothing is connected, so the app opens the channel as host, waits for presence, sends `end` if no other room holds the code, and closes; with no connection the record is only deleted, and guests see what they see today. **A new room replacing a saved one** sends nothing: its guests keep "away" until they leave, and the dialog on Create says the saved room will be gone.

**The ended state on a guest** overrides what a closed channel would otherwise show: the header says "Room ended", not "Reconnecting…"; the deck is replaced by the message and the matches; Back leaves without the dialog that promises "You can come back with the same code". `connected`, `_deckEnd` and `_askToLeave` all check it first.

Old phones are safe: `SupabaseRoomChannel` subscribes only to the events in `_events` (`hello`, `deck`, `state`), so `end` never reaches them; `_onMessage` would also drop an unknown event. A lost `end` leaves the guest as today ("creator away"). No repeat, since the creator has left the channel.

## The dialog

Creator: **Leave for now** / **End room for everyone** / Cancel. Also from the waiting screen. A guest's Leave is unchanged.

## What could break rooms that work today

- **Holding sends** must apply to a resumed host only. A new host keeps today's path, code check included.
- **Saving in `_changed()`** must never throw into the room. A damaged record is ignored and dropped, never blocking Create.
- **Restoring partly** is worse than not at all: without the likes, a restarted group guest gets empty ones and loses its own. A record that fails to parse is not resumed.
- **A changed card order** would move a running guest's place. Cards are restored in order and only appended.
- **`end` from the wrong phone** must be ignored, or a stranger with the code could close a room.
- **`roomDeckBuilder`** changes shape, and with it its tests.
- Existing limit, unchanged: while the creator is away, a new room may take the code.

## Tests (fake channel)

- Return after dispose: same code and ID, deck in order, own place, skips not shown again, matches not announced as new.
- A running guest and a restarted guest, two and group, each: likes given while away count; no seat is lost; a third phone is still told the room is full.
- Beta 6 guest (no `v`, no `end`): carries on after a return; unaffected by `end`.
- Code taken: nothing sent to the other room's guests, no new code, record kept.
- `rev` with the saved value ahead of the clock.
- 24 hours: offered at 23, gone at 25, offered when `savedAt` is in the future.
- `end`: from the creator, from a stranger, lost.
- The deck builder resumes at the saved page.
- A damaged record: Create still works.
