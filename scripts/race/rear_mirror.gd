class_name RearMirror
extends Control
## Rear-view mirror for the cockpit and bonnet views: a small second camera on the back of the car, drawn into a
## mirror-shaped panel at the top of the screen (flipped, like a real mirror). It only renders while it is visible,
## so it costs nothing in the chase views or when the setting is Off.

## Settings "mirror_view": 0 Off, 1 Virtual (this panel), 2 Real (the picture is drawn on the car's interior mirror glass).
## Settings "mirror" (quality): 1 Low, 2 Medium, 3 High. Each entry: viewport width, update interval (s), draw distance (m).
const QUALITY := [
	{},
	{"w": 224, "dt": 1.0 / 12.0, "far": 40.0},
	{"w": 320, "dt": 1.0 / 20.0, "far": 50.0},
	{"w": 448, "dt": 0.0, "far": 120.0},
]
const ASPECT := 3.4
## Render layers: the mirror camera leaves out the shadowed sun (it uses its own shadowless copy, so no shadow pass is
## drawn for it) and the small props and weather particles. Bits above 20 are outside every other camera's default mask.
const SMALL_LAYER := 1 << 17
const SUN_LAYER := 1 << 18
const MIRROR_SUN_LAYER := 1 << 22
const MIRROR_MASK := (0xFFFFF & ~(SMALL_LAYER | SUN_LAYER)) | MIRROR_SUN_LAYER
const NAMES := ["Low", "Medium", "High"]   # quality; storage index is 1..3
const VIEW_NAMES := ["Off", "Virtual", "Real"]   # setting "mirror_view"

var car: Node3D
var _vp: SubViewport
var _cam: Camera3D
var _tex: TextureRect
var _quality := -1
var _clock := 0.0
var _want := false
var _real := false
var _glass_mat: StandardMaterial3D
var _sun: DirectionalLight3D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_tex = TextureRect.new()
	_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tex.flip_h = true   # a mirror reverses left and right
	_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(_tex)
	resized.connect(_layout)


## Called every frame by the race: shown only in a mounted view with the setting on. `cockpit` is true in the cockpit view,
## the only one with an interior mirror to draw on (Real falls back to the panel in the bonnet view).
func set_active(on: bool, cockpit := false) -> void:
	var q := clampi(int(Settings.g("mirror")), 1, 3)
	var mode := clampi(int(Settings.g("mirror_view")), 0, 2)
	on = on and mode > 0 and car != null and is_instance_valid(car)
	var glass: MeshInstance3D = car.get("mirror_glass") if on else null
	var real := on and mode == 2 and cockpit and glass != null
	if on != _want or real != _real or (on and q != _quality):
		var was_real := _real
		_want = on
		_real = real
		visible = on and not real
		if on:
			_build(q)
		elif _vp:
			_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if real:
			if _glass_mat == null:
				_glass_mat = StandardMaterial3D.new()
				_glass_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				_glass_mat.albedo_color = Color(0.94, 0.96, 1.0)
				_glass_mat.uv1_scale = Vector3(-1.0, 0.756, 1.0)   # flipped like a mirror, cropped to the glass shape
				_glass_mat.uv1_offset = Vector3(1.0, 0.122, 0.0)
				_glass_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
			_glass_mat.albedo_texture = _vp.get_texture()
			glass.material_override = _glass_mat
			glass.visible = true
		elif was_real and car != null and is_instance_valid(car):
			var old: MeshInstance3D = car.get("mirror_glass")
			if old:
				old.visible = false


func _build(q: int) -> void:
	_quality = q
	var spec: Dictionary = QUALITY[q]
	if _vp == null:
		_vp = SubViewport.new()
		_vp.msaa_3d = Viewport.MSAA_DISABLED
		_vp.positional_shadow_atlas_size = 0
		_vp.gui_disable_input = true
		add_child(_vp)
		_cam = Camera3D.new()
		_cam.fov = 62.0
		_cam.near = 0.5
		_cam.cull_mask = MIRROR_MASK
		_vp.add_child(_cam)
		_sun = DirectionalLight3D.new()
		_sun.shadow_enabled = false
		_sun.layers = MIRROR_SUN_LAYER
		_vp.add_child(_sun)
		_cam.current = true
		_tex.texture = _vp.get_texture()
	var w := int(spec["w"])
	_vp.size = Vector2i(w, int(round(w / ASPECT)))
	_cam.far = float(spec["far"])
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if float(spec["dt"]) <= 0.0 else SubViewport.UPDATE_DISABLED
	_layout()


func _layout() -> void:
	if _tex == null:
		return
	var vw := get_viewport_rect().size
	var w := clampf(vw.x * 0.30, 200.0, 520.0)
	var h := w / ASPECT
	size = Vector2(w, h)
	position = Vector2((vw.x - w) * 0.5, maxf(vw.y * 0.065, 40.0))
	_tex.position = Vector2.ZERO
	_tex.size = size
	queue_redraw()


func _process(dt: float) -> void:
	if not _want or _vp == null or car == null or not is_instance_valid(car):
		return
	# Mounted on the rear of the roof line, looking straight back along the car's own pitch and roll.
	var xf := car.global_transform
	_cam.global_transform = Transform3D(xf.basis, xf.origin + xf.basis * Vector3(0.0, 1.2, -2.3))
	_follow_sun()
	var spec: Dictionary = QUALITY[_quality]
	if float(spec["dt"]) > 0.0:
		_clock += dt
		if _clock >= float(spec["dt"]):
			_clock = 0.0
			_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


## The mirror's own sun matches the stage's key light (direction, colour, strength) but casts no shadows.
func _follow_sun() -> void:
	var st: Variant = car.get("stage")
	if _sun == null or st == null or not is_instance_valid(st):
		return
	var key: DirectionalLight3D = (st as Object).get("key_light")
	if key == null:
		_sun.visible = false
		return
	_sun.visible = key.visible
	_sun.global_basis = key.global_basis
	_sun.light_color = key.light_color
	_sun.light_energy = key.light_energy
	_sun.light_indirect_energy = key.light_indirect_energy


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r.grow(3.0), Color(0.06, 0.06, 0.07, 0.95), true)
	draw_rect(r.grow(3.0), Color(0.62, 0.62, 0.64), false, 1.5)
