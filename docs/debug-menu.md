# Hidden debug menu

The debug tools are hidden from players. To show them:

**On the title screen (the menu with Time Trial / Championship, after "tap to start"), tap the big PAPER RALLY logo
at the top-left 7 times quickly** (each tap within 1.5 seconds of the last). A "Debug menu on" tag flashes and the
phone gives a short buzz.

Unlocking lasts until the app is closed; the next launch hides the tools again.

What it shows while unlocked:
- Settings > **Debug** tab: Automatic test (benchmarks, crash hunts), Debug log, Show FPS counter, Debug panel and test switches.
- Pause menu: **Debug log** button.

Notes for developers:
- Code: `DEBUG_TAPS`, `_debug_unlocked`, `_on_logo_tap()` (an invisible hotspot in `_title()`) and `_tab_count()` in `scripts/main.gd`.
- An automatic test that is already running carries on after a crash or restart without the menu being unlocked,
  and its results page still opens at the end.
- Dev screenshots with `--tab=` unlock the menu automatically.

**Release builds:** the "Version for testing" switch (Settings > Debug) and the unlock card's "Test unlock" button are shown only in
debug-exported test builds (`Unlock.test_switch_allowed()` = `OS.is_debug_build()`). The release `.aab` for Google Play never shows them,
so the hidden menu cannot unlock the full game for free. The Debug log and Automatic test remain available.
