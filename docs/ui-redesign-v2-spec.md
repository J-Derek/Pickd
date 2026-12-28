# Pickd UI Redesign v2 — Engineering Spec ("Cinema Darkroom")

> **Purpose:** Complete, zero-ambiguity execution blueprint for rebuilding Pickd's UI so it looks and feels like a senior human mobile engineer built it (MUBI × Letterboxd × Apple TV × Linear), **not** an AI-generated template.
>
> **How to use this doc:** Execute strictly Phase 1 → Phase 6 in order. Run `flutter analyze` and `flutter test` after every phase. Do **not** invent new colors, new glows, or new layout patterns outside this spec.

---

## 1. Anti-AI-Slop Rules (Hard Bans)

Every single one of these patterns is **banned**. If you write any of them, delete it immediately:

1. **NO fuzzy neon outer glows (`BoxShadow` with colored `blurRadius` around buttons, orbs, or nav dots).** Depth comes from crisp surface contrast (`#09090B` → `#121317` → `#1B1D22`), `1px` translucent hairline borders (`white @ 8–14%`), and subtle dark drop shadows — never cyan/neon halos.
2. **NO floating pill-inside-a-pill bottom dock.** Use a grounded, edge-to-edge translucent bar with a `0.5px` top hairline border and crisp `10.5px` tab labels.
3. **NO Tinder 4-circle button row on Discover.** Use the custom Cinema Control Rail specified in Section 5.4 (matte rounded-square `Undo` / `Skip` / `Seen it` buttons + solid warm-white `Save` pill).
4. **NO giant solid aqua billboard banners** (kills the old Profile guest box). Large cards stay matte Obsidian (`bgSurface`) with crisp `1px` hairline borders and at most a subtle `10%` radial corner wash.
5. **NO static glare or permanent overlays on movie posters.** At rest, posters are 100% pure and unobscured (`2:3`). Specular sheen is **drag-only** (`0%` opacity when idle). First-time swipe hint sits *outside* the poster artwork.
6. **NO stacked double tab bars** (kills Watchlist's old pill-toggle + underline-tabs stack).
7. **NO icon-only ambiguous buttons without labels or tooltips.** Every action button has either a visible text label (`10.5–11px`) or an explicit `Tooltip` + `Semantics(label: ...)`.
8. **NO infinite `AnimationController.repeat()` inside `MediaDeck` or any widget tested with `pumpAndSettle()`.** Use event-driven animations (`AnimatedSwitcher`, `AnimatedContainer`, `AnimatedScale`, `TweenAnimationBuilder`, one-shot controllers) so `flutter test` `pumpAndSettle()` always settles cleanly.

---

## 2. Strict 3-Color System (`lib/core/config/app_theme.dart`)

The entire app uses **strictly 3 color families** (each with deep, mid, bright, and tinted variants). Zero gold, zero purple, zero stray hues.

### Color 1 — Obsidian & Film-Stock (Neutral Ramp)
```dart
static const bgPrimary     = Color(0xFF09090B); // Deep obsidian canvas
static const bgSurface     = Color(0xFF121317); // Cards, sheets, nav bar base
static const bgElevated    = Color(0xFF1B1D22); // Controls, inputs, chips
static const line          = Color(0x14FFFFFF); // 1px hairline border (white @ 8%)
static const lineStrong    = Color(0x26FFFFFF); // Focused/active hairline (white @ 15%)
static const textMuted     = Color(0xFF858A93); // Kickers, inactive icons, hints
static const textSecondary = Color(0xFFA6AAB2); // Supporting copy, metadata
static const textPrimary   = Color(0xFFF4F1EA); // Warm film-stock white (headlines, primary CTA)
```

### Color 2 — Pickd Aqua (Brand Signature — Deep, Tint, Muted, Base, Bright)
```dart
static const onPick     = Color(0xFF062024); // Deep teal ink on aqua
static const pickTint   = Color(0x1C5CE1E6); // 11% tint for selected cards/pills/corner wash
static const pickMuted  = Color(0xFF2B8A91); // Muted teal for subtle borders/tracks
static const pick       = Color(0xFF5CE1E6); // Saved state, active indicator bar, rating star, focus ring
static const pickBright = Color(0xFF9AF3F7); // Hairline sheen peak
```

### Color 3 — Cinema Crimson (Semantic Destructive & Heat — Tint, Base, Soft)
```dart
static const errorTint = Color(0x22E05252); // 13% crimson tint (error banner, skip press)
static const error     = Color(0xFFE05252); // Skip icon, error border, destructive icons
static const love      = Color(0xFFFF8A80); // Soft crimson (Love it stamp, error text)
```

### Typography (`AppTheme`)
Keep bundled `SofiaSansExtraCondensed` and `SofiaSans` (zero new packages/assets):
- `AppTheme.title(double size)`: `SofiaSansExtraCondensed`, `w800`, `height: 0.98`, `color: textPrimary`.
- `AppTheme.kicker([Color color = textMuted])`: `SofiaSans`, `11px`, `w700`, `letterSpacing: 1.4`, `color: color` — always rendered uppercase for editorial section labels (`STEP 01 / 02`, `STREAMING ON`, `YOUR TOP 3`).
- `AppTheme.text(double size, {int weight = 500, Color color = textPrimary, double? height})`: `SofiaSans`.

### Input & Button Theme Defaults (`AppTheme.theme`)
- **Inputs:** `borderRadius: BorderRadius.circular(14)` (replaces bulky `27px` pills), `fillColor: bgElevated`, `enabledBorder: 1px line`, `focusedBorder: 1.5px pick`, `errorBorder: 1.5px error`.
- **FilledButton:** `backgroundColor: textPrimary`, `foregroundColor: bgPrimary`, `minimumSize: Size(64, 52)`, `shape: StadiumBorder()`.
- **Corner Radii:** `radiusSmall = 10`, `radius = 14`, `radiusCard = 16`, `radiusPosterHero = 18`, `radiusSheet = 24`.

---

## 3. Motion & Tactile Effects (`lib/core/widgets/motion.dart`)

Real, snappy, shadcn / Linear-grade micro-interactions — **event-driven** (never slow, never floaty, never blocking `pumpAndSettle()`):

1. **`BouncyTap`** (reusable press wrapper):
   - Scales child `1.0 → 0.96` in `80ms` (`Curves.easeOut`) on `onTapDown`, springs back `160ms` (`Curves.easeOutBack`) on release/cancel.
   - Optional `HapticFeedback` (`selectionClick`, `lightImpact`, or `mediumImpact`).
   - Respects `MediaQuery.disableAnimationsOf(context)` (skips scale if disabled).
2. **`StaggeredReveal`** (snappy entrance wrapper):
   - Uses `TweenAnimationBuilder<double>` with a short delay (`index.clamp(0, 8) * 28ms`), `220ms` `Curves.easeOutCubic`, fading `0 → 1` and sliding `Offset(0, 10) → Offset.zero`.
   - Bypasses immediately if `MediaQuery.disableAnimationsOf(context)` is true.
3. **`SpecularSheen`** (one-shot metallic ticket glint):
   - Triggered by a `bool active` transition (false → true): sweeps a subtle `45°` `LinearGradient` (`transparent → white@18% → transparent`) across the child once in `420ms` (`Curves.easeOutCubic`), then stops cleanly.
   - Used on Mood card selection, Taste favorite selection, and Detail `Save` toggle.
4. **`SlidingSegmentedPill<T>`** (reusable sliding switcher):
   - Matte `bgSurface` container (`radius: 14`, `1px line`, `padding: 3px`) with an `AnimatedAlign` (`220ms`, `Curves.easeOutCubic`) warm-white or `bgElevated` sliding thumb.
   - Used for `All · Movies · TV` on Discover and `To Watch · Watched` on Watchlist.
5. **`CinemaSurface`** (`lib/core/widgets/cinema_surface.dart`):
   - Reusable matte/frosted container: `color: bgSurface`, `borderRadius`, `border: Border.all(color: line, width: 1)`, optional `topSheen: true` (subtle top-edge `1px` `LinearGradient` highlight like shadcn/Linear cards), and optional `aquaCornerWash: true` (subtle top-left radial `pickTint` gradient, zero outer neon glow).

---

## 4. Shared Widgets & Navigation Upgrades

### `MainShell` (`lib/features/shell/main_shell.dart`)
- **Grounded, edge-to-edge frosted bar** (kills both the old square grey box AND the AI floating pill-in-a-pill):
  - `ClipRect` + `BackdropFilter(sigmaX: 20, sigmaY: 20)` over `bgPrimary.withValues(alpha: 0.88)`.
  - Top border: `Border(top: BorderSide(color: AppTheme.line, width: 0.75))`.
  - 5 tabs (`Discover`, `Search`, `Watchlist`, `Gems`, `Profile`) using `GestureDetector` / `InkResponse` with `splashColor: Colors.transparent, highlightColor: Colors.transparent` (zero square grey box!).
  - **Active tab:** Top-aligned `AnimatedContainer` indicator bar (`width: 20, height: 2, radius: 1, color: AppTheme.pick`), crisp `textPrimary` icon (`22px`), `10.5px` `w600` label in `textPrimary`.
  - **Inactive tab:** `width: 0` indicator bar, `textMuted` icon & label.
  - Triggers `HapticFeedback.selectionClick()` on tap.
  - Keep `PopScope` back-to-Discover and exit dialog intact.

### `AmbientBackdrop` (`lib/core/widgets/ambient_backdrop.dart`)
- Upgrade blur visibility so posters genuinely light the top of the screen:
  - Upper `65%` blurred poster image (`ImageFilter.blur(sigmaX: 44, sigmaY: 44)`) at `opacity: 0.34`, masked with a vertical `LinearGradient` (`black@100%` at top → `black@55%` at 45% → `transparent` at 72%) over `bgPrimary`.
  - Crossfades smoothly in `350ms` via `AnimatedSwitcher` (event-driven, settles cleanly).

### `Poster` (`lib/core/widgets/poster.dart`)
- Always `2:3` aspect ratio.
- Wrap in a `Container` with `foregroundDecoration: BoxDecoration(borderRadius: ..., border: Border.all(color: AppTheme.line, width: 1))` so dark posters never melt into `#09090B`.
- Hero posters (`radiusPosterHero = 18`) get a soft dark shadow (`Colors.black.withValues(alpha: 0.55), blurRadius: 28, offset: Offset(0, 14)` — dark elevation shadow only, never colored).

### `MediaMeta` (`lib/core/widgets/media_meta.dart`)
- Rating star icon (`LucideIcons.star` / `Icons.star_rounded`) in `AppTheme.pick`, rating number in `AppTheme.textPrimary` (`w700`), separated by crisp `·` dots from year, runtime/seasons, and genres in `AppTheme.textSecondary`.

---

## 5. Screen-by-Screen Blueprint

> **Test-Safety Contract:** Keep EVERY exact string asserted by `test/screens_test.dart` and `test/media_deck_test.dart` intact (listed in bold below). Every screen must render with zero overflow on `360 × 640` at `1.3x` text scale.

### 5.1 `SplashScreen` (`lib/features/onboarding/screens/splash_screen.dart`)
- `#09090B` canvas with a subtle centered radial `pickTint` glow behind the Pickd logo.
- One-shot entrance (`TweenAnimationBuilder`: `scale 0.92 → 1.0`, `opacity 0 → 1`, `420ms`) + `SpecularSheen` sweep + tracked kicker `STOP SCROLLING · START WATCHING`.

### 5.2 `MoodSelectionScreen` (`lib/features/onboarding/screens/mood_selection_screen.dart`)
- **Header:** Thin `2px` progress bar (`50%` filled in `pick`, `bgElevated` track), `STEP 01 / 02` kicker, headline **`What are you in the mood for?`** (`34px` condensed, keep exact text for tests!), concise subtitle `Pick one or more vibes.`.
- **Body:** **2-column Editorial Mood Card Grid** (`GridView.builder` / `SliverGrid`, `crossAxisCount: 2`, `mainAxisSpacing: 10`, `crossAxisSpacing: 10`, `childAspectRatio: 1.55` — adjust dynamically on `textScale > 1.15` so it never overflows at `1.3x`!).
  - Update `mood_config.dart` to give each mood a crisp Lucide icon and a 2–3 word cue (e.g., Action → `Fast & kinetic`, Comedy → `Sharp & light`, Crime → `Dark & gritty`, Drama → `Deep & human`, Horror → `Tense & eerie`, Sci-Fi → `Vast & strange`, Thriller → `Edge of seat`, Mystery → `Twists & clues`, Romance → `Warm & close`, Animation → `Crafted worlds`, Adventure → `Big & bold`, Documentary → `Real stories`, Family → `Watch together`, Fantasy → `Myth & magic`).
  - Each card: `BouncyTap` + `SpecularSheen(active: selected)` + `CinemaSurface(radius: 16)`:
    - Unselected: `bgSurface`, `1px line`, `textSecondary` icon, `21px` condensed title, `12px` muted cue.
    - Selected: `pickTint` fill, `1.5px pick` border, `pick` icon, crisp check badge top-right.
- **Footer:** Gradient scrim into `bgPrimary`, live counter (`2 moods selected`), full-width warm-white `Next` pill button (`BouncyTap`).

### 5.3 `TasteProfileScreen` (`lib/features/onboarding/screens/taste_profile_screen.dart`)
- **Header:** `2px` progress bar (`100%` `pick`), `STEP 02 / 02` kicker, headline **`Pick 3 you already love`** (exact text for tests!).
- **Film-Strip Selection Tray:** Compact `CinemaSurface` (`radius: 14`, `padding: 10`) holding **3 mini `2:3` poster slots (`28×42`)** that animate in (`AnimatedScale`) as films are picked, plus `X / 3` counter.
- **Search:** Matte search field (`radius: 14`).
- **Grid:** 3-column `2:3` poster grid (`10px` gap) with `BouncyTap`, `1px line` frames, `2px pick` border + top-right check badge when selected.
- **Footer:** Warm-white CTA button (`Start discovering`).

### 5.4 `SwipeScreen` & `MediaDeck` (`lib/features/swipe/screens/swipe_screen.dart`, `lib/core/widgets/media_deck.dart`)
- **Background:** Live `AmbientBackdrop` lit by top card's poster.
- **Top Bar:**
  - Left: `SlidingSegmentedPill` (`All · Movies · TV`, `height: 36`).
  - Right: Matte `bgElevated` mood pill (`1px line`, sliders icon + active mood label, `height: 36`).
- **Center Stage (`MediaDeck`):**
  - `2:3` poster (`radiusPosterHero = 18`, `1px lineStrong` rim, dark elevation shadow).
  - Live depth stack: card #2 peeks `10px` below at `0.94` scale & `0.5` opacity, rising smoothly as card #1 drags.
  - **Drag-only specular glare:** Subtle diagonal white sheen (`max 10%` opacity) proportional to `percentThresholdX.abs()` — strictly `0%` at rest!
  - **Drag stamps:** Crisp matte-obsidian tilted badges (`SAVED` `pick`, `SKIP` `error`, `SEEN IT` `textPrimary`, `LOVE IT` `love`) with `1.5px` colored border.
  - **First-time hint:** Slim dismissible bar placed cleanly *below* the top bar or *above* the title lockup — never covering the poster!
- **Title Lockup (below poster):** `AnimatedSwitcher` (`180ms`) crossfading bold condensed title (`26–28px`, max 1 line on small phones, 2 lines max) + `MediaMeta` line (`★ 8.4 · 2024 · Sci-Fi, Drama`).
- **Cinema Control Rail (replaces Tinder 4-circle row — zero neon glows!):**
  - Clean horizontal row with `10px` gaps:
    - **`Undo`** (`Semantics(label: 'Undo')`): `46×46` matte rounded-square (`radius: 14`, `bgElevated`, `1px line`), muted `10.5px` label underneath.
    - **`Skip`** (`Semantics(label: 'Skip')`): `48×48` matte rounded-square (`radius: 14`, `bgElevated`, `1px line`, `error` `X` icon, `errorTint` press fill), `10.5px` label underneath.
    - **`Save`** (`Semantics(label: 'Save')`): **Hero warm-white `#F4F1EA` pill** (`height: 48`, `padding: horizontal 22`, `StadiumBorder`, `bgPrimary` bookmark icon + bold **`Save`** text — crisp, unmistakable, zero neon AI glow!).
    - **`Seen it`** (`Semantics(label: 'Seen it')`, only when `allDirections == true`): `48×48` matte rounded-square (`radius: 14`, `bgElevated`, `1px line`, eye icon), `10.5px` label underneath.
  - Keep compact vertical spacing so `MediaDeck` passes the `360 × 568` at `1.3x` text scale test with zero overflow!

### 5.5 `GemsScreen` (`lib/features/gems/screens/gems_screen.dart`)
- Shares `MediaDeck` (`allDirections: false`) + live `AmbientBackdrop`.
- **Header:** Left = diamond icon + `Hidden gems` (`24px` condensed) with `UNDER-THE-RADAR` micro-kicker. Right = compact matte `Classics` toggle pill (`pickTint` + `1px pick` border when active).

### 5.6 `MovieDetailScreen` (`lib/features/detail/screens/movie_detail_screen.dart`)
- **Parallax Backdrop Header (`CustomScrollView` + `SliverAppBar`):**
  - Full-bleed `16:10` artwork with multi-stop darkroom scrim into `#09090B`.
  - **No `PICKD` wordmark in header.** Only two matte frosted corner buttons (`42×42`, `radius: 14`, `bgPrimary @ 0.65`, `1px lineStrong`): `Back` (top-left, tooltip `'Back'`) and `Seen it` (top-right, tooltip `'Seen it'`).
- **Editorial Hero Lockup (overlapping bottom of scrim):**
  - Left: Crisp `2:3` mini poster (`92×138`, `radius: 12`, `1px lineStrong`, dark shadow).
  - Right: Bold condensed title (`30px`), `MediaMeta` (`★` in `pick` + score · year · runtime/seasons), and subtle matte genre pills (`bgElevated`, `1px line`).
- **Asymmetric Primary Action Row (`60/40` split):**
  - `Expanded(flex: 3)`: Warm-white `Watch Trailer` pill (`BouncyTap`, play icon).
  - `Expanded(flex: 2)`: `SpecularSheen` + matte `Save` pill (`bgElevated`, `1px lineStrong`) that transitions smoothly to `pickTint` + `1.5px pick` border + `pick` bookmark icon when saved (`Saved`).
- **Content Sections (`StaggeredReveal`):**
  - Synopsis (`15px`, `height: 1.5`, expandable if > 4 lines).
  - `CinemaSurface` (`STREAMING ON` kicker + `44×44` rounded provider logos).
  - `CinemaSurface` 2-column Facts Grid (`STATUS`, `RELEASED / AIRED`, `NETWORK / STUDIO` kickers above `textPrimary` values).
  - TV Seasons `CinemaSurface` row (when TV) with episode count pill + chevron.
  - Horizontal `CAST` (circular portraits) and `MORE LIKE THIS` (`2:3` posters with `1px` rims).

### 5.7 `TvSeasonsScreen` & Trailer Widgets
- Horizontal matte season pills (`bgElevated`, active = warm-white `textPrimary`) + `CinemaSurface` episode cards (`16:9` still thumbnail, `S01 · E04` `pick` kicker, episode title, runtime, 2-line overview).
- `FloatingTrailerPlayer` / `TrailerFullscreenDialog`: `radius: 16`, `1px lineStrong` frame, clean matte controls.

### 5.8 `WatchlistScreen` (`lib/features/watchlist/screens/watchlist_screen.dart`)
- **Header:** `Watchlist` (`32px` condensed) on left + 3 compact `40×40` matte icon buttons (`radius: 12`, `1px line`, with tooltips) on right: `Search`, `Sort`, `Grid/List` toggle.
- **Single Sliding Switcher:** `SlidingSegmentedPill` (`To watch` | `Watched` with counts). **No second underline tab bar stacked beneath it.**
- **Lightweight Type Chips:** Slim horizontal `All` / `Movies` / `TV` chips (`height: 32`, `pickTint` + `1px pick` when selected).
- **Grid / List:**
  - Grid: 3-column `2:3` posters with `1px line` frames, clean 1-line title + `★` rating below; move/remove actions via long-press + subtle top-right frosted mini-button (`28×28`, `bgPrimary @ 0.72`, `⋯` icon) so it never collides with title text.
  - Empty state keeps exact text **`Nothing saved yet`** (for tests!).
- **Hard Guardrail:** Preserve `_move` order (**remove first, then add**) in `watchlist_screen.dart`.

### 5.9 `SearchScreen` (`lib/features/search/screens/search_screen.dart`)
- Sticky matte search bar (`radius: 14`, `1px line`, `1.5px pick` focus border, clear button).
- Default state: Horizontal quick-mood chips + editorial header **`Trending this week`** (keep exact text for tests!) + 3-column `2:3` poster grid with crisp condensed rank badges (`01`, `02`, `03` in `bgPrimary @ 0.82` + `1px lineStrong`, `pick` text for `01`).
- Results state: `CinemaSurface` `MediaRow` items (`2:3` thumb, title, `MediaMeta`, `FILM`/`SERIES` micro-badge, `BouncyTap` quick-save bookmark button).

### 5.10 `ProfileScreen`, `ProfileSheets` & `SwipeHistoryScreen`
- **Account Hero Card (`CinemaSurface` with `aquaCornerWash: true`, `topSheen: true`, `radius: 18`):**
  - Guest: `SYNC YOUR PICKS` kicker, **`Keep your watchlist safe`** (`26px` condensed — exact text for tests!), concise 1-line copy, warm-white `Create free account` pill CTA. **Zero solid neon-aqua billboard box.**
  - Signed-in: Circular avatar (`1.5px pick` ring), display name, email, matte `Edit` pill.
- **3-Column Cinema Stats Bar:** Single `CinemaSurface` with `1px line` vertical dividers showing condensed numerals (`SWIPED`, `WATCHLIST`, `WATCHED`).
- **Your Top 3 Showcase:** `YOUR TOP 3` kicker + `Edit` button on right, followed by 3 evenly spaced, full-width `2:3` posters in a `Row` (`10px` gaps).
- **Grouped Settings Card:** Single `CinemaSurface` with `1px line` horizontal dividers: `Swipe history`, `Include films from 1990 and older` switch, `Reset recommendations`, and `Sign out` (`love` text / `error` icon when signed in). Keep dead controls hidden.
- **`SwipeHistoryScreen`:** Empty state keeps exact text **`No swipes yet`**. Rows show 3-color-only status pills (`SAVED` `pickTint`/`pick`, `SEEN` `bgElevated`/`textPrimary`, `LOVED` `errorTint`/`love`, `SKIPPED` `bgElevated`/`textMuted`) + matte `Undo` pill.
- **`ProfileSheets`:** Keep exact texts **`Edit profile`** and **`New password again`**.

### 5.11 `AuthScreen`, `ResetPasswordScreen`, `AuthGateSheet`
- Pickd emblem + bold condensed headline — keep exact test strings:
  - `AuthScreen`: **`Create your account`**
  - `ResetPasswordScreen`: **`Choose a new password`**
  - `AuthGateSheet`: **`Keep swiping as a guest`**
- Matte inputs (`radius: 14`, `1px line`, `1.5px pick` focus), warm-white primary CTA (`BouncyTap`), error banner (`errorTint` fill, `1px error` border, `love` text).
- `Open Email` was removed after the review: `mailto:` starts a blank email and cannot open the inbox.

---

## 6. Phased Execution Checklist

Run `flutter analyze` (expect only the 1 pre-existing `anonKey` note in `lib/main.dart`) and `flutter test` (all 27 green) after **every single phase**:

- [ ] **Phase 1 — Foundation & Motion:** Update `docs/DESIGN.md`, `lib/core/config/app_theme.dart`, create `lib/core/widgets/motion.dart` (`BouncyTap`, `StaggeredReveal`, `SpecularSheen`, `SlidingSegmentedPill`) and `lib/core/widgets/cinema_surface.dart`, upgrade `ambient_backdrop.dart`, `poster.dart`, `media_meta.dart`, and `lib/features/shell/main_shell.dart`.
- [ ] **Phase 2 — Onboarding:** Update `lib/core/config/mood_config.dart`, `splash_screen.dart`, `mood_selection_screen.dart`, `taste_profile_screen.dart`.
- [ ] **Phase 3 — Discovery:** Upgrade `lib/core/widgets/media_deck.dart` (depth stack, drag-only glare, stamps, non-covering hint, Cinema Control Rail), `swipe_screen.dart`, `gems_screen.dart`.
- [ ] **Phase 4 — Detail & Media:** Rebuild `movie_detail_screen.dart` (parallax scrim, mini-poster hero lockup, 60/40 action row, `CinemaSurface` cards), `tv_seasons_screen.dart`, `floating_trailer_player.dart`, `trailer_fullscreen_dialog.dart`.
- [ ] **Phase 5 — Library, Search, Profile & Auth:** Rebuild `watchlist_screen.dart` (keep `_move` remove-then-add!), `search_screen.dart`, `profile_screen.dart`, `profile_sheets.dart`, `swipe_history_screen.dart`, `auth_screen.dart` (keep `url_launcher`!), `reset_password_screen.dart`, `auth_gate_sheet.dart`.
- [ ] **Phase 6 — Build & Verify:** Run `flutter analyze`, `flutter test` (27/27), commit cleanly on `feature/ui-redesign` (never `main`, never push without 21's approval), and rebuild `build/app/outputs/flutter-apk/app-release.apk` using the `--dart-define` keys from `scripts/run.ps1` without printing them.
