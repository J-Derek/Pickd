# Taste Engine & V2 Handover

## Latest status (23 December): start here

**Pick Together is being built on `feature/pick-together` (from `feature/trailer-controls` at `8c7d9aa`), on 21's go-ahead of 23 December, before the phone test.** Local only, not pushed. No new APK was built for it.

- **Step 1 done:** `DiscoveryService.buildDeck` takes optional `history`, `providerIds`, `watchRegion` and `shortRuntimeOnly` (favourites were already arguments); left out, the deck is the same as before. A build with its own `history` does not clear Discover's "Because you liked" reasons. The card save/load code is now `HiveService.cardToJson` / `cardFromJson`. `allowOldMovies` still comes from the phone's profile (the plan does not mention it). Tests: `test/room_deck_test.dart`; 151/151 passed.
- **Step 2 done:** `lib/core/services/together_room_service.dart` (room code, `TogetherMatchTracker`, `TogetherRoomSession`, and `RoomChannel` with its Supabase version) and the last guest room in `HiveService`. Tests on a fake channel: `test/together_room_test.dart`; **177/177** pass. `SupabaseRoomChannel` has never run against Supabase.
- **Step 3 done:** `/together` (`lib/features/together/screens/together_screen.dart`, lobby to deck on one screen) and the match and matches sheets (`widgets/together_match_sheet.dart`); `MediaDeck` has `likeWording`; the session has `hostHere`. Choices made: the lobby starts from the phone's mood and filters and never writes them back; "My services" is one switch for the saved services (they are chosen on Discover); no mood is allowed; a guest is told "No room found" after 10 seconds. Tests: `test/together_screen_test.dart` (a two-phone run on the fake channel), plus additions to `room_deck_test.dart` and `media_deck_test.dart`; **205/205** pass. Nothing tried on a phone or against Supabase.
- **Step 4 done:** Discover has a 48px `Pick together` button that opens `/together`. The planning session chose the layout (not 21; easy to undo): the slider icon is gone from the mood pill, which keeps a border and the screen-reader label `Change mood, <mood>`. The All/Movies/TV pill is 156 wide below 460 and 184 from 460 up. Rendered with the real fonts at 360, 381, 412 and 430 wide, 1.0x and 1.3x text: no label that fits without the button is cut, and "Movies" is whole. Some long mood labels are still cut, never worse than before. Test: `test/discover_top_bar_test.dart`; **220/220** pass. Not tried on a phone.
- **Wrong code fixed:** a guest's new room is kept apart until the films arrive, so a wrong code no longer replaces the saved room (`test/together_room_test.dart`).

**`feature/trailer-controls` is merged into `dev` (pull request 6, `5f5c9c5`) and pushed.** Its APK is the GitHub pre-release `v2.0.0-beta.2`; 21 will test it on `TECNO_BG7` from that download. `main` is untouched. Supabase Realtime public channel access is confirmed on.

- **`fix/pre-release` (`eea682f`):** done and reviewed, 113 tests pass. Includes `release/2.0.0`. Not tried on a phone.
- **`feature/trailer-controls` (from `fix/pre-release`, merged into `dev`):**
  - Shops left out of the services list: committed (`69103f3`) and reviewed.
  - Film info in the full-screen trailer: finished and passing tests (`test/trailer_test.dart`).
  - Brightness and volume slides: finished via `com.pickd.pickd/player_controls` platform channel in `MainActivity.kt` + `lib/core/services/player_controls.dart` (no new package). Left strip controls brightness, right strip controls volume, both stay outside the video `Rect`, and brightness resets to system on fullscreen exit, close, `dispose()`, and app background.
  - GitHub Release update checker & in-app updater: `getAppVersion`, `getCacheDir`, and `installApk` in `MainActivity.kt` + `lib/core/services/update_service.dart` (24h throttle, `.apk` asset URL, dismissible) + auto-check on launch in `MainShell` + in-app `.apk` download with progress bar in `lib/core/widgets/update_dialog.dart` + Android `FileProvider` Package Installer handoff (`REQUEST_INSTALL_PACKAGES` in `AndroidManifest.xml`, `android/app/src/main/res/xml/file_paths.xml`) + `Check for updates` row in Profile.
  - Hold-to-Peek Quick Preview (`#12`): `lib/core/widgets/quick_peek_sheet.dart` on long-press of any card in `MediaDeck` (instant darkroom sheet, zero WebView lag).
  - Offline 25-Card Deck Pre-Cache (`#14`): `HiveService.saveCachedDeck` / `getCachedDeck` (caps at 25, preserves overview/backdrop/genres/popularity) + automatic fallback in `SwipeDeckNotifier.loadDeck`.
  - `flutter analyze` clean (only the known `anonKey` note); `flutter test` passed **128/128** at `5bfe712`. See the second review below for the current numbers.
