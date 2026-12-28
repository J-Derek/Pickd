# Beta 6 plan: simpler Pickd

Written 25 December by the planning session, from the code at `674955e` (beta 5). **Approved, being built on `feature/beta-6`.**
Reviewed the same day by Gemini Neon in Antigravity. Its findings were checked against the code, and this version includes the ones that held.
It turns `simplify-plan.md` into steps a worker can build from, and adds the faults found on the phone.

## What the user gets

- **Four tabs:** Discover, Search, Watchlist, Profile. Gems is no longer a tab.
- **One Filters button on Discover** that always says what is on, for example `Movies · Comedy +1` or `Gems · Drama`.
- **One Filters panel:** films or TV, Hidden gems, mood, country and services, about 90 minutes, older films.
- **A details page that opens more smoothly,** which was the worst lag on the phone.

Not in beta 6: light mode, new features, changes to scoring, changes to Pick Together's rules.

## What the code showed

These change or sharpen the agreed idea:

1. **Hidden gems shows films only today.** `GemsScreen` never passes a filter, and `buildDeck` defaults to films. With the switch inside Filters, gems will also work for TV and for both.
2. **TV gems may run short.** The top-up for a thin gems deck in `discovery_service.dart` is for films only.
3. **Discover already half-supports gems, wrongly.** `loadMore` reads `profile.gemsMode`, which nothing ever sets, while `loadDeck` takes its own argument. The mode must live in one place.
4. **The offline deck needs no new key.** Gems decks are never saved offline, and the plan keeps that. `simplify-plan.md` asked for the mode in the key; the existing guard already keeps the two apart with less code.
5. **"Older films" is also written to the user's account.** The app never reads it back, but the save moves with the switch so nothing is lost.
6. **Pick Together is not affected.** Its lobby takes mood, services and length from the phone, and the deck follows the older-films choice, all as now. Films/TV and gems are not carried over, so a room never uses gems mode.
7. **`back_button_dispatcher.dart` is unused.** `MainShell` handles Back. It can go instead of being edited.
8. **Gems can break the chosen mood.** When a mood has too few gems, the top-up adds drama, science fiction, mystery and thriller. If nothing fits the mood, the last fallback then shows those anyway. A user who picked Comedy would get thrillers, and would never see the "no gems" message.
9. **Gems asks for films it then throws away.** It asks the film service for films from 1990 and older even when that choice is off, and for 2020 films, which the gems rule refuses. Pages come back thinner than they should.
10. **No connection looks like "no gems".** The film service code returns an empty list when offline, and the check for a connection is skipped in gems mode.
11. **The seek bar over the trailer is not ours.** `youtube_player_flutter` always hides YouTube's controls on phones and draws its own over the video.

## Decisions

| Question | Decision | Why |
|---|---|---|
| Is Hidden gems remembered after closing the app? | No. It starts off, as films/TV already does | Nobody opens Pickd to an odd deck and wonders why |
| Are mood, services, length and older films remembered? | Yes, exactly as now | No conversion of saved data is needed |
| Does gems stay on through more cards, Undo and retry? | Yes, until switched off or the app closes | Same as films/TV |
| What happens when the account changes or signs out? | Gems goes off and films/TV goes back to All | Signing out clears the moods, and Apply needs one, so gems would be stuck on until a mood is picked |
| Which swipes work in gems? | All of Discover's, including up for Seen it | One deck, one set of rules |
| Do gems swipes count towards the guest sign-up prompt? | Yes | They are now Discover swipes |

## The Filters button

- Text is `<what> · <first mood> +<how many more>`.
- `<what>` is left out for All. Otherwise it is `Movies`, `TV`, `Gems`, `Movie gems` or `TV gems`.
- `+N` counts the other moods, plus one for "watchable tonight" (services or length) and one for older films.
- If no mood is saved, the first other choice takes its place: `Tonight`, `Older films`, or `Tonight +1` for both. With nothing on it says `Filters`.
- Screen readers hear every active choice in full, not `+3`.
- It fills the row left by the All/Movies/TV control, beside Pick together. The mood name may be shortened with "…", but never `<what>` or `+N`. So `+N` is a separate piece of text, straight after the mood (`Flexible`, not `Expanded`).

## The Filters panel

Order: **Show** (All, Movies, TV), **Hidden gems**, **Mood**, **Watchable tonight** (country, about 90 minutes, services), **Older films**. Title: `Filters`.

- The whole panel scrolls as one list. Today the moods and the services each scroll inside it.
- It is at most 90% of the screen high, so there is always page above it to tap to close.
- **Apply** stays fixed at the bottom. It still needs at least one mood, and waits while a new country's services load.
- Nothing changes until Apply. Closing the panel drops the edits.
- Apply reloads the deck once, and only if something changed. The order of moods or services does not count as a change.
- Apply closes the panel at once. It never waits for the account save.

## Steps

One commit each, in this order. The app works after every step.

