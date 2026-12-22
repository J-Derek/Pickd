# Taste Engine & V2 Tasks

> **Start with "Latest status" at the top of `taste-engine-handover.md`.** Open now: Pick Together rooms, Cinema DNA card, real phone check of `feature/trailer-controls` (film info, brightness/volume slides, GitHub update checker, Hold-to-Peek, and Offline 25-card deck cache are all done — 127/127 tests pass).

Read [taste-engine-handover.md](taste-engine-handover.md) first. Full product roadmap is in [v2-roadmap-ideas.md](v2-roadmap-ideas.md).

## Done

- [x] Six faults from the phone test, plus six found in review (`331ff6d`)
- [x] Picks learn from swipes, ratings and favourites
- [x] Hidden gems no longer shows very famous films
- [x] **Task 1 — Taste Engine v2** (`78ab49d`, `0d5cc8a`): favourite decay, hub dampening, safer surprises, faster page 1 (`<= 10` calls), `reasonFor` cleared on `page == 1`, verified with `tool/taste_compare`
- [x] **Task 2 — Real phone test on `TECNO_BG7`**: tab switch keeps card, Details top bar under clock, fullscreen trailer `ROTATION_90` + Back -> `ROTATION_0`, PiP pop-out + resize, `Open in YouTube`, Close `X`, `Seen it`, `Undo`, offline search message, 30+ real swipes + page 2, `Leave Pickd?`, `Reset recommendations?` dialog, 0 Flutter crashes
- [x] Trailer Error 152/153 fix (`origin: 'https://com.pickd.pickd'`, `privacyEnhancedMode: false`) + loading spinner + 10s timeout fallback replacing WebView (`b4fa37a`, `bd4f000`, `756f59a`) — verified `PlayerState.playing` on *Avengers: Doomsday* over VPN
- [x] External TMDB links on Cast, Director, TV Creators, TV Network, Hero Poster, and Where to Watch chips (`63f7028`)
- [x] In-app **How Pickd works** sheet in Profile + updated `README.md` (`235090a`)
- [x] Merged `feature/taste-engine` into `dev` (`35c7747`, pushed `origin/dev`)
- [x] **Phase A — Tier 2 Quick Wins** on `feature/v2-quick-wins` (`143f83a`, 90/90 tests, APK built 60.0 MB):
  - [x] `#8` TV Commitment & Cliffhanger Badge
  - [x] `#9` Watchlist Roulette ("Pick 1 For Me", 1-reroll cap)
  - [x] `#7` "Watchable Tonight" Filter (`My Services` + `< 95m`)
  - [x] `#10` "Spin a Deck From This Film" (`MicroDeckScreen`)

## 1. Phone check of Phase A

- [x] Installed on `TECNO_BG7` and all four features checked
- [x] Cast link opens TMDB in the browser
- [x] Favourites are kept out of Discover
- [x] Let people choose their country for streaming services (`fix/pre-release`)
- [ ] Check on the phone: change the country, Apply, and look at Discover, Gems and "Where to watch"
- [ ] Decide whether shops such as "Apple TV Store" should be left out of the service list
- [ ] Count a swipe that starts within 0.2 seconds of the last one

## 2. Task 3 — Signed-in test (needs 21's email and password)

- [ ] Sign up from a guest and check that the picks carry over.
- [ ] Sign out and in again, and on a cleared app: do the picks still match?
- [x] Hidden gems read the account's lists too (`fix/pre-release`).
- [x] Reset lasts after a restart for signed-in users (`fix/pre-release`).
- [ ] Check both with a real account.

## 3. Phase B — OMDb Multi-Source Ratings (`#1`)

- [ ] Get `OMDB_API_KEY` (21 says it is in his Gmail from 21 December 2026) and keep it in `scripts/keys.local.json` (ignored by Git, as `run.ps1` is public).
- [ ] Add `TmdbService.getExternalIds(id, isTv: ...)` + cached `lib/core/services/omdb_service.dart`.
- [ ] Render **IMDb · Rotten Tomatoes · Metacritic** in a `CinemaSurface` strip on `MovieDetailScreen` (hidden gracefully when key is empty).

## 4. Phase C — Tier 3 Flagship (`feature/v2-flagship`, after 21's yes)

- [ ] `#11` **"Pick Together" Live Match Rooms** — Supabase Realtime Broadcast + Presence (0 new Postgres tables, 4-char code, guest-friendly). Plan reviewed and updated: `docs/pick-together-plan.md`. Not started; waits for the user's go-ahead.
- [ ] `#13` **Shareable 9:16 Cinema DNA Card** — `RepaintBoundary.toImage` (ask 21 before adding `share_plus` + `path_provider`).
- [ ] `#12` **Hold-to-Peek Quick Preview** — instant darkroom preview sheet (backdrop, 2-line hook, streaming badges, runtime/commitment badge, 1-tap `Play trailer`) instead of WebView-in-swiper.
- [ ] `#14` **Offline 25-Card Deck Pre-Cache** — Hive snapshot + `DefaultCacheManager` poster warm-up + offline save queue.

## 5. Release (only when 21 says so)

- [x] Merge `feature/v2-quick-wins` into `dev`
- [ ] Merge `dev` into `main`
- [ ] New TMDB key, and ask TMDB about its terms
