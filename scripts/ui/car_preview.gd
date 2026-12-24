class_name CarPreview
extends TextureRect
## The chosen paper car on its own, see-through behind, swaying gently so its sides can be seen. Whatever is
## under this control is what the car stands on.

const POSE := 0.72

var still := false   # for photographs
var _vp: SubViewport
var _holder: Node3D
var _mat: ShaderMaterial
var _t := 0.0
var _landed := 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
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


func _process(delta: float) -> void:
	if still:
		return
	_t += delta
	_landed = minf(_landed + delta * 3.2, 1.0)
	_holder.rotation.y = POSE + sin(_t * 0.7) * 0.3
	_holder.position.y = 0.7 * (1.0 - _landed) * (1.0 - _landed)