### 1. One gems mode in the deck
- `swipe_provider.dart`: add `gems` to `SwipeDeckState`. `loadDeck({bool? gems, MediaFilter? filter})` keeps the current value when one is left out. `loadMore` reads the state, not the profile.
- An empty deck always checks the connection, gems or not. With no connection and no saved deck, show "Films did not load" with **Try again**.
- `resetForAccount()` turns gems off and films/TV back to All.
- `discovery_service.dart`, in gems mode only: top up with the chosen moods' genres, and use `_gemGenres` only when there is no mood. Never use trending or ignore the mood. Ask for the same years that `_passes` accepts. Pick Together and normal Discover must give the same decks as before.
- Leave the stored `gemsMode` field in `UserProfileModel`. Removing a saved field risks reading old profiles wrongly.
- Update the four test stand-ins that override `loadDeck`: `discover_top_bar`, `guest_prompt`, `rebuild` and `watch_country`.

### 2. Filters panel and button
- Rename `mood_sheet.dart` to `filters_sheet.dart` and `MoodSheet` to `FiltersSheet`. Add the new choices. It returns what was chosen, or nothing if unchanged. It stays free of providers, as the mood sheet is now.
- `swipe_screen.dart`: replace the segmented control and mood pill with the Filters button. Load the deck from the panel's result, and add `gems` to the values the screen watches.
- Move the older-films switch out of `profile_screen.dart`, with its account save. `SwipeScreen` does that save after the panel closes, only if the choice changed, without waiting for it.
- Empty and finished decks with gems on say so. The button is `Turn off Hidden gems`, which is also true for TV. It turns gems off and keeps the other filters. Without gems the messages stay, but say "filters" instead of "mood".

### 3. Four tabs
- Delete `gems_screen.dart`, its tab and `gemsRefreshProvider` with its four uses. `watch_country_test.dart` reads it too, so change that test in the same commit.
- Send `/gems` to `/swipe`. Nothing in the app or its Android links opens `/gems` from outside, so one line is enough.
- Rewrite two entries in "How Pickd works" (`profile_sheets.dart`): "Moods & filters" and "Hidden Gems & Reset". `screens_test.dart` checks both titles.

### 4. Details page lag
Measured on the TECNO BG7: opening details from Discover showed 32 to 50% late frames, and the app skipped about 0.9 s when a trailer opened. **The cause is not proven**, so make one change at a time and measure each on the phone.

**The best clue:** the same page opened from Search showed only 3 to 7%. Both make the same six requests and bake the same glow, so those alone do not explain the gap. A clear difference is what slides away underneath: Discover has its own full-screen glow and large cards. The films opened may also have differed.

- **4a. Measure first.** Open the same film from Search and from Discover, twice each. Then try Discover with its glow hidden during the slide. This shows whether the page underneath is the cost.
- **4b. One update instead of six.** Each of the six requests in `initState` redraws the whole page when it answers. Start them at once, but show their results together when the opening animation ends. The rest of the page is empty until then anyway, so the first version of this step (build it later) would have changed nothing. If a request is slow, show the others and add it when it comes.
- **4c. The glow.** Details bakes a new glow as it slides in, often one Discover has just made. Wait until the slide ends, or reuse Discover's. Only if 4a or a measurement shows it matters.
- **4d.** `_still()` uses a `ShaderMask`, which is costly on this graphics chip. Try a cheaper fade, only if it looks the same over the page's glow. Compare pictures first.
- **4e.** Find what blocks the app as the trailer opens before changing anything.

### 5. YouTube's own controls on the trailer
YouTube allows nothing in front of its player, and the package draws its controls there. Passing our own `builder` does not help: YouTube's controls stay hidden and a touch layer still covers the video.
- Use `youtube_player_iframe` directly in `trailer_fullscreen_dialog.dart` and `floating_trailer_player.dart`. It is already installed as part of the current package, so there should be nothing to download. Drop `youtube_player_flutter`.
- **What changes for the user:** YouTube's own play button and seek bar. Dragging sideways to seek and the package's full-screen button go.
- So Pickd needs its own way out of full screen, **beside** the video, always reachable. Back still works too.
- Must still work: opens in full screen, tap shows the film info beside the video, brightness and volume swipes, swipe up for full screen, small window, keeping the place, the failed-to-load message.
- Update `trailer_test.dart`: it taps the package's own buttons, tests the sideways drag, and ignores an overflow that comes from the package's controls in the small window.
- **This needs the phone.** The tests use a stand-in for the player, so they cannot show whether taps and swipes still reach both YouTube and Pickd. Keep it on its own branch until it is tried.

### 6. Remove what is unused
Prove each with a search, then remove it. One commit per group.
- **Code:** `back_button_dispatcher.dart`, `setFilter` in `swipe_provider.dart` (unused after step 2), `getTrailerKey` and `getTvTrailerKey`, the unused `isHiddenGem`, `hasTrailer` and `youtubeUrl` on the film and show models, then `Env.youtubeBaseUrl`.
- **Packages:** `riverpod_annotation`, `freezed_annotation`, `json_annotation`, `equatable`, `freezed`, `json_serializable`, `riverpod_generator`. No file imports or uses them. Keep `hive_generator` and `build_runner`.
- **Picture:** `assets/logo.jpg` (0.42 MB) is bundled and never shown.
- **Docs:** correct `docs/ARCHITECTURE.md`, `docs/CONTEXT.md`, `docs/CLAUDE.md` and `README.md`, and the "five main screens" comment in `main_shell.dart`.
- Expect about 0.4 MB off the app. Unused Dart code is already left out of builds.
- Removing packages may need the internet to work out versions again. Do it on a good connection.

