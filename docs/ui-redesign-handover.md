# UI redesign handover

> The current work is in [taste-engine-handover.md](taste-engine-handover.md). This page is kept for the design rules and history.

Updated 18 December 2026, when work handed back from Antigravity to Claude Code. The open work is in [ui-redesign-tasks.md](ui-redesign-tasks.md) and the full Cinema Darkroom v2 visual spec is in [ui-redesign-v2-spec.md](ui-redesign-v2-spec.md).

## In short

- **Folder:** `C:\Projects\pickd`
- **Branch:** `feature/ui-redesign` (started from `main` at `c49e4ea`). **Everything is committed cleanly** — working tree is clean. Do **not** commit to `main` and do **not** push until 21 approves.
- **Release APK built and verified:** `build/app/outputs/flutter-apk/app-release.apk` (42.1 MB).
- **Analyzer & tests:** `flutter analyze` has only 1 pre-existing info (`anonKey` deprecated in `lib/main.dart:30`). `flutter test` passes **34/34** tests.
- **Not yet tested on a physical Android phone** (`adb devices` was empty) and **not yet tested with a live Supabase account**.

## Commit history on `feature/ui-redesign`

| Commit | Summary |
|---|---|
| `2ee9ab5` | Initial UI redesign committed (149 files from Claude Code) |
| `595b752` | Android build fixed: Gradle `9.3.1`, `open_mail_app` replaced with `url_launcher` (`mailto:`), launcher icons regenerated, star-rating claim removed from `docs/CLAUDE.md` |
| `a2a9186` | **Cinema Darkroom v2 redesign** across all screens (`docs/DESIGN.md`, `app_theme.dart`, `motion.dart`, `cinema_surface.dart`, grounded frosted `MainShell`, Cinema Control Rail on `MediaDeck`, 2-col `MoodSelectionScreen`, hero lockup on `MovieDetailScreen`, single-switcher `WatchlistScreen`, dark-glass `ProfileScreen`) |
| `aba2cb2` | First review fixes: symmetric `MediaRow(compact: true)` padding, `48×48` Watchlist menu hit target + long-press sheet, `Semantics(button: true)` on custom pills, Detail top-right `Seen it` orb + 4-line `Read more`, Search quick-mood chips + quick-save, `#09090B` nav/launch colors, framed floating trailer, deleted unused `underline_tabs.dart` |
| `b505028` | Second review fixes: removed duplicate poster when `backdropPath == null`, `1.3x` text-scale Watchlist grid + `SlidingSegmentedPill` + `ProfileScreen` stats bar, genre-backed Search chips (`discoverMovies` + `discoverTv`), `Saved` + `Seen it` mutual exclusivity |
| `462ab90` | Logic & trailer upgrades: fixed `SwipeDeckNotifier` `_deckIndex` pagination + `_loadingMore` lock, `Love it` saves to Watchlist (+ undo cleanup), removed untimed pre-`runApp` `signInAnonymously()` hang, PiP ↔ fullscreen `startSeconds` handoff, landscape rotation in fullscreen trailer, `Open in YouTube` fallback, `Trailers & Clips` strip on Detail |

## The v2 design rules ("Cinema Darkroom")

21 rejected the v1 redesign as too flat/AI-looking and locked a strict **3-color Cinema Darkroom** aesthetic (full spec in [ui-redesign-v2-spec.md](ui-redesign-v2-spec.md) and [DESIGN.md](DESIGN.md)):

1. **Strictly 3 color families** — Obsidian/Film-Stock (`#09090B`, `#121317`, `#1B1D22`, `#F4F1EA`), Pickd Aqua (`#5CE1E6` + tint/muted/bright), and Cinema Crimson (`#E05252` + tint/soft). No gold, purple, or stray hues.
2. **No fuzzy neon glows** (`BoxShadow` colored halos) and **no floating pill-in-a-pill bottom dock**. Depth comes from matte surface contrast, `1px` translucent hairline borders (`AppTheme.line` / `AppTheme.lineStrong`), and dark elevation shadows.
3. **Posters stay whole and unobscured at rest** (`2:3`, `1px` rim). Specular sheen is drag-only (`0%` at rest); swipe hints sit outside the poster.
4. **No infinite `AnimationController.repeat()`** in widgets tested by `pumpAndSettle()`. All animations respect `MediaQuery.disableAnimationsOf(context)`.

## Key architecture & build notes

- **Android build:** Gradle `9.3.1` (`android/gradle/wrapper/gradle-wrapper.properties`) + library namespace fallback (`android/build.gradle.kts`) + `open_mail_app` removed (used removed v1 embedding `Registrar` on Flutter 3.47; replaced with `url_launcher` `mailto:` in `auth_screen.dart`).
- **Build command:** Always build with `SUPABASE_URL` and `SUPABASE_ANON_KEY` from `scripts/run.ps1`, plus `--dart-define-from-file=scripts/keys.local.json`, which holds `TMDB_TOKEN` — **never print or copy them**. Run one heavy Gradle build at a time (16 GB RAM).
- **Watchlist / Watched invariant:** Both lists share one stored record per title. Whenever moving or toggling a title between `watchlistProvider` and `watchedVaultProvider`, **always remove from the old list first, then add to the new list**.
- **Test-safety strings:** `test/screens_test.dart` asserts exact headings (`What are you in the mood for?`, `Pick 3 you already love`, `Nothing saved yet`, `Trending this week`, `Keep your watchlist safe`, `No swipes yet`, `Create your account`, `Choose a new password`, `Edit profile`, `New password again`, `Keep swiping as a guest`) at `360 × 640` with `1.3x` text scale. `test/media_deck_test.dart` asserts semantics labels `Save`, `Skip`, `Seen it`, `Undo` at `360 × 568` with `1.3x` text scale. Keep all 27 tests passing.

## What was checked vs not checked

- **Checked:** `flutter analyze` (1 pre-existing `anonKey` note), `flutter test` (34/34 pass), `flutter build apk --release` (`42.1 MB` APK built cleanly).
- **Not checked:** Physical Android phone QA (swipe feel, trailer playback, landscape rotation, keyboard, back button, offline, restart persistence), live Supabase account flows, and updated screenshots in `assets/screenshots/`.
