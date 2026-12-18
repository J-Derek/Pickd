# UI redesign handover

Written 18 December 2026, when work moved from Claude Code to Antigravity. The open work is in [ui-redesign-tasks.md](ui-redesign-tasks.md).

## In short

Every screen has been rebuilt and the app runs in Chrome. It has **not** run on an Android phone, and no Android install file (APK) has been produced yet. **The redesign itself is not committed.** Only this document and the task list are. The code is loose changes in the folder on the user's computer, so it is not on GitHub.

- Folder: `C:\Projects\pickd`
- Branch: `feature/ui-redesign`, started from `main` at `c49e4ea`
- Do not run `git checkout .`, `git restore .`, `git reset --hard`, `git stash` or `git clean` before committing. That would remove or hide the redesign.

## What the user asked for

A complete remake of the interface, planned with mockups first, then built and tested without them.

The user was sent these defaults and has not answered them. The build follows them:

| Choice | What was built |
|---|---|
| Accent color | Aqua from the logo replaces purple |
| Controls that did nothing (Push Notifications, Help Center, Send Feedback) | Hidden |
| Save icon | Bookmark instead of heart |
| Pushing to GitHub | Only the two handover documents. The user has not asked for the code to be pushed |

## The design

Posters are shown whole and everything else stays quiet. Aqua only means "picked". The rules, colors, type and shared widgets are in [DESIGN.md](DESIGN.md).

In `design-review/` (ignored by git on this computer only):

- `PLAN.md`: the plan that was sent for review. `after/` and `compare/`: mockups. `before/`: the old app
- `built/`: real screenshots. `m` is 412 x 915, `large` is 360 x 640 with 130% text, then `paths`, `offline` and `restart`
- `tools/`: the scripts that drive the app in Chrome

One difference from the plan: the poster does not grow into the detail screen, because that screen opens on a wide still.

## What changed

- **Theme:** `lib/core/config/app_theme.dart`. The old names (`accentPrimary`, `bgMuted` and others) are gone.
- **Shared widgets:** `lib/core/widgets/`. `MediaDeck` runs the swipe cards on both Discover and Hidden gems.
- **Screens:** all of them. The Profile sheets moved to `profile_sheets.dart`.
- **Removed:** `genre_chip.dart`, `settings_sheet.dart`, `walkthrough_overlay.dart`, the Apple SF fonts (not licensed for Android), and the `google_fonts` and `showcaseview` packages.
- **Swapped:** `lucide_icons` for `lucide_icons_flutter`, because the old one does not compile on Flutter 3.47.5.
- **Android launch screen:** now dark instead of white.
- **Changed by Flutter's own tooling:** `analysis_options.yaml`, `android/gradle.properties`, `windows/flutter/generated_*`.

### Bugs fixed on the way

| Bug in the old app | Fix |
|---|---|
| Undo reversed the wrong film | `MediaDeck._onUndo` |
| Moving a title between Watchlist and Watched deleted its stored record, because both lists share one | `_move` in `watchlist_screen.dart` removes first, then adds. Keep that order |
| Guests lost titles saved from Detail or Gems after a restart | `addMedia` in `watchlist_provider.dart` |
| "Newest first" showed new saves last until a restart | Same function |
| Undo in Swipe history read a field that is never stored; "Loved" showed as "Skipped" | `swipe_history_screen.dart` |
| Changing only the mood wiped saved favorites | `_finish` in `taste_profile_screen.dart` |
| Late search results could replace newer ones | `search_screen.dart` |

`watchlist_provider.dart` is the only provider that was changed. Services, models, routes and the database were left alone.

## What was checked

- `flutter analyze`: one note, about the deprecated `anonKey` in `main.dart`. It was there before.
- `flutter test`: all 27 pass. New files: `media_deck_test.dart`, `watchlist_test.dart`, `screens_test.dart`.
- Chrome, using real film data and a dummy account server: onboarding, all swipe directions, undo, guest prompt, detail, seasons, lists, search, gems, profile, history, form errors, offline, 360 x 640, and 130% text. No runtime errors.
- Guest lists after restarts and moves, in Chrome.

### Not checked

- Anything on a real Android phone: swipe feel, speed, keyboard, back button, vibration.
- Trailer playback. The controls appear, but the video area was blank in the automated browser.
- Signing in, signing up, password reset, profile editing and sync. No test account was made on the live database. The move fix for signed-in users comes from reading the code.
- The last two edits (new saves first, and wrapping mood chip text) pass the tests but were made after the last Chrome run.

## The Android build

It fails on this computer for two reasons that were there before the redesign:

1. The only Java here is version 25, and Gradle 8.14 does not support it. Gradle 9.3.1 does and is already downloaded.
2. `open_mail_app` 0.4.5 does not declare a namespace, which the Android plugin requires.

Both fixes were tried in a temporary copy, **not in this project**. The build got past both errors and was compiling when it was stopped, so they look right but are not proven. The exact edits are in task 2.

## Good to know

- Film requests that fail come back as empty lists, so the app cannot tell "no results" from "no internet". That is why empty screens mention the connection.
- In Chrome, posters that were already shown can turn black. This is a browser-only image problem. `design-review/tools/build.sh` works around it in a copy of the app. Do not change the app for it.
- Desktop Chrome draws buttons 8 pixels shorter than Android does.
- `docs/CLAUDE.md` says to branch from `dev`. This branch came from `main`, because `dev` only adds the marketing website.
- `docs/CLAUDE.md` still describes a star rating after swiping up. The app has never had one.
- Never print API keys or copy them into other files.
