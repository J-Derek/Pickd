# Putting the invite link online

The files are ready in `web-invite/`. Nothing is online yet. Until a site is chosen, Pickd shares the room code only, as before.

1. **Choose a site with its own name**, such as a free `something.netlify.app` or `something.pages.dev`. A GitHub Pages *project* page will not do: Android looks for `/.well-known/assetlinks.json` at the root of the host.
2. **Upload the contents of `web-invite/`** so that `https://HOST/join/` and `https://HOST/.well-known/assetlinks.json` both open. The second must answer directly, without a redirect, as JSON. Check that your host uploads the folder that starts with a dot. (On GitHub Pages also add an empty file named `.nojekyll`.)
3. **Build Pickd with the site's name**, host only, in lowercase, without `https://` or a slash (Android matches it case-sensitively):

   ```
   --dart-define=INVITE_HOST=HOST
   ```

   Add it to the release build command (and to `scripts/run.ps1` for test runs). This one value sets the shared link, the QR code in the waiting room and the Android intent filter.
4. **Test on a phone:** send yourself the invite and tap it. Android checks the site when Pickd is installed, so reinstall after the site is up.

`assetlinks.json` holds the fingerprint of the release certificate, taken from the beta 6 APK. It changes only if the signing key changes. If Pickd goes to Google Play with Play App Signing, add Google's fingerprint to the list as a second entry.
