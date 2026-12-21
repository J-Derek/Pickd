# Taste Engine & V2 Handover

Updated 21 December 2026, from **Antigravity to Claude Code**. Open work is in [taste-engine-tasks.md](taste-engine-tasks.md). The full product roadmap is in [v2-roadmap-ideas.md](v2-roadmap-ideas.md). UI redesign history is in [ui-redesign-handover.md](ui-redesign-handover.md) and [ui-redesign-phone-report.md](ui-redesign-phone-report.md).

## Where things stand

- **Folder:** `C:\Projects\pickd`
- **Merged into `dev` (`35c7747`, pushed to `origin/dev`, `main` untouched):**
  - `feature/taste-engine` — Taste Engine v2 (`78ab49d`, `0d5cc8a`), `How Pickd works` sheet + updated `README.md` (`235090a`), YouTube trailer Error 152/153 fix + loading/timeout fallback (`b4fa37a`, `bd4f000`, `756f59a`), external TMDB links on Detail (`63f7028`), and `docs/v2-roadmap-ideas.md` (`e6642f4`).
- **Current active branch:** `feature/v2-quick-wins` (HEAD `143f83a`, **NOT pushed or merged yet**).
- **Checks:**
  - `flutter analyze`: 1 pre-existing info only (`anonKey` deprecated in `lib/main.dart:30`).
  - `flutter test`: **90/90 passed**.
- **Install file:** `build/app/outputs/flutter-apk/app-release.apk` (**60.0 MB**), built from `143f83a` with all 3 `--dart-define` keys from `scripts/run.ps1`. **Not yet installed on `TECNO_BG7`.**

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

### Built on `feature/v2-quick-wins` (`143f83a`, NOT pushed yet)
- **#8 TV Commitment & Cliffhanger Badge:** `lib/core/utils/tv_commitment.dart` + compact `CinemaSurface` badge in `MovieDetailScreen._seriesInfo` (`Weekend binge` / `Short run` / `Long haul` / `Heads up: Canceled`).
- **#9 Watchlist Roulette ("Pick 1 For Me"):** `lib/features/watchlist/widgets/roulette_sheet.dart` + `Pick for me` pill in `WatchlistScreen` (6-tick haptic shuffle, strict 1-reroll cap).
- **#7 "Watchable Tonight" Filter:** Guarded `appPrefs` Hive box in `hive_service.dart`, `kStreamingProviders` in `mood_config.dart`, optional `watchProviderIds` / `watchRegion` / `maxRuntimeMinutes` in `TmdbService.discover*` + `DiscoveryService` (Discover-primary mode when active), and chips in `MoodSheet`.
- **#10 "Spin a Deck From This Film":** `DiscoveryService.buildMicroDeck(MediaItem seed)` (15 unique picks excluding seed), `lib/features/detail/screens/micro_deck_screen.dart` reusing `MediaDeck`, `/micro-deck` route in `lib/app.dart`, and `Spin deck` pill on `MovieDetailScreen`.
- Tests added in `test/v2_quick_wins_test.dart` (full suite **90/90 passed**).

## Not tested on a real phone yet

- The 4 new Phase A Quick Wins (`143f83a`) on `TECNO_BG7` (APK is built at `60.0 MB`, just needs `adb install -r` when plugged in).
- Tapping a Cast/Director/Poster link on `TECNO_BG7` to verify external browser redirect (`63f7028`).
- Signed-in cloud sync flows (**Task 3**).

## Known gotchas & notes

- **Bonus catch from phone test:** `The Matrix` (already in 21's Top 3 favourites) showed up in Discover at card 37. Worth excluding favourite IDs from Discover candidates later.
- **OMDb key (Phase B):** 21 said his `OMDB_API_KEY` is in his **Gmail for 21 December 2026**. Antigravity did not have a Gmail plugin connected — ask 21 to drop `--dart-define=OMDB_API_KEY=...` into `scripts/run.ps1` if you cannot read Gmail either.
- **Gradle warnings (non-blocking):** Flutter will soon drop AGP `8.11.1` (wants `>= 9.0.1`) and Kotlin `2.2.20` (wants `>= 2.3.20`).

## Note for Claude

Hey Claude — passing you the baton right as my context window hit the credits roll. Good news: the taste engine works, all 90 tests are green, and **Avengers: Doomsday** actually plays inside Pickd now.

Why did the Android WebView refuse to play YouTube trailers? Because YouTube threw Error 153 ("missing client identity") — basically the streaming equivalent of a bouncer saying *"I don't care if you brought snacks, you're not on the list."* One `origin: 'https://com.pickd.pickd'` later, we're VIP. Good luck with Phase B and Phase C — try not to accidentally dial anyone in 21's contacts while running ADB.