## Tests

- **Moved, not deleted:** the two Hidden gems tests in `account_taste_test.dart` now run through Discover's deck.
- **Changed:** `tab_shell`, `screens`, `watch_country` and `discover_top_bar`. The last must measure the new button at 320, 360, 381, 412, 430, 460 and 600 wide, at 1.0x and 1.3x text, with the real fonts.
- **Renamed only:** the two "gems ignore up" tests in `media_deck_test.dart`. Pick Together still uses that behaviour.
- **New:**
  - gems stays on through more cards, Undo and retry, and is off after a restart, a sign-out or an account change
  - gems with a mood never shows a film outside that mood, even when few are left
  - gems with no connection offers Try again, not "turn off gems"
  - a gems deck is never saved or shown as the offline deck
  - Apply with no change does not reload; Apply with several changes reloads once
  - older films still reaches the account, and a failure does not block Apply
  - an empty gems deck offers the way back, and it works
  - a room built while gems is on is the same as with it off
  - gems with TV only, checked with made-up answers. `fake_tmdb.dart` returns no shows today, so add some
- **Before the build:** all tests pass and the analyzer shows only the known `anonKey` note. Try gems with TV on the real film service. If it is often empty, add the same top-up for TV.

## Who builds it

| Steps | Session | Model |
|---|---|---|
| 1 to 3, then 6 | `pick-together-screens` | Sonnet |
| 4 and 5 | `pickd-lag-hunt` | Sonnet |
| Test build 2.0.0+6 | `pickd-sentry` | Sonnet |

They touch the same files, so they work one after another. The planning session checks each step before it goes into `dev`. `main` waits for Derek.

Steps 1 to 3 and 6 need no phone and little data, so they go first and into `dev` once checked. Steps 4 and 5 need the phone, charged, before they go in.

## Answered by Derek (25 December): yes to all four

He also said to start building. Steps 1 to 3 and 6 go first. Steps 4 and 5 wait for his phone.

1. **Changing films/TV takes three taps (Filters, Movies or TV, Apply) instead of one. Happy with that?** Recommended: yes, it is the price of one clean button. An earlier version of this plan said two, which was wrong.
2. **Should Hidden gems switch off when the app closes?** Recommended: yes.
3. **Hold the beta 6 release until the lag is measured on your phone?** Recommended: yes, but build steps 1 to 3 and 6 now. If the phone stays away for long, release those as beta 6 and keep steps 4 and 5 for beta 7.
4. **Use YouTube's own controls on trailers (step 5)?** Recommended: yes, it follows YouTube's rules and removes the double bar. The cost is no sideways drag to seek.

## Phone test (28 December, TECNO BG7, 2.0.0+6)

**Works:** films load with the new key, Filters, TV gems, the empty gems message and its button, skip and undo, all four tabs. Pick Together with the laptop as two friends: join, three-way match, closest picks, creator away and back (a like made meanwhile still counted), leave, and the phone as creator with real films. No crash.

**Lag, the answer to 4a.** Late frames (over 25 ms) while details opens:

| Opened from | Late frames |
|---|---|
| Trending, first time (three films) | 3, 7 and 2% |
| Trending, the same films again (two times each) | 26 to 43% |
| Search, one film already loaded (four times) | 40 to 48% |
| Discover, the same film (four times) | 30 to 41% |

So Discover underneath is not the cost. The first open is smooth because the page is still empty while it slides in. When everything is already in memory, the whole page is built and drawn during the slide. **4b is the fix:** keep the content back until the slide ends, also when it is ready at once. 4c and 4d only if that is not enough.

Filters opens with 7 to 18% late (one 0.6 s pause the first time), scrolls with 4%, and dragging a card has none. The trailer was not measured again.

**Found:**
1. The Filters panel leaves almost no page above it. It opens inside the tabs, so 90% of the screen fills nearly all the room there is.
2. After Pickd is closed and reopened, a rejoined room starts at film 1 and shows the old matches again. The likes are kept.
3. TV with Horror or Thriller and gems off shows other genres (The Pitt for Horror). TMDB has no such TV genres, so the deck falls back to trending. Older than beta 6.

**Not tried:** larger text, the trailer, mobile data on the phone, Wi-Fi lost on the phone itself, a crash report from this build.

**4b built (branch `fix/details-slide`, not merged, not tried on a phone):** the six requests' answers, the wide still and the glow now wait for the slide to end and arrive in one update. The work has moved to just after the slide, so measure the slide and the moment after it separately.

## Still open from beta 5

- Larger text sizes were not tried on the phone.

## Done when

- Four tabs and one Filters panel, and the button always shows what is on.
- Everything listed under Tests passes.
- Details opens with clearly fewer late frames than beta 5 on the same phone, unless step 4 moves to beta 7.
- Derek has tried it.
