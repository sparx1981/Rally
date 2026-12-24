class_name CarPreview
extends TextureRect
## The chosen paper car on its own, see-through behind, swaying gently so its sides can be seen until a finger turns it.
## Whatever is under this control is what the car stands on.

const POSE := 0.72
const REACH := 3.5      # radians for a finger drawn right across, so the side nearest the player stays under it
const FASTEST := 14.0   # radians a second after a hard flick

var still := false   # for photographs
var _vp: SubViewport
var _holder: Node3D
var _mat: ShaderMaterial
var _t := 0.0
var _landed := 1.0
var _yaw := POSE
var _held := false       # a finger is on it
var _turned := false     # it has been turned by hand, so it no longer sways
var _drawn := 0.0        # how far the finger went since the last frame, radians
var _spin := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE if still else Control.MOUSE_FILTER_STOP
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	texture = _vp.get_texture()
	resized.connect(_fit)
	_fit()
	_mat = ShaderMaterial.new()
	_mat.shader = Stage.paper_shader()
	_mat.set_shader_parameter("fibre", Stage.fibre_tex())
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#f4eee4")
	env.ambient_light_energy = 0.22
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	for light: Array in [[Color("#fbeedd"), 0.5, -50.0, 35.0], [Color("#f2dcc2"), 0.3, -30.0, 0.0]]:
		var l := DirectionalLight3D.new()
		l.light_color = light[0]
		l.light_energy = light[1]
		l.rotation = Vector3(deg_to_rad(float(light[2])), deg_to_rad(float(light[3])), 0)
		_vp.add_child(l)
	var cam := Camera3D.new()
	cam.fov = 28
	cam.position = Vector3(0, 6.2, 9.8)
	_vp.add_child(cam)
	cam.look_at(Vector3(0, 0.6, 0))
	_holder = Node3D.new()
	_holder.rotation.y = POSE
	_vp.add_child(_holder)


## Drawn at the screen's real pixels, not the menu's own larger units, which left the car soft on a phone.
func _fit() -> void:
	var fine := clampf(get_viewport().get_stretch_transform().get_scale().x, 1.0, 2.0) if not still else 2.0
	_vp.size = Vector2i((size * fine).max(Vector2(8, 8)))


func shot() -> Image:
	return _vp.get_texture().get_image()


func show_car(c: Dictionary, num: int) -> void:
	for ch in _holder.get_children():
		ch.queue_free()
	var model := CarModel.build(c, num, _mat, true)
	_holder.add_child(model["root"])
	Showcase.dress(model, String(c["id"]), 0.0)


## A newly chosen car is set down on the stand.
func drop() -> void:
	_t = 0.0
	_landed = 0.0
	_turned = false
	_held = false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and event.is_pressed():
		_held = true
		_turned = true
		_drawn = 0.0
		_spin = 0.0
	elif _held and event is InputEventMouseMotion:
		_drawn += (event as InputEventMouseMotion).relative.x / size.x * REACH


## By hand, then running on for a moment after a flick. It stays as it was left.
func _turn(delta: float) -> void:
	if _held:
		_yaw += _drawn
		_spin = clampf(lerpf(_spin, _drawn / maxf(delta, 0.001), 1.0 - exp(-delta * 25.0)), -FASTEST, FASTEST)
		_drawn = 0.0
		# Asked for rather than waited for: leaving the app with a finger down never says it was lifted.
		_held = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		return
	_yaw += _spin * delta
	_spin *= exp(-delta * 3.0)


func _process(delta: float) -> void:
	if still:
		return
	_t += delta
	_landed = minf(_landed + delta * 3.2, 1.0)
	if _turned:
		_turn(delta)
	else:
		_yaw = POSE + sin(_t * 0.7) * 0.3
	_holder.rotation.y = _yaw
	_holder.position.y = 0.7 * (1.0 - _landed) * (1.0 - _landed)
