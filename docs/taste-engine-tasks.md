# Taste Engine & V2 Tasks

> **Start with "Latest status" at the top of `taste-engine-handover.md`.** Beta 5 (rooms of 2 to 6 and four fixes) is reviewed, passed its live test and is merged into `dev` (pull request 17). **424/424** tests pass; `flutter analyze` shows only the 1 known `anonKey` info. Build 2.0.0+5 is published as `v2.0.0-beta.5`; next is the test on real phones.

Read [taste-engine-handover.md](taste-engine-handover.md) first. Full product roadmap is in [v2-roadmap-ideas.md](v2-roadmap-ideas.md).

## Done

- [x] Beta 7 item 18, new fonts in the theme (merged into `release/beta-7`) and the pass over all screens (`feature/screen-pass`, not merged, not tried on a phone)
- [ ] Beta 6 step 4b, smooth details slide (`fix/details-slide`): built and tested on the computer; phone measurement and merge open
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

## 0. `feature/trailer-controls` and trailer swipes

- [x] Trailers open in full screen, with the upright view and small window one tap away (201/201 tests)
- [ ] Phone check of full-screen opening (list in the handover)
- [x] Film info, brightness and volume slides in the full-screen trailer
- [x] Swipes on the video itself: left half brightness, right half volume (165/165 tests). A grey area in YouTube's rule on touch events (Required Minimum Functionality, "Mouseovers"), chosen knowingly by the user
- [ ] Phone check of swipes on the video (list in the handover)
- [x] Update checker and in-app updater
- [x] Four review findings fixed (`4aa5a58`, `8a8b74f`, `8dde39b`, `c19a882`) and reviewed again by Claude Code
- [x] Small cleanup (`f1a4edf`): two analyzer notes, outside tap during a download, late brightness reply. Reviewed by Claude Code
- [x] Strengthen the outside-tap test and add a back-button check (143/143 tests pass)
- [x] Rebuild the release APK after the cleanup
- [ ] Phone test on `TECNO_BG7` (list in the handover)
- [x] Merge into `dev` (pull request 6, `5f5c9c5`), published as pre-release `v2.0.0-beta.2`

## 1. Phone check of Phase A

- [x] Installed on `TECNO_BG7` and all four features checked
- [x] Cast link opens TMDB in the browser
- [x] Favourites are kept out of Discover
- [x] Let people choose their country for streaming services (`fix/pre-release`)
- [ ] Check on the phone: change the country, Apply, and look at Discover, Gems and "Where to watch"
- [x] Leave shops such as "Apple TV Store" out of the service list (`69103f3`)
- [ ] Count a swipe that starts within 0.2 seconds of the last one

## 2. Task 3 — Signed-in test (needs 21's email and password)

- [ ] Sign up from a guest and check that the picks carry over.
- [ ] Sign out and in again, and on a cleared app: do the picks still match?
- [x] Hidden gems read the account's lists too (`fix/pre-release`).
- [x] Reset lasts after a restart for signed-in users (`fix/pre-release`).
- [ ] Check both with a real account.

## 3. Phase B — OMDb Multi-Source Ratings (`#1`)

- [x] 21 opens the activation link in the OMDb email (key activated). The key is kept in `scripts/keys.local.json` (ignored by Git, as `run.ps1` is public).
- [x] (`feature/omdb-ratings`, `2c8cfbc`) Look up the IMDb ID through TMDB (`tmdb_service.dart`) + cached `lib/core/services/omdb_service.dart`.
- [x] (`feature/omdb-ratings`, `2c8cfbc`) Render **IMDb · Rotten Tomatoes · Metacritic** in a `CinemaSurface` strip on `MovieDetailScreen` (hidden gracefully when key is empty).
- [x] Check real scores: confirmed outside the app on 23 December.
- [ ] See the scores in the app on a phone.
- [x] Merge `feature/omdb-ratings` into `dev` (pull request 7, `e7c1fcd`).

## 4. Phase C — Tier 3 Flagship (`feature/v2-flagship`, after 21's yes)

