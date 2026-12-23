# Takeover: Claude Code has run out of tokens

You are taking over Pickd for 21. Written 24 December 2026, 00:15. Git is newer than this page: check it first.

## Before you touch anything

1. In `C:\Projects\pickd` run `git status`, `git branch --show-current`, `git worktree list` and `git log --oneline -5` on each branch below.
2. Uncommitted changes there belong to the last Claude worker. Read them and carry on from them. Never discard or stash them. Line-ending changes under `windows/flutter` are noise.
3. If a Claude session is still changing files in that folder, stop and tell 21. Two assistants must never work in it together.
4. Read "Latest status" in `docs/taste-engine-handover.md`, then `docs/taste-engine-tasks.md`, `docs/pick-together-plan.md` and `docs/simplify-plan.md`.

## Where things stand

- `dev` is beta 4 (2.0.0+4), published as a pre-release. No one has tried it on a phone yet. 21 is waiting for beta 5.
- `feature/beta-5-fixes` (local, from `dev`): 21 approved four fixes.
  1. Edit beside YOUR TOP 3 opens the favourites picker: done, `03104f2`
  2. One name each for "Seen it", "More like this" and "Full screen": done, `3160ffa`
  3. A swipe down on Discover does nothing: done, `b2143c0`
  4. Small, faint text: in progress. Nothing below size 12, contrast at least 4.5 to 1 (3 to 1 for large text), fixed through the `AppTheme` tokens, checked at 320, 360 and 412 wide and at 1.0x and 1.3x text, with before and after pictures
- `feature/pick-together-groups` (local, `5c78c36`, 324 tests, code reviewed): rooms for 2 to 6. One change is wanted: once every place has been taken, everyone still counted liking a film is a match, with a minimum of 2 people. While places are still empty it needs 3. The 30-second wait stays, matches are never taken back, and one person alone never matches.

## What to do next, in order

1. Finish fix 4, then the change to groups. A test for each, that fails without it.
2. Merge the two branches together on a new local branch, then run `flutter analyze` (only the known `anonKey` note is allowed) and every test.
3. Update the handover and the tasks document.
4. Stop and report to 21. The live room test, pushing, merging, building and publishing beta 5 come after 21 says so to you.

The new layout in `docs/simplify-plan.md` comes after beta 5.

## Rules from 21

- Never commit to `main`. Do not push, merge or publish until 21 says so to you.
- Stay inside the three-colour Cinema Darkroom system: `AppTheme` tokens, `CinemaSurface`, `BouncyTap`. No hardcoded colours, no neon glows, no endless animations.
- `scripts/run.ps1` holds real keys. Use it to build, but never print the keys or copy them into other files. The same goes for every private file Git ignores.
- When moving a title between `watchlistProvider` and `watchedVaultProvider`, remove first, then add.
- Do not touch live Supabase accounts or data. Run one heavy Gradle build at a time.
- Before any tap on the phone, check that it is awake and that Pickd is in front.
- The scoring is points only. Never call it AI in the app or the documents.
- Say plainly what you tested and what you did not. Update the documents after every finished task.