- **Review of `117bf27`, `9f9eba1`, `5bfe712` by Claude Code (22 December):** 128/128 tests pass, nothing tried on a phone. All four findings are now fixed:
  1. **Offline deck shows the wrong films — FIXED.** Added `TmdbService.isReachable()` (`noCache: true` bypassing `_CacheInterceptor`) and `HiveService.deckCacheKey(...)` keying the cached deck by filter, moods, streaming services, country, short runtime, and `allowOldMovies`. `loadDeck` only falls back when TMDB is unreachable and the key matches. Tested in `test/v2_offline_peek_update_test.dart` (failed on old code, passes now).
  2. **"Pickd is up to date" when the check failed — FIXED.** Added `UpdateCheckStatus` / `UpdateCheckResult` and `UpdateService.checkForUpdateResult(...)`. Profile shows `'Could not check for updates. Check your connection and try again.'` on failure and `'Pickd is up to date'` only on a real match; launch auto-check stays silent on failure. Tested in `test/v2_offline_peek_update_test.dart`.
  3. **The update downloads again after the permission step — FIXED.** Added `canRequestPackageInstalls` and `openInstallPermissionSettings` to `MainActivity.kt` + `PlayerControls`. `UpdateDialog` now checks and requests install permission before downloading, cancels in-flight downloads on close/replace so two writes never target `pickd-update.apk` concurrently, and ignores cancel exceptions instead of opening the browser. Tested in `test/v2_offline_peek_update_test.dart`.
  4. Smaller — **FIXED.** Trailer fullscreen now pre-fetches and waits for real brightness/volume before sending the first drag change, keeps the volume slide active beside the film info (strictly outside the video `Rect`), and adds screen reader `Brightness` / `Volume` `Semantics` actions (`increase` / `decrease`). Tested in `test/trailer_test.dart`.
- **Second review by Claude Code (22 December), `4aa5a58` to `c19a882`: passed, ready for the phone check.** 140/140 tests pass on a rerun, and the tests for fixes 3 and 4 fail when those fixes are broken on purpose. The analyzer shows 3 notes, not 1: the known `anonKey` note plus two in test files (unused `_SlowAdapter` in `v2_offline_peek_update_test.dart`, deprecated `pipelineOwner` in `trailer_test.dart`). Clean those two up before merging. Nothing tried on a phone yet.
- **Small cleanup before the phone test — DONE.**
  1. Cleared both analyzer notes in test files (`_SlowAdapter` removed from `v2_offline_peek_update_test.dart`; deprecated `pipelineOwner` replaced with `bNode.owner!` / `vNode.owner!` in `trailer_test.dart`). `flutter analyze` now reports only the 1 pre-existing `anonKey` info.
  2. `update_dialog.dart`: set `barrierDismissible: false` and wrapped in `PopScope(canPop: !_downloading, ...)`, with a `Cancel` button while downloading that cancels the token and closes the dialog. Tested in `test/v2_offline_peek_update_test.dart` (failed on old code, passes now).
  3. `trailer_fullscreen_dialog.dart`: added `_fullscreenEpoch` guard so late `getBrightness()` / `getVolume()` replies after leaving fullscreen are ignored and cannot change brightness after reset. Tested in `test/trailer_test.dart` (failed on old code, passes now).
