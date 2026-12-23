# Free game and "Full game" unlock

Plan: free download on Google Play with one in-app purchase ("Full game", about GBP 1.50) that unlocks everything.
No ads, no subscription, no second purchase for now.

## What is free (set in `scripts/autoload/unlock.gd`, the only place that lists it)
- Cars: Ventura 60, Marten RS, Sandhopper.
- Stages: the Sprint (4 km) stage at Meadow Run, Sandstone Canyon and Alpine Pass, forward only.
- Modes: Time Trial and Race vs AI on those stages. All graphics, controls and settings.

## What the purchase unlocks
All other cars, all other locations, Classic / Long / Marathon lengths, reverse stages, Rallycross circuits, Championship.

## How the lock works
- `Unlock` autoload: `car_open()`, `stage_open()`, `location_open()`, `variant_open()`, `mode_open()`, `is_full()`.
- The full-game flag is stored in `user://entitlements.cfg` (not in settings, so a settings reset does not touch it).
- Menus show "FULL GAME" markers and open `Main._unlock_card()` instead of continuing. `Main._start_race()` is the final guard.
- One gentle offer is shown after the first finished race of the free game (`unlock_prompt_seen` setting).
- Automatic tests and dev screenshots set `Unlock.force_full`, so they always have every car and stage.
- Debug menu (see `docs/debug-menu.md`) > "Version for testing" switches between Free game and Full game. This switch exists only in debug-exported test builds (`Unlock.test_switch_allowed()`); the release bundle for Google Play never shows it and ignores any saved debug unlock.

## Google Play Billing (connected in 1.0.179)
- Plugin: `addons/GodotGooglePlayBilling/` (Godot's official plugin v3.3.0, Play Billing Library 9.1.0). The Play Billing AARs
  were built from source (github.com/godotengine/godot-google-play-billing, built against Godot 4.4.1) because release downloads
  were not reachable; rebuild the same way if the plugin is ever updated.
- The export uses the Gradle build (`gradle_build/use_gradle_build=true`). `tools/setup_android_build.sh` installs the template
  (not kept in git, about 200 MB) and patches it: Android Gradle Plugin 8.13.2, Gradle 8.14.3, Kotlin 2.2.21, compileSdk 36,
  target API 36, JDK 21 allowed. min SDK is 24, target 36 (Play requires a recent target). It also sets
  `enableOnBackInvokedCallback="false"`: apps that target Android 16 otherwise lose the Back call Godot 4.4 listens for.
- `Unlock` (autoload) owns the purchase: product id `paper_rally_full_game`, local price from Play, restore on every start
  (Play reports owned products) and on every return to the app (cleared payments, promo codes), acknowledges the purchase (otherwise Play refunds after 3 days), pending payments grant nothing,
  and a refund removes a bought unlock the next time the game starts online. The debug-menu "Test unlock" is kept separate
  (`source = debug`) and is never removed by Play.
- Purchases only work in a build installed from Google Play (internal testing counts). A sideloaded test APK shows
  "Purchases are only available in the version installed from Google Play".

## Play Console steps (you do these, I cannot)
1. Create a Google Play developer account (one-off 25 USD) and finish identity verification.
2. Create the app "Paper Rally", package name **com.paperrally.game** (must match the export), free app.
3. Set up Play App Signing and an upload key (release keystore). The export currently signs with the debug key, which Play rejects.
4. Monetise > Products > In-app products > Create: product ID **paper_rally_full_game** (cannot be changed later), name
   "Full game", description, price (GBP 1.49 or similar; other countries can be set automatically), Activate.
5. Release > Testing > Internal testing: upload an app bundle, add yourself as a tester, and add your Google account under
   Setup > License testing so test purchases are free.
6. Install from the internal-testing link and test: Unlock, cancel, restore after reinstall, refund.

## Still to do before release
1. Release signing: create the upload keystore and export a **release AAB** (`gradle_build/export_format=1`). The debug APK is
   about 400 MB; Play's limit for the base bundle is 200 MB, so assets will probably need Play Asset Delivery or smaller audio/
   textures. Check the real AAB size first.
2. Store listing: say clearly what the free game contains and that one purchase unlocks the rest. Content rating, data safety
   (no personal data collected), privacy policy.

## Download size (Google Play limit: 200 MB base download)

- Release AAB measured 1.0.180: 278 MB (a 64-bit phone downloads about 250 MB).
- 1.0.181: colour textures and UI images are imported as lossy WebP (quality 0.8) instead of lossless. AAB 235 MB, a 64-bit phone downloads about 208 MB.
- 1.0.182: the four 2048 px Sandhopper-exterior Ultra maps are imported at 1024 px (`process/size_limit`; sources untouched). AAB 221 MB, a 64-bit phone downloads about 195 MB.
- Export filter now excludes `build/*`. Local preview images and old test APKs in `build/` were being packed into the game (about 33 MB). With that fixed the release AAB is 188 MB and a 64-bit phone downloads about 162 MB.
- Tried and dropped: re-encoding the co-driver audio to 22 kHz / 48 kbps saved only 4 MB (each short clip carries about 4 KB of Ogg header), so the voices stay as recorded.
- Kept lossless on purpose: `*_detail`, `*_finish`, `relief_*`, `surf_*` and anything with "normal" in the name. These are packed data maps, and lossy
  compression smears their saturated colour edges. Do not switch them to lossy.
- Next options if still over: lower the voice-pack bitrate (44 MB of ogg), halve the `ultra` data maps, or Play Asset Delivery.

## Release signing and the bundle

- Play wants a signed `.aab`. Build it with `tools/export_release_aab.sh` (needs the three `GODOT_ANDROID_KEYSTORE_RELEASE_*` variables; see the script header).
- The upload key (`paperrally-upload.keystore`, alias `paperrally-upload`) lives outside the repo. The owner keeps the file and its password in their own safe place. Never commit it.
- Play App Signing keeps the real app key. If the upload key is lost, Play support can reset it.
- Debug test APKs still use the debug key and are not for Play.
