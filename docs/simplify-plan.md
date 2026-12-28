# Make Pickd simpler: plan

Agreed idea: fewer tabs, one place for every filter, no unused code. Light mode comes after. Nothing here is built yet. It comes after beta 5 (groups and four small fixes).

## What changes for the user

| Now | After |
|---|---|
| 5 tabs: Discover, Search, Watchlist, Gems, Profile | 4 tabs: Discover, Search, Watchlist, Profile |
| Hidden gems is its own deck: right to save, left to skip | "Hidden gems" is a switch in the filter panel, with all of Discover's swipes |
| Discover's bar: All/Movies/TV, mood, Pick together | One filter button that names the current choice, and Pick together |
| "Include films from 1990 and older" is in Profile | It is in the filter panel with the other choices |

Kept as they are: swiping, Search, Watchlist and Watched, details, trailers, Pick Together, swipe history, Top 3, accounts, updates.

Cost to accept: changing Movies/TV takes two taps instead of one. The filter button must always show what is active, so nobody wonders where their films went.

## Steps

### 1. One filter panel
- Extend `MoodSheet` (`lib/features/swipe/screens/mood_sheet.dart`). It already has mood, country, streaming services and ~90 minutes. Add All/Movies/TV, Hidden gems and older films. Rename the panel to "Filters".
- Order: Show, Hidden gems, Mood, Watchable tonight, Older films. It must open at a comfortable height and scroll as one list, not a list inside a list.
- Apply reloads the deck once, and only if something changed.
- The button on Discover shows the choice, for example `Movies · Comedy +1` or `Hidden gems · Drama`. Check it at 360 to 460 wide and 1.0x and 1.3x text, with real fonts.
- Keep a visible way back to the normal deck when Hidden gems is on.

### 2. Hidden gems inside Discover
- `SwipeDeckNotifier.loadDeck` and `loadMore` already take `gemsMode`. Make it part of `SwipeDeckState`, so paging, undo, retry and account changes keep the mode.
- The saved offline deck's key must include the mode, or gems could show up in the normal deck.
- Films already swiped stay hidden in both modes, as now.
- Remove the Gems tab, `GemsScreen`, `/gems` and `gemsRefreshProvider`. Move its tests to the new place instead of deleting them. Any old link to `/gems` goes to Discover.
- Decide by test, not by guess: gems with Movies or TV chosen, which the old screen did not offer, must not give an empty deck too often. If it does, say so in the empty message.
- Swipes in gems will now count towards the guest sign-up prompt, as Discover's do.

### 3. Remove what is unused
- Use the list from the lag investigation: dead code, packages and images, each with proof that nothing uses it.
- One commit per group, so any of them can be undone. Compare the app's size before and after.
- Correct "How Pickd works", `docs/ARCHITECTURE.md` and other docs that describe removed parts.

### 4. Light mode (later, its own plan)
- A Dark, Light or Match phone setting in Profile. Dark stays the default.
- It needs a designed light palette first: `AppTheme` colours are constants used about 350 times in 33 files, and the look was agreed as a dark cinema.
- Show the user pictures of 3 or 4 main screens in light before any building.

## Who does what

Use the session that already knows the code. Start a new one only where none does.

| Work | Session | Why | Model |
|---|---|---|---|
| Steps 1 and 2 | `pick-together-screens` | Rebuilt and measured Discover's bar, knows the deck and the lobby's filters | Sonnet |
| Lag fixes and step 3 | `pickd-lag-hunt` | Finds the causes and the unused code | Opus to investigate, Sonnet to fix |
| Trailer fixes | `trailer-fullscreen` | Working on that screen now | Sonnet |
| Test builds | `pickd-sentry` | Built and signed beta 3 | Sonnet |
| Light mode | New session | No session has worked on themes | Opus for the design, Sonnet to build |

- Steps 1, 2 and 3 touch the same files, so they run one after another, never at the same time.
- If a session's history has grown so long that it costs more than a fresh start, begin a new one with a full brief instead.
- The planning session checks every step before it is merged into `dev`. `main` still needs the user's own yes.

## Done when
- Four tabs, one filter panel, and no way to lose track of the active filters.
- Every feature above still works, with tests, and the analyzer shows only the known `anonKey` note.
- The user has tried it on their phone.