- **Third review by Claude Code (23 December), `f1a4edf`: passed, ready for the phone test.** 142/142 tests pass on a rerun and the analyzer shows only the `anonKey` note. The late brightness test fails on the old code, as it should. The update window does stay open on an outside tap and on the back button during a download, but its new test does not prove that: it still passes with the protection removed.
  - [x] Test only, does not block the phone test: in `test/v2_offline_peek_update_test.dart`, after `tapAt`, call `pump()`, `pump(const Duration(seconds: 1))`, `pump()` before the checks, and add the same check for the back button. **Done (23 December):** two tests, outside tap and back button (simulated with `handlePopRoute`); both fail with the protection removed and pass with it. 143/143 tests pass; no app code changed, APK not rebuilt.
- **Current test build:** the GitHub pre-release `v2.0.0-beta.2`, from `feature/trailer-controls`. Not yet tried on a phone.
- **`feature/omdb-ratings`:** merged into `dev` (pull request 7, `e7c1fcd`). The OMDb key returns real scores (checked outside the app); not yet seen in the app. `feature/pick-together` does not have these commits, and merging `dev` will conflict in this file and the tasks file only.
- **Next, one at a time:** the phone test of `v2.0.0-beta.2`; the two-phone test of Pick Together (step 5 of `docs/pick-together-plan.md`, on `feature/pick-together`), Shareable Cinema DNA Card (`#13`), and Google Auth (queued for the end).
- **Phone check to do:** first swipe after the guest prompt, Watchlist, credit on Profile, data kept after a restart, crash log, country picker, sign-in (the user types the email and password), plus:
  - Trailer: slides start from the real level, volume works beside the film info, brightness resets on exit. The slides do not appear when the black bars beside the video are very narrow.
  - Hold-to-Peek on a card.
  - Offline deck with the same and with changed choices, and how long it takes to load on a weak connection.
  - "Check for updates" online and offline. Android may close Pickd when the install permission is changed. A full update cannot be tested until a version newer than 2.0.0 is on GitHub.
  - Afterwards, clear the test picks from the phone.
- **Then:** publishing 2.0.0 as a full release or touching `main` needs the user's own yes. The signing key file is backed up; check that its password is too.
- **After every finished task:** update this file and the tasks file.

Updated 23 December 2026 by Claude Code. Open work is in [taste-engine-tasks.md](taste-engine-tasks.md). The full product roadmap is in [v2-roadmap-ideas.md](v2-roadmap-ideas.md). UI redesign history is in [ui-redesign-handover.md](ui-redesign-handover.md) and [ui-redesign-phone-report.md](ui-redesign-phone-report.md).

## Where things stand

- **Folder:** `C:\Projects\pickd`
- **Merged into `dev` (`origin/dev` is at `e7c1fcd` on 23 December, `main` untouched):** pull requests 6 and 7 (above), and before them:
  - `feature/taste-engine` — Taste Engine v2 (`78ab49d`, `0d5cc8a`), `How Pickd works` sheet + updated `README.md` (`235090a`), YouTube trailer Error 152/153 fix + loading/timeout fallback (`b4fa37a`, `bd4f000`, `756f59a`), external TMDB links on Detail (`63f7028`), and `docs/v2-roadmap-ideas.md` (`e6642f4`).
- **`feature/v2-quick-wins`** (Phase A) is merged into `dev` after a review by Claude Code. See "Review of Phase A" below.
- **`release/2.0.0`** (in `dev`; the branch itself is not on GitHub) prepares version 2.0.0 with a permanent signing key. It was installed and checked on the phone.
- **`fix/pre-release`** (in `dev`; the branch itself is not on GitHub) starts from `release/2.0.0`. See "Fixes before the release" below.
- **Checks:** `flutter analyze` shows only the known `anonKey` note. `flutter test` passes 113 of 113 on `fix/pre-release`. For `feature/trailer-controls`, see "Latest status".
- **Private keys:** new keys go in `scripts/keys.local.json`, which Git ignores. `scripts/run.ps1` is public on GitHub, so never add a key there.

## Fixes before the release (`fix/pre-release`)

