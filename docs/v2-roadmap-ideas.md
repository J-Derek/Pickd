# Pickd — Next-Level Product & Feature Roadmap

Curated from `/btw` product & API strategy session with 21. Ordered by ROI and execution tier.

---

## Tier 1 — Immediate Polish & Core Upgrades (Post-Trailer Pass)

1. **OMDb Multi-Source Ratings on Detail (`omdbapi.com` — Free 1,000 req/day)**
   - Fetch `imdb_id` via TMDB `external_ids`, query OMDb (cached), and render **IMDb · Rotten Tomatoes · Metacritic** scores in a `CinemaSurface` ratings strip on `MovieDetailScreen` (strictly 3-color palette).
   - Config: `--dart-define=OMDB_API_KEY=...` in `scripts/run.ps1`.
2. **Director + Circular Cast Row on `MovieDetailScreen` (TMDB `/credits`)**
   - Uses existing TMDB token (zero new API). Adds Movie Director to the Facts card and a horizontal `CAST` portrait strip.
3. **1-Tap Quick Mood Bottom Sheet on `SwipeScreen`**
   - Tapping the top-right mood pill opens an in-place `CinemaSurface` bottom sheet to toggle tonight's vibes and reload the deck immediately (keep full Mood + Taste editing on Profile).
4. **Remember Skipped Titles in `GemsScreen`**
   - Record left-swipes on Hidden Gems to `HiveService` / Supabase so skipped gems do not reappear on refresh/reopen.
5. **Preserve Ratings & Years on Signed-In Watchlist**
   - Store or hydrate `voteAverage` and `year` for signed-in Watchlist/Watched items so cards stay rich after reload.
6. **Optimistic State Updates in `watched_vault_provider.dart`**
   - Update local `WatchedVaultNotifier` state immediately before Supabase calls so `Seen it` feels instant.

---

## Tier 2 — Quick-Win Differentiators (Pure TMDB + Local Math, 1–2 Days)

7. **"Watchable Tonight" Filter (My Services + `< 95 min` Time-Box)**
   - Let users pick the streaming services they pay for once + a quick `< 95 min` / `Any` toggle so every card in the deck is immediately watchable tonight.
8. **TV "Commitment & Cliffhanger" Badge**
   - Combine TMDB `status`, `number_of_episodes`, and `episode_run_time` into an honest badge on TV cards/Detail (`Weekend Binge · 7h total · Ended` vs `Long Haul · 64h · Returning` vs `Heads up: Canceled`).
9. **Watchlist Roulette — "Pick 1 For Me" (1-Reroll Cap)**
   - Button on `WatchlistScreen` that filters saved titles by tonight's mood/runtime, runs a tactile film-strip shuffle with haptic ticks, and lands on one pick — capped at **1 reroll** to kill decision paralysis.
10. **"Spin a Deck From This Film" (Micro-Vibe Rabbit Hole)**
    - Action on Detail / Watched cards that pulls that film's TMDB keywords (`neo-noir`, `time loop`, `heist`), director, and recommendations to spin up an instant 15-card micro-deck.

---

## Tier 3 — Flagship Viral & Retention Features (V2)

11. **"Pick Together" — Live Match Rooms (Supabase Realtime)**
    - 1-tap 4-character room code or share link (works for guests too, zero sign-up wall).
    - Syncs a shared 15-card mood deck across 2+ phones via **Supabase Realtime**; triggers an instant **"TONIGHT'S PICK"** reveal when everyone swipes right on the same title.
12. **Hold-to-Peek Muted Trailer Preview on Deck Cards**
    - Press-and-hold any card in `MediaDeck` to crossfade into a muted trailer preview inside the card frame; release to keep swiping.
13. **Shareable `9:16` "Cinema DNA" Card**
    - Auto-generated darkroom taste card on Profile (signature sub-vibe, era leaning, pickiness rate, Top 3 posters) with 1-tap export to IG Stories / WhatsApp.
14. **Commute / Airplane Offline Deck Pre-Cache**
    - Quietly pre-cache the next 25 deck cards + poster thumbnails on Wi-Fi so Discover swipes offline and flushes saves when back online.

---

## Optional Supplementary APIs Evaluated
- **Keep TMDB** as core engine.
- **OMDb API:** Best add-on for IMDb / Rotten Tomatoes / Metacritic scores.
- **Trakt API:** Optional trending/community sync & scrobbling.
- **TVmaze API:** Keyless CC BY-SA fallback for TV episode schedules.
- **Fanart.tv API:** Transparent HD movie title logos for Detail headers.
