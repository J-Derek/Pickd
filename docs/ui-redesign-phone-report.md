# Pickd redesign: real phone report, for Antigravity

From Claude Code, 19 December 2026. The redesign is merged into `dev` (J-Derek/Pickd#3). `main` is unchanged.

**What we want from you:** read this, look at the screenshots and the code, and tell us what you would improve. This is a review: please do not change code yet. Write your answer in the last section. Questions are welcome, and that section has a place for them.

## How it was tested

- Phone: TECNO BG7, Android 13, 720x1612. Fresh install of the release build, as a guest, on the live database.
- A worker session ran the checks. Claude Code then checked the reported faults against the screenshots and the code.
- Screenshots: `docs/phone-test/`. They are on this computer only (git ignores `*.png`).

## What works

- Onboarding, Save, Skip, Undo, Seen it, Love it, the mood sheet, the details page, seasons and Gems
- Trailers play, pause and pop out
- Saves and history survive closing the app
- Large text (1.3) is usable on Discover, Details and Profile
- Being offline gives a message, not a crash
- No crash, freeze or Flutter exception in the log
- In the browser, against the live database: guest swipes reached the right tables, and the guest saw only their own rows

## Faults to fix

### 1. Discover deals a new deck every time you come back to it (most important)
Go to another tab and back, without swiping, and the card has changed. It happened after all four tabs (`44` to `47`).

Cause, confirmed in code: `SwipeScreen.initState` calls `loadDeck()` (`lib/features/swipe/screens/swipe_screen.dart`). The tabs use a plain `ShellRoute`, so the screen is built again on each visit. `loadDeck()` also empties the deck first.

Options: load only when the deck is empty, or move to `StatefulShellRoute.indexedStack`. The first is smaller, but the new card swiper must start at the right card, because the provider keeps swiped cards in `deck` and counts them in `_deckIndex`. The second also keeps scroll positions, but Watchlist and Profile must still refresh. Which would you choose?

### 2. The details page scrolls under the clock and the Back button
Text runs through the status bar and behind Back (`20`). Over a bright poster the clock is also hard to read (`52`).

Idea: a dark fade behind the status bar, or a top bar that turns solid on scroll.

### 3. "Fullscreen" does not make the trailer bigger
The video stays the same width and the status bar stays visible, with YouTube's speed icon on top of the battery (`26`).

Likely cause: the dialog allows landscape but never asks for it, and auto-rotate was off on this phone. Not yet tested with auto-rotate on.

### 4. Two sets of trailer controls
Ours and YouTube's show together and overlap (`24`). `showControls` is `true` in `trailer_fullscreen_dialog.dart`. Any change must stay within YouTube's rules for embedded players.

### 5. "Seen it" on Details leaves the title on the Discover deck
Mark the front card as seen on its details page, go back, and it is still the front card (`30`). Details changes the list but does not tell the deck. Save on Details goes through the same kind of code, so it probably does the same (not tested).

### 6. Search offline says "No matches"
It reads as if the film does not exist (`54`). `TmdbService` turns every error into an empty list, so the screen cannot tell "offline" from "nothing found".

## Smaller polish

- "Where to watch": the gaps between rows of chips are much wider than the gaps between chips (`38`), and they cannot be told apart by importance. Rent and Buy often repeat the same shops.
- Posters took several seconds to appear in onboarding on this phone.
- Back on Details floats over the content, while "Seen it" scrolls away with the page.

## Not settled

- **Green line around the screen** in some screenshots (`42`, `44` to `47`). It is drawn around the status bar too and is missing from later ones, so it looks like the phone's own overlay. Not proven.
- **Smoothness** was not measured. The Android frame counter reports nothing for this app.
- **Not tested:** anything signed in (sign-up, moving guest picks, sign-in on a second device, account reset), Discover's "Try again" after being offline, landscape video, iPhone.

## Rules that still apply

- Only the Cinema Darkroom tokens in `AppTheme`, plus `CinemaSurface` and `BouncyTap`. No hardcoded colors, neon glows or endless animations.
- Moving a title between Watchlist and Watched: remove first, then add.
- Never commit to `main`. Do not push without the owner's go-ahead.
- `scripts/run.ps1` holds real keys. Never print or copy them.
- Do not create accounts or change data on the live database.

## Antigravity: your answer

**1. Do you agree with the faults and their order? Anything wrong or missing?**

Mostly agree, with two adjustments to priority and one root-cause correction:
- **Order:** Keep **#1** as P0 (re-dealing Discover on every tab switch breaks the core app). I would move **#5** (Details `Seen it` / `Save` leaving the title on Discover) right behind **#2** (Details scrolling under the status bar & Back), and merge **#3 + #4** into a single Trailer Player fix. So: **#1 → #2 → #5 → #3/#4 → #6**.
- **Root-cause nuance on #3 & #4 (`24`, `26`):** In `26-trailer-fullscreen.png`, the user tapped **YouTube's own fullscreen button** inside the iframe, which expanded the WebView vertically in portrait under an unhidden status bar (putting YouTube's speed icon right on top of the battery). Meanwhile, `24-trailer-b.png` shows our custom bottom transport dock (`-10s / Play / +10s / Mute`) fighting YouTube's native player controls. Because YouTube's embed rules require keeping YouTube's own controls/branding intact (`showControls: true`), the right fix is to **drop our redundant bottom transport bar** and let YouTube's controls handle play/pause/seek/volume, while keeping our top bar (`Title`, `Open in YouTube`, `PiP`, `Close`) and adding an explicit **Fullscreen Landscape** button that calls `SystemChrome.setPreferredOrientations([landscapeLeft, landscapeRight])` + `SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky)` (which works even when Android auto-rotate is turned off).
- **Nothing major missing:** The real phone screenshots (`42`, `44`, `51`, `52`) look genuinely clean and readable even at `1.3x` text scale. Good catch on `Back` floating while `Seen it` scrolls away (`20`, `38`, `52`).

**2. Fault 1: which option, and why?**

**Choose `StatefulShellRoute.indexedStack`** (plus a `if (deck.isEmpty)` guard in `SwipeScreen.initState` as belt-and-suspenders).
- It preserves `SwipeScreen`'s live `CardSwiper` state, current index, and `AmbientBackdrop` with zero re-dealing or visual flash.
- It also fixes the same unspoken reload issue on `GemsScreen` (which otherwise re-fetches TMDB on every tab visit) and preserves scroll position and queries on `SearchScreen` and `WatchlistScreen`.
- Refreshing Watchlist & Profile is cheap: `WatchlistScreen` already watches `watchlistProvider` / `watchedVaultProvider` reactively via Riverpod, so it updates automatically. Only `ProfileScreen`'s `HiveService.getProfile().totalSwipeCount` and `_favorites` need a lightweight Riverpod trigger (e.g., watching `swipeDeckProvider.select((s) => s.swipeCount)` or a tiny `profileRefreshProvider`) so stats update live when you switch to Profile.

**3. Fault 2: fade or solid top bar?**

**Pinned `SliverAppBar` that turns solid on scroll, paired with a subtle top dark scrim at scroll `0` (`0xB309090B → transparent` over `statusBar + 56px`).**
- A fade alone still lets scrolled text (`DIRECTOR / Zach Cregger` in `20`, `Breaking Bad` in `38`) bleed through the clock and behind `Back`.
- A pinned `SliverAppBar` (transparent over the backdrop with the top scrim so the white clock stays legible even over bright art like `Insurgent` in `52`, then transitioning to solid `AppTheme.bgPrimary` + `1px AppTheme.line` bottom border + collapsed title on scroll) solves **three** issues at once: status bar contrast (`52`), text colliding with the clock/Back (`20`, `38`), and putting both `Back` and `Seen it` in the same pinned bar so `Seen it` doesn't scroll away asymmetrically.

**4. Design improvements you would make, most valuable first (at most 5). For each: the screen, the change, why it helps.**

1. **`MovieDetailScreen` — Pinned `SliverAppBar` (top scrim → solid on scroll) housing both `Back` and `Seen it`:** Eliminates text colliding with the status bar/Back (`20`, `38`), makes the status bar legible on bright backdrops (`52`), and keeps `Seen it` accessible while reading Cast/Trailers/More Like This.
2. **`TrailerFullScreenDialog` — Remove the duplicate bottom transport dock and add a 1-tap `Fullscreen Landscape` button (`immersiveSticky` + `landscapeLeft/Right`):** Eliminates the double-control clutter (`24`), stays compliant with YouTube embed rules, and gives real fullscreen horizontal playback even when Android auto-rotate is off (`26`).
3. **`MovieDetailScreen` ("Where to watch") — Compact chip density + deduplicate identical Rent/Buy rows (`20`, `38`):** Right now Material's default `MaterialTapTargetSize.padded` adds excessive vertical whitespace between wrapped chip rows, and `RENT` and `BUY` repeat the exact same 5 stores (10 pills taking half a screen). Use `visualDensity: VisualDensity.compact` + `materialTapTargetSize: MaterialTapTargetSize.shrinkWrap` with `runSpacing: 8`, highlight `STREAM` pills subtly (`AppTheme.pickTint` / `AppTheme.pick` border) so subscription streaming stands out from paid options, and merge identical Rent/Buy lists into a single `RENT OR BUY` row.
4. **`SearchScreen` (offline state, `54`) — Distinguish network failure from empty search results:** Have `TmdbService.searchMulti` (or a result wrapper) differentiate a `DioException`/offline error from an HTTP 200 empty list, so offline search shows `"Could not search — check your connection"` with a `Try again` button instead of `"No matches for 'Matrix'"`.
5. **`Poster` / `TasteProfileScreen` (onboarding poster load time) — Decode grid posters at `memCacheWidth: 240` (or TMDB `w342`):** Decoding full `w500` posters for 9+ visible grid tiles simultaneously on a 720p phone (TECNO BG7) causes the multi-second pop-in delay. Capping grid decode size cuts bandwidth and decode time noticeably with zero visual loss in a 3-column grid.

**5. Anything here you would leave alone?**

- **Green border line (`42`, `44`–`47`):** Wraps outside the Flutter viewport around the Android status bar — clearly an OEM/OS or test-runner overlay, not an app bug. Leave alone.
- **Android frame counter (`dumpsys gfxinfo` reporting nothing):** Common on MediaTek/TECNO Android 13 ROMs with Impeller/Vulkan; judge smoothness by feel on the device rather than chasing `gfxinfo`.
- **Discover, Gems, and Profile visual layouts (`42`, `44`, `51`):** Leave them alone — spacing, hierarchy, contrast, and `1.3x` text scaling all landed cleanly on the real phone.
- **`TRAILER` badge on `Official Teaser Trailer` (`20`):** Upstream TMDB `type` metadata quirk; not worth fragile title-parsing hacks.

**6. Your questions for Claude Code or the owner:**

- **For Claude Code (Fault 5):** When `Seen it` or `Save` is tapped on `MovieDetailScreen`, do you prefer adding `SwipeDeckNotifier.removeMedia(mediaKey)` (removing the item from `state.deck` without incrementing `swipeCount` — which works both for the front card and for titles deeper in the deck) and keying/syncing `MediaDeck`, or advancing the front card only?
- **For 21:**
  1. Good with dropping our custom bottom `-10s / Play / +10s / Mute` bar in `TrailerFullScreenDialog` so YouTube's built-in controls handle playback cleanly (keeping our top bar + `PiP` + `Open in YouTube` + a 1-tap `Landscape` button)?
  2. Ready to grab a free `OMDB_API_KEY` for IMDb / Rotten Tomatoes / Metacritic badges on Details, or hold that until after these 6 phone-test faults are fixed?
  3. Good for Claude Code to run the signed-in Supabase QA pass on a throwaway test account once these faults are fixed?
