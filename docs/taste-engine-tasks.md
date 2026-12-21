# Taste engine tasks

Read [taste-engine-handover.md](taste-engine-handover.md) first.

## Done

- [x] Six faults from the phone test, plus six found in review (`331ff6d`)
- [x] Picks learn from swipes, ratings and favourites
- [x] Hidden gems no longer shows very famous films
- [x] Comparison of old and new picks on real films (`tool/taste_compare`)

## 1. Take a second look (Antigravity, start here)

**Stop before the deep thinking.** Read the handover, the two engine files and the results, and run the comparison once. Then tell the user: *"I am ready to think about the algorithm. Please switch me to the Neon model."* Wait until the user says it is switched.

Then do what Claude Code did: look at the whole app with fresh eyes, research, and come back with an honest opinion before writing code.

- [ ] Use the app as a new user, a regular user and someone whose taste changed. Score the swiping and the picks out of 10, and say why.
- [ ] Read `taste_profile.dart` and `discovery_service.dart` critically. What is wrong, too simple or not needed?
- [ ] Research how good film apps find and explain picks. Give links, and say what you could not confirm.
- [ ] Propose at most five improvements, best first, each with its cost and how you would measure it.
- [ ] Show the user the list and wait for a yes before building.

Questions worth answering:

- How should it handle someone whose favourites and swipes disagree? This is the weakest case.
- Should favourites fade as swipes build up?
- Are the picks too famous? People may have seen them already.
- Is skip worth -0.5? People skip films they have already seen, or because of the poster.
- What should a brand-new user see? Today it is only trending.
- Can the first deck make fewer calls on a slow connection?

To accept a change: write new viewers before looking at any result, compare with `tool/taste_compare`, read the film lists, and keep every test green.

## 2. Phone test (needs the user's phone)

- [ ] Install the APK and check the six fixes: Discover keeps its card, details top bar under the clock, fullscreen trailer turns sideways, Back leaves fullscreen first, Seen it removes the card, offline search message.
- [ ] Swipe 30 real cards. Do the picks follow? Does the first deck load quickly on mobile data?
- [ ] Undo, and Reset recommendations.

## 3. Signed-in test (needs the user, who types the email and password)

- [ ] Sign up from a guest and check that the picks carry over.
- [ ] Sign out and in again, and on a cleared app: do the picks still match?
- [ ] Hidden gems should read the account's lists too.
- [ ] Decide whether Reset should last after a restart for signed-in users.

## 4. Next features, after the user's yes

- [ ] **Pick for me tonight:** ask mood, time and streaming services, then show about four different films, each with a reason such as "Because you loved Heat".
- [ ] **This or that** at the start, in place of hunting for favourites.
- [ ] Match with a friend.

## 5. Release (only when the user says so)

- [ ] Push this branch and open a pull request into `dev`
- [ ] `dev` into `main`
- [ ] New TMDB key, and ask TMDB about its terms
