# Taste Engine & V2 Handover

## Latest status (24 December, beta 5): start here

**Next: `beta-7-plan.md`** (1 January 2027). Written, reviewed by Neon and corrected. The user split it into beta 7 and beta 8 and started the coding that day. Sonnet workers write, the planning session reviews, and checked steps are merged into `release/beta-7` (local, not pushed).

**Beta 7, merged into `release/beta-7`, not tried on a phone:**
- Item 1, in-app updates: one-tap install, size and SHA-256 check, "Beta updates" switch. The Android side is all in `ApkInstaller.kt`. The first real one-tap install can only be tried from beta 7 to a later build. Sign-out also turns "Beta updates" off.
- Items 2, 3 and 17: unreleased titles left out of Discover and rooms, age label on the details page, Horror and Thriller for TV by keyword.
- Item 5, "Your taste": Reset removes only skips and marks the time; older saved and watched titles stay hidden but teach nothing. The mark lives on the phone (`tasteResetAt` for a guest, `tasteResetAt_<id>` per account, kept through sign-out), so a second phone does not know of it. Delete account (item 15) must remove it too.
- Items 6 and 7, rooms, tried on the fake channel only: one message for many matches (`dc0b812`), and what the others are doing after the last card (`8432c4b`, `f38e963`). A room `state` now carries `v: 3` when the phone says when it finishes; `hello` still says 2. Also the show rating beside an NR entry (`365ef70`).
- Item 11, past matches, fake channel only: saved on the phone at every new match, listed for 30 days after the room's last one, pinned ones for good, at most 50 unpinned rooms. Sign-out keeps them, deleting the account clears them.
- Item 15, delete my account or data: the app side. The user still has to run `supabase/delete_my_account.sql` (check first, as its top says); until then the button says it could not delete and clears nothing. Web page text in `delete-account-page.md`, not published, contact address still a placeholder.
- Item 10, leave for now or end the room, fake channel only, by `room-return-design.md`. First phone test: leave for now and go straight back, as the old connection may still be closing.
- Items 13 and 14, invite link and QR code. `io.supabase.pickd://join#CODE` always works; the shared `https` link and the QR code need the `INVITE_HOST` build value and the files in `web-invite/` online (`invite-link-setup.md`; the user picks the site). First phone test: tap an invite in a chat app while Pickd is open and check that no second Pickd starts.
- Item 18, first part: Bricolage Grotesque for titles, Plus Jakarta Sans for text. The room header no longer grows past 1.3x text.
- Item 8, "Pick for us", fake channel only: the creator's phone chooses, a guest's tap asks through its `state`. Only when everyone who counts says `v: 3` in `hello`, which beta 7 now sends.
- Item 18, second part: every screen checked in test pictures at 320, 360 and 412 wide, 1.0x and 1.3x text. Long titles, descriptions and the search hint may end in dots. 642 tests pass, 2 skipped, on the merged branch.

**Next:** the signed test build 2.0.0-beta.7+7 from `release/beta-7`, then one phone test of everything and item 4, the trailer. The user lends the phone on request; on 1 January another tool was testing on it, so ask first. Nothing is published without the user's yes.

**1 January 2027: beta 6 is published** as the pre-release `v2.0.0-beta.6`, built from `5c1d596` on `release/beta-6` (sha256 `fccae3ec...f7617e`, 45,623,844 bytes, signer as beta 5). It holds the three phone fixes and step 4b, all merged on `fix/beta-6-phone`, which is not yet in `dev`. 482 tests pass. The fixes are not yet tried on a phone. Next: phone test and lag measurement, merge into `dev`, then the in-app updates in the tasks document.

**28 December, beta 6 step 4b (branch `fix/details-slide`, not merged, not tried on a phone):** a details page now slides in with only what it was given. The requests' answers, the wide still and the glow arrive in one update when the slide ends.