- **Swipe after the guest prompt:** it was never lost. The browser test script read an outdated card label and saw one title twice. The title on screen and the swipe count were right. `test/guest_prompt_test.dart` now guards this.
- **Hidden gems** learn from the signed-in account's lists, as Discover does.
- **Reset recommendations** lasts after a restart. The phone keeps the time of the reset for each account, and only titles saved after it count. Signing out clears it.
- **Country for streaming services:** tap the country next to "Watchable tonight". "Where to watch" follows it. It starts from the country in the phone's language settings, or the United States if there is none. The countries and services come from TMDB. Services the new country lacks are dropped.

Not tested: none of this was tried on a phone or with a real account, only in automated tests.

Good to know:

- A title that was already in the account before Reset keeps its old date. Saving it again does not make the account's copy count.
- The reset time uses the phone's clock, and the account's dates use the server's clock.
- TMDB lists no services for India at the moment, and ranks shops such as "Apple TV Store" high in some countries. The sheet shows TMDB's first eight, plus the best known ones and the ones already chosen.
- Signing out also clears the country, so it goes back to the phone's own.
- A swipe that starts within 0.2 seconds of the last one is not counted. This comes from the card package and is not fixed. Seen in automated tests, not checked on a phone.

## Review of Phase A (Claude Code, 21 December)

Faults found and fixed before merging:

- "Watchable tonight" topped up short decks with trending titles that ignored the chosen services.
- Paramount+ used an old TMDB id that finds 4 films. The right one (2303) finds over 1,000.
- Spin deck showed titles already saved or watched. Saving one and pressing Undo deleted the first save and its rating.
- Spin deck said "No similar picks found" without a connection. It now offers Try again.
- Favourites are no longer suggested in Discover.
- Signing out now clears the chosen services. The mood button counts the filter.

Checked on `TECNO_BG7`: the filter, Spin deck with save and Undo, Pick for me with one reroll, the canceled-show badge, a cast link, and no crashes.

Known limit: TMDB's running-time filter lets a few films through up to 99 minutes, so the chip says "~90 min or less".

## Rules from the user (21)

- Never commit to `main`. Do not push or merge until 21 says so.
- `scripts/run.ps1` holds real API keys. Use them to build, never print or copy them.
- Stay strictly inside the three-colour Cinema Darkroom palette (`AppTheme`, `CinemaSurface`, `BouncyTap`). No neon glows, no endless animations (`pumpAndSettle()`-safe).
- When moving a title between Watchlist and Watched, remove from the old list first, then add to the new list.
- Do not create accounts or modify live Supabase data without 21's explicit go-ahead.
- One heavy Android build at a time (16 GB RAM).
- **TMDB terms ban ML/AI apps.** Keep Pickd 100% deterministic points scoring — no ML, no embeddings, no chatbot, never call it AI in the app.
- Always state plainly what was tested and what was not.
- **Phone ADB safety:** Always check `mWakefulness=Awake` AND `mCurrentFocus` matches `com.pickd.pickd` before sending any `input tap` via ADB. (An unguarded tap once hit the Phone app home screen.)

## What Antigravity finished & verified

### Merged in `dev` (`35c7747`)
1. **Taste Engine v2 (`78ab49d`, `0d5cc8a`):**
   - Favourite decay (`favFadeHalf = 6.0`), tightened recency, hub dampening (`hubVotes = 8000`, `hubMaxPenalty = 0.40`), safer surprises (Family/Animation tone guard fixed *Magnolia* appearing in Pixar decks).
   - Faster page 1 (`<= 10` calls for films) and deterministic cold-start discover blend.
   - `DiscoveryService.reasonFor(mediaKey)` cleared on `page == 1`.
   - Verified with `tool/taste_compare/run.ps1 real`, `real -Hidden`, and `more` (all metrics improved; `taste moved to horror` kids bleed dropped `6/20 -> 0/20`).
2. **Real phone QA on `TECNO_BG7` (`119161544D000426`, `720x1612`):**
   - Verified: tab switch keeps Discover card, Details top bar under clock, `Seen it` removes card, `Undo` restores card, offline search message + cached Trending, 30+ real swipes + page-2 pagination (`7 -> 37 SWIPED`), `Leave Pickd?` dialog, `Reset recommendations?` dialog, `How Pickd works` sheet, zero Flutter crashes in logcat.
   - Phone settings adjusted as requested by 21: `stay_on_while_plugged_in = 3`, `vibrate_when_ringing = 1`.
