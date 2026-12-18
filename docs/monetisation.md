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
- Debug menu (see `docs/debug-menu.md`) > "Version for testing" switches between Free game and Full game.

## Still to do before release
1. Add Google Play Billing: the export currently has `gradle_build/use_gradle_build=false`; billing needs a Gradle build and
   the Godot Google Play Billing plugin. `Unlock.purchase()` is a stub: it only grants the game from the hidden debug menu.
2. Create the in-app product in Play Console (a one-time "managed product", e.g. `full_game`), then test with a licensed
   tester account on an internal-testing track.
3. Read the real price from Play (never hard-code it), add "Restore purchase" (Play re-reports owned products at start),
   and call `Unlock.set_full(true)` only after the purchase is verified and acknowledged.
4. Store listing: say clearly what the free game contains and that one purchase unlocks the rest.
