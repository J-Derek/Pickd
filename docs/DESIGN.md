# Pickd design system

The poster is the interface. Posters are already designed, so the app shows them whole and stays quiet around them.

The values below live in `lib/core/config/app_theme.dart`. Use `AppTheme` and the shared widgets. Do not write colors, fonts or corner sizes into a screen.

## Rules

1. **Never crop or cover a poster.** Posters keep their 2:3 shape. Titles, ratings and controls sit outside them. The exceptions are temporary states: the swipe labels, the first-time hint and the selected mark when picking favorites.
2. **One accent, one meaning.** Aqua (`pick`) means picked: saved, selected or active. Main buttons are warm white. The only large aqua area is the guest account prompt on Profile.
3. **The film lights the screen.** Discover, Hidden gems and Detail use a soft blur of the current artwork as their background.
4. **Every screen has a loading, empty and error state** with one clear next step. The film service returns an empty list when the network fails, so empty states also mention the connection.

## Color

| Token | Value | Use |
|---|---|---|
| `bgPrimary` | `#0B0C0E` | Screen background |
| `bgSurface` | `#15171A` | Sheets, dialogs, trays, loading shapes |
| `bgElevated` | `#1F2226` | Fields, chips, round buttons, menus |
| `line` | `#2B2F34` | Dividers |
| `textPrimary` | `#F5F3EE` | Main text, main buttons |
| `textSecondary` | `#B3B6BA` | Supporting text |
| `textMuted` | `#8D9197` | Quiet text and inactive icons |
| `pick` / `onPick` | `#6BE3EA` / `#07262A` | Picked state, and text on it |
| `error` | `#FF8A7A` | Errors and actions that delete |

## Type

Both fonts are bundled in `assets/fonts` under the SIL Open Font License.

- `AppTheme.title(size)`: Sofia Sans Extra Condensed, extra bold. Sizes 60, 50, 42, 30, and 26 to 27 inside rows and mood chips.
- `AppTheme.text(size)`: Sofia Sans. Sizes 18, 17 for buttons and rows, 16, 14, and 12 in the tab bar only.

## Space, shape and touch

- Screen margin: 20
- Corners: 10 small posters, 14 large posters and panels, 22 sheets and dialogs, fully round for controls
- Smallest touch target: 48 x 48
- Icon-only buttons need a `tooltip`, which is also what screen readers say

## Shared widgets (`lib/core/widgets`)

| Widget | Use |
|---|---|
| `Poster`, `PosterButton`, `posterGrid` | Any poster, and poster grids |
| `MediaDeck` | The swipe deck on Discover and Hidden gems |
| `MediaMeta` | Rating, year and facts on one line |
| `MediaRow` | A title in a list |
| `UnderlineTabs` | Small filters |
| `AmbientBackdrop` | Blurred artwork background |
| `StateMessage` | Empty and error states |
| `ShimmerCard`, `DeckSkeleton` | Loading |
| `ClearableTextField`, `PasswordField`, `BusyButton`, `FormError` | Forms |
| `confirm`, `showCustomSnackBar` | Confirmation dialog and short messages |

## Motion

The card follows the finger and tilts up to 9 degrees. Save, Skip, Seen it and Love it appear in proportion to the drag. The background crossfades in 300 ms. Loading shapes stay still when the phone asks for reduced motion.