- **Beta 5 is beta 4 plus rooms of 2 to 6 and four fixes** (Edit opens the favourites picker, one name per action, a swipe down does nothing, no text under 12 with 4.5 to 1 contrast). Merged into `dev` (pull request 17, `67c30a0`). Build 2.0.0+5 is checked and published as the pre-release `v2.0.0-beta.5`. The simpler layout is beta 6.
- **Checks:** `flutter test` 424/424, `flutter analyze` only the known `anonKey` note. Reviewed by the planning session and by Antigravity.
- **Found in review and fixed:** a swipe up that began with a small wobble down was lost (`1a39097`, `e0676d0`).
- **Live group test on the real Supabase (24 December, with the user's approval, run by the planning session on one computer, Broadcast and Presence only):**
  - First run on `e0676d0`: 24 of 25. Six phones reached 100 cards but did not agree.
  - **Cause, confirmed live:** Realtime does not keep the order of a map's keys (880 of 880 updates arrived in another order), so tied closest picks were listed differently on each phone. Never rely on the order of a map that came over Realtime. Fixed in `97fffc0`.
  - Also fixed: a lost message is recovered (`9d56be5`), and a creator returning to a full room no longer sends the films once per guest (`b6a37d2`, `0f47da1`).
  - Second run on `457acf0`: the room of six 6 of 6 (creator back in 12.0 s, peak 78 messages in a second), then the full script 25 of 25 (peak 66; the free limit is 100). No server refusals. Largest deck message 109,642 bytes.
- **Known limits:** a guest asks for missing films once per batch, so if that answer is lost too it waits for the next batch or a reconnect. A lost first hello when joining is not recovered. A phone that vanishes silently is noticed after about 60 s, then stops counting after another 30 s.
- **Not tested:** rooms on real phones, mobile data, and several full rooms at the same time (they share the project's message limit).
- **Beta 5 on the user's TECNO BG7 (25 December):** cold start, lists and top 3, all swipes, Edit, trailer full screen and back, and text at the phone's own small size all pass, with no crash. Pick Together and larger text were not tried: the room test stopped before a room opened.
- **Lag on that phone (60 Hz, late means over 25 ms):** worst is opening details from Discover, 32 to 50% late frames. Details scrolling 4 to 6%, Discover drag and swipes 0 to 2%. About 0.9 s of frames were skipped as the trailer opened. The graphics chip looks like the limit, measured on older builds only; the cause is not proven. Keep Impeller for now.
- **Next: `beta-6-plan.md`.** Written 25 December, then reviewed by Gemini Neon and corrected. The user approved it on 25 December: steps 1 to 3 and 6 are merged into `dev` (pull request 19) and checked, with step 6 (cleanup), on 28 December: 459 tests pass. Test build 2.0.0+6 was tried on the phone the same day and works; see "Phone test" in the plan for the four things found. Steps 4 and 5 wait for the phone. It is not published.

## Previous status (23 December)

**Beta 4 (build 2.0.0+4, branch `claude/beta-4` from `dev` `b10348c`):** pull requests 11 (full-screen trailers), 12 (lag fixes) and 13 (Pick Together for two) are merged into `dev`. The APK is built for the planning session to check and publish. Not tried on a phone. The paragraphs below that call these branches unmerged or unbuilt are older.

**Pick Together is being built on `feature/pick-together` (from `feature/trailer-controls` at `8c7d9aa`), on 21's go-ahead of 23 December, before the phone test.** Local only, not pushed. No new APK was built for it. `origin/dev` (`9cf9e06`) is merged into it: speed fixes, trailer swipes, ratings and crash reports; `origin/dev` at `d74ac4a` (full-screen trailers) was merged after the live test; then the lag fixes (`d108671`): the deck keeps both behaviours, and held swipes are tested inside a room; **299/299** tests pass, only the `anonKey` note. Crash reports replace a `pickd-room:CODE` channel name with `pickd-room:[code]`.

- **Step 1 done:** `DiscoveryService.buildDeck` takes optional `history`, `providerIds`, `watchRegion` and `shortRuntimeOnly` (favourites were already arguments); left out, the deck is the same as before. A build with its own `history` does not clear Discover's "Because you liked" reasons. The card save/load code is now `HiveService.cardToJson` / `cardFromJson`. `allowOldMovies` still comes from the phone's profile (the plan does not mention it). Tests: `test/room_deck_test.dart`; 151/151 passed.
- **Step 2 done:** `lib/core/services/together_room_service.dart` (room code, `TogetherMatchTracker`, `TogetherRoomSession`, and `RoomChannel` with its Supabase version) and the last guest room in `HiveService`. Tests on a fake channel: `test/together_room_test.dart`; **177/177** pass. `SupabaseRoomChannel` had not run against Supabase at that step (see the live test below).
- **Step 3 done:** `/together` (`lib/features/together/screens/together_screen.dart`, lobby to deck on one screen) and the match and matches sheets (`widgets/together_match_sheet.dart`); `MediaDeck` has `likeWording`; the session has `hostHere`. Choices made: the lobby starts from the phone's mood and filters and never writes them back; "My services" is one switch for the saved services (they are chosen on Discover); no mood is allowed; a guest is told "No room found" after 10 seconds. Tests: `test/together_screen_test.dart` (a two-phone run on the fake channel), plus additions to `room_deck_test.dart` and `media_deck_test.dart`; **205/205** pass. Nothing tried on a phone or against Supabase at that step.
- **Step 4 done:** Discover has a 48px `Pick together` button that opens `/together`. The planning session chose the layout (not 21; easy to undo): the slider icon is gone from the mood pill, which keeps a border and the screen-reader label `Change mood, <mood>`. The All/Movies/TV pill is 156 wide below 460 and 184 from 460 up. Rendered with the real fonts at 360, 381, 412 and 430 wide, 1.0x and 1.3x text: no label that fits without the button is cut, and "Movies" is whole. Some long mood labels are still cut, never worse than before. Test: `test/discover_top_bar_test.dart`; **220/220** pass. Not tried on a phone.
- **Wrong code fixed:** a guest's new room is kept apart until the films arrive, so a wrong code no longer replaces the saved room (`test/together_room_test.dart`).
- **Beta 4 is two people (user's decision, 23 December); groups come in beta 5.** A third phone is told "This room is for two right now. Groups are coming soon."
- **Groups of 2 to 6 are built (`feature/pick-together-groups`, from `39f3348`; local, not pushed):** size picker (starts at 2), "3 of 4 in room", full match when everyone likes a title (at least 3 people while places are empty; once every place was taken, everyone still there, from 2), Closest picks, and a 30 s wait before someone gone stops counting. A room of two behaves as before; its full-room text is now "This room is for 2 and every place is taken." A returning guest gets their likes back from the host. **324/324** tests, only the `anonKey` note. Tested on the fake channel only, with screenshots at 320 and 412 wide: **not run against Supabase or on phones.** Beta 4 (`39f3348`) and this build were run against each other on the fake channel. The uncommitted live script has checks for 3 to 6 phones; ask the user before running it.
- **Known, not fixed:** at 2x text on a 320 wide phone the big room code on the waiting screen wraps onto two lines, in rooms of two as well.
- **Live room test passed (23 December, `6e9a829`):** run on one computer by the planning session, with the user's approval, through the real Supabase project with the public key, Broadcast and Presence only. All 11 checks passed, in about 4 minutes.
  - Join: the guest had the films in 2,951 ms, the same 20 of 20. A match took 515 ms. A third phone was told the room was full after 2,509 ms and the first two were undisturbed.
  - Guest cut off and back: rejoined in 13.6 s, and the like made offline counted. Silent signal loss: the guest noticed after 36 s and the host after 61 s, rejoined in 13.1 s, and the like counted. App reopened: same seat, films in 3.0 s, 3 of 3 matches.
  - Host cut off: the guest saw "Partner disconnected" after 3.4 s, host back in 12.0 s. Host silent: noticed after 57.6 s, back in 11.3 s.
  - 100 cards reached both sides (largest deck message 108,739 bytes, the limit is 256 KB). An unknown code was not found after 10 s. Leaving closed every channel. Peak 7 sends in one second; at most 2 presence updates from one phone in 30 s (the limit is 5).
  - **Not covered:** the test's own listener for server messages failed (123 times), so refusals or warnings from Supabase were not recorded. A connection that drops repeatedly was not tried. Nothing ran on real phones.
- **Still needs two real phones:** joining by a shared code, the screens during a match and a lost connection, locking the phone or switching apps, mobile data and Wi-Fi changes, and posters loading.

**23 December, lag fixes (branch `claude/lag-hunt-0d7e61`, pull request 12, merged into `dev` at `d108671`):** seven fixes from the findings below, one commit each. 205/205 tests, only the `anonKey` note. **Not tried on a phone, and no APK built.**

| Fix | Before | After (computer counts) |
|---|---|---|
| Details page, scrolling: elements repainted per frame | 453 | 2 |
| Discover, dragging a card: repainted per frame | 219 | 44 |
| Second swipe 50 to 200 ms after the first | lost | counts |
| Picture fade in / placeholder out | 500 / 1000 ms | 150 / 150 ms |
| Glow pictures drawn at rest after a swipe | 2 | 1 |
| Reading the swipe history at 50 / 300 / 1,000 swipes | 2.5 / 13.5 / 54 ms | 0.7 / 1.8 / 7.4 ms |
| Emulator code in the release APK | about 23 MB | left out in the build file; **never compiled**, size not measured |

- **Quick swipes:** the card now leaves in 140 ms instead of 200 (undo and snap-back too). The deck holds a swipe or button press made while a card is moving and does it when it lands. A swipe that begins while a card is flying does not drag the next card; it flies when the finger lifts.
- **Still lost:** a swipe that begins before the phone has drawn one frame after the last lift. That is under 16 ms normally, longer only if the phone stalls.
- **Preparing the next page of cards** got clearly faster only at 1,000 swipes (200 to 100 ms on the computer).
- **First thing once builds are allowed:** a debug build and a release build. A mistake in the new Gradle lines would break both.
- **To check on a phone:** swipe fast, then Undo and the buttons fast; swipe to the last card; pictures appear without a flash; scroll a details page; after a release build, that it installs on a 32-bit and a 64-bit phone.
- **Release builds no longer run on emulators.** Debug builds do.
- **Left for later:** showing the saved deck at once, the details still's shader mask, Impeller against Skia, the unused packages and picture.

**23 December, why it still lags: findings, nothing changed in the app (branch `claude/lag-hunt-0d7e61`):** measured on the computer at `9cf9e06` (beta 3), no phone connected. Counts carry over to a phone, computer times do not. Ranked:

1. **Details page, scrolling (measured):** every scroll step repaints the whole page, 453 elements per frame. One `RepaintBoundary` round the scrolled column makes it 2. Same look, low risk.
2. **Discover, dragging (measured):** every drag step lays out and repaints the whole page, 219 elements per frame. A `RepaintBoundary` with `SizedBox.expand` inside round the card area, plus one round each poster, makes it 43. A boundary alone does not help. Same look, low risk.
3. **Quick swipes (measured):** a second swipe within 200 ms of the first is thrown away by `flutter_card_swiper`. Shorten its leaving animation, or replace it later.
4. **First deck (measured and read):** 13 to 14 film requests must all finish before the first card, after the splash, guest sign-in and two account reads. The deck saved from last time is used only offline; it could show at once.
5. **Pictures (read):** each fades in for 500 ms while its placeholder fades out for 1000 ms. Shorter fades change the look slightly.
6. **Graphics chip (needs the phone):** the details still uses a `ShaderMask`, and there are about 33 clips a frame. PowerVR chips older than CXT run Impeller on OpenGL ES (Flutter's source); the phone's chip is not recorded.
7. **After a swipe (measured):** the old glow picture stays drawn under the new one for good. Drop it when the fade ends. Same look.
8. **Loading more cards (measured):** the whole swipe history is decoded again for each page, so it slows down with use (3 to 46 ms on the computer from 50 to 1,000 swipes).

- **Not causes:** no screen works while idle, no hidden player stays alive, and unused code is left out of the app when built.
- **Removed in beta 6:** seven unused packages and `assets/logo.jpg`. About 23 of the APK's 69 MB is for emulators only (x86_64).
- **Needs the phone:** real frame times, and Impeller against Skia. A script and two separate test apps are ready on 21's computer. They install beside the beta and do not touch its data.

**23 December, crash reports (Sentry), build 2.0.0+3:** merged into `dev` (pull request 10, `9cf9e06`), after the speed fixes (pull request 8) and the trailer swipes (pull request 9). Beta 3 (`v2.0.0-beta.3`, build 2.0.0+3) is published as a pre-release and its download was checked. The phone test of beta 3 is still open. With this, `sentry_flutter` 10 sends crash and app-not-responding reports from release builds that have `SENTRY_DSN` (in `scripts/keys.local.json`, Sentry project in the EU region). Without the address, or in a debug build, the app starts as before. If Sentry fails or takes over 2 seconds, the app starts anyway. 189/189 tests, only the `anonKey` note. **Not tried on a phone: no crash has been sent from Android.**

**23 December, trailers open in full screen (merged into `dev`, pull request 11, `d74ac4a`; 201/201 tests then, only the `anonKey` note, no APK built, not tried on a phone):**

- The Trailer button, a clip and the floating window's "Full screen" open sideways at once; a start position is kept. Full screen is entered once, when the dialog opens, so nothing pulls the viewer back in. On the web it opens upright as before (a browser needs a tap); that branch was only read, not run.
- Ways out: the player's own button, Android Back, or two buttons in the bar beside the video (upright view, small window), shown with the film info by a tap. Upright is unchanged; Back again closes.
- A trailer that fails or times out turns the phone upright, with the message and "Open in YouTube"; the header's full screen button is hidden then. While loading, the message is beside the video (under it when upright). Before, it sat behind the player and could not be seen.
- Popping out straight from full screen leaves full screen first, or the package hides the new small window.
- Phone check: the upright flash when opening, autoplay while the phone turns during loading, small window straight from full screen, airplane-mode timeout, the two buttons clear of the camera and gesture areas.
- Picture-in-picture outside the app: not added, and not clearly allowed. The installed player packages have no support for it (Android offers it per activity, so it would need native work). YouTube bars background play, with the example of videos playing when the window is "closed or minimized" ([guide](https://developers.google.com/youtube/terms/developer-policies-guide)); the pages checked never mention picture-in-picture.
- Older issue noticed: YouTube asks for players of at least 200 x 200 ([minimum functionality](https://developers.google.com/youtube/terms/required-minimum-functionality)); the small window is under 200 high at every size.

- **Sent, app (Dart) errors:** error type and message, stack trace, app and build number, phone model, Android version, memory, storage, battery, screen, language, time zone, and the names of the packages in the app. Code: `lib/core/services/crash_reporting.dart`.
- **Removed from app errors before sending:** everything from `?` or `#` on in any address, request headers and cookies, the user and the device ID, emails and account IDs in text. If this cleaning fails, the report is dropped. Offline and timeout errors are not sent.
- **Native (Java, C++, app not responding) reports skip that cleaning.** They hold the error message as Java wrote it (it could contain an address or other text), stack traces of the threads, the same phone and app details, the app's permissions and where it was installed from. The user and device ID is the word `anonymous` for everyone (`MainActivity.onCreate` writes the file Sentry reads it from; recheck this when upgrading Sentry).
- **Turned off:** personal data, tracing, profiling, session replay, screenshots, view hierarchy, logs, metrics, session tracking, breadcrumbs, client reports.
- **On the Sentry site:** "Prevent Storing of IP Addresses" is still **OFF**, waiting for the user's decision (the app sends no address of its own, the server sees the connection).
- **Test event:** one `Pickd setup test` (environment `setup-test`) was accepted on 23 December. It was sent from the computer through the same options and cleaning, not through Android. It was sent before a fix to the cleaning, so its release reads `[email]+3`; later reports keep the real release name. The Sentry test event arrived clean.
- **Updater:** it compares only `2.0.0`, not the build number or `-beta.3`, and GitHub's "latest release" skips pre-releases. Beta users are not offered beta 3, and would not be offered a final `2.0.0` either; give the final release a higher version such as `2.0.1`, or tell testers to install it by hand.
- **Building in a fresh worktree:** also copy `android/app/src/main/res/mipmap-*/launcher_icon.png` from the main folder; `*.png` is ignored by Git, so the build fails without them.

**Earlier, 23 December, trailer swipes on the video (from `dev` `e7c1fcd`, 165/165 tests, only the `anonKey` note, not tried on a phone):** in full screen an up or down swipe on the left half of the video, or the bar beside it, changes brightness; the right half changes volume. The app only watches the pointer (parent `Listener`); nothing is drawn in front of the player, and the meter stays in the black bar. With no bar (under 28 px) the swipe works and no meter shows. Watching swipes on the player is a grey area in YouTube's rule on touch events (Required Minimum Functionality, "Mouseovers"); the user chose this knowingly. The package's own swipe-to-full-screen is off, because a quick swipe down on the video left full screen; a detector behind the player keeps swipe up to enter it when upright, and stops the package's sideways seek from taking vertical swipes. Phone check: slow and quick swipes on both halves, slanted swipes (no jump in the video), taps and sideways seeking as before, notification shade and home swipes change nothing, swipe up when upright.

**`feature/trailer-controls` and `feature/omdb-ratings` are merged into `dev`.** The notes below about them being unmerged are older history. Supabase Realtime public channel access is confirmed on.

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
- **Published test builds:** `v2.0.0-beta.1`, `v2.0.0-beta.2` and `v2.0.0-beta.3` (build 2.0.0+3), all GitHub pre-releases.
- **OMDb ratings (merged):** OMDb key activated; real scores confirmed outside the app on 23 December, not yet seen in the app on a phone.
- **Next, one at a time:** the phone test of `v2.0.0-beta.3` (including the OMDb scores), the two-phone test of Pick Together (step 5 of `docs/pick-together-plan.md`, on `feature/pick-together`), Shareable Cinema DNA Card (`#13`), and Google Auth (queued for the end).
- **Phone check to do:** first swipe after the guest prompt, Watchlist, credit on Profile, data kept after a restart, crash log, country picker, sign-in (the user types the email and password), plus:
  - Trailer: slides start from the real level, volume works beside the film info, brightness resets on exit. Swipes also work on the video itself (see the 23 December note at the top); no meter shows when the black bars are very narrow.
  - Hold-to-Peek on a card.
  - Offline deck with the same and with changed choices, and how long it takes to load on a weak connection.
  - "Check for updates" online and offline. Android may close Pickd when the install permission is changed. A full update cannot be tested until a version newer than 2.0.0 is on GitHub.
  - Afterwards, clear the test picks from the phone.
- **Then:** publishing 2.0.0 as a full release or touching `main` needs the user's own yes. The signing key file is backed up; check that its password is too.
- **After every finished task:** update this file and the tasks file.

Updated 23 December 2026 by Claude Code. Open work is in [taste-engine-tasks.md](taste-engine-tasks.md). The full product roadmap is in [v2-roadmap-ideas.md](v2-roadmap-ideas.md). UI redesign history is in [ui-redesign-handover.md](ui-redesign-handover.md) and [ui-redesign-phone-report.md](ui-redesign-phone-report.md).

## Speed fixes (23 December, merged into `dev`, pull request 8)

21 reported that the 2.0.0 pre-release is very laggy on `TECNO_BG7`. Fixed one commit each. **No phone was connected: no frame rate or start time was measured, so whether the lag is gone is unknown.**

- **Glow behind the deck and details page:** the blur is now made once per poster, not on every frame. In test renders the blur and mask layers are gone and the picture differs from the old one by at most 3 levels of 255. A new glow now waits for its picture before fading in over the old one.
- **Images:** decoded no bigger than shown (posters under 400px; detail stills, quick peek, episode stills, trailer thumbnails). Poster grids ask TMDB for w342 when it is enough, and wide pictures for w780 or w1280 instead of the original. A grid poster cached only at the old size is downloaded again, which matters offline. The next three deck posters load early.
- **Swipes:** Discover no longer rebuilds its screen and header, a drag no longer rebuilds the posters, and reading 1,000 swipes of history went from about 500ms to 45ms in a debug test run.
- **Loading placeholders:** the shimmer is painted directly, not through a mask layer per card. The `shimmer` package is removed.
- **App-wide check:** hidden tabs are offstage with animations paused (go_router), the tab bar watches no providers, the lists build lazily and the details scroll does not rebuild the page. Still layers, not changed: the details wide picture, the card stamp while dragging, and the fade-in of search, mood and trailer items.
- **Impeller, not changed:** a release build of Flutter 3.47.5 can still turn it off with `<meta-data android:name="io.flutter.embedding.android.EnableImpeller" android:value="false" />` inside `<application>` (the engine warns that the opt-out is deprecated). If the lag stays, compare two builds on the phone.
- **Start-up:** Supabase and Hive open together. The splash screen still waits a fixed 520ms, and up to 4s for a new guest sign-in.
- **Logging:** release builds already logged nothing from dio. Debug builds no longer print the access token.
- **First deck load, not changed:** `loadDeck` waits for the account lists, then for every TMDB request of the deck (limits: 10s to connect, 15s to answer), so one slow request holds up the whole deck, and the fill-in requests after it run in turn. Showing the saved deck first is more than a small change: its key leaves out the favourite films and the account, so it could show the wrong picks, and the new deck would have to be added without replacing the cards on screen.
- **Still costs something:** the details page's wide picture has its own `ShaderMask` while scrolling.
- **Phone check, still to do:** swipe and scroll smoothness, the glow on the real screen (banding, the fade between posters), poster sharpness, start-up time, and first deck load on mobile data.

## Where things stand

- **Folder:** `C:\Projects\pickd`
- **Merged into `dev` (`origin/dev` is at `9cf9e06` on 23 December, `main` untouched):** pull requests 6 to 10 (above), and before them:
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
- The TMDB token is in `scripts/keys.local.json` (`TMDB_TOKEN`), never in `run.ps1`. Every build needs `--dart-define-from-file=scripts/keys.local.json`, or no films show. Never print or copy the keys.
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

- **OMDb key:** it is in `scripts/keys.local.json` on 21's computer. It is activated: real scores confirmed outside the app on 23 December, not yet seen in the app on a phone.
- **Building with OMDb:** add `--dart-define-from-file=scripts/keys.local.json` to the build command. `scripts/run.ps1` does this by itself. Without it the scores are simply left out.
- **OMDb licence:** its content is CC BY-NC 4.0, so non-commercial use only.
- **Gradle warnings (non-blocking):** Flutter will soon drop AGP `8.11.1` (wants `>= 9.0.1`) and Kotlin `2.2.20` (wants `>= 2.3.20`).

## Beta 5 fixes (24 December, branch `feature/beta-5-fixes`, from beta 4 `464932e`)

Four approved fixes, one local commit each, not pushed or merged. The groups branch is separate and does not contain them.

- `03104f2` Edit beside YOUR TOP 3 opens the favourites picker, with the current ones picked. Mood, swipes and lists stay.
- `3160ffa` One name each: Seen it, More like this (button: Swipe these), Full screen.
- `b2143c0` A swipe down does nothing. Old `heart` entries still count as saved and show as SAVED.
- Fixed after review (24 December, `beta-5-local`): in `b2143c0` a small wobble down stopped a swipe up from counting, showed the SEEN IT stamp on a card held below its place, and locked the deck for a second after a swipe down. `_NoDownSwipe` in `media_deck.dart` lets the card move down and refuses it only on release.
- `5bbae41` No text under 12. Contrast fixes: red text on raised surfaces is now `love`; the poster glow on details is dimmed (scrim 0.80 and 0.86, was 0.66 and 0.81) and its labels are `textSecondary`. Swipe history no longer overflows at 320 wide with 1.3x text; the mood sheet's country row can also wrap (it only overflowed with the wide test font).

Not tested on a phone. Contrast over the glow is for a pure white poster; text over other artwork was worked out from the colours, not from pictures of real posters.

## Note for Claude

Hey Claude — passing you the baton right as my context window hit the credits roll. Good news: the taste engine works, all 90 tests are green, and **Avengers: Doomsday** actually plays inside Pickd now.

Why did the Android WebView refuse to play YouTube trailers? Because YouTube threw Error 153 ("missing client identity") — basically the streaming equivalent of a bouncer saying *"I don't care if you brought snacks, you're not on the list."* One `origin: 'https://com.pickd.pickd'` later, we're VIP. Good luck with Phase B and Phase C — try not to accidentally dial anyone in 21's contacts while running ADB.
