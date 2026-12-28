# UI redesign tasks

> The current work is in [taste-engine-tasks.md](taste-engine-tasks.md). This page is kept for the design rules and history.

Read [ui-redesign-handover.md](ui-redesign-handover.md) and [ui-redesign-v2-spec.md](ui-redesign-v2-spec.md) first. Work from top to bottom. Run `flutter analyze` and `flutter test` (all green) after each task.

---

## Completed

- [x] **1. Save initial redesign** — Committed on `feature/ui-redesign` (`2ee9ab5`).
- [x] **2. Build Android APK** — Upgraded Gradle to `9.3.1`, added library namespace fallback, replaced broken `open_mail_app` with `url_launcher` (`mailto:`), regenerated launcher icons, built `app-release.apk` (`595b752`).
- [x] **3. Cinema Darkroom v2 UI redesign + 2 review passes** — Full 3-color darkroom rebuild (`a2a9186`), Carbon review fixes (`aba2cb2`), Neon review fixes (`b505028`).
- [x] **4. Core logic & trailer upgrades** — Fixed `SwipeDeckNotifier` pagination + `Love it` save, removed untimed `main.dart` startup hang, added PiP ↔ fullscreen timestamp handoff, landscape rotation, `Open in YouTube` fallback, and `Trailers & Clips` strip (`462ab90`).

---

## Next Up — High-ROI Product Upgrades (Approved by 21)

Implement these 5 upgrades in order on `feature/ui-redesign`, staying strictly inside the 3-color Cinema Darkroom design system (`AppTheme` + `CinemaSurface` + `BouncyTap`), then rebuild the release APK:

- [x] **5.1 Cast + Movie Director on `MovieDetailScreen` (uses existing TMDB key):**
  - Add `TmdbService.getCredits(int id, {required bool isTv})` calling `/${isTv ? 'tv' : 'movie'}/$id/credits`.
  - Return the movie `Director` (from `crew` where `job == 'Director'`) and top 10 `cast` members (`name`, `character`, `profile_path`).
  - Show `DIRECTOR` inside the `CinemaSurface` Facts card for movies (matching TV's `CREATED BY` / `NETWORK`), and add a horizontal `CAST` strip with circular actor portraits (`56px`, `1px AppTheme.line` border, clean initials/icon fallback) + name + character below.

- [x] **5.2 1-Tap Mood Bottom Sheet on `SwipeScreen`:**
  - Tapping the top-right mood pill (`Crime +1`) currently pushes the full 2-screen onboarding flow (`/onboarding/mood` → `/onboarding/taste`).
  - Replace that tap with a `showModalBottomSheet` using the same 2-column `kGenres` cards in a compact sheet, with an `Apply` warm-white pill button that saves `profile.selectedMoodIds` to Hive and reloads `swipeDeckProvider` in 1 tap (do not touch saved favorites). Keep full Taste/Mood editing on `ProfileScreen`.

- [x] **5.3 Remember skipped titles in `GemsScreen`:**
  - Swiping left on `GemsScreen` currently does nothing, so skipped gems come back on refresh or reopen.
  - Record left-swipes via `HiveService.addToSwipeHistory(item, 'skip')` (and `supabaseDbServiceProvider.recordSwipe` when signed in, wrapped in try/catch like `SwipeDeckNotifier`), and remove from swipe history on `_onUndo`.

- [x] **5.4 Preserve `voteAverage` & `year` on Watchlist/Watched for signed-in users:**
  - Signed-in lists loaded from Supabase currently drop TMDB ratings and years (or show `0` / empty) because those fields aren't hydrated.
  - Preserve/hydrate `voteAverage` and `year` cleanly for signed-in `watchlistProvider` and `watchedVaultProvider` items (check local Hive swipe history cache first, and/or persist if Supabase columns exist — do **not** run destructive DB migrations without asking 21).

- [x] **5.5 Optimistic UI on `watched_vault_provider.dart`:**
  - Update `state` immediately in `WatchedVaultNotifier.addMedia`, `remove`, and `clear` for signed-in users (rolling back on error), matching `watchlist_provider.dart` so tapping `Seen it` feels instant instead of waiting on 3 sequential Supabase calls.

- [x] **5.7 Full review of v2, fixes:**
  - `Love it` keeps its LOVED label for guests and is migrated with the watchlist.
  - A late answer no longer replaces the Discover deck, and pages that failed offline are asked for again.
  - Reset recommendations also clears the account's swipe history (not tested against a live account).
  - `Open Email` was removed: `mailto:` starts a blank email and cannot open the inbox.
  - Card gradients, full-width cards, `textMuted` contrast, touch areas and screen reader labels.

- [x] **5.6 Verify, commit, and rebuild APK:**
  - Run `flutter analyze` (expect only the 1 pre-existing `anonKey` note) and `flutter test` (all tests green; add unit/widget tests for any new logic if helpful).
  - Commit on `feature/ui-redesign` (never `main`, never push without 21's approval).
  - Rebuild `build/app/outputs/flutter-apk/app-release.apk` using the `--dart-define` keys from `scripts/run.ps1` and `--dart-define-from-file=scripts/keys.local.json` (which holds `TMDB_TOKEN`) without printing them.

---

## Optional Upgrade (Wait for 21's API Key)

- [ ] **6. OMDb Ratings Strip on `MovieDetailScreen` (IMDb + Rotten Tomatoes + Metacritic):**
  - Blocked until 21 grabs a free key at `omdbapi.com/apikey.aspx` and adds `--dart-define=OMDB_API_KEY=...` to `scripts/run.ps1`.
  - When ready: add `OMDB_API_KEY` to `Env`, fetch `imdb_id` via TMDB `/${isTv ? 'tv' : 'movie'}/$id/external_ids`, fetch OMDb scores (cached), and render a compact 3-column `CinemaSurface` ratings strip on `MovieDetailScreen` strictly in the 3-color palette.

---

## Real-Device & Live-Account QA (Wait for 21's Phone & Approval)

### 7. Test on a real Android phone
21 needs to connect an Android phone with USB debugging on (`adb devices`).
- [ ] Swipe in all 4 directions, Undo, and `Love it` (verify it saves to Watchlist and undoes cleanly).
- [ ] Play a trailer fullscreen, rotate to landscape, pop out to PiP (verify timestamp resumes), expand back to fullscreen, and test `Open in YouTube`.
- [ ] Test 1-tap Mood bottom sheet on Discover and genre chips on Search.
- [ ] Check keyboard on Search, Watchlist search, and Auth forms (no hidden fields).
- [ ] Test Android back button on every screen.
- [ ] Save a title from Detail, force-close and reopen the app, verify it persists.
- [ ] Move a title between Watchlist and Watched (and toggle `Seen it` / `Save` on Detail), restarting in between.
- [ ] Turn off internet and open Discover, Gems, Search, and Detail.

### 8. Test with a live Supabase account (needs 21's approval first)
- [ ] Sign up, sign in, sign out, and reset password (check the emails arrive).
- [ ] Migrate guest picks into the account on sign-in.
- [ ] Edit display name, avatar, and password.
- [ ] Move titles between lists, verify ratings/years persist, and restart.

### 9. Finish & Ship
- [ ] Replace old screenshots in `assets/screenshots/` referenced by `README.md` with fresh v2 phone captures.
- [ ] Confirm with 21 before pushing `feature/ui-redesign` and opening a PR to `dev`.