3. **Trailer playback fix (`b4fa37a`, `bd4f000`, `756f59a`):**
   - Switched both players (`trailer_fullscreen_dialog.dart`, `floating_trailer_player.dart`) to `origin: 'https://com.pickd.pickd'` and `privacyEnhancedMode: false`, eliminating YouTube Error 152/153 (`sameAsNotEmbeddable2`).
   - Added loading spinner + 10s timeout fallback that **replaces** the WebView (instead of stacking over Android's `SurfaceView`).
   - Verified on `TECNO_BG7` over VPN: `PlayerState.playing error: YoutubeError.none` on *Avengers: Doomsday*, fullscreen `ROTATION_90`, Back -> `ROTATION_0`, PiP pop-out, PiP resize (`medium -> large`), `Open in YouTube`, and Close `X`.
   - Note: 21's phone has Private DNS `dns.adguard.com`; on restricted Wi-Fi without VPN, WebView throws Chromium `net_error -202`.
4. **External TMDB links (`63f7028`):**
   - Cast portraits, Director, TV Created By, TV Network, Hero Poster, and Where to Watch chips open externally on TMDB (`LaunchMode.externalApplication`).
5. **Docs & in-app guide (`235090a`, `e6642f4`):**
   - Added `HowToUseSheet` in Profile (`How Pickd works` row), updated `README.md` with real `--dart-define` commands and usage guide, added `docs/v2-roadmap-ideas.md`.

### Phase A (`143f83a`, merged)
- **#8 TV Commitment & Cliffhanger Badge:** `lib/core/utils/tv_commitment.dart` + compact `CinemaSurface` badge in `MovieDetailScreen._seriesInfo` (`Weekend binge` / `Short run` / `Long haul` / `Heads up: Canceled`).
- **#9 Watchlist Roulette ("Pick 1 For Me"):** `lib/features/watchlist/widgets/roulette_sheet.dart` + `Pick for me` pill in `WatchlistScreen` (6-tick haptic shuffle, strict 1-reroll cap).
- **#7 "Watchable Tonight" Filter:** Guarded `appPrefs` Hive box in `hive_service.dart`, `kStreamingProviders` in `mood_config.dart`, optional `watchProviderIds` / `watchRegion` / `maxRuntimeMinutes` in `TmdbService.discover*` + `DiscoveryService` (Discover-primary mode when active), and chips in `MoodSheet`.
- **#10 "Spin a Deck From This Film":** `DiscoveryService.buildMicroDeck(MediaItem seed)` (15 unique picks excluding seed), `lib/features/detail/screens/micro_deck_screen.dart` reusing `MediaDeck`, `/micro-deck` route in `lib/app.dart`, and `Spin deck` pill on `MovieDetailScreen`.
- Tests added in `test/v2_quick_wins_test.dart` (full suite **90/90 passed**).

## Not tested on a real phone yet

- Signed-in cloud sync flows (**Task 3**).
- Everything in `fix/pre-release`.

## Known gotchas & notes

- **OMDb key:** it is in `scripts/keys.local.json` on 21's computer. It is activated and returns real scores.
- **OMDb licence:** its content is CC BY-NC 4.0, so non-commercial use only.
- **Gradle warnings (non-blocking):** Flutter will soon drop AGP `8.11.1` (wants `>= 9.0.1`) and Kotlin `2.2.20` (wants `>= 2.3.20`).

## Note for Claude

Hey Claude — passing you the baton right as my context window hit the credits roll. Good news: the taste engine works, all 90 tests are green, and **Avengers: Doomsday** actually plays inside Pickd now.

Why did the Android WebView refuse to play YouTube trailers? Because YouTube threw Error 153 ("missing client identity") — basically the streaming equivalent of a bouncer saying *"I don't care if you brought snacks, you're not on the list."* One `origin: 'https://com.pickd.pickd'` later, we're VIP. Good luck with Phase B and Phase C — try not to accidentally dial anyone in 21's contacts while running ADB.
