# Hidden debug menu

The debug tools are hidden from players. To show them:

**Tap the version number (the small "v1.0.x" label, bottom-right of the title screen) 7 times quickly**
(each tap within 1.5 seconds of the last). The label changes to "DEBUG ON".

Unlocking lasts until the app is closed; the next launch hides the tools again.

What it shows while unlocked:
- Settings > **Debug** tab: Automatic test (benchmarks, crash hunts), Debug log, Show FPS counter, Debug panel and test switches.
- Pause menu: **Debug log** button.

Notes for developers:
- Code: `DEBUG_TAPS`, `_debug_unlocked`, `_on_version_tap()` and `_tab_count()` in `scripts/main.gd`.
- An automatic test that is already running carries on after a crash or restart without the menu being unlocked,
  and its results page still opens at the end.
- Dev screenshots with `--tab=` unlock the menu automatically.
