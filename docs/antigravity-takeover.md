# Takeover: Claude Code has run out of tokens

You are taking over Pickd for 21. Written 24 December 2026, 00:35. Git is newer than this page: check it first.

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
  4. Small, faint text: done, `5bbae41` (nothing below size 12, contrast at least 4.5 to 1). Branch ends at `3458e9d`
  Not reviewed by the planning session yet.
- `feature/pick-together-groups` (local): rooms for 2 to 6, reviewed up to `5c78c36`. The change to matching after someone leaves is in `d9a9262`, not reviewed yet. The last worker was still finishing the script for the live test (kept outside the repo); a leftover `test/zz_dry_test.dart` is that worker's scratch file, not part of the app.

## What to do next, in order

1. Read both branches as a reviewer: the four fixes from `464932e` to `3458e9d`, and `d9a9262`. Fix real faults only, each with a test that fails without the fix.
2. Merge the two branches and `origin/dev` together on a new local branch, then run `flutter analyze` (only the known `anonKey` note is allowed) and every test.
3. Update the handover and the tasks document.
4. Stop and report to 21. The live room test, pushing, merging, building and publishing beta 5 come after 21 says so to you.

The new layout in `docs/simplify-plan.md` comes after beta 5.

## Rules from 21

- Never commit to `main`. Do not push, merge or publish until 21 says so to you.
- Stay inside the three-colour Cinema Darkroom system: `AppTheme` tokens, `CinemaSurface`, `BouncyTap`. No hardcoded colours, no neon glows, no endless animations.
- `scripts/keys.local.json` and `scripts/run.ps1` hold the build keys. Use them to build, but never print the keys or copy them into other files. The same goes for every private file Git ignores.
- When moving a title between `watchlistProvider` and `watchedVaultProvider`, remove first, then add.
- Do not touch live Supabase accounts or data. Run one heavy Gradle build at a time.
- Before any tap on the phone, check that it is awake and that Pickd is in front.
- The scoring is points only. Never call it AI in the app or the documents.
- Say plainly what you tested and what you did not. Update the documents after every finished task.
