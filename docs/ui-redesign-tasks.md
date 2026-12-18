# UI redesign tasks

Read [ui-redesign-handover.md](ui-redesign-handover.md) first. Work from top to bottom.

## 1. Save the work

- [ ] Run `flutter pub get`, `flutter analyze` and `flutter test`. Expect one analyzer note and 27 passing tests.
- [ ] Commit everything on `feature/ui-redesign`, including the new files. Never commit to `main`.

Done when `git status` is clean. Do not push the code until the user agrees.

## 2. Build the Android install file

- [ ] In `android/gradle/wrapper/gradle-wrapper.properties`, change `gradle-8.14-all.zip` to `gradle-9.3.1-all.zip`.
- [ ] In `android/build.gradle.kts`, add this just above the `subprojects` block that contains `evaluationDependsOn`:

```kotlin
// open_mail_app declares no namespace, which the Android plugin requires. This is
// only a default: a package that sets its own overrides it.
subprojects {
    plugins.withId("com.android.library") {
        extensions.configure<com.android.build.gradle.LibraryExtension> {
            namespace = "com.pickd.plugin.${project.name}"
        }
    }
}
```

- [ ] Run `flutter build apk --release` with the project's usual three `--dart-define` values. Do not print them.

Gradle may use up to 8 GB of this computer's 16 GB of memory, so do not run another build next to it.

Done when `build/app/outputs/flutter-apk/app-release.apk` exists.

## 3. Test on a real phone

The user needs to connect an Android phone with USB debugging on. `adb devices` was empty on 18 December.

- [ ] Swipe in all four directions, and use the buttons and Undo. Check that it feels smooth.
- [ ] Play a trailer full screen, then with "Keep playing while I browse".
- [ ] Check the keyboard in Search, in Watchlist search and on the account forms. No field should be hidden.
- [ ] Use the Android back button on every screen.
- [ ] Save a title from its detail page, close the app fully, reopen it, and check it is still there.
- [ ] Move a title to Watched and back, restarting in between.
- [ ] Check that a new save appears first in the Watchlist.
- [ ] Turn off the internet and open Discover, Gems and Search.

## 4. Test with an account

Needs the user's agreement, because it uses the live database.

- [ ] Sign up, sign in, sign out and reset a password.
- [ ] Add guest picks to the account after signing in.
- [ ] Edit the name and avatar, and change the password.
- [ ] Move a title between lists and restart.

## 5. Finish

- [ ] Compare the screens on the phone with `design-review/after/` and fix differences.
- [ ] Replace the old pictures in `assets/screenshots/` that `README.md` shows.
- [ ] Remove the star rating claim from `docs/CLAUDE.md`.

## Questions for the user

1. Are aqua, the bookmark icon and hiding the three dead controls all right?
2. May the code be pushed and a pull request opened?
3. May a test account be created on the live database?

## Found, but not part of the redesign

- `main.dart` waits for the guest sign-in before it shows anything, so a bad connection delays the start.
- For signed-in users, lists reload without ratings and years, because the database does not store them.
- Swipes in Hidden gems are not remembered, so the same titles can come back.

## Running it in Chrome again (optional)

The project has no `web` folder, and web is not a target, so use a copy:

1. Copy the project to a folder named `src` outside the repository. In it, run `flutter create --platforms web .`
2. Put `design-review/tools/` next to `src`, and run `npm install` inside `tools`.
3. In `tools`, run `bash build.sh`, then `node drive.mjs ../src/build/web ../run/m 412 915 main`

The other scenarios are `paths`, `offline` and `restart`. Set `SCALE=1.3` for large text.
