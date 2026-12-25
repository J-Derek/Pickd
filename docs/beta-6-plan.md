# Beta 6 plan: simpler Pickd

Written 25 December by the planning session, from the code at `674955e` (beta 5). **Nothing is built. This is for review first.**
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
5. **"Older films" is also written to the user's account.** That must move with the switch, or the account's copy goes out of date.
6. **Pick Together is not affected.** Its lobby takes mood, services and length from the phone, and the deck follows the older-films choice, all as now. Films/TV and gems are not carried over, so a room never uses gems mode.
7. **`back_button_dispatcher.dart` is unused.** `MainShell` handles Back. It can go instead of being edited.

## Decisions

| Question | Decision | Why |
|---|---|---|
| Is Hidden gems remembered after closing the app? | No. It starts off, as films/TV already does | Nobody opens Pickd to an odd deck and wonders why |
| Are mood, services, length and older films remembered? | Yes, exactly as now | No conversion of saved data is needed |
| Does gems stay on through more cards, Undo, retry, an account change? | Yes, until switched off or the app closes | Same as films/TV |
| Which swipes work in gems? | All of Discover's, including up for Seen it | One deck, one set of rules |
| Do gems swipes count towards the guest sign-up prompt? | Yes | They are now Discover swipes |

## The Filters button

- Text is `<what> · <first mood> +<how many more>`.
- `<what>` is left out for All. Otherwise it is `Movies`, `TV`, `Gems`, `Movie gems` or `TV gems`.
- `+N` counts the other moods, plus one for "watchable tonight" (services or length) and one for older films.
- If no mood is saved, it shows the rest of what is on, or `Filters` when there is nothing.
- Screen readers hear every active choice in full, not `+3`.
- It fills the row left by the All/Movies/TV control, beside Pick together. The mood name may be shortened with "…", but never `<what>` or `+N`. So `+N` is a separate piece of text, not the end of one long string.

## The Filters panel

Order: **Show** (All, Movies, TV), **Hidden gems**, **Mood**, **Watchable tonight** (country, about 90 minutes, services), **Older films**. Title: `Filters`.

- The whole panel scrolls as one list. Today the moods and the services each scroll inside it.
- **Apply** stays fixed at the bottom. It still needs at least one mood, and waits while a new country's services load.
- Nothing changes until Apply. Closing the panel drops the edits.
- Apply reloads the deck once, and only if something changed.

## Steps

One commit each, in this order. The app works after every step.

### 1. One gems mode in the deck
- `swipe_provider.dart`: add `gems` to `SwipeDeckState`. `loadDeck({bool? gems, MediaFilter? filter})` keeps the current value when one is left out. `loadMore` reads the state, not the profile.
- Leave the stored `gemsMode` field in `UserProfileModel`. Removing a saved field risks reading old profiles wrongly.
- Update the four test stand-ins that override `loadDeck`: `discover_top_bar`, `guest_prompt`, `rebuild` and `watch_country`.

### 2. Filters panel and button
- Rename `mood_sheet.dart` to `filters_sheet.dart` and `MoodSheet` to `FiltersSheet`. Add the new choices. It returns the chosen films/TV and gems values, or nothing if unchanged.
- `swipe_screen.dart`: replace the segmented control and mood pill with the Filters button. Load the deck from the panel's result.
- Move the older-films switch out of `profile_screen.dart`, with its account save. A failed account save must not block Apply, as now.
- Empty and finished decks with gems on say so. The button is `Show all films`, which turns gems off and keeps the other filters. Without gems the messages stay, but say "filters" instead of "mood".

### 3. Four tabs
- Delete `gems_screen.dart`, its tab and `gemsRefreshProvider` with its four uses.
- Send `/gems` to `/swipe`. Nothing in the app or its Android links opens `/gems` from outside, so one line is enough.
- Rewrite two entries in "How Pickd works" (`profile_sheets.dart`): "Moods & filters" and "Hidden Gems & Reset".

### 4. Details page and trailer
Measured on the TECNO BG7: opening details from Discover showed 32 to 50% late frames, and the app skipped about 0.9 s when a trailer opened. **The cause is not proven**, so make one change at a time and measure each on the phone.
- **4a.** Build the page below the first screen only after the opening animation ends. Keep its place, so nothing jumps.
- **4b.** `_still()` uses a `ShaderMask`, which is costly on this graphics chip. Try a cheaper fade, only if it looks the same over the page's glow. Compare pictures first.
- **4c.** Find what blocks the app as the trailer opens before changing anything.
- **4d.** The app's seek bar and time sat over YouTube's bottom bar. Nothing of ours may cover the player, so check this and fix it.

### 5. Remove what is unused
Prove each with a search, then remove it. One commit per group.
- **Code:** `back_button_dispatcher.dart`, and anything steps 1 to 3 leave behind.
- **Packages:** `riverpod_annotation`, `freezed_annotation`, `json_annotation`, `equatable`, `freezed`, `json_serializable`, `riverpod_generator`. No file imports or uses them. Keep `hive_generator` and `build_runner`.
- **Picture:** `assets/logo.jpg` (0.42 MB) is bundled and never shown.
- **Docs:** correct `ARCHITECTURE.md`, `CONTEXT.md`, `docs/CLAUDE.md` and `README.md`.
- Expect about 0.4 MB off the app. Unused Dart code is already left out of builds.
- Removing packages may need the internet to work out versions again. Do it on a good connection.

## Tests

- **Moved, not deleted:** the two Hidden gems tests in `account_taste_test.dart` now run through Discover's deck.
- **Changed:** `tab_shell`, `screens`, `watch_country` and `discover_top_bar`. The last must measure the new button at 360, 381, 412, 430, 460 and 600 wide, at 1.0x and 1.3x text, with the real fonts.
- **Renamed only:** the two "gems ignore up" tests in `media_deck_test.dart`. Pick Together still uses that behaviour.
- **New:**
  - gems stays on through more cards, Undo, retry and an account change, and is off after a restart
  - a gems deck is never saved or shown as the offline deck
  - Apply with no change does not reload; Apply with several changes reloads once
  - older films still reaches the account, and a failure does not block Apply
  - an empty gems deck offers the way back, and it works
  - a room built while gems is on is the same as with it off
  - gems with TV only, checked with made-up answers
- **Before the build:** all tests pass and the analyzer shows only the known `anonKey` note. Try gems with TV on the real film service. If it is often empty, add the same top-up for TV.

## Who builds it

| Steps | Session | Model |
|---|---|---|
| 1 to 3 | `pick-together-screens` | Sonnet |
| 4 and 5 | `pickd-lag-hunt` | Sonnet |
| Test build 2.0.0+6 | `pickd-sentry` | Sonnet |

They touch the same files, so they work one after another. The planning session checks each step before it goes into `dev`. `main` waits for Derek.

Steps 1 to 3 need no phone and little data. Step 4 can be written without the phone but not proven, so it needs the phone, charged, before release.

## Questions for Derek

1. **Films/TV takes two taps instead of one. Still happy with that?** Recommended: yes, it is the price of one clean button.
2. **Should Hidden gems switch off when the app closes?** Recommended: yes.
3. **Hold beta 6 until the details lag is measured on your phone?** Recommended: yes. If the phone stays away for long, release steps 1 to 3 first.

## Still open from beta 5

- Pick Together has not been tried on a real phone. The test stopped before a room opened.
- Larger text sizes were not tried on the phone.

## Done when

- Four tabs and one Filters panel, and the button always shows what is on.
- Everything listed under Tests passes.
- Details opens with clearly fewer late frames than beta 5 on the same phone.
- Derek has tried it.
