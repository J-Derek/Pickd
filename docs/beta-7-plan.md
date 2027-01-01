# Beta 7 plan: deciding together, safer for children, updates in one tap

Written 1 January 2027 by the planning session, from the code of the published beta 6 (`5c1d596`), a live room test on Derek's phone that day, and checks against TMDB and Google's own pages.

**Status: for review by Neon. Nothing is being built.** Derek has said yes to every item except 17, which is new here. Building starts only when he says "build it", and the beta 7 APK is made only when everything below is in.

Neon: please start at [Questions for Neon](#questions-for-neon). Review only: no code, no branch changes.

## What the user gets

| # | Item | Area |
|---|---|---|
| 1 | One-tap in-app updates, with a switch for betas | App |
| 2 | No films or shows that are not out yet | Films |
| 3 | Age label on films and shows | Films |
| 4 | Trailer keeps playing when leaving full screen | Films |
| 5 | "Your taste" in Profile, favourites also in Filters, and a Reset that only clears taste | App |
| 6 | One message for many matches, not a chain of pop-ups | Room |
| 7 | "Your friend is still swiping" | Room |
| 8 | "Pick for us" | Room |
| 9 | Final vote on the matches | Room |
| 10 | Leave for now, or end the room for everyone | Room |
| 11 | Past matches, kept 30 days, can be pinned | Room |
| 12 | Family night room | Room |
| 13 | Invite link | Link |
| 14 | QR code for the room | Link |
| 15 | Delete my account | Account |
| 16 | Child mode with a PIN | Everywhere |
| 17 | Horror and Thriller for TV (**new, proposed**) | Films |

The numbers are this plan's own; `taste-engine-tasks.md` lists the same items in another order.

**Not in beta 7:** joining from a browser (the main feature of beta 8), "Not tonight", language and decade filters, "Well-rated only", light mode, Google sign-in, the new logo (its design is still being chosen), YouTube's own controls. Scoring stays points only.

## What the checks showed

These change or sharpen the ideas:

1. **Google Play forbids item 1.** A Play app may not update itself outside Google Play, and updating itself is not an allowed reason for `REQUEST_INSTALL_PACKAGES`. Fine for the APK on GitHub. A Play version would have to be built without the updater and that permission, which today's app already has. Keep all of it behind one place so it can be left out later; do not build the Play version now.
2. **TV does have horror.** TMDB has no Horror or Thriller *genre* for TV, so beta 6 says "TV has no Horror". But it has *keywords*: `horror` (315058) finds 172 shows with 50 or more votes, among them FROM, The Walking Dead and American Horror Story. `thriller` (316362) finds 203 and `psychological thriller` (12565) 75.
3. **TMDB's rating filter alone is not safe for children.** "PG or lower" lets in "NR" (not rated), which TMDB ranks lowest: 5,876 films with 100 votes or more, against 3,354 for the exact list `G|PG`. The exact list is better but not enough. A title can have several US ratings, and one match is enough for the filter.
4. **The same for TV, checked on the first 60 shows of each search.** `TV-Y|TV-Y7|TV-G|TV-PG` gave 1,484 shows, 6 of the 60 with an "NR" entry. `TV-Y|TV-Y7|TV-G` gave 678, with 4 "NR", 2 TV-14 and 1 TV-PG. The film list `G|PG` had 2 of 60 that are also PG-13 or NR. So every title needs its own check as well.
5. **Ratings are only in details, not in lists.** Search, recommendations and trending carry no rating, so child mode cannot trust those lists as they come.
6. **The room already sends most of what item 7 needs.** Each phone sends how many cards it has `left`, but only when a like changes or five are left, so the end is never reported. In a group only the creator sees it: guests ignore each other's `state`, and the creator passes nothing on when only `left` changed.
7. **Unknown room messages are ignored** by beta 5 and 6 (`_onMessage`), and extra fields in `state` are skipped. `hello` carries a version (`v: 2`), but only the creator hears every guest's. The creator never answers a hello, and after a creator's return guests in a group send only `state`. So the creator must keep the versions and tell the others.
8. **A creator cannot come back after closing Pickd,** because only guests save their place. "Leave for now" and that known limit are the same piece of work.
9. **Reset deletes a guest's lists on purpose:** a guest's watchlist is read from the swipe history. Clearing only the taste therefore needs a "forget what came before this moment" mark, which exists for accounts (`getTasteResetAt`).
10. **Deleting an account is small on the server.** In `supabase_schema.sql` the profile, swipes and watchlist all go with the user (`ON DELETE CASCADE`). The live database has not been compared with that file.
11. **Guests are Supabase users too** (anonymous sign-in), so they also leave data behind.
12. **No pause in our code.** Nothing in Pickd pauses the trailer on leaving full screen. The likely cause is the web view stopping while the player package moves it. Not proven.

## The items

### 1. In-app updates
Code for all three parts is written on `feature/in-app-updates`, not committed, and the Kotlin has never been compiled.
- Android 12 and newer: a `PackageInstaller` session that may skip the question. Android still asks the first time, and may ask again. Older phones keep today's installer screen.
- The download's size and SHA-256 are checked against the GitHub release. No match: delete, do not install, say so. A release without a digest is checked by size only.
- "Beta updates" in Profile, off by default. Beta 7 must be built as `2.0.0-beta.7+7`; as `2.0.0+7` it would take itself for the full release.
- Beta 6 cannot offer beta 7, so beta 7 is installed by hand once.

### 2. Not released yet
Written on `feature/review-picks`, not committed. Covers Discover and room decks, from discover, recommendations and trending. Search, details and the watchlist still show such titles, as people may want to save them.

### 3. Age label
TMDB's US rating, as Kenya is not in its list. On the details page, from the details call already made (`append_to_response`). On the swipe card only if it costs no extra request per card. No label for none, empty or "NR". Screen readers hear what it means. Nothing may be added to the slide of the details page, which was just made light.

### 4. Trailer
Find the cause on the phone first. Then: one that was playing keeps playing, one the viewer paused stays paused. Check full screen in and out, and the pop-out window.

### 5. Your taste
- Profile: one part "Your taste" with the three favourites and Edit, then Reset, each with one line saying what it does.
- Filters: a "Your favorites" row that opens the same picker.
- Reset clears what swipes taught Pickd. It never touches Watchlist or Watched, guests included. Favourites stay, and the dialog says so.
- Swiped titles may come up again after a reset, except those in Watchlist or Watched.

### 6 and 7. Matches arriving
- One new match: its own sheet, as now. Several waiting: one short message, "9 new matches", with "See matches". Opening the list marks all as seen. Coming back to a room does not announce old matches as new.
- Phones also send `left` when it reaches 0. In a group the creator passes on, in its own `state`, how many people are still swiping, and sends it when that number changes. After the last card the person sees that the other is still swiping and that matches may still come. When the other is out of the room, it says that instead.

### 8 and 9. Deciding
One "Decide" button in the match list, from two matches on, with two choices:
- **Pick for us:** one match at random.
- **Vote again:** everyone answers yes or no on just the matches. Most yes wins; a tie is settled at random among the tied.

Every phone shows the same film. The creator's phone makes the choice and sends it with the room state; a guest's tap only asks for it. Each round has its own number, so two taps at once give one result and a late vote for an old round is dropped. Matches that arrive during a vote wait for the next one. Someone gone for 30 seconds stops counting, as in groups today; a room of two needs the same rule for this. While the creator is away, guests are told so and nothing is chosen.
- Shown only when every phone in the room is on beta 7. Phones say `v: 3` in `hello`; the creator keeps each seat's version, saves it with the room (item 10) and puts one "everyone can decide" flag in its `state`. Without the flag, one line says that someone needs the update.

### 10. Leave or end
The creator chooses:
- **Leave for now:** the room can be opened again from Pick Together for 24 hours, with its films, likes and matches. This also covers an app that was closed.
- **End room for everyone:** guests see "The creator ended the room" and keep the matches on screen until they leave.

A guest's Leave stays as it is. For the return, the creator's phone saves the code, its own ID, the size, seats with their versions, films, likes and the room's choices. It must come back with the **same ID**, because guests accept films only from the creator they know. If the code was taken by another room meanwhile, say so and open the past matches. An end message counts only from the known creator.

### 11. Past matches
- Saved on each phone by itself at every match, not when the room ends, so a crash loses nothing.
- Pick Together's first screen gets "Past matches": one entry per room with date, number of people and number of matches.
- An entry goes 30 days after the room's last match unless pinned. Pinned ones stay until removed.
- "Save all to Watchlist". Titles already there are skipped; order of remove-then-add between Watched and Watchlist stays as it is.
- On the phone only. Signing out keeps them, deleting the account clears them.

### 12. Family night
A switch in the lobby: films rated G or PG, shows rated TV-Y, TV-Y7, TV-G or TV-PG, by exact list. Cards come only from `/discover` with that list, never from recommendations or trending, the way "Watchable tonight" already works. Before a card goes to the room, the creator's phone looks up its US ratings: **every** one must be on the list, and no rating means left out. That is one request per card, a few at a time, kept for next time. It cannot be combined with Horror or Thriller. Say "US age ratings" on screen and promise nothing more.

### 13 and 14. Link and QR code
- A link such as `https://<site>/join#5VVA`. The code sits behind `#`, so it is never sent to the web server.
- With Pickd installed it opens the room; otherwise the page shows the code, a download button and how to install. The page is one plain file without tracking.
- For Android to open Pickd directly, the site must serve `/.well-known/assetlinks.json` with our signing fingerprint. On GitHub Pages that path belongs to the account's main site, not to a project page, so a small free site with its own name is simpler. A button on the page is the fallback where Android opens the browser anyway.
- Opening a link while in another room asks first. A wrong or dead code gives today's "No room found".
- The QR code holds the same link, so any camera app reads it and Pickd needs no scanner. It needs one small package to draw it. Dark squares on a light tile, or cameras fail.
- **Going online needs Derek's yes.**

### 15. Delete my account
Google Play requires a way inside the app and a web page for the request.
- In Profile, for accounts: says what goes, asks for the word DELETE, then deletes and returns to the start.
- Server: one SQL function that deletes only the caller's own user, with an empty `search_path`, callable by signed-in users only. The `service_role` key is never used in the app.
- The phone then clears its own copy: lists, history, favourites, past matches, saved rooms, PIN.
- If the server cannot be reached, nothing is cleared and it says so.
- Guests get the same under the name "Delete my data".
- Web page: how to do it in the app, and how to ask without the app. That second way needs a contact address Derek is willing to make public.
- **Derek runs the SQL himself** after reading it, once the live tables have been compared with the file. Tested only on a throwaway account.

### 16. Child mode
Last, as it touches almost every screen.
- Profile: choose a limit and a 4-digit PIN. An icon shows that it is on.

| Limit | Films | Shows |
|---|---|---|
| Little kids | G | TV-Y, TV-G |
| Kids 7+ | G, PG | TV-Y, TV-Y7, TV-G, TV-PG |
| Teens 13+ | G, PG, PG-13 | TV-Y, TV-Y7, TV-G, TV-PG, TV-14 |

- **Rule: a title is shown only if it has a US rating and every US rating it has is allowed.** One check, in one place, that every screen uses.

| Place | How |
|---|---|
| Discover, gems | Only `/discover` with the exact ratings, then the check per title, as in Family night |
| Search, its trending row, and the favourites picker | Look up the rating of each result, a few at a time, kept for next time; show a title only once it passes |
| Details, "More like this", quick peek, links | The same check before opening. No trailer until it passes |
| Pick Together, creating | Always the child limit's list. Family night's list is the same as Kids 7+; with Little kids the stricter list counts |
| Pick Together, joining | Each phone checks the cards itself and answers a hidden one as a skip |
| Watchlist and its random pick, Watched, history, past matches, offline deck | Hidden, not deleted, until child mode is off |
| Profile | PIN to turn it off, change the limit, reset, sign out or delete the account |

- The PIN is stored as a salted hash. After 5 wrong tries, wait 30 seconds.
- Forgot the PIN: an account owner signs in again; a guest must clear the app's data. Say so when the PIN is set.
- It is a help for parents, not a guarantee: ratings can be wrong, trailers open on YouTube through a button, and uninstalling removes it. The screen says so in one sentence. "Open in YouTube" is hidden while it is on.

### 17. Horror and Thriller for TV (proposed)
For those two moods, ask `/discover/tv` by keyword (315058; 316362 or 12565) instead of saying "TV has no Horror". Derek named FROM as an example, and it is found this way. Keep the message only for an empty answer.
- `_passes` in `discovery_service.dart` would throw these shows away again, as it asks for the mood's genre (FROM has 9648, 18 and 10765). Shows found by keyword must be marked as fitting the mood.
- Several moods together must still mean "any of these". Genres and keywords cannot be joined that way in one request, so it takes two.
- Romance stays as it is. Its keyword also brings Better Call Saul.

## Order of work

Three worker sessions, each in its own worktree. At most two work at once, never on the same files. The planning session reads and tests every step before it is merged.

| Step | Items | Worker | Model |
|---|---|---|---|
| A1 | 1: finish, compile | `pickd-sentry` | Sonnet |
| A2 | 2, 3, 17 | `pick-together-screens` | Sonnet |
| B | 6, 7, then 11, then 10, then 8 and 9 | `pick-together-screens` | Sonnet; Opus reviews the design of 10 |
| C | 5, then 4 (4 needs the phone) | `pickd-lag-hunt` | Sonnet |
| D | 12 | `pick-together-screens` | Sonnet |
| E | 13, 14, 15: app side, page and SQL as files | `pickd-sentry` | Sonnet |
| F | 16 | One worker, after everything else is merged | Opus plans, Sonnet builds |
| G | Full test, release build, phone test | `pickd-sentry`, planning session | Sonnet |

- 1 and 13 both change `MainActivity.kt` and the manifest, so E comes after A1.
- C and A1 both change Profile, so C starts from the merged A1.
- `hive_service.dart` is shared: A1, B and C all change it. So A1 is merged first, then the storage part of C (the reset mark), then B starts from there. A2 does not touch it and can run beside A1.
- B is in that order because past matches need the seen-marks of 6, and deciding needs the saved room of 10.
- 12 before 16: child mode reuses its rating lists.
- One Gradle build at a time. Checked steps are merged into one new branch, `release/beta-7`, made from `fix/beta-6-phone`, and then into `dev` by pull request. `main` waits for Derek.

## Tests

- **Existing:** 482 pass on the merged beta 6 code (`3e412c0`). The analyzer has not yet had a good run on it, so that comes first.
- **Updates:** version order, switch, wrong size, wrong hash, no digest, cancelled, failed.
- **Films:** unreleased by every source, missing date, label for film, show, none and NR. Horror on TV, with other moods, and empty.
- **Taste:** reset as guest and with an account leaves Watchlist and Watched untouched.
- **Rooms, on the fake channel:** many matches at once, `left` at 0, two taps at once, tie, a vote while someone leaves, creator away, return after the app was closed, code taken meanwhile, end message from someone else, and **every one of them with a beta 6 phone in the room**.
- **Past matches:** expiry at 30 days, pinned, clock set back, save all twice.
- **Child mode:** every row of the table above, no connection, no rating, a new screen that forgets the check.
- **Live, with Derek's yes:** a room on the real server, and deleting a throwaway account.
- **Phone:** first and second update, trailer, link and QR code from WhatsApp, two real phones in a room, larger text, mobile data, and the details page measured again (slide and the moment after it separately).

## Risks

| Risk | What we do |
|---|---|
| 17 items is a lot for one release, and bugs would hide among them | Steps are merged one by one, each with its tests. Private test builds on Derek's phone in between, if he agrees |
| The creator's return breaks rooms that work today | Its own step, design reviewed first, tests with old phones |
| Child mode gives false safety | Hide when unsure, exact ratings, honest wording |
| A mistake in the delete function removes the wrong person | It takes no argument, only the caller's own ID; tested on a throwaway account |
| More requests in Search with child mode on | A few at a time, kept for next time; only while it is on |
| A later move to Google Play | Updater and its permission kept in one place |

## Questions for Neon

Please answer each with agree, or what you would change and why. Point to the file and line where you can.

1. **Creator's return (10):** is saving the room on the creator's phone and returning with the same ID enough, or does `together_room_service.dart` depend on something else that is lost?
2. **Deciding (8, 9):** is putting the round and its result in the creator's `state` sound when messages are lost or arrive twice? Is one button with two choices clear, or is Vote again too much beside Pick for us?
3. **Child mode (16):** which screen or path to a film is missing from the table?
4. **Ratings:** is there a cheaper way to rate search results than one request each? Are findings 3 and 4 right, and is the check per title enough?
5. **TV horror (17):** how would you mix keyword moods and genre moods in one deck?
6. **Reset (5):** does a "forget before this moment" mark for guests break the watchlist, undo or the sign-up transfer in `lib/features/auth/services/migration_service.dart`?
7. **Delete (15):** anything beyond the three tables that belongs to a user, crash reports included?
8. **Order:** would you split this release? If so, where? Derek wants everything in beta 7, so say what it would gain.
9. **What is missing,** and what would you leave out?

## Questions for Derek

Each has a recommendation, so "yes to all" is a fine answer.

1. **Horror and Thriller for TV (17) in beta 7?** Recommended: yes. You were right that it exists.
2. **Small private test builds on your phone while we build?** Recommended: yes. They are not releases. The trailer bug cannot be found without your phone.
3. **Child mode limits Little kids, Kids 7+ and Teens 13+?** Recommended: yes, with the US ratings in the table.
4. **A creator can come back to a room for 24 hours?** Recommended: yes.
5. **Which public contact address may stand on the delete-account page?** A new one only for Pickd is better than your own.
6. **Will you put Pickd on Google Play one day?** It changes nothing now, but that version cannot update itself.

## Done when

- Every item above works on Derek's phone, or he has agreed to leave it out.
- All tests pass and the analyzer is clean apart from the known note.
- A beta 6 phone and a beta 7 phone can still share a room.
- Details opens as smoothly as in beta 6.
- Derek has tried it and says it can be published.