- [ ] `#11` **"Pick Together" Live Match Rooms** — Supabase Realtime Broadcast + Presence (0 new Postgres tables, 4-char code, guest-friendly). Plan reviewed and updated: `docs/pick-together-plan.md`. Started 23 December on `feature/pick-together` (user's go-ahead, before the phone test), merged into `dev` in pull request 13. Steps 1 to 4 of 5 done (299/299 tests); groups of 2 to 6 for beta 5 built on `feature/pick-together-groups` (324/324 tests, fake channel only, live checks open); the two-phone check is left.
  - [x] Live room test on one computer against Supabase (23 December, `6e9a829`, 11/11 checks; details in the handover)
  - [ ] Test on two real phones
  - [x] Beta 4 stays at two people; the full-room message says groups are coming
  - [ ] Not tried live: a connection that drops repeatedly, and recording refusals from the server
- [ ] `#13` **Shareable 9:16 Cinema DNA Card** — `RepaintBoundary.toImage` (ask 21 before adding `share_plus` + `path_provider`).
- [x] (`9f9eba1`) `#12` **Hold-to-Peek Quick Preview** — instant darkroom preview sheet (backdrop, 2-line hook, streaming badges, runtime/commitment badge, 1-tap `Play trailer`) instead of WebView-in-swiper.
- [x] (`9f9eba1`, `4aa5a58`) `#14` **Offline Deck Pre-Cache** — Hive snapshot of the latest deck (up to 25 cards, 20 in practice).
  - [ ] Not built: poster warm-up and offline save queue.

## Speed fixes (23 December, pull request 8)

- [x] Glow baked once, images decoded to size, next posters loaded early, fewer rebuilds, faster history reads, parallel start-up, token out of debug logs.
- [x] Review and merge into `dev`.
- [ ] Phone check on `TECNO_BG7`: smoothness, glow, poster sharpness, start-up and first deck load.
- [ ] Not built: show the saved deck while a new one loads, and stop one slow request holding up the deck.

## Crash reports (Sentry, 23 December)

- [x] Crash and app-not-responding reports only, cleaned before sending; one test event accepted
- [x] Review and merge `claude/sentry-crash-reports-c4bf8a` (pull request 10, `9cf9e06`)
- [x] Beta 3 (`v2.0.0-beta.3`, build 2.0.0+3) published as a pre-release; download checked
- [x] On the Sentry site: the test event arrived clean
- [ ] On the Sentry site: turn on "Prevent Storing of IP Addresses" (still off, the user decides)
- [ ] Phone check: the app starts as fast as before, a forced crash arrives, being offline sends nothing

## Lag fixes (23 December, branch `claude/lag-hunt-0d7e61`)

- [x] Find why it still lags (findings in the handover)
- [x] Fewer repaints (details scroll, card drag), quick swipes count, shorter picture fades, old glow dropped, swipe history kept in memory, emulator code out of the release APK
- [ ] Measure on the phone, Impeller against Skia (two test apps ready; 21 agreed, waiting for the phone by cable)
- [ ] Phone check of the fixes after a build (list in the handover)
- [x] Review and merge into `dev` (pull request 12)

## Beta 6 (building since 25 December)

- [x] Review of `docs/beta-6-plan.md` by Gemini Neon, checked and added to the plan
- [x] The user said yes to all four questions and to building (25 December)
- [x] Steps 1 to 3 on `feature/beta-6`: gems mode, Filters button and panel, four tabs. Checked 28 December, 452 tests pass
- [x] Four small fixes from that check, and step 6. Checked 28 December, 459 tests pass
- [x] Merge `feature/beta-6` into `dev` (pull request 19, 28 December)
- [x] TV gems on the real film service: enough for Comedy, Drama and Documentary, thin for Romance, none for Horror and Thriller, as TMDB has no such TV genres
- [x] Test build 2.0.0+6 on the phone (28 December): Discover, Filters, Hidden gems, four tabs and Pick Together all work, no crash. Results in `beta-6-plan.md`
- [x] Details page: hold the content until it has slid in (step 4b, `233e80e`; lag on the phone not yet measured again)
- [x] Beta 6 published as `v2.0.0-beta.6` (1 January 2027)
- [ ] Phone test of the published beta 6, then merge `fix/beta-6-phone` into `dev`
- [x] Filters panel leaves 64 px of page above it (`bc1468c`; not yet tried on the phone)
- [x] Pick Together: a guest who comes back carries on where they left and sees no old match again (`55f7776`; not yet tried on the phone). A creator who closes Pickd still cannot get the room back: only a new room with a new code
- [x] TV with only Horror or Thriller says so and offers Movies, instead of showing other genres (`3fd763c`; not yet tried on the phone). Romance on TV stays, as a short deck
- [ ] Steps 4 and 5 (need the phone)
- [ ] Larger text on the phone (Pick Together was tried on 28 December)

## Beta 5 fixes (24 December, branch `feature/beta-5-fixes`)

- [x] Edit beside YOUR TOP 3, one name per thing, swipe down does nothing, small and faint text
- [ ] Review and merge (together with the groups branch)
- [ ] Phone check: edit favourites, drag a card down, read the details screen over a bright poster

## 5. Release (only when 21 says so)

- [x] Merge `feature/v2-quick-wins` into `dev`
- [x] 21 backed up the signing key file
- [ ] 21 confirms the signing key password is kept somewhere safe
- [ ] Publish 2.0.0 on GitHub (the file must be named `app-release.apk`)
- [ ] Merge `dev` into `main`
- [x] New TMDB key (28 December): the old one stopped working, so builds made with it, beta 5 included, probably show no films
- [ ] Ask TMDB about its terms

**Beta 7 and 8:** the full plan is `beta-7-plan.md` (1 January 2027), reviewed by Neon. The user split it and started the coding that day: Family night, child mode and the final vote are beta 8, everything else is beta 7. Where this file differs, the plan counts.

## Next version: In-app updates (approved 1 January 2027, build after the beta 6 phone test)

Pickd already checks GitHub once a day, downloads the APK with a progress bar and opens Android's installer. It only looks at full releases, so betas never show.

Built on `feature/in-app-updates` (step A1 of `beta-7-plan.md`), waiting for review: 500 tests pass, the analyzer shows only the `anonKey` note and a debug APK compiles. Nothing is tried on a phone. Beta 7 must be built as `2.0.0-beta.7+7`: as `2.0.0+7` it would take itself for the full release. Releases without a digest are checked by size only.

- [x] One-tap install on Android 12 and newer: `PackageInstaller` session with `USER_ACTION_NOT_REQUIRED` and the `UPDATE_PACKAGES_WITHOUT_USER_ACTION` permission. Keep the normal Install screen as the fallback, as Android may still ask (always the first time)
- [x] Check the download's size and SHA-256 against the GitHub release before installing
- [x] "Beta updates" switch in Profile: also offer pre-releases, and compare the beta number, as the updater now only compares `2.0.0`
- [ ] Try it on the TECNO phone: first update, second update, no connection, damaged file

## Next version: picks from the Play Store reviews (1 January 2027)

Why: `docs/play-store-review-check.md`. **Approved for building by the user on 1 January 2027, as beta 7**. **On hold since the live room test: the user is still collecting fixes, and nothing is built until he says so.** His rule: do not build the beta 7 APK until everything in this section and the in-app updates is in it. On `feature/in-app-updates` and `feature/review-picks`.

- [x] Leave out films and shows that are not released yet (`37b0c9d`; not tried on a phone)
- [x] In a room, a guest is not shown titles they have already watched. Already in the app (`_hidden` in `together_room_service.dart`); the review check had this wrong. Extra tests are in `37b0c9d`
- [x] Built, not online (`feature/invite-link`, not tried on a phone). The user still chooses the site; then follow `docs/invite-link-setup.md`. Invite link that opens the room, or the download page without Pickd. After the in-app updates, as both change `MainActivity.kt` and the manifest. Needs a web page, so the user's OK before it goes online
- [x] Built and merged into `release/beta-7`, SQL not run, not tried on a phone or live. Still to do by the user: run `supabase/delete_my_account.sql` after its check, choose the contact address and publish `docs/delete-account-page.md`. Delete my account, in the app and by a web link (Google Play requires both). Plan first: it needs a change in Supabase, which is the user's to approve

- [x] Age label on the details page, from TMDB's US rating (`e4d18bd`, `fd07077`; not tried on a phone). Swipe cards get none in beta 7, as TMDB's lists carry no rating
- [x] Horror and Thriller for TV, found by TMDB's keywords, in Discover and rooms (`32c979b`; tried on the real film service, not on a phone)
- [ ] Child mode, last of the beta 7 work as it touches almost every screen: an age limit and a PIN that cover Discover, Search, Pick Together, trailers and similar titles, and hide titles with no rating. Films can be filtered by rating in `/discover`; whether shows can is not checked
- [x] "Pick for us" in Pick Together (user's idea): with two or more matches, one tap chooses one of them at random, and every phone in the room shows the same film. Built: `b6f7756` and `7cdac95` on `feature/pick-for-us`, fake channel only, not tried on a phone or live
- [x] When one person has finished the cards and the other has not, say so (`8432c4b`, `f38e963`; fake channel only, not tried live or on a phone)
- [x] Many matches at once must not open one pop-up after another: one match has its sheet, several one message, and the list counts them as seen (`dc0b812`; not tried on a phone)
- [x] Leaving a room as its creator (user's idea): two choices, "Leave for now" (come back to the same room, its films and matches) and "End room for everyone". Ending tells the other phones "The creator ended the room" and keeps their matches on screen until they leave. Today leaving wipes the creator's side and sends no word, so a friend only sees "Partner disconnected" (or "Creator away" in a group). "Leave for now" needs the creator's rejoin, a known limit of beta 6, and so also covers a creator whose app was closed Built: `40ccd64` on `feature/room-return`, fake channel only, not tried on a phone or live
- [x] Keep a room's matches after it closes (user's idea, approved 1 January 2027 with 30 days). Today a match is kept only if someone taps "Save to Watchlist" on it, one film at a time. Each phone saves the room's matches by itself, with no button and no account. Pick Together's first screen gets "Past matches", one entry per room with its date. An entry goes after 30 days unless it is pinned. "Save all to Watchlist" on the match list. Store listings of CineDuo, FlickPicker, Film Queue and Movie Swiper say they keep matches in a shared list; none was tried Built: `78dddb7`, fake channel only, not tried on a phone
- [x] Built on `feature/your-taste` (beta 7 item 5), not tried on a phone. Reset now removes only skips; saved and watched titles stay for guests and accounts. Favourite films and Reset in one place (raised by the user, approved 1 January 2027). Until 18 December, changing the mood on Discover also led to the "Pick 3 you already love" screen (`1e7701e` ended that). The picks are still used: a new user's first films come from them, and they fade as likes come in. Today they can only be changed at Edit beside YOUR TOP 3, while Reset recommendations sits elsewhere in Profile and leaves the favourites as they are. Wanted: one "Your taste" part in Profile with the favourites, Edit and Reset, and a "Your favorites" row in Filters that opens the same picker. Reset also clears a guest's watchlist and watched titles, which its name does not say: let it clear only the taste
- [ ] Trailer pauses by itself on leaving full screen with the button, and play must be tapped again (found by the user on beta 6, 1 January 2027). Nothing in Pickd's code pauses it there: `_onFullscreenChanged` only changes the layout, orientation and system bars. Likely the web view pausing while the player package moves it; not proven, so find the cause on the phone first. Wanted: a playing trailer keeps playing, and one the viewer paused stays paused. Check both ways in and out, and the pop-out window
- [x] Built (`feature/invite-link`), shows only once a site is set, not scanned with a real camera. QR code for the room, next to the code (approved 1 January 2027). It holds the invite link, so the friend's own camera app reads it and Pickd needs no scanner. Comes after the invite link
- [ ] Family night: a room with only G and PG films (approved 1 January 2027). Uses the age ratings, titles with no rating stay out. Whether shows can be filtered by rating is not checked yet
- [ ] Final vote (approved 1 January 2027): with several matches, everyone votes again on just those. Design it together with "Pick for us"

**Beta 8 (approved 1 January 2027):** a friend joins a room from a browser, without the app and also on an iPhone. It needs a small web version of the room.

Ideas from the store pages of 17 similar apps (read, not tried), not decided: a "Well-rated only" filter. Later: open a film straight in its streaming app, a reminder for movie night, a home screen widget, "Did you watch it?" after a match.

Not suggested: couple statistics and charts, quests, paid plans, a swipe timer.

Details page on the published beta 6: the user opened the same film two or three times and saw no lag (by eye, not measured).

Live room test, 1 January 2027, published beta 6 on the user's phone with a laptop as the friend: joined by code in 2 seconds, new cards arrived twice, 10 matches. The creator's phone dropped out of the room for a while and came back to the same room by itself.

Later, not in this version: a "Not tonight" button, language and decade filters.
