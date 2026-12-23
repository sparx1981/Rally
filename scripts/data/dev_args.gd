class_name DevArgs
extends RefCounted
## The developer switches given on the command line ("-- --shot=... --stage=3"). They exist in developer and test
## (debug-exported) builds only: Android lets another app start a game with extra switches, and some of these open every car
## and stage, so a release build answers as if none were given. Read once and kept, because some are asked for many times a frame.

static var _args := PackedStringArray()
static var _known := {}
static var _read := false


static func all() -> PackedStringArray:
	if not _read:
		_read = true
		if OS.is_debug_build():
			_args = OS.get_cmdline_user_args()
			for a in _args:
				_known[a] = true
	return _args


static func has(flag: String) -> bool:
	if not _read:
		all()
	return _known.has(flag)
