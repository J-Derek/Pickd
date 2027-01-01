# Pickd design system — Cinema Darkroom

The poster is the interface. Posters stay whole and unobscured at rest; everything around them is matte obsidian glass, crisp `1px` hairlines, and restrained Pickd Aqua.

The values below live in `lib/core/config/app_theme.dart`. Use `AppTheme` and the shared widgets. Do not write colors, fonts, or corner sizes into a screen.

## Rules

1. **Strictly 3 color families.** Obsidian/Film-Stock (neutrals), Pickd Aqua (brand/active/saved), and Cinema Crimson (destructive/skip/heat). No gold, purple, or stray hues.
2. **No fuzzy neon glows.** Depth comes from surface contrast, `1px` translucent hairline borders, and dark drop shadows — never colored outer halos.
3. **Never crop or cover a poster at rest.** Posters keep their `2:3` shape with a `1px` hairline rim. Specular sheen is drag-only (`0%` when idle); swipe hints sit outside the poster.
4. **Every screen has loading, empty, and error states** with one clear next step.
5. **Reduced motion respected.** All animations check `MediaQuery.disableAnimationsOf(context)`.

## Color (3 Families)

| Token | Value | Use |
|---|---|---|
| `bgPrimary` | `#09090B` | Deep obsidian canvas |
| `bgSurface` | `#121317` | Cards, sheets, nav bar base |
| `bgElevated` | `#1B1D22` | Controls, inputs, chips |
| `line` / `lineStrong` | `white @ 8%` / `15%` | `1px` hairline borders |
| `textPrimary` | `#F4F1EA` | Warm film-stock white (headlines, primary CTAs) |
| `textSecondary` | `#A6AAB2` | Supporting text, metadata |
| `textMuted` | `#858A93` | Kickers, inactive icons, hints |
| `pick` / `onPick` | `#5CE1E6` / `#062024` | Saved state, active indicator, rating star, focus |
| `pickTint` / `pickMuted` / `pickBright` | `aqua @ 11%` / `#2B8A91` / `#9AF3F7` | Selected fills, subtle tracks, sheen peak |
| `error` / `errorTint` / `love` | `#E05252` / `crimson @ 13%` / `#FF8A80` | `error`: icons, borders, text on dark surfaces. `love`: red text on raised surfaces and the poster glow |

Text directly on a poster glow is `textSecondary` or brighter, never `textMuted`.

## Type

Bundled in `assets/fonts` under the SIL Open Font License:
- `AppTheme.title(size)`: Bricolage Grotesque, `w800`, drawn at 70% of `size` (never below 12) because it is wide, `1.08` line height, `-0.02em` spacing, optical size matching the drawn size.
- `AppTheme.kicker()`: Plus Jakarta Sans, `12px`, `w700`, uppercase, `letterSpacing: 1.4`.
- `AppTheme.text(size)`: Plus Jakarta Sans (`15–16px` body, `14px` meta, `12px` labels, nothing smaller; heaviest weight `800`).

## Shared widgets (`lib/core/widgets`)

- `CinemaSurface`, `BouncyTap`, `StaggeredReveal`, `SpecularSheen`, `SlidingSegmentedPill`
- `Poster`, `PosterButton`, `posterGrid`, `MediaDeck`, `MediaMeta`, `MediaRow`
- `AmbientBackdrop`, `StateMessage`, `ShimmerCard`, `DeckSkeleton`
- `ClearableTextField`, `PasswordField`, `BusyButton`, `FormError`, `confirm`, `showCustomSnackBar`
