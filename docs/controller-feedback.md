# What a controller feels

Godot 4.4 cannot shake a controller on Android. `PadFeel` (`scripts/autoload/pad_feel.gd`, a child of `Haptics`) does it in two other ways at once:

1. **By motor.** `tools/pad_motor` holds a small Java class. `tools/stamp_build.sh` copies it into the Android project before every export. It drives motors
   Android knows about, and speaks to a Razer Kishi over USB, which does not declare any. Settings → Audio & Haptics → *Razer Kishi feedback* chooses how:
   Way 1 tries whatever answers, Way 2 only the older message, Off leaves the USB device alone.
2. **By sound.** Very low sounds on a mixer channel of their own (`audio/feel`, made by `tools/feel.py`), for Razer's Nexus app, which turns a game's
   sound into feedback. Silent while the motors answer.

`RoadFeel` (`scripts/race/road_feel.gd`) says what each surface feels like: weight, buzz, rhythm and unevenness. Slides, kerbs and water come on top. Blows
(crashes, landings, bumps, gears) go through `Haptics.impulse` as before.

The same code is in Paper Racers. Rules learned there the hard way:

- A quiet controller is a healthy one. Never restart it, let go of it or release its buttons because it is silent.
- A controller can come back under another number in the middle of a press. Whatever was held under the old one must be released.
- Never send faster than the frames last, and ask Android for the USB device only outside a race.

`godot --headless --path . res://tools/pad_feel_check.tscn` checks all of that against a stand-in. Whether it *feels* right can only be tried on a phone.
*Copy controller report* on the settings page puts what happened on the clipboard.
