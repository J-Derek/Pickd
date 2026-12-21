# Taste engine handover

Updated 21 December 2026, from Claude Code to Antigravity. The open work is in [taste-engine-tasks.md](taste-engine-tasks.md). The look of the app is covered by [ui-redesign-handover.md](ui-redesign-handover.md), and the phone test by [ui-redesign-phone-report.md](ui-redesign-phone-report.md).

## Where things stand

- **Folder:** `C:\Projects\pickd`
- **Branch:** `feature/taste-engine`. It holds two pieces of work: the phone-test fixes (`331ff6d`) and the taste engine on top.
- The redesign is already in `dev`. This branch is not pushed, and not merged into `dev` or `main`.
- `flutter analyze` shows only the known `anonKey` note. `flutter test` passes 78 of 78.
- Install file: `build/app/outputs/flutter-apk/app-release.apk`, built from this branch.
- **Not tested on a real phone yet:** both the phone-test fixes and the taste engine.

## Rules from the user

- Never commit to `main`. Do not push or merge until the user says so.
- `scripts/run.ps1` holds the keys. Use them to build. Never print them or copy them.
- Stay inside the three-colour Cinema Darkroom design. No glows, no endless animations.
- When a title moves between Watchlist and Watched, remove it from the old list first, then add it.
- Do not touch live accounts or data without the user's go-ahead.
- One heavy Android build at a time. The computer has 16 GB of memory.
- Say plainly what you tested and what you did not.

## What was wrong

Swipes only hid titles. They never changed the picks. The deck used the first three favourites, matched any one genre, then shuffled the result.

## How it works now

It is plain points scoring, on the phone, with no extra service.

1. **Learn** (`lib/core/services/taste_profile.dart`). Built fresh from swipe history and favourites each time, so Undo and Reset take the learning back. A love or favourite is worth 3, a save 2, a skip -0.5, and a rating replaces those. Every number is in `TasteWeights`.
2. **Choose seeds.** Up to seven liked titles. Swiped likes and favourites take turns, so ten favourites cannot hide what someone saved yesterday. Later pages keep the top three and move on through the rest.
3. **Collect candidates** (`lib/core/services/discovery_service.dart`). TMDB recommendations for each seed, the two genre mixes they like most (romance *with* comedy, not either one), shared themes, and the director and lead actor. Trending is only a fallback.
4. **Rank.** How many liked titles suggest it, genre, decade, and rating, with ratings from few people pulled down.
5. **Mix.** A surprise about every fifth card, never from a genre they keep skipping. No genre fills much more than its share of what they like.

A chosen mood is still a strict filter. Hidden gems now also needs 2,000 raters or fewer, because the old rule let in very famous films.

## Results on real films

Nine made-up viewers. Each had 11 liked films, 6 skipped films, and 6 more films they would like that the engine never saw. The number is how many of those 6 turned up. The old version is random, so it is averaged over 10 runs.

| Viewers | Old, first 20 cards | New, first 20 | Old, first 40 | New, first 40 |
|---|---|---|---|---|
| 5 used while tuning (30 films) | 1.1 | 8 | 1.5 | 11 |
| 4 kept aside (24 films) | 2.6 | 8 | 4.4 | 12 |

Read these with care:

- The held-back films are well known, which suits an engine that likes well-rated films.
- Small numbers. One film more or less means nothing.
- The four viewers were kept aside for the first run, which gave 9 in the first 20. Two later fixes were made for other reasons, and the four were run again. They are no longer unseen, so write new ones.
- **Weakest case:** someone whose favourites are one thing and whose swipes are another. "Moved to horror" found 0 in the first 20, although the list has plenty of horror. "Moved to romance" found 1, and got The Avengers and The Lord of the Rings.

Other checks on real data: series picks, a mood, a brand-new user, eight pages in a row with no repeats, and learning mid-session (a crime fan saves 5 animated films, and animated cards on the next page go from 0 to 12 of 20).

A first build makes about 17 calls for films, and about 27 for films and series together.

## Measure before you change it

```powershell
tool\taste_compare\run.ps1 real
```

```powershell
tool\taste_compare\run.ps1 more
```

Add `-Hidden` to the first one for the four viewers kept aside. TMDB answers are cached in the temp folder, so later runs are quick. Read the film lists too, as good numbers can hide silly picks.

## Things to know

- **TMDB's terms ban using its data with machine learning or AI apps**, not only for training. So: no model, no embeddings, no chatbot, and do not call it AI in the app. Ask TMDB before launch whether points scoring is fine. Charging users needs a paid agreement, and ads probably do too.
- Signing in on a new phone does not copy swipe history down. The engine reads the account's saved and watched lists instead. Hidden gems does not do this yet.
- After Reset recommendations, a signed-in user's saved lists stop shaping picks only until the app restarts.
- `PickdBackButtonDispatcher` exists but is not wired into the app.
