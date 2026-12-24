class_name Car
extends Node3D
## Arcade rally car on the flat paper ground. Kinematic yaw from steering, friction-limited lateral
## grip (so cars slide and drift when demand exceeds grip), handbrake turns, auto gearbox.
## Car forward is +Z in local space; heading h rotates +Z toward +X.

signal headlights_changed(on: bool)
signal gear_changed(gear: int, previous: int)
signal impact(strength: float)
signal landed(strength: float)
signal compressed(strength: float)
signal splashed(strength: float)

const BASE_TOP := 33.0
const SPEED_BOOST := 1.1   # every car 10% faster: top speed, pull and the gear speeds that go with them
const BASE_ACC := 14.5
const BASE_MU := 17.0
const BRAKE := 28.0
## Displayed speed per m/s (the game's scale, shared by the HUD tag and the cockpit dial).
const DISPLAY_KPH := 4.6
const DISPLAY_MPH := 2.9
const HANDBRAKE_DRAG := 3.6   # was 14: stopped the car faster than the pedal and killed powerslides
const GEAR_TORQUE := [1.0, 1.0, 0.88, 0.77, 0.69, 0.62]
const GEARS := [0.0, 8.0, 14.0, 20.0, 26.0, 31.0]
const GRAVITY := 22.0
const MAX_LAUNCH_VY := 4.2
const RX_LAUNCH_VY := 7.5   # rallycross jumps are built to fly

var stats: Dictionary
var driver_name := ""
var is_player := false
var number := 1
var track: Track
var stage: Stage

var pos := Vector2.ZERO
var h := 0.0
var vel := Vector2.ZERO
var yaw_rate := 0.0
## Dune buggy only: 0..1 how far the inside wheels are off the ground in a corner taken too hard, and which side it leans to.
var lean := 0.0
var _lean_dir := 0.0
var _lean_vis := 0.0
## True while the bonnet or cockpit camera is riding on the body (set by the race): the buggy's lean is toned right down there.
var mounted_view := false
var throttle := 0.0
var brake := 0.0
var steer := 0.0
var handbrake := 0.0
var frozen := true

var track_i := 0
var s := 0.0
var lat := 0.0
var on_road := true
var slip := 0.0
var v_long := 0.0
var gear := 1
var _arm_gear := 1
var _flick_t := -1.0       # seconds into the driver's switch flick, or -1 when idle
var _flick_next := 1.0 if DevArgs.has("--flick") else 20.0
var _flick_up := false
var _flick_kind := 0       # 0 random console flick, 1 the lights switch
var _lights_override := -1 # -1 follow the stage, 0 forced off, 1 forced on (the lights button)
var _flick_done := false
var _lever_t := 0.0   # seconds left of the hand-to-gear-lever reach
var _transmission_ratio := 1.0
var rpm := 900.0
var acoustic_rpm := 900.0
var _fan_speed := 0.0
var _fan_angle := 0.0
var finished := false
var joker_taken := false   # rallycross: has used the Joker lane this race
var lap := 0               # completed laps
var laps_total := 0
var joker_penalty := 0.0
var finish_time := -1.0
var surface := 1.0
var in_puddle := false
var in_water := false
var patch_kind := ""
var y := 0.0
var vy := 0.0
var airborne := false
var air_time := 0.0
var half_len := 2.0
var half_wid := 0.95
var wheel_r := 0.4
var head_pos := Vector3(0.35, 1.3, 0)
var lamp_pos := Vector3(0, 0.6, 2.0)
var model_root: Node3D
var _model: Dictionary
var _mat: Material
var _cockpit: Dictionary = {}
var _trip_centikm := -1
var _lights: Array = []
var _prev_gh := 0.0
var _s_height := 0.0
var _slope := 0.0
var _suspension_offset := Vector2.ZERO
var _suspension_velocity := Vector2.ZERO
var _suspension_pose := Vector3.ZERO
var _previous_pose := Vector3.ZERO
var render_fraction := 1.0
var _wheel_base := PackedVector3Array()
var _has_prev_gh := false

var _body: Node3D
var _wheels: Array = []
var _spin := 0.0
var _contact: MeshInstance3D


func setup(car_stats: Dictionary, num: int, stg: Stage, mat: Material) -> void:
	stats = car_stats
	number = num
	stage = stg
	track = stg.track
	era = CarEraProfile.for_stats(car_stats)
	var compliant: bool = stg.def.loc_id in ["moor","canyon","gorge","pinewood","meadow","lakes","taiga"]
	suspension_travel = ((0.16 if compliant else 0.10) + 0.06*float(stats.offroad)) * float(era.travel_scale)
	_arch_room = (ARCH_ROOM.get(String(stats.get("id", "")), [0.06, 0.06]) as Array).duplicate()
	if String(stats["style"]) == "buggy":
		_arch_room = [INF, INF]
	elif CarModel.has_open_wheels(String(stats["style"])):
		_arch_room[0] = INF   # concept cars: the front wheels stand clear of the body, the rears sit in arches
	var m := CarModel.build(stats, num, mat, is_player)
	add_child(m["root"])
	_body = m["body"]
	for part: Node in _body.get_children():
		if part is MeshInstance3D:
			_exterior_meshes.append(part)
	_open_steering = is_player and CarModel.has_open_wheels(stats["style"])
	_wheels = m["wheels"]
	for wheel in _wheels:
		_wheel_base.append(wheel.position)
	half_len = float(m["length"]) * 0.5
	half_wid = float(m["width"]) * 0.5
	wheel_r = float(m["wheel_r"])
	head_pos = m["head"]
	_exterior_cabin = CarModel.exterior_cabin(stats.style, head_pos, mat)
	_body.add_child(_exterior_cabin)
	lamp_pos = m["lamp"]
	model_root = m["root"]
	_model = m
	_mat = mat
	if _mat is ShaderMaterial:
		_mat.set_shader_parameter("rub_extent",Vector4.ZERO)
	_make_contact()
	_make_exhaust()
	_make_backfire()
	_make_wheel_debris()
	_make_dirt()
	if Settings.fx_level() >= 1:
		_make_brake_glow()
	_make_rear_lamps()
	if not is_player:
		add_to_group(RivalEngines.GROUP)   # you hear rivals close behind and alongside


const SHADOW_DIVISIONS := 4
var _contact_mesh: ImmediateMesh
var _contact_ink: ShaderMaterial
var _shadow_pos := Vector2.INF
var _shadow_heading := INF


func _make_contact() -> void:
	_contact_mesh = ImmediateMesh.new()
	_contact_ink = ShaderMaterial.new()
	_contact_ink.shader = preload("res://shaders/contact_shadow.gdshader")
	_contact_ink.set_shader_parameter("ink", Color(stage.wx.leak).lerp(Color("#403d44"), 0.72))
	var axle: Vector3 = _wheels[0].position
	_contact_ink.set_shader_parameter("wheel_center", Vector2(axle.x / (half_wid * 2.36), axle.z / (half_len * 2.16)))
	_contact = MeshInstance3D.new()
	_contact.mesh = _contact_mesh
	_contact.material_override = _contact_ink
	_contact.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_contact)
	_contact.top_level = true


func _update_contact() -> void:
	var ground := track.surface_height(pos, s, lat)
	var lift := maxf(0.0, y - ground)
	_contact.visible = not in_water and not in_puddle and (on_road or not track.overlaps_water(pos, 0.0)) and ground > track.terrain.sea_y and lift < 2.1
	if not _contact.visible:
		return
	_contact_ink.set_shader_parameter("opacity", 0.42 * (1.0 - smoothstep(0.12, 2.1, lift)))
	if pos.distance_squared_to(_shadow_pos) < 0.035 and absf(angle_difference(_shadow_heading, h)) < 0.045:
		return
	_shadow_pos = pos
	_shadow_heading = h
	_contact.global_position = Vector3(pos.x, ground, pos.y)
	var forward := fwd()
	var right := right_axis()
	var course := track.tang[track_i]
	var normal := track.nrm[track_i]
	var vertices := PackedVector3Array()
	for row in SHADOW_DIVISIONS + 1:
		for col in SHADOW_DIVISIONS + 1:
			var uv := Vector2(col, row) / SHADOW_DIVISIONS
			var offset := right * (uv.x - 0.5) * half_wid * 2.36 + forward * (uv.y - 0.5) * half_len * 2.16
			var station := s + offset.dot(course)
			var lateral := lat + offset.dot(normal)
			var on_deck := track.on_road_at(station, lateral, 0.1)
			var surface_y := track.surface_height(pos + offset, station, lateral)
			vertices.append(Vector3(offset.x, surface_y - ground + (Stage.ROAD_Y if on_deck else 0.0) + 0.035, offset.y))
	_contact_mesh.clear_surfaces()
	_contact_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var stride := SHADOW_DIVISIONS + 1
	for row in SHADOW_DIVISIONS:
		for col in SHADOW_DIVISIONS:
			var i := row * stride + col
			for vertex: int in [i, i + stride, i + 1, i + 1, i + stride, i + stride + 1]:
				_contact_mesh.surface_set_uv(Vector2(vertex % stride, vertex / stride) / SHADOW_DIVISIONS)
				_contact_mesh.surface_add_vertex(vertices[vertex])
	_contact_mesh.surface_end()


## Brake lights (bright red) and reversing lights (white): glowing lamp faces on the tail plus a
## small light that washes the road behind.
var _brake_lamps: Array = []
var _rear_state := -1
var _exterior_cabin: MeshInstance3D
var _exterior_meshes: Array[MeshInstance3D] = []
var _halos: Array = []
var _wash_tail: MeshInstance3D   # lamp light lying on the road behind and ahead of the car (night and rain)
var _wash_head: MeshInstance3D
var _wash_wet := 0.0
var _rev_lamps: Array = []
var _brake_light: OmniLight3D
var _rev_light: OmniLight3D
var _seated := false   # the view is from the driver's seat: see CockpitLamps
var _seat_lamps := CockpitLamps.new()


var _hopper_tail := false
var _hopper_running := false

func _make_rear_lamps() -> void:
	_hopper_tail = _body.has_node("SandhopperChassis")
	var lamp: Vector3 = _model["lamp"]
	var y := lamp.y + 0.04
	var z := -half_len - 0.03
	var mk := func(col: Color) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = col
		return m
	var red: StandardMaterial3D = mk.call(Color(1.0, 0.16, 0.1))
	var white: StandardMaterial3D = mk.call(Color(1.0, 0.98, 0.92))
	for index in 2:
		var xs := -1.0 if index == 0 else 1.0
		var lens := Rect2(Vector2(xs*half_wid*0.68,y),Vector2(0.30,0.12))
		if not _model.rear_lenses.is_empty():
			lens = _model.rear_lenses[index]
		if _hopper_tail:
			# Match Tail_Lens and Tail_Amber in tools/blender/hopper_exterior.py.
			lens = Rect2(xs * .509, .851, .163, .095)
			z = -1.748
		elif stats.style in ["scorpion","sandrail"]:
			lens = Rect2(xs*.46,1.11,.21,.06)
			z = -2.072
		elif str(stats.style).begins_with("concept_"):
			var layout: Dictionary = CarModel.Concepts.Bodies.LAYOUT[stats.style]
			lens = layout.brake
			lens.position.x *= xs
			z = layout.brake_z
		var bm := BoxMesh.new()
		bm.size = Vector3(lens.size.x*0.83, lens.size.y*0.78, 0.024)
		var b := MeshInstance3D.new()
		b.mesh = bm
		b.material_override = red
		b.position = Vector3(lens.position.x,lens.position.y,z-0.01)
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.visible = false
		_body.add_child(b)
		_brake_lamps.append(b)
		var rm := BoxMesh.new()
		rm.size = Vector3(0.1, 0.08, 0.03)
		var r := MeshInstance3D.new()
		r.mesh = rm
		r.material_override = white
		r.position = Vector3(lens.position.x - signf(lens.position.x)*(lens.size.x*0.5+0.045),lens.position.y,z)
		if _hopper_tail:
			rm.size = Vector3(.129,.028,.012)
			r.position = Vector3(xs * .509,.768,-1.759)
		elif stats.style in ["scorpion","sandrail"] or str(stats.style).begins_with("concept_"):
			rm.size = Vector3(.05,.036,.013)
			r.position = Vector3(lens.position.x-xs*(lens.size.x*.5-.028),lens.position.y,z-.009)
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.visible = false
		_body.add_child(r)
		_rev_lamps.append(r)
	_brake_light = OmniLight3D.new()
	_brake_light.light_color = Color("#ff3a24")
	_brake_light.light_energy = .72
	_brake_light.omni_range = 3.8
	_brake_light.position = Vector3(0, y, z - 0.5)
	_brake_light.visible = false
	_body.add_child(_brake_light)
	_rev_light = OmniLight3D.new()
	_rev_light.light_color = Color("#fff4e0")
	_rev_light.light_energy = 1.6
	_rev_light.omni_range = 6.0
	_rev_light.position = Vector3(0, y, z - 0.6)
	_rev_light.visible = false
	_body.add_child(_rev_light)


func _update_rear_lamps() -> void:
	var braking := service_brake > 0.08 and not frozen
	var reversing := gear == 0 and not frozen
	var state := int(braking) | (int(reversing) << 1) | (int(_hopper_running) << 2)
	if state == _rear_state:
		return
	_rear_state = state
	var rear_ok := false
	for b in _brake_lamps:
		var ok: bool = not b.get_meta("broken", false)
		rear_ok = rear_ok or ok
		b.visible = (braking or _hopper_running) and ok
		if _hopper_tail and b.visible:
			(b.material_override as StandardMaterial3D).albedo_color = Color(1,.16,.1) if braking else Color(.67,.045,.025)
	for r in _rev_lamps:
		r.visible = reversing and not r.get_meta("broken", false)
	_brake_light.visible = braking and rear_ok
	if _wash_tail:
		# The tail wash swells and brightens under braking.
		var bk := 1.0 if (braking and rear_ok) else 0.0
		(_wash_tail.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.16, 0.10) * (0.30 * _wash_wet * (1.0 + 1.6 * bk))
	_rev_light.visible = reversing


## Low chase view sits right behind the car: keep the player's own dust and spray low and small
## so the car stays visible through it.
var _low_view := false
func set_low_view(on: bool) -> void:
	if on == _low_view:
		return
	_low_view = on


## Grip of a surface patch under this car. Rallycross loose surfaces start the race watered (like
## watered mud) and dry out lap by lap, faster on the racing line than off it; stepping off the line
## costs 15 percent; and a change of surface is eased in over about 0.15 s.
var _rx_grip := 1.0


# Relative bite, extra rolling loss per second and lateral force retention.
# Apply on top of each course's authored grip and drag.
const LOOSE_RESPONSE := {
	"mud": Vector3(.92,.035,.78), "deep snow": Vector3(.91,.085,.81),
	"ice": Vector3(.78,.004,.62), "sand": Vector3(.95,.075,.82),
	"gravel": Vector3(.98,.023,.90), "fine_gravel": Vector3(.99,.016,.93),
	"coarse_gravel": Vector3(.96,.029,.86), "chalk": Vector3(.98,.019,.91),
	"granite": Vector3(.98,.022,.89), "forest_dirt": Vector3(.97,.033,.88),
	"clay": Vector3(.96,.037,.87), "ford": Vector3(.93,.06,.84)
}


func _patch_grip(patch: Dictionary, lateral: float) -> float:
	var response: Vector3 = LOOSE_RESPONSE.get(patch.get("kind",""), Vector3(1,0,1))
	var g := float(patch.get("grip", 1.0)) * response.x
	if not patch.get("rx", false) or patch["kind"] == "tarmac":
		return g
	var hw := track.road_half_width(s)
	var on_line := absf(lateral) < hw * 0.4
	var wet := 0.12 * maxf(0.0, 1.0 - (0.18 if on_line else 0.08) * float(lap))   # lap 1 is damp, not mud-slick
	if patch["kind"] != "ford" and patch["kind"] != "mud":
		g = lerpf(g, float(Rallycross.SURFACES["mud"].grip), wet)
	if not on_line:
		g *= 0.85
	return g


## Small dirt, gravel and snow flicked back by the driven wheels (subtle, and only on loose ground).
var _debris: Array[CPUParticles3D] = []


func _make_wheel_debris() -> void:
	var split := drive_split()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.032, 0.022, 0.032)   # grit and dirt clods, not stones
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mesh.material = mat
	for i in 4:
		var driven := (split > 0.2) if i < 2 else (split < 0.8)
		if not driven:
			continue
		var p := CPUParticles3D.new()
		p.local_coords = false
		p.mesh = mesh
		p.amount = maxi(3, int((9.0 + 5.0 * Settings.fx_level()) * float(Settings.g("particles"))))
		p.lifetime = 0.7
		p.explosiveness = 0.0
		p.randomness = 0.6
		p.direction = Vector3(0.0, 0.75, -1.0)
		p.spread = 26.0
		p.initial_velocity_min = 2.4
		p.initial_velocity_max = 6.0
		p.gravity = Vector3(0, -14.0, 0)
		p.damping_min = 0.4
		p.damping_max = 1.2
		p.scale_amount_min = 0.4
		p.scale_amount_max = 1.2
		p.angular_velocity_min = -300.0
		p.angular_velocity_max = 300.0
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.emitting = false
		var wp: Vector3 = _wheel_base[i]
		p.position = Vector3(wp.x, wheel_r * 0.55, wp.z - wheel_r * 0.9)
		_body.add_child(p)
		p.set_meta("wheel", i)
		_debris.append(p)


const WATER_MIST := Color("#d2dce1")
var _contacts := PackedStringArray(["road","road","road","road"])
var _plumes: Array[Dictionary] = [{},{},{},{}]
var _active_puffs: Array[CPUParticles3D] = [null,null,null,null]


func _contact_material(i: int) -> String:
	var label := wheel_surface[i]
	var wp := _wheel_base[i]
	var point := pos + fwd()*wp.z + right_axis()*wp.x
	if stage.scenery:
		for pd in stage.scenery.puddles:
			if point.distance_squared_to(pd[0]) < float(pd[1])*float(pd[1]):
				return "water"
	var station := track.route_station(s + (point-pos).dot(track.tang[track_i]))
	if label == "ford" or track.inside_ford(point,station):
		return "water"
	if label in ["road","verge"] and (stage.kind() == "snow" or int(Settings.g("season")) == 3):
		return "deep snow"
	if label == "road" and (track.rx or stage._tyre_kind() == "tarmac"):
		return "tarmac"
	return label


func _surface_color(label: String) -> Color:
	if label == "water":
		return WATER_MIST
	if label == "verge":
		return Color(stage.def.pal.ground)
	if track.rx and Rallycross.SURFACES.has(label):
		return Color(Rallycross.SURFACES[label].color)
	if label == "sand":
		return Color(stage.def.pal.ground).lerp(Color("#e6b479"),.35)
	if label in ["gravel","mud","ice","deep snow","bare road"]:
		return stage.road_parts.patch_color(label)
	return Color(stage.def.pal.road)


func _loose_color(i: int) -> Color:
	var label := _contacts[i]
	if label in ["tarmac","industrial","bare road","water","ice"]:
		return Color.TRANSPARENT
	return _surface_color(label)


func landing_burst(strength: float) -> void:
	for i in 4:
		var label := _contact_material(i)
		if label in ["tarmac","industrial","bare road"] and stage.kind() != "rain":
			continue
		var kind := "dust"
		if label in ["water","mud"] or stage.kind() == "rain":
			kind = "spray"
		elif label in ["ice","deep snow"]:
			kind = "snow"
		var puff := Puffs.make(kind,_surface_color(label))
		puff.emitting = false
		puff.one_shot = true
		puff.amount = maxi(3,roundi((5.+8.*strength)*float(Settings.g("particles"))))
		puff.lifetime = .75
		puff.explosiveness = .94
		puff.scale_amount_min = .25
		puff.scale_amount_max = .7
		puff.spread = 48.
		var wp := _wheel_base[i]
		puff.direction = Vector3(signf(wp.x),.35,signf(wp.z))
		puff.initial_velocity_max = 3.+4.*strength
		add_child(puff)
		puff.position = Vector3(wp.x,.1,wp.z)
		puff.finished.connect(puff.queue_free)
		puff.emitting = true


func _update_plumes() -> void:
	var spd := speed()
	for i in 4:
		var label := _contact_material(i)
		_contacts[i] = label
		var skid := clampf(maxf(slip,absf(axle_slip[i/2])),0.,1.)
		if i >= 2:
			skid = maxf(skid,handbrake)
		var kind := "dust"
		if label == "water":
			kind = "spray"
		elif label in ["deep snow","ice"]:
			kind = "snow"
		elif label == "mud":
			kind = "mud"
		elif stage.kind() == "rain":
			kind = "spray"
		elif label in ["tarmac","bare road","industrial"]:
			kind = "smoke"
		var intensity := smoothstep(1.,18.,spd) * (.52+.48*skid) + skid*.42*smoothstep(.5,5.,spd)
		if kind == "smoke":
			var spin := throttle > .85 and spd < 9. and (drive_split() > .2 if i < 2 else drive_split() < .8)
			intensity *= 1. if spin or DevArgs.has("--smokedemo") else smoothstep(.22,.65,skid)
		if label == "ice":
			intensity *= .35
		if label == "water":
			intensity = smoothstep(.5,7.,spd)*(.85+.15*skid)
		var on := intensity > .02 and not frozen and not airborne and wheel_load[i] > .025
		var previous := _active_puffs[i]
		if previous and (not on or previous != _plumes[i].get(kind)):
			previous.emitting = false
			_active_puffs[i] = null
		if not on:
			continue
		var puff: CPUParticles3D = _plumes[i].get(kind)
		if not puff:
			# Separate pools let older spray settle when the tyre reaches dry ground.
			puff = Puffs.make("spray" if kind == "mud" else kind,Color.WHITE)
			var budget := 15 if is_player else 9
			if kind != "smoke":
				budget = 26 if is_player else 12
				if kind in ["spray", "mud"]:
					puff.lifetime = .82 if kind == "mud" else .95
					puff.gravity.y = -5.5 if kind == "mud" else -3.8
					puff.scale_amount_max = 1.05 if kind == "mud" else 1.35
				else:
					puff.lifetime = 1.35 if kind == "snow" else 1.8
					puff.gravity.y = -.38 if kind == "snow" else .35
					puff.scale_amount_max = 2.15
				puff.scale_amount_curve = Puffs._curve([Vector2(0, .42), Vector2(.15, 1), Vector2(.65, .9), Vector2(1, .45)])
				var ramp := puff.color_ramp
				ramp.offsets = PackedFloat32Array([0., .07, .46, 1.])
				ramp.set_color(1, Color(1, 1, 1, .68))
				ramp.set_color(2, Color(1, 1, 1, .42))
			puff.amount = maxi(4, roundi(budget * float(Settings.g("particles"))))
			puff.randomness = .35
			puff.emitting = false
			puff.set_meta("size",puff.scale_amount_max)
			add_child(puff)
			_plumes[i][kind] = puff
		var tint := _surface_color(label)
		match kind:
			"snow": tint = tint.lerp(Color("#edf6ff"),.82)
			"spray": tint = tint.lerp(WATER_MIST,.82)
			"smoke": tint = tint.lightened(.72)
			"dust": tint = tint.lightened(.27)
		tint.a = minf(1.,intensity)
		puff.color = tint
		var wp := _wheel_base[i]
		puff.position = Vector3(wp.x,wheel_height[i]-y+.14,wp.z)
		var smoke := kind == "smoke"
		var size := float(puff.get_meta("size")) * lerpf(.5 if smoke else .65, 1., minf(intensity, 1.))
		if _low_view:
			size *= .52 if smoke else .72
		puff.scale_amount_min = size * (.48 if smoke else .62)
		puff.scale_amount_max = size
		puff.direction = Vector3(signf(wp.x)*(.85 if label == "water" else .32), .58 if kind == "smoke" else 1.05,1. if v_long < 0 else -1.)
		puff.initial_velocity_max = maxf(puff.initial_velocity_min,1.5+intensity*(4. if kind in ["spray","mud"] else 2.))
		puff.emitting = true
		_active_puffs[i] = puff


## Stones kicked up by the driven wheels fly, land on the road and bounce a couple of times before settling.
func _update_stones(delta: float) -> void:
	if Settings.fx_level() < 1 or stage == null:
		return
	if _stones.is_empty():
		_stone_mesh = BoxMesh.new()
		_stone_mesh.size = Vector3(0.09, 0.06, 0.09)
		var sm := StandardMaterial3D.new()
		sm.roughness = 1.0
		sm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		sm.albedo_color = Color(stage.def.pal.road).darkened(0.25)
		_stone_mesh.material = sm
		for i in 10:
			var n := MeshInstance3D.new()
			n.mesh = _stone_mesh
			n.material_override = sm.duplicate()
			n.visible = false
			n.top_level = true
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(n)
			_stones.append({"node": n, "vel": Vector3.ZERO, "life": 0.0})
	var wheel := int(_debris[Engine.get_physics_frames() % _debris.size()].get_meta("wheel")) if not _debris.is_empty() else 0
	var col := _loose_color(wheel) if wheel_load[wheel] > .025 else Color.TRANSPARENT
	var loose := col.a > 0.0 and absf(v_long) > 6.0 and not airborne and not frozen and not in_water and (throttle > 0.4 or slip > 0.3)
	_stone_t -= delta
	if loose and _stone_t <= 0.0:
		_stone_t = randf_range(0.08, 0.2)
		for st: Dictionary in _stones:
			if st.life <= 0.0:
				var n: MeshInstance3D = st.node
				(n.material_override as StandardMaterial3D).albedo_color = col
				var wp := _wheel_base[wheel]
				n.global_position = global_position + right_axis3()*wp.x + fwd3()*wp.z + Vector3.UP*.15
				n.visible = true
				st.life = 1.6
				st.vel = Vector3(vel.x, 0.0, vel.y) * 0.55 - fwd3() * randf_range(1.0, 3.0) + Vector3(randf_range(-2.0, 2.0), randf_range(2.5, 5.0), randf_range(-2.0, 2.0))
				break
	for st: Dictionary in _stones:
		if st.life <= 0.0:
			continue
		st.life -= delta
		var n: MeshInstance3D = st.node
		var v: Vector3 = st.vel
		v.y -= 22.0 * delta
		n.global_position += v * delta
		n.rotate_x(6.0 * delta)
		var gp := Vector2(n.global_position.x, n.global_position.z)
		var gh: float = stage.track.surface_height(gp, s, lat) + 0.04
		if n.global_position.y < gh and v.y < 0.0:
			n.global_position.y = gh
			v.y = -v.y * 0.42
			v.x *= 0.7
			v.z *= 0.7
			if absf(v.y) < 0.8:
				v = Vector3.ZERO
		st.vel = v
		if st.life <= 0.0:
			n.visible = false


func fwd3() -> Vector3:
	return Vector3(sin(h), 0.0, cos(h))


func right_axis3() -> Vector3:
	return Vector3(cos(h), 0.0, -sin(h))


func _update_wheel_debris() -> void:
	if _debris.is_empty():
		return
	for p in _debris:
		var i := int(p.get_meta("wheel"))
		var col := _loose_color(i)
		p.emitting = col.a > 0. and wheel_load[i] > .025 and throttle > .25 and speed() > 3. and not airborne and not frozen
		if p.emitting:
			p.color = col
		p.speed_scale = clampf(0.7 + absf(v_long) / 30.0 + slip, 0.7, 1.8)


## Mud and wet-ground splatter along the lower flanks: grows while the car drives through muck, never washes off.
var _stones: Array = []        # pooled thrown stones: {node, vel, life}
var _stone_mesh: BoxMesh
var _stone_t := 0.0
var _sparks: CPUParticles3D
var _spark_t := 0.0
var dirt := 0.0
var dust_film := 0.0
var _disc_heat := 0.0
var _wheel_vis := 0.0
var _wheel_vis_rate := 0.0
var _open_steering := false
var _disc_bloom: Array = []
var _disc_glow: Array = []
var _dirt_nodes: Array = []


## Sparks thrown when the bodywork scrapes a wall or barrier.
func spark(at_world: Vector3, outward: Vector3) -> void:
	if _body == null or Settings.fx_level() < 1:
		return
	if _sparks == null:
		_sparks = CPUParticles3D.new()
		_sparks.local_coords = false
		var q := BoxMesh.new()
		q.size = Vector3(.012,.105,.012)
		_sparks.particle_flag_align_y = true
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.85, 0.4)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.7, 0.2)
		m.emission_energy_multiplier = 2.5
		q.material = m
		_sparks.mesh = q
		_sparks.amount = 22
		_sparks.lifetime = 0.45
		_sparks.explosiveness = 0.35
		_sparks.spread = 40.0
		_sparks.initial_velocity_min = 3.0
		_sparks.initial_velocity_max = 8.0
		_sparks.gravity = Vector3(0, -12.0, 0)
		_sparks.scale_amount_min = 0.4
		_sparks.scale_amount_max = 1.2
		_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_sparks.emitting = false
		add_child(_sparks)
	_sparks.global_position = at_world
	_sparks.direction = (outward + Vector3.UP * 0.7).normalized()
	_sparks.emitting = true
	_spark_t = 0.18


## Brake discs glow orange behind the wheel spokes after hard braking, most visibly at night.
func _make_brake_glow() -> void:
	if _wheels.is_empty():
		return
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(0, 0, 0, 1)
	m.disable_fog = true
	for i in _wheels.size():
		var wnode: Node3D = _wheels[i]
		var disc := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = wheel_r * 0.5
		cm.bottom_radius = wheel_r * 0.5
		cm.height = 0.02
		cm.radial_segments = 14
		disc.mesh = cm
		disc.material_override = m.duplicate()
		disc.rotation.z = PI * 0.5
		disc.position = Vector3(signf(wnode.position.x) * 0.0925, 0.0, 0.0)
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		disc.visible = false
		wnode.add_child(disc)
		_disc_glow.append(disc)
		# A soft additive bloom around the disc so the glow reads from the chase cameras, not only up close.
		var bloom := Sprite3D.new()
		var gt := GradientTexture2D.new()
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 64
		gt.height = 64
		var gr := Gradient.new()
		gr.colors = PackedColorArray([Color(1, 0.55, 0.18, 1), Color(1, 0.3, 0.05, 0.35), Color(1, 0.2, 0.0, 0)])
		gr.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		gt.gradient = gr
		bloom.texture = gt
		bloom.pixel_size = wheel_r * 2.6 / 64.0
		bloom.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		bloom.shaded = false
		bloom.double_sided = true
		bloom.transparent = true
		bloom.no_depth_test = false
		bloom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bloom.material_override = null
		bloom.position = disc.position + Vector3(signf(wnode.position.x) * 0.12, 0.0, 0.0)
		bloom.visible = false
		wnode.add_child(bloom)
		_disc_bloom.append(bloom)


var _disc_light: OmniLight3D


## Ultra, player car only: hot discs light the arches and the road beside the car with a soft orange spill.
func _make_disc_light() -> void:
	if not is_player or str(Settings.g("preset")) != "ultra" or _disc_light != null:
		return
	_disc_light = OmniLight3D.new()
	_disc_light.light_color = Color(1.0, 0.5, 0.16)
	_disc_light.omni_range = 3.4
	_disc_light.omni_attenuation = 1.6
	_disc_light.light_energy = 0.0
	_disc_light.shadow_enabled = false
	_disc_light.visible = false
	_disc_light.position = Vector3(0, 0.28, half_len * 0.55)
	_body.add_child(_disc_light)
	CockpitLamps.inside_only(_disc_light, _seated)


func disc_heat() -> float:
	return _disc_heat


func _update_brake_glow(delta: float) -> void:
	if _disc_glow.is_empty():
		return
	_disc_heat = clampf(_disc_heat + service_brake * clampf(speed() / 22.0, 0.0, 1.6) * delta * 1.1 - delta * 0.34, 0.0, 1.0)   # heats quicker than it cools: gone ~3 s after you lift
	if DevArgs.has("--heat"):
		_disc_heat = 1.0
	var night := stage.tod > 0 or stage.changing_light()
	var level := pow(_disc_heat, 1.4) * (0.8 if night else 0.6)
	for d: MeshInstance3D in _disc_glow:
		d.visible = level > 0.05
		if d.visible:
			(d.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.45, 0.12) * (level * 1.1)
	if _disc_light == null:
		_make_disc_light()
	if _disc_light != null:
		var spill := clampf((level - 0.25) * 1.4, 0.0, 1.0) * (1.0 if night else 0.35)
		_disc_light.visible = spill > 0.02
		_disc_light.light_energy = spill * 0.7
	for bsp: Sprite3D in _disc_bloom:
		bsp.visible = level > 0.12
		if bsp.visible:
			var a := clampf((level - 0.12) * 1.3, 0.0, 1.0) * (0.55 if night else 0.35)
			bsp.modulate = Color(1, 1, 1, a)
			bsp.modulate.a = a


const SplashCard := preload("res://scripts/car/splash_card.gd")
var _dirt_tones: Array[Color] = []


func _make_dirt() -> void:
	_dirt_tones = SplashCard.tones(stage)
	if _mat is ShaderMaterial:
		for m: ShaderMaterial in [_mat, _dirt_finish()]:
			if m != null:
				m.set_shader_parameter("dirt_col", _dirt_tones[0])
				m.set_shader_parameter("dust_col", _dirt_tones[1])
				m.set_shader_parameter("axles", Vector2(_wheel_base[0].z, _wheel_base[2].z))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	for sx: float in [-1.0, 1.0]:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(half_len * 1.55, wheel_r * 1.1)
		mi.mesh = q
		mi.material_override = m
		mi.position = Vector3(sx * (half_wid + 0.012), wheel_r * 0.95, -half_len * 0.02)
		mi.rotation.y = sx * PI * 0.5
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		_body.add_child(mi)
		_dirt_nodes.append(mi)


func _update_dirt(delta: float) -> void:
	if _sparks != null and _spark_t > 0.0:
		_spark_t -= delta
		if _spark_t <= 0.0:
			_sparks.emitting = false
	var mucky := patch_kind == "mud" or in_puddle or in_water or (stage.kind() == "rain" and (patch_kind in ["", "gravel"]) and (not stage.track.rx or on_road == false))
	if mucky and speed() > 3.0 and not airborne:
		dirt = minf(1.0, dirt + delta * 0.012 * clampf(speed() / 14.0, 0.0, 2.0))
	# Dry loose ground (gravel, dirt, sand, off the road): a pale film of dust builds on the lower body instead.
	var loose := _loose_color(2).a > 0.0 and stage.kind() != "rain" and stage.kind() != "snow"
	if loose and not mucky and speed() > 6.0 and not airborne:
		dust_film = minf(1.0, dust_film + delta * 0.01 * clampf(speed() / 16.0, 0.0, 2.0))
	_update_brake_glow(delta)
	if _dirt_nodes.is_empty():
		return
	var amount := maxf(dirt, dust_film * 0.8)
	var wet := dirt / maxf(dust_film + dirt, 0.001)
	_sync_dirt_shader(amount, wet)
	var show := amount > 0.04 and Settings.fx_level() == 0
	for n: MeshInstance3D in _dirt_nodes:
		n.visible = show
	if show:
		var mat := _dirt_nodes[0].material_override as StandardMaterial3D
		if mat.albedo_texture == null:
			mat.albedo_texture = SplashCard.picture(_dirt_tones[0], _dirt_tones[1])
		mat.albedo_color.a = minf(amount * 1.2, 0.95)


# --- Tyre smoke and exhaust backfires -----------------------------------------------------------------------
const BACKFIRE_STYLES := ["groupb_rwd", "quattro", "t16", "sixr4", "r5", "rally1", "wrc", "impreza", "integrale", "evo", "celica", "rally2", "pikes", "groups", "stratos", "m1", "cossie", "gt4"]
var _flame: Node3D
var _flame_t := 0.0
var _flame_sparks: CPUParticles3D
var _bf_prev_throttle := 0.0
var _bf_pops := 0
var _bf_next := 0.0
var _bf_cd := 0.0


## Fewer dust motes while the car sits on the grid or crawls: the extra emitter only spawns once it is moving
## (motes already in the air fade out over 1.6 s).
func _update_beam_dust() -> void:
	if _beam_dust_extra:
		_beam_dust_extra.emitting = _beam_dust_extra.visible and absf(v_long) > 5.0 and not frozen


func _make_backfire() -> void:
	var tip: Vector3 = _model.get("exhaust", Vector3(-0.45, 0.3, -half_len - 0.1))
	_flame = Node3D.new()
	_flame.position = tip
	_flame.scale = Vector3.ONE * 0.0001   # stays "visible" but tiny so its pipeline is compiled before the first pop
	for k in 2:
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 0.10 if k == 0 else 0.055
		cm.height = 0.85 if k == 0 else 0.55
		cm.radial_segments = 6
		cone.mesh = cm
		cone.rotation_degrees = Vector3(-90, 0, 0)
		cone.position = Vector3(0, 0, -cm.height * 0.5)
		var fm := StandardMaterial3D.new()
		fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		fm.cull_mode = BaseMaterial3D.CULL_DISABLED
		fm.albedo_color = Color(1.0, 0.5, 0.12, 0.85) if k == 0 else Color(1.0, 0.92, 0.6, 0.95)
		fm.disable_fog = true
		cone.material_override = fm
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_flame.add_child(cone)
	_body.add_child(_flame)
	if Settings.fx_level() >= 1:
		var sp := CPUParticles3D.new()
		sp.one_shot = true
		sp.emitting = false
		sp.amount = 12
		sp.lifetime = 0.4
		sp.explosiveness = 1.0
		sp.local_coords = false
		sp.direction = Vector3(0, 0.25, -1)
		sp.spread = 28.0
		sp.initial_velocity_min = 4.0
		sp.initial_velocity_max = 9.0
		sp.gravity = Vector3(0, -9.0, 0)
		var qm := QuadMesh.new()
		qm.size = Vector2(0.035, 0.035)
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		sm.albedo_color = Color(1.0, 0.65, 0.2)
		sm.disable_fog = true
		qm.material = sm
		sp.mesh = qm
		sp.position = tip
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body.add_child(sp)
		_flame_sparks = sp
		sp.emitting = true   # one throwaway burst at setup compiles the spark pipeline ahead of the first pop


func _backfire_capable() -> bool:
	return str(stats["style"]) in BACKFIRE_STYLES


var _flame_t0 := 0.1


func _bf_prog() -> float:
	for a in DevArgs.all():
		if a.begins_with("--bfprog="):
			return float(a.substr(9))
	return 0.0


## Flame colour follows its temperature: it starts white-yellow and hot, then cools through orange to a dull red.
func _flame_ramp(k: float) -> void:
	if _flame == null:
		return
	var hot := [Color(1.0, 0.97, 0.80, 0.95), Color(1.0, 0.80, 0.34, 0.9)]
	var cool := [Color(1.0, 0.62, 0.22, 0.7), Color(0.92, 0.28, 0.10, 0.55)]
	for i in 2:
		var cone := _flame.get_child(i) as MeshInstance3D
		if cone != null:
			(cone.material_override as StandardMaterial3D).albedo_color = (hot[i] as Color).lerp(cool[i], k)


## A bang and a lick of flame from the exhaust (strength 0..1), with a puff of smoke and a few sparks.
func backfire(strength := 0.8, with_sound := true) -> void:
	if _flame == null or in_water:
		return
	_flame_t = randf_range(0.05, 0.11) * (0.8 + strength * 0.5)
	_flame_t0 = _flame_t
	_flame.scale = Vector3(randf_range(0.8, 1.15), randf_range(0.8, 1.15), 0.6 + strength * 0.9)
	if _flame_sparks:
		_flame_sparks.restart()
		_flame_sparks.emitting = true
	exhaust_puff(0.22)
	var loud := is_player
	var cam := get_viewport().get_camera_3d()
	if not loud and cam != null:
		loud = global_position.distance_to(cam.global_position) < 22.0
	if loud and with_sound:
		Sfx.exhaust_pop((0.0 if is_player else -8.0) - randf() * 3.0)


func _update_backfire(delta: float) -> void:
	if _flame == null:
		return
	_bf_cd = maxf(0.0, _bf_cd - delta)
	if DevArgs.has("--bfdemo") and is_player:
		_flame_t = maxf(_flame_t, 0.3)   # hold the flame on for a still
		_flame_ramp(_bf_prog())
		_flame.visible = true
	if _flame_t > 0.0:
		_flame_t -= delta
		_flame.scale.x = randf_range(0.8, 1.15)
		_flame_ramp(1.0 - clampf(_flame_t / maxf(_flame_t0, 0.01), 0.0, 1.0))
		if _flame_t <= 0.0:
			_flame.scale = Vector3.ONE * 0.0001
	if _backfire_capable() and not frozen and not in_water and absf(v_long) > 8.0:
		var rpm_f := clampf((rpm - 1100.0) / 5800.0, 0.0, 1.0)
		if _bf_prev_throttle > 0.6 and throttle < 0.2 and rpm_f > 0.55 and _bf_cd <= 0.0 and randf() < 0.6:
			_bf_pops = randi_range(1, 4)
			_bf_next = 0.04
			_bf_cd = 1.2
		if _bf_pops > 0 and throttle < 0.15:
			_bf_next -= delta
			if _bf_next <= 0.0:
				backfire(randf_range(0.4, 1.0))
				_bf_pops -= 1
				_bf_next = randf_range(0.07, 0.22)
		elif throttle > 0.3:
			_bf_pops = 0
	_bf_prev_throttle = throttle


func _make_exhaust() -> void:
	var cold := stage.kind() == "snow" or int(Settings.g("season")) == 3
	_smoke = Puffs.make("exhaust", Color("#e3e9f2") if cold else Color("#bdbdbd"))
	_smoke.emitting = false
	# Smoke comes out of the exhaust tip the model actually has.
	_smoke.position = _model.get("exhaust", Vector3(-0.45, 0.3, -half_len - 0.1))
	_body.add_child(_smoke)


var _smoke: CPUParticles3D
var _spray: CPUParticles3D
var _ford_depth := 0.0
var _smoke_t := 0.0


## A big volumetric burst of water when driving through a splash.
func spray(v: float) -> void:
	if _spray == null:
		_spray = Puffs.make("splash", WATER_MIST)
		_spray.set_meta("full_min", _spray.scale_amount_min)
		_spray.set_meta("full_max", _spray.scale_amount_max)
		_spray.position = Vector3(0, 0.3, 0.6)
		add_child(_spray)
	var puff_scale := 0.45 if _low_view else 1.0
	_spray.scale_amount_min = _spray.get_meta("full_min") * puff_scale
	_spray.scale_amount_max = _spray.get_meta("full_max") * puff_scale
	_spray.amount = roundi(clampi(int(v * 2.0), 20, 60) * (0.6 if _low_view else 1.0))
	_spray.initial_velocity_max = 4.0 + v * 0.3
	_spray.restart()
	_crown(v)


var _water_level := 0.0
var _wake_pts: Array = []     # Vector3(x, z, time laid)
var _wake_node: MeshInstance3D
var _wake_mat: ShaderMaterial
var _wake_clock := 0.0
var _wake_trail := _empty_trail()
const WAKE_POINTS := 28
const WAKE_REACH := 11.0      # metres the oldest ring has spread by the time it fades
var _wake_time := 0.0


static func _empty_trail() -> PackedVector4Array:
	var trail := PackedVector4Array()
	trail.resize(WAKE_POINTS)
	return trail


## A wake built from the path the car really took through the water: points are laid as it drives, and a shader turns
## each into a ring that widens and fades, so the wake bends with every turn.
func _update_wake(delta: float) -> void:
	if Settings.fx_level() < 1 or (not in_water and _wake_pts.is_empty()):
		return
	_wake_time += delta
	var spd := absf(v_long)
	if in_water and spd > 3.0:
		_wake_clock -= delta
		if _wake_clock <= 0.0:
			_wake_clock = 0.22
			_wake_pts.append(Vector3(global_position.x, global_position.z, _wake_time))
			if _wake_pts.size() > WAKE_POINTS:
				_wake_pts.remove_at(0)
	while not _wake_pts.is_empty() and _wake_time - float((_wake_pts[0] as Vector3).z) > 6.0:
		_wake_pts.remove_at(0)
	if _wake_pts.is_empty():
		if _wake_node != null:
			_wake_node.visible = false
		return
	if _wake_node == null:
		_wake_mat = ShaderMaterial.new()
		_wake_mat.shader = preload("res://shaders/wake_trail.gdshader")
		_wake_mat.render_priority = 3   # on top of the stream, which is drawn at 2
		_wake_mat.set_shader_parameter("foam_tex", preload("res://assets/textures/fx_foam.png"))
		var pm := PlaneMesh.new()
		_wake_node = MeshInstance3D.new()
		_wake_node.mesh = pm
		_wake_node.material_override = _wake_mat
		_wake_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_wake_node.top_level = true
		add_child(_wake_node)
	_wake_node.visible = true
	var newest: Vector3 = _wake_pts[-1]
	var over := Rect2(newest.x, newest.y, 0.0, 0.0)
	for q in _wake_pts.size():
		var pt: Vector3 = _wake_pts[q]
		over = over.expand(Vector2(pt.x, pt.y))
		_wake_trail[q] = Vector4(pt.x, pt.y, _wake_time - pt.z, 0.0)
	# Every pixel of the sheet works through the whole trail, so keep it just big enough for the widest ring.
	over = over.grow(WAKE_REACH)
	(_wake_node.mesh as PlaneMesh).size = over.size
	_wake_node.global_position = Vector3(over.get_center().x, _water_level + 0.05, over.get_center().y)
	_wake_mat.set_shader_parameter("laid", _wake_pts.size())
	_wake_mat.set_shader_parameter("trail", _wake_trail)


var _crown_drops: CPUParticles3D
var _crown_sheet: MeshInstance3D
var _crown_tween: Tween


const CROWN_OPEN := Vector3(3.1, 2.3, 3.6)   # wide enough to stand clear of the car, so the chase cameras see it
const CROWN_TIME := 0.6


## The crown of a splash: a flared sheet of water thrown up around the nose, with bright droplets flying out of it.
func _crown(v: float) -> void:
	if Settings.fx_level() < 1:
		return
	var k := clampf(v / 16.0, 0.75, 1.25) * (0.85 if _low_view else 1.0)
	if _crown_drops == null:
		var p := CPUParticles3D.new()
		p.one_shot = true
		p.emitting = false
		p.amount = 64
		p.angle_max = 90.0   # snips of paper, each turned its own way
		p.lifetime = 0.95
		p.explosiveness = 1.0
		p.local_coords = false
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		p.emission_ring_axis = Vector3(0, 1, 0)
		p.emission_ring_radius = 1.5
		p.emission_ring_inner_radius = 1.0
		p.emission_ring_height = 0.05
		p.direction = Vector3(0, 1, 0)
		p.spread = 42.0
		p.gravity = Vector3(0, -13.0, 0)
		var qm := QuadMesh.new()
		qm.size = Vector2(0.12, 0.12)
		var dm := StandardMaterial3D.new()
		dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		dm.billboard_keep_scale = true
		dm.albedo_color = Color(0.95, 0.98, 1.0, 0.95)
		dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dm.disable_fog = true
		dm.render_priority = 4
		qm.material = dm
		p.mesh = qm
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.position = Vector3(0, 0.12, half_len * 0.25)
		add_child(p)
		_crown_drops = p
		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.0
		cyl.bottom_radius = 0.8
		cyl.height = 0.8
		cyl.radial_segments = 32
		cyl.rings = 1
		cyl.cap_top = false
		cyl.cap_bottom = false
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
		sm.albedo_texture = preload("res://assets/textures/fx_crown.png")   # a cut-paper lip of water fingers and flung snips (tools/blender/make_fx.py)
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		sm.disable_fog = true
		sm.render_priority = 4
		sm.uv1_scale = Vector3(1.0, 2.0, 1.0)   # a cylinder's side is given only the top half of a picture
		cyl.material = sm
		var sh := MeshInstance3D.new()
		sh.mesh = cyl
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sh.position = Vector3(0, 0.1, half_len * 0.25)
		sh.visible = false
		add_child(sh)
		_crown_sheet = sh
	_crown_drops.direction = Vector3(0.0, 1.0, v * 0.07)   # they travel with the car, not left standing behind it
	_crown_drops.initial_velocity_min = 4.0 * k
	_crown_drops.initial_velocity_max = 9.0 * k
	_crown_drops.scale_amount_min = 0.7 * k
	_crown_drops.scale_amount_max = 1.5 * k
	_crown_drops.restart()
	_crown_drops.emitting = true
	var mat: StandardMaterial3D = (_crown_sheet.mesh as CylinderMesh).material
	if _crown_tween != null and _crown_tween.is_valid():
		_crown_tween.kill()
	_crown_sheet.visible = true
	_crown_sheet.scale = Vector3(1.8, 0.9, 2.4) * k
	var surface := maxf(0.06, float(track.feature_at(s, "splash", 3.0).get("water_y", global_position.y)) - global_position.y)
	_crown_drops.position.y = surface + 0.1
	_crown_sheet.position.y = surface + 0.4 * 0.9 * k   # stands on the water: the sheet grows upward, not both ways
	mat.albedo_color.a = 1.0
	_crown_tween = create_tween().set_parallel(true)
	_crown_tween.tween_property(_crown_sheet, "scale", CROWN_OPEN * k, CROWN_TIME).set_ease(Tween.EASE_OUT)
	_crown_tween.tween_property(_crown_sheet, "position:y", surface + 0.4 * CROWN_OPEN.y * k, CROWN_TIME).set_ease(Tween.EASE_OUT)
	_crown_tween.tween_property(mat, "albedo_color:a", 0.0, CROWN_TIME).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	_crown_tween.chain().tween_callback(func(): _crown_sheet.visible = false)


## A puff of exhaust smoke (backfires, launches).
func exhaust_puff(dur := 0.25) -> void:
	_smoke_t = maxf(_smoke_t, dur)


## Headlights (and a little red tail glow) for dusk and night. Only the player's beam casts
## shadows, to keep phones fast.
var _lamps_night := false   # the headlamps were built at night strength (so their level scales down by day)


func enable_lights(shadows: bool, night := false) -> void:
	if not _lights.is_empty():
		return   # already built: never stack a second set of lamps
	_lamps_night = night
	# Two dipped-beam headlamps: a wide, soft-edged spread that lights the road ahead and the verges,
	# brightest close in and fading with distance (no hard central hot-spot).
	var lamp: Vector3 = _model["lamp"]
	var mounts: PackedVector3Array = _model.beam_mounts
	var shadow_given := false
	for i in mounts.size():
		var mount := mounts[i]
		var main_lens := mount.z >= half_len - 0.10
		var sl := SpotLight3D.new()
		sl.light_color = Color("#ffe6c0")
		sl.light_energy = (24.0 if night else 4.8) / mounts.size()
		sl.spot_range = 72.0 if night else 38.0
		sl.spot_angle = 36.0 if main_lens else 22.0
		sl.spot_angle_attenuation = 2.6
		sl.spot_attenuation = 0.85 if night else 1.4
		# A shadow-casting spot light renders the scene again. Dusk and rain beams are short and soft, so only a night beam in
		# the dry or snow casts shadows (the cost breakdown showed the extra passes took roughly half the frame rate in rain).
		var beam_shadow := shadows and night and stage.kind() != "rain" and not Settings.no_shadow_lights()
		# One shadow map serves both lamps: they sit about a metre apart and throw near-identical shadows, and a second
		# shadow pass cost roughly three times the first in testing.
		sl.shadow_enabled = beam_shadow and main_lens and not shadow_given
		shadow_given = shadow_given or sl.shadow_enabled
		if sl.shadow_enabled:
			# The shadowed lamp only reaches the near road: its shadow map then holds the few props within about 26 m
			# instead of every tree down a 72 m cone. The other lamp carries the long throw (boosted below).
			sl.spot_range = SHADOW_LAMP_RANGE
			sl.light_energy *= 0.75
			sl.set_meta("near_lamp", true)
		sl.shadow_bias = 0.08
		sl.position = mount
		sl.rotation = Vector3(-0.085, PI + signf(mount.x)*0.035, 0.0)
		_body.add_child(sl)
		_lights.append(sl)
	var pods := night and Settings.fx_level() >= 2 and str(stats.get("style", "")) in POD_STYLES
	for node in _lights:
		var beam := node as SpotLight3D
		if beam == null or beam.has_meta("near_lamp") or beam.position.z < half_len - 0.10:
			continue
		if shadow_given:
			beam.light_energy *= 1.45   # the long-throw lamp makes up for the shadowed lamp's shorter reach
		if pods:
			# Roof/bumper spot pods add reach to the main beam instead of being two more 105 m lights of their own.
			beam.spot_range = POD_BEAM_RANGE
			beam.light_energy *= 1.3
	if Settings.fx_level() >= 1 and not DevArgs.has("--nodust") and stage.kind() == "dry":
		_make_headlight_dust(lamp, night)
	if LightHalo.enabled():
		for i in mounts.size():
			var hl := LightHalo.make(Color("#fff0d0"), 1.5, 0.9)
			hl.position = mounts[i] + Vector3(0, 0, 0.12)
			_body.add_child(hl)
			hl.set_meta("head", true)
			_halos.append(hl)
		for sx: float in [-1.0, 1.0]:
			var tl := LightHalo.make(Color("#ff3a2a"), 0.9, 0.8)
			tl.position = Vector3(sx * half_wid * 0.72, lamp.y, -half_len - 0.12)
			_body.add_child(tl)
			_halos.append(tl)
	if LightHalo.enabled() and (night or stage.kind() == "rain"):
		# Lamp light bleeding over the road: strongest on a wet surface.
		var wet := 1.0 if stage.kind() == "rain" else 0.45
		_wash_tail = LightHalo.road_wash(Color("#ff2a1a"), half_wid * 2.0 + 1.4, 4.2, 0.30 * wet)
		_wash_tail.position = Vector3(0, 0.03, -half_len - 1.4)
		_body.add_child(_wash_tail)
		_wash_head = LightHalo.beam_pool(Color("#ffe8c0"), 9.0, 22.0, 0.30 * wet)
		_wash_head.position = Vector3(0, 0.03, half_len + 11.0)
		_body.add_child(_wash_head)
		_wash_wet = wet
		_rear_state = -1
	if LightHalo.enabled():
		_make_beam_cones(mounts)
		_update_beam_cones(1.0 if night else 0.0)
	if pods:
		_make_pod_lamps(lamp)
	if night and Settings.fx_level() >= 1:
		var under := OmniLight3D.new()
		under.light_color = Color(stats["accent"]).lightened(0.2) if stats.has("accent") else Color("#ffb070")
		under.light_energy = 1.1
		under.omni_range = 3.2
		under.position = Vector3(0, 0.12, 0)
		_body.add_child(under)
		_lights.append(under)
	var tail := OmniLight3D.new()
	tail.light_color = Color("#ff5a3a")
	tail.light_energy = 0.7
	tail.omni_range = 4.0
	tail.position = Vector3(0, lamp.y, -half_len - 0.4)
	_body.add_child(tail)
	_lights.append(tail)


const SHADOW_LAMP_RANGE := 26.0   # m: how far the one shadow-casting headlamp reaches
const POD_BEAM_RANGE := 100.0     # m: main beam reach on cars with spot pods (the pods themselves are glow only)
const POD_STYLES := ["quattro", "stratos", "groupb_rwd", "t16", "integrale", "evo", "impreza", "wrc", "rally1", "rally2", "groups", "escort", "cossie", "e36", "gtv6", "m1", "capri"]
var _beam_cones: Array = []
var _beam_cone_mat: ShaderMaterial


## The beam itself, seen in the air: a long soft cone from each main lens that only shows in rain, snow, mist and dust.
func _make_beam_cones(mounts: PackedVector3Array) -> void:
	_beam_cone_mat = ShaderMaterial.new()
	_beam_cone_mat.shader = preload("res://shaders/beam_cone.gdshader")
	_beam_cone_mat.set_shader_parameter("k", 0.0)
	for mount in mounts:
		if mount.z < half_len - 0.10:
			continue
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 3.4
		cm.bottom_radius = 0.07
		cm.height = 34.0
		cm.radial_segments = 14
		cm.rings = 1
		cm.cap_top = false
		cm.cap_bottom = false
		cone.mesh = cm
		cone.material_override = _beam_cone_mat
		var a := PI * 0.5 + 0.085
		cone.rotation = Vector3(a, 0.0, 0.0)
		cone.position = mount + Vector3(signf(mount.x) * 0.0, cos(a) * 17.0, sin(a) * 17.0)
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body.add_child(cone)
		_beam_cones.append(cone)


## Where the beam is and how strongly the air shows it, for the rain and snow shaders (drops inside the beam light up).
func push_beam_globals() -> void:
	var k := 0.0
	if _beam_cone_mat != null:
		k = float(_beam_cone_mat.get_shader_parameter("k"))
	var b := _body.global_basis
	var o := _body.global_position + b.y * 0.65 + b.z * half_len
	var d := (b.z - b.y * 0.085).normalized()
	RenderingServer.global_shader_parameter_set("beam_o", Vector4(o.x, o.y, o.z, 0.955))
	RenderingServer.global_shader_parameter_set("beam_d", Vector4(d.x, d.y, d.z, k))


## How strongly the beam shows: rain and snow fill the air with drops, dusk haze and dust catch a little.
func _update_beam_cones(level: float) -> void:
	if _beam_cone_mat == null:
		return
	var kind := stage.kind() if stage != null else "dry"
	var air := 0.95 if kind == "rain" else (0.8 if kind == "snow" else (0.30 if stage != null and stage.tod > 0 else 0.20))
	var k := 1.0 if DevArgs.has("--cone") else smoothstep(0.12, 0.7, level) * air
	_beam_cone_mat.set_shader_parameter("k", k)
	# A beam too faint to see (clear air in a daytime lights-on) is not drawn at all: it is two long blended cones across the view.
	var drawn := k > 0.03
	var shown := 0
	for cone: MeshInstance3D in _beam_cones:
		if not cone.has_meta("own_x"):
			cone.set_meta("own_x", cone.position.x)
		cone.position.x = float(cone.get_meta("own_x"))   # damage is told apart by which side a lamp is on
		cone.visible = drawn and _lamp_power(cone) > .36 and not (_seated and shown > 0)
		if cone.visible:
			shown += 1
			if _seated:
				cone.position.x = 0.0   # from the seat the two beams in the air are one, down the middle
	_beam_cone_mat.set_shader_parameter("boost", 1.8 if _seated else 1.0)


## Rally driving lamps: a pair of narrow, long-range spots with their own glow, for the cars that carry them.
func _make_pod_lamps(lamp: Vector3) -> void:
	var pod_mat := StandardMaterial3D.new()
	pod_mat.albedo_color = Color("#2a2624")
	pod_mat.roughness = 0.9
	var lens_mat := StandardMaterial3D.new()
	lens_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lens_mat.albedo_color = Color("#fff4d8")
	for sx: float in [-1.0, 1.0]:
		var at := Vector3(sx * half_wid * 0.26, lamp.y + 0.16, half_len - 0.42)
		var housing := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.085
		cyl.bottom_radius = 0.095
		cyl.height = 0.12
		cyl.material = pod_mat
		housing.mesh = cyl
		housing.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		housing.position = at
		housing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body.add_child(housing)
		var lens := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 0.07
		disc.bottom_radius = 0.07
		disc.height = 0.01
		disc.material = lens_mat
		lens.mesh = disc
		lens.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		lens.position = at + Vector3(0, 0, 0.065)
		lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body.add_child(lens)
		# No real light here: the main beam takes the pods' extra reach (see enable_lights); the lens and glow remain.
		if LightHalo.enabled():
			var hl := LightHalo.make(Color("#fff4dc"), 1.2, 0.8)
			hl.position = at + Vector3(0, 0, 0.1)
			_body.add_child(hl)
			hl.set_meta("head", true)
			_halos.append(hl)


## Rivals carry no real lights (the budget belongs to the player), only the glow of their lamps, so you can see them coming.
func enable_rival_lights() -> void:
	if not LightHalo.enabled() or not _halos.is_empty():
		return
	var mounts: PackedVector3Array = _model.beam_mounts
	for i in mounts.size():
		var mount := mounts[i]
		if mount.z < half_len - 0.10:
			continue
		var hl := LightHalo.make(Color("#fff0d0"), 1.7, 0.85)
		hl.position = mount + Vector3(0, 0, 0.14)
		hl.set_meta("head",true)
		_body.add_child(hl)
		_halos.append(hl)
	var lamp: Vector3 = _model["lamp"]
	for sx: float in [-1.0, 1.0]:
		var tl := LightHalo.make(Color("#ff3a2a"), 1.0, 0.8)
		tl.position = Vector3(sx * half_wid * 0.72, lamp.y, -half_len - 0.12)
		_body.add_child(tl)
		_halos.append(tl)
	for h in _halos:
		(h as Node3D).visible = false


var _beam_dust: CPUParticles3D
var _beam_dust_extra: CPUParticles3D
var _beam_dust_mat: StandardMaterial3D


## A few very small motes of dust hanging in the air ahead of the car. They are lit by the headlamps themselves (a
## shaded material), so they only show inside the beam, never behind the car or off to the sides. They stay put in
## the world, so they stream past as the car drives through them.
func _make_headlight_dust(lamp: Vector3, night: bool) -> void:
	_beam_dust = _build_beam_dust(lamp, night, 40)
	_beam_dust_extra = _build_beam_dust(lamp, night, 100)   # joins in once the car is moving (see _update_beam_dust)
	_beam_dust_extra.emitting = false


func _build_beam_dust(lamp: Vector3, night: bool, count: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = count
	p.lifetime = 1.6
	p.preprocess = 1.6 if count < 60 else 0.0
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(3.0, 0.9, 7.0)
	p.direction = Vector3(0, 0.2, 0)
	p.spread = 180.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.03
	p.initial_velocity_max = 0.18
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 16
	gt.height = 16
	var gr := Gradient.new()
	gr.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.0)])
	gt.gradient = gr
	var m: StandardMaterial3D = _beam_dust_mat if _beam_dust_mat != null else StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = gt
	m.albedo_color = Color(1.0, 0.95, 0.82, 0.9)
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var q := QuadMesh.new()
	q.size = Vector2(0.04, 0.04)
	q.material = m
	p.mesh = q
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.75, 1.0])
	p.color_ramp = ramp
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = Vector3(0, lamp.y + 0.3, half_len + 8.5)
	p.visible = night
	_body.add_child(p)
	_beam_dust_mat = m
	return p


## Detailed lamps and windows for photo mode (see Showcase), and away with them again.
## The glow round each lamp draws in, or it would hide the very glass it comes from.
func show_glass() -> MeshInstance3D:
	_look_close(true)
	return Showcase.dress(_model, String(stats.id), _last_level, _pushed_in)


func hide_glass(glass: MeshInstance3D) -> void:
	_look_close(false)
	Showcase.undress(_model, glass)


func _look_close(on: bool) -> void:
	_close_look = on
	for h: MeshInstance3D in _halos:
		(h.material_override as StandardMaterial3D).billboard_keep_scale = on   # without this a glow is always drawn at full size
	_apply_halos()
	_aim_upper_lamps(half_len if on else -1.0)


## Lamps above the bonnet shine on it from close by and burn it out in a photograph: there they shine from the nose, at `from`, instead.
## Below nothing puts them back.
func _aim_upper_lamps(from: float) -> void:
	for node in _lights:
		var beam := node as SpotLight3D
		if beam == null:
			continue
		if from > 0.0 and beam.position.z < half_len - 0.10:
			beam.set_meta("own_z", beam.position.z)
			beam.position.z = from + 0.05
		elif from < 0.0 and beam.has_meta("own_z"):
			beam.position.z = beam.get_meta("own_z")
			beam.remove_meta("own_z")


## How far damage has moved the body near a spot on it.
func _pushed_in(at: Vector3) -> Vector3:
	if _pristine_shell.is_empty():
		return Vector3.ZERO
	var now: PackedVector3Array = (_body.get_child(0) as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var nearest := 0
	for i in mini(now.size(), _pristine_shell.size()):
		if _pristine_shell[i].distance_squared_to(at) < _pristine_shell[nearest].distance_squared_to(at):
			nearest = i
	return now[nearest] - _pristine_shell[nearest]


## The HUD follows the actual lamps, including during a reach.
func lights_on() -> bool:
	return _last_level > 0.0


## The on-screen lights button: flips the headlamps against what they are doing now. Daylight stages have no lamps built, so
## they are made on demand. In the cockpit the driver reaches for the switch and the lamps change as the hand lands on it.
func toggle_headlights() -> bool:
	var turn_on := not (_pending_raw >= 0.12 if _has_pending else lights_on())
	_lights_override = 1 if turn_on else 0
	if turn_on and _lights.is_empty() and stage != null:
		enable_lights(false, stage.tod == 2)
		# Newly built lights default to visible. Keep them dark until contact.
		_apply_headlight_level(0.0)
	set_headlight_level(stage.car_lamp_level() if stage != null else 0.0)
	return turn_on


var _has_pending := false      # lamps waiting for the driver's hand to reach the switch
var _pending_raw := 0.0


func set_headlight_level(raw_level: float) -> void:
	if _lights_override == 0:
		raw_level = 0.0
	elif _lights_override == 1:
		# Forced on in daylight. Lamps built for night run hard, so a daytime switch-on is a modest 30 percent of that.
		raw_level = maxf(raw_level, 0.3 if _lamps_night else 1.0)
	var want_on := raw_level >= 0.12
	if want_on != lights_on() and not _cockpit.is_empty() and _cockpit["root"].visible:
		# Cockpit view: hold the change until the hand has pressed the switch (see _update_driver).
		_has_pending = true
		_pending_raw = raw_level
		return
	if _has_pending and _flick_kind == 1 and not _flick_done and _flick_t >= 0.0:
		# A second tap before contact withdraws along the same path.
		_flick_t = PRESS_END - _flick_t
		_flick_done = true
	_has_pending = false
	_apply_headlight_level(raw_level)


func _apply_headlight_level(raw_level: float) -> void:
	# Headlights are for dusk and night: in the daylight part of a time-of-day journey they stay off, so a night-strength
	# lamp a metre or two in front of the cockpit camera cannot flood the hood and the road.
	var level := 0.0 if raw_level < 0.12 else raw_level
	_hopper_running = _hopper_tail and level > 0.0
	if _beam_dust:
		_beam_dust.visible = level > 0.05
		_beam_dust.emitting = _beam_dust.visible
		_beam_dust_extra.visible = level > 0.05
		_beam_dust_mat.albedo_color = Color(1.0, 0.95, 0.82, clampf(level, 0.0, 1.0) * 0.9)
	for node in _lights:
		var light := node as Light3D
		if not light.has_meta("full_energy"):
			light.set_meta("full_energy", light.light_energy)
		light.visible = level > 0.004 and not light.get_meta("broken", false) and bool(Settings.g("car_real_lights"))
		light.light_energy = float(light.get_meta("full_energy")) * level * (_lamp_power(light) if light is SpotLight3D else 1.)
	if _seated:
		_seat_lamps.gather(_lights, _body)
	else:
		_seat_lamps.off()
	var was_on := lights_on()
	_last_level = level
	_apply_test_switches()
	_update_beam_cones(level)
	_apply_halos()
	if was_on != lights_on() and not _warming:
		headlights_changed.emit(lights_on())


var _last_level := 0.0
var _ground_view := false
var _close_look := false


## From the cockpit, bonnet or low camera the car's own lamp halos sit right at the lens: they would blind the player, and
## they are only there for other people to see. They also fade in properly with the light level instead of popping on.
func set_ground_view(on: bool) -> void:
	if on == _ground_view:
		return
	_ground_view = on
	_apply_halos()


func _apply_halos() -> void:
	var k := smoothstep(0.12, 0.7, _last_level)
	if _wash_tail:
		_wash_tail.visible = lights_on()
		_wash_tail.scale = Vector3(1.0, 1.0, lerpf(0.5, 1.0, k))
	if _wash_head:
		_wash_head.visible = lights_on() and not _ground_view
	for i in _halos.size():
		var h := _halos[i] as Node3D
		var own_headlight := h.has_meta("head") and _ground_view
		var power := _lamp_power(h) if h.has_meta("head") else 1.
		h.visible = power>.12 and lights_on() and not own_headlight and not h.get_meta("broken", false)
		h.scale = Vector3.ONE * lerpf(0.35, 1.0, k) * maxf(.001,power) * (0.32 if _close_look else 1.0)


## Behind the loading screen: build the lamps and light them for a few frames, so that switching them on mid-race does not
## stop the game while the phone works out how to draw everything they shine on.
func warm_lamps(on: bool) -> void:
	if not on:
		_apply_headlight_level(_warm_from)
		_warming = false
		return
	if _lights.is_empty() and stage != null:
		enable_lights(false, stage.tod == 2)
		_apply_headlight_level(0.0)
	_warm_from = _last_level
	_warming = true
	_apply_headlight_level(1.0)


var _warm_from := 0.0
var _warming := false   # lit behind the loading screen only: nobody is told, and nothing is logged


## Sync the visible car to the physics state now (before the camera follows it), so fast-moving
## close cameras never lag a frame behind.
func sync_now() -> void:
	position = Vector3(pos.x, y + (Stage.ROAD_Y if on_road else 0.0), pos.y)
	rotation.y = h


var _pristine_glass: PackedVector3Array
var _pristine_shell: PackedVector3Array
var _damage_count := 0
var _parts: Array = []


func damage_level() -> int:
	return _damage_count


# Glass keeps its original counter. Repeated solver contacts count once per zone.
# One lazily allocated texture per rubbed vehicle. Four strips store the two
# flanks, nose and tail. RGB is transferred paint, alpha is abrasion depth.
var _paint_map: Image
var _paint_texture: ImageTexture
var _last_paint := -1.
var _paint_strokes := 0


func scrape_paint(at: Vector2, inward: Vector2, relative: Vector2, strength: float, tint: Color) -> void:
	if not Settings.g("visual_damage") or _impact_clock-_last_paint < .115 or not _mat is ShaderMaterial:
		return
	var slide := absf(relative.dot(inward.orthogonal()))
	if strength < 2. and slide < 3.:
		return
	var side := absf(inward.dot(right_axis())) > .75
	var along := fwd() if side else right_axis()
	var sign_out := -inward.dot(right_axis() if side else fwd())
	var face := (0 if side else 2) + (1 if sign_out>0. else 0)
	var extent := half_len if side else half_wid
	var center := (at-pos).dot(along)
	# Corner support chooses an extreme point even on a nearly parallel wall.
	center *= 1.-smoothstep(.87,.998,absf(sign_out)) if side else 1.
	var direction := -signf(relative.dot(along))
	if direction==0.:
		direction = 1.
	var span := clampf(.14+slide*.043+strength*.017,.20,extent*1.15)
	var force := clampf(.13+strength*.025+slide*.005,.18,.67)
	_last_paint = _impact_clock
	_paint_strokes += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = number*719+face*67+_paint_strokes*104729
	if not _paint_map:
		var resolution := 512 if is_player and Settings.fx_level()>=2 else 256
		_paint_map = Image.create(resolution,256,false,Image.FORMAT_RGBA8)
		_paint_map.fill(Color(0,0,0,0))
	var width := _paint_map.get_width()
	var scale := width/(extent*2.3)
	var start := clampf(center-direction*span*.35,-extent,extent)
	var p := CarModel.shape(stats.style)
	var height: float = p.ride+p.low*.5
	var base := (34. if side else 24.)+rng.randf_range(-4.,4.)
	var slope := rng.randf_range(-3.,3.)
	var paint := tint.srgb_to_linear()
	for lane in range(2+int(force*5.)):
		var length := maxi(3,int(scale*span*rng.randf_range(.38,1.)))
		var x0 := width*.5+(start+direction*span*rng.randf_range(-.13,.32))*scale
		var y0 := base+rng.randf_range(-7.,7.)
		var depth := force*rng.randf_range(.54,1.05)
		for k in length:
			var t := float(k)/length
			var x := int(x0+direction*k)
			if x<0 or x>=width or rng.randf()<.025+t*t*.28:
				continue
			var y := face*64+clampi(roundi(y0+slope*t+rng.randf_range(-.12,.12)),1,62)
			var old := _paint_map.get_pixel(x,y)
			var cut := depth*smoothstep(0.,.08,t)*(1.-t*.68)*rng.randf_range(.89,1.11)
			if cut < .025:
				continue
			paint.a = minf(1.,maxf(old.a,cut)+minf(old.a,cut)*.48)
			_paint_map.set_pixel(x,y,Color(paint.r*paint.a,paint.g*paint.a,paint.b*paint.a,paint.a))
	if _paint_texture:
		_paint_texture.update(_paint_map)
	else:
		_paint_texture = ImageTexture.create_from_image(_paint_map)
		_mat.set_shader_parameter("rub_map",_paint_texture)
		# A buggy's painted tub sits well inside its exposed wheels.
		var flank_min := .48 if stats.style in ["buggy","scorpion","sandrail"] else .68
		_mat.set_shader_parameter("rub_extent",Vector4(half_wid,half_len,height,flank_min))
		preload("res://scripts/car/hopper_exterior.gd").sync_finish(_mat)


var _lamp_hits := {}
var _dragging: Array[LooseMount] = []


func _mechanical_hit(zone: String, state: Dictionary, x: float) -> void:
	if zone not in ["front","rear"] or state.hits<4 or state.load<47.:
		return
	var front := zone=="front"
	if front and absf(x)>half_wid*.29:
		var side := signf(x)
		_lamp_hits[side] = int(_lamp_hits.get(side,0))+1
	var mount := _mounts.get("bf" if front else "br") as LooseMount
	if mount and mount not in _dragging and not mount.node.has_meta("lost"):
		var box := (mount.node as MeshInstance3D).mesh.get_aabb()
		var drop := (box.position.y-.008)/maxf(.01,box.size.x*.89)
		mount.travel = signf(mount.travel)*asin(clampf(drop,0.,.38))
		_dragging.append(mount)


func _lamp_power(node: Node3D) -> float:
	if _lamp_hits.is_empty() or not Settings.g("visual_damage"):
		return 1.
	var side := signf(node.position.x)
	var hits := int(_lamp_hits.get(side,0))
	if hits==0:
		return 1.
	if hits>=3:
		return 0.
	var phase := fmod(_impact_clock+side*.67+1.,3.85)
	var dip := maxf(1.-absf(phase-.45)/.16,1.-absf(phase-1.01)/.08)
	return 1.-smoothstep(0.,1.,dip)*(.75 if hits==1 else .96)


func _update_mechanical() -> void:
	var enabled := bool(Settings.g("visual_damage"))
	if not _lamp_hits.is_empty():
		_apply_headlight_level(_last_level)   # refresh the lamps for damage only: never disturbs a pending switch press
	if not enabled or airborne or speed()<6. or _spark_t>0.:
		return
	for mount in _dragging:
		if mount.node.has_meta("lost") or mount.amount<.82:
			continue
		var box := (mount.node as MeshInstance3D).mesh.get_aabb()
		var lip := box.get_center()
		lip.x = box.end.x if mount.travel<0. else box.position.x
		lip.y = box.position.y
		var contact := mount.node.to_global(lip)
		if to_local(contact).y<.055:
			spark(contact,Vector3(-vel.x,0.,-vel.y).normalized())
			break


var _impact_clock := 0.
var _zone_hits := {}
var body_dents := 0
var loose_panels := {}
# A damaged mount rotates around the remaining fastener in body space.
# The original flap keeps its own local airbrake pivot underneath this node.
class LooseMount:
	var node: Node3D
	var pivot: Vector3
	var travel: float
	var wing: bool
	var amount := 0.
	var rate := 4.
	var phase := 0.

	func tick(dt: float, speed: float, shock: float) -> void:
		phase = fmod(phase+dt*lerpf(9.,18.,minf(speed/40.,1.)),TAU)
		var air := smoothstep(0.,40.,speed)
		var vibration := sin(phase)*(.16*air+.2*minf(1.,shock*.3))
		var target := (.45+.34*air if wing else .82-.12*air)+vibration
		var remaining := minf(.1,dt)
		while remaining>0.:
			var step := minf(remaining,.012)
			rate += ((target-amount)*140.-rate*8.)*step
			amount = clampf(amount+rate*step,0.,1.)
			remaining -= step
		var turn := Basis(Vector3.BACK,travel*amount)
		if not wing:
			turn = Basis(Vector3.UP,signf(pivot.z*travel)*.055*amount)*turn
		node.transform = Transform3D(turn,pivot-turn*pivot)


var _mounts := {}
var _wing_skin: PanelCut


func _loosen_trim(zone: String, x: float) -> void:
	var rear := zone=="rear"
	var side := 1. if x>=0. else -1.
	var key := "br" if rear else "bf"
	var bumper := _model.detach.get(key) as MeshInstance3D
	if bumper and not _mounts.has(key):
		if stats.style=="classic":
			# The Ventura has independent chrome overriders. Keep the unhit
			# half on its original bracket, with its own body-space transform.
			var half := PanelCut.new()
			half.blade = true
			half.bounds = AABB(Vector3(0. if side>0. else -2.,0.,-3.),Vector3(2.,2.,6.))
			half.material_override = bumper.material_override
			bumper.mesh = half.cut(bumper.mesh)
			bumper.remove_meta("rest_shape")
			_body.add_child(half)
			bumper = half
		var box := bumper.mesh.get_aabb()
		var mount := LooseMount.new()
		mount.node = bumper
		mount.pivot = box.get_center()
		mount.pivot.x -= side*box.size.x*.39
		# Leave ground clearance at full extension, including the bottom lip.
		mount.travel = -side*clampf((box.position.y-.075)/maxf(box.size.x*.89,.01),0.,.24)
		_mounts[key] = mount
	var flaps: Array = _model.get("flaps",[])
	if not rear or _mounts.has("wing"):
		return
	var concept: Dictionary = CarModel.Concepts.Bodies.LAYOUT.get(stats.style,{})
	if concept.has("wing"):
		var box_of: AABB = concept.wing
		var aero := LooseMount.new()
		aero.wing = true
		aero.pivot = Vector3(-side*box_of.end.x*.5,box_of.position.y+.05,box_of.get_center().z+.1)
		aero.travel = side*.13
		_wing_skin = PanelCut.new()
		_wing_skin.blade = true
		_wing_skin.bounds = box_of
		_wing_skin.material_override = (_body.get_child(0) as MeshInstance3D).material_override
		_body.add_child(_wing_skin)
		aero.node = _wing_skin
		_mounts["wing"] = aero
		return
	if flaps.is_empty():
		return
	var p := CarModel.shape(stats.style)
	if p.wing in ["boot","none"]:
		return # Low spoilers already move and detach with the boot.
	var flap := flaps.back() as MeshInstance3D
	var mount := LooseMount.new()
	mount.wing = true
	mount.pivot = flap.position
	mount.pivot.x = -side*flap.mesh.get_aabb().size.x*.44
	mount.travel = side*.12
	if p.wing in ["big","huge","small","boot_high","ducktail"] and p.deck>=.3:
		_wing_skin = PanelCut.new()
		_wing_skin.blade = true
		var height: float = p.ride+p.low+{"big":.42,"huge":.58,"small":.25}.get(p.wing,.4)
		var end: float = -p.L*.5
		if p.wing in ["huge","big"]:
			_wing_skin.endplate_x = p.W*.495
		var front := minf(end+.7,p.cab_r+.06)
		_wing_skin.bounds = AABB(Vector3(-p.W*.6,height-.065,end-.18),
			Vector3(p.W*1.2,.35,front-end+.18))
		_wing_skin.material_override = (_body.get_child(0) as MeshInstance3D).material_override
		mount.node = _wing_skin
		mount.pivot.y = height
	else:
		# Roof-mounted wings share their leading edge with the cabin.
		mount.node = Node3D.new()
		mount.travel = -side*.078
	_body.add_child(mount.node)
	flap.reparent(mount.node,false)
	_mounts["wing"] = mount


const DamageJob := preload("res://scripts/car/damage_job.gd")
var _shell_arrays: Array = []
var _job: DamageJob
var _pending_hits: Array = []
var _cut_targets: Array = []
var damage_worker_us := 0
var damage_apply_us := 0
var damage_peak_us := 0
var damage_detail := -1
var _whole_glass: ArrayMesh
const PanelCut := preload("res://scripts/car/panel_cut.gd")


var _rim_runout := Vector4.ZERO
var _broken_tip := 0.
var _pipe_bent := false


func _fail_components(zone: String, state: Dictionary, x: float, z: float) -> void:
	if state.hits<4 or state.load<47.:
		return
	var side := signf(x)
	# Only a local hit near an axle can bend a rim. Keep the tyre contact model intact.
	if absf(x)>half_wid*.62 and absf(absf(z)-absf(_wheel_base[0].z))<wheel_r+.22:
		var index := (0 if z>0. else 2)+(0 if x>0. else 1)
		_rim_runout[index] = minf(.026,state.load*.00032)
	if zone not in ["rear","front"]:
		return
	var rear := zone=="rear"
	var key := "br" if rear else "bf"
	if state.hits>=6 and state.load>=72. and _mounts.has(key):
		var bar := _mounts[key].node as MeshInstance3D
		if not bar.has_meta("lost"):
			_release_part(bar,side,"rear" if rear else "front")
	if not rear or not _mounts.has("wing"):
		return
	if _wing_skin and _broken_tip==0. and not _wing_skin.has_meta("lost"):
		var edge := _wing_skin.endplate_x
		if str(stats.style).begins_with("concept_"):
			edge = (CarModel.Concepts.Bodies.LAYOUT[stats.style].wing as AABB).end.x*.82
		if is_finite(edge):
			var tip := PanelCut.new()
			tip.blade = true
			_broken_tip = edge*(side if side!=0. else 1.)
			tip.bounds = AABB(Vector3(edge if _broken_tip>0. else -3.,0.,-4.),Vector3(3.-edge,3.,4.))
			tip.material_override = _wing_skin.material_override
			_wing_skin.add_child(tip)
			_wing_skin.mesh = tip.cut(_wing_skin.mesh)
			if tip.mesh:
				_release_part(tip,signf(_broken_tip),"tip")
			tip.queue_free()
			return
	if state.hits>=7 and state.load>=86.:
		if _wing_skin:
			if not _wing_skin.has_meta("lost"):
				_release_part(_wing_skin,side,"wing")
		else:
			var flap := _model.flaps.back() as MeshInstance3D
			if not flap.has_meta("lost"):
				_release_part(flap,side,"wing")


func _lose_mirror(key: String, side: float) -> void:
	var part := _model.detach.get(key) as MeshInstance3D
	if not part or part.has_meta("lost"):
		return
	_release_part(part,side)


func _release_part(part: MeshInstance3D, side: float, kind := "") -> void:
	part.set_meta("lost",true)
	part.hide()
	var bounds := part.mesh.get_aabb()
	var center := bounds.get_center()
	var a := part.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in points.size():
		points[i] -= center
	a[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = part.material_override
	mi.top_level = true
	add_child(mi)
	mi.global_transform = part.global_transform.translated_local(center)
	var launch := right_axis3()*side*2. + Vector3(vel.x,3.,vel.y)*.5
	var lid := side == 0. and kind.is_empty()
	if not kind.is_empty():
		var direction := 1. if kind=="front" else -1.
		launch = Vector3(vel.x,1.2 if kind in ["front","rear"] else 2.4,vel.y)
		launch += fwd3()*direction*5.+right_axis3()*side*(3. if kind=="tip" else 1.)
	if lid or kind=="wing":
		# Slide the lid aft under fixed wings. Carry any lid-mounted flap with it.
		if lid:
			launch = Vector3(vel.x,1.45,vel.y) - fwd3()*7.
		for flap: Node3D in _model.get("flaps",[]):
			if flap.get_parent()==part:
				var copy := flap.duplicate() as Node3D
				mi.add_child(copy)
				copy.position -= center
	_parts.append({"node":mi,"vel":launch,"life":4.,"lid":lid or kind in ["wing","front","rear"]})


func _dent_trim(part: MeshInstance3D, center: Vector3, outward: Vector3, radius: float, crush: float) -> void:
	var a := part.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	if not part.has_meta("rest_shape"):
		part.set_meta("rest_shape",v.duplicate())
	var original: PackedVector3Array = part.get_meta("rest_shape")
	for i in v.size():
		v[i] = _job._crush_point(original[i],v[i],center,outward,radius,crush)
	a[Mesh.ARRAY_VERTEX] = v
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	part.mesh = mesh


func _update_parts(delta: float) -> void:
	for i in range(_parts.size() - 1, -1, -1):
		var pt: Dictionary = _parts[i]
		pt.life = float(pt.life) - delta
		var n: MeshInstance3D = pt.node
		var v: Vector3 = pt.vel
		v.y -= 22.0 * delta
		n.global_position += v * delta
		var lid: bool = pt.get("lid",false)
		if lid:
			n.global_basis = n.global_basis.slerp(Basis(Vector3.UP,n.global_rotation.y),1.-exp(-delta*6.))
		else:
			n.rotate_x(5.0 * delta)
			n.rotate_z(3.0 * delta)
		var gh: float = stage.track.surface_height(Vector2(n.global_position.x, n.global_position.z), s, lat) + 0.05
		if n.global_position.y < gh and v.y < 0.0:
			n.global_position.y = gh
			v.y = -v.y * 0.3
			v.x *= 0.6
			v.z *= 0.6
		pt.vel = v
		if float(pt.life) <= 0.0:
			n.queue_free()
			_parts.remove_at(i)


## Press the actual bodywork and its printed detail inward around the contact point.
func add_damage(at: Vector2, strength: float, contact_normal := Vector2.ZERO) -> void:
	if _body == null or strength <= 4.0:
		return
	var local := at - pos
	var x := clampf(local.dot(right_axis()), -half_wid, half_wid)
	var z := clampf(local.dot(fwd()), -half_len, half_len)
	var side_hit := absf(x) / half_wid > absf(z) / half_len
	if _damage_count < 20:
		if not side_hit and z > 0.0 and strength > 8.0:
			_crack_screen(x, strength)
		_damage_count += 1
	if not Settings.g("visual_damage") or strength < 6.5:
		return
	# The wall solver uses an extreme corner even for a square side-on hit.
	# Spread a broadside contact towards the door, keeping oblique hits local.
	if contact_normal != Vector2.ZERO:
		var across := contact_normal.dot(right_axis())
		side_hit = absf(across) > .75
		if side_hit:
			x = -signf(across)*half_wid
			z *= 1.-smoothstep(.83,.985,absf(across))
		else:
			z = -signf(contact_normal.dot(fwd()))*half_len
	var zone := ("right" if x > 0 else "left") if side_hit else ("front" if z > 0 else "rear")
	if side_hit and absf(z) > half_len*.45:
		zone += "_front" if z > 0 else "_rear"
	if not _register_hit(zone,x,z,side_hit,strength,1.):
		return
	# Doors also spring from front, rear and corner impacts, not just broadside ones; otherwise they would almost never open.
	if zone != "left" and zone != "right" and not CarModel.has_open_wheels(stats.style):
		var door_side := ""
		if zone.begins_with("left") or zone.begins_with("right"):
			door_side = zone.substr(0,zone.find("_"))
		elif absf(x) > half_wid*.12:
			door_side = "right" if x > 0.0 else "left"
		else:
			door_side = "right" if (_door_alt % 2) == 0 else "left"   # a square-on hit takes turns between the two doors
			_door_alt += 1
		_register_hit(door_side,half_wid if door_side == "right" else -half_wid,0.,true,strength,1.,true)


var _door_alt := 0


## Count a hit against a body zone and, once it has built up enough, apply it. Returns false when the hit was too soon after the last to count.
func _register_hit(zone: String, x: float, z: float, side_hit: bool, strength: float, weight: float, door_only := false) -> bool:
	var state: Dictionary = _zone_hits.get(zone,{"last":-1.,"hits":0,"load":0.})
	if weight >= 1. and _impact_clock-state.last < .45:
		return false
	state.last = _impact_clock
	state.hits += 1
	state.load += minf(strength,18.)*weight
	_zone_hits[zone] = state
	if state.hits < 2 or state.load < 17.:
		return true
	# Preserve hit order while the previous cut is in flight. Capture local
	# coordinates and cumulative thresholds now, even if the car later turns.
	if _job:
		_pending_hits.append([zone,state.duplicate(),x,z,side_hit,strength,door_only])
		return true
	_apply_hit(zone,state,x,z,side_hit,strength,door_only)
	return true


## door_only: a door is being sprung by a front or rear impact, so no dent is pressed into the side.
func _apply_hit(zone: String, state: Dictionary, x: float, z: float, side_hit: bool, strength: float, door_only := false) -> void:
	if zone in ["front","rear"] and state.hits >= 3 and state.load >= 33.:
		_loosen_trim(zone,x)
	_fail_components(zone,state,x,z)
	_mechanical_hit(zone,state,x)
	if loose_panels.has(zone):
		var loose = loose_panels[zone]
		if zone=="rear" and state.hits>=5 and state.load>=57. and not loose.detached:
			loose.detached = true
			_release_part(loose,0.)
		elif not loose.detached:
			loose.swing_rate = loose.limit*4.
			if state.hits>=4 and state.load>=47. and z>.1 and side_hit:
				_lose_mirror("mr" if x>0 else "ml",signf(x))
		return
	# Cap mesh rebuilds independently of hinge motion and lid release.
	if state.hits > 7 or body_dents >= 20:
		return
	body_dents += 1
	var shell := _body.get_child(0) as MeshInstance3D
	_job = DamageJob.new()
	if damage_detail<0:
		var preset := str(Settings.g("preset"))
		if preset=="custom":
			preset = str(Settings.g("base_preset"))
		damage_detail = {"low":0,"medium":1,"high":2,"ultra":3}.get(preset,1)
	_job.detail = damage_detail
	_job.arrays = shell.mesh.surface_get_arrays(0) if _shell_arrays.is_empty() else _shell_arrays.duplicate()
	_job._pristine_shell = _pristine_shell
	_job._wheel_base = _wheel_base
	_job.wheel_r = wheel_r
	_job.half_len = half_len
	var outward := Vector3(signf(x), 0, 0) if side_hit else Vector3(0, 0, signf(z))
	var center := Vector3(x, _model["lamp"].y, z)
	if side_hit:
		center.x = outward.x * half_wid
	else:
		center.z = outward.z * half_len
	var crush := 0.0 if door_only else clampf(strength * .0031, .023, .056)
	var radius := .84 + crush * 3.
	if not side_hit:
		var bumper := _model.detach.get("bf" if z > 0 else "br") as MeshInstance3D
		if bumper:
			_dent_trim(bumper,center,outward,radius,crush)
	_job.center = center
	_job.outward = outward
	_job.crush = crush
	_job.radius = radius
	if state.hits>=3 and state.load>=33. and not CarModel.has_open_wheels(stats.style):
		var p := CarModel.shape(stats.style)
		_job.pipe = zone=="rear" and not _pipe_bent and x<half_wid*.15
		_job.flap = zone.contains("_") and state.hits==3
		_job.tip_x = -p.W*.29*(1.-CarModel._body_taper(stats.style).y)
		_job.tip_y = p.ride+.05
		_job.flap_z = signf(z)*(half_len-.8)-wheel_r-.12
		_job.flap_x = signf(x)*(half_wid-.20)
	# Keep the thin panes seated in the folded window seals after a side impact.
	var panes := _model.glazing as MeshInstance3D
	if panes:
		var glass_arrays := (_whole_glass if _whole_glass else panes.mesh).surface_get_arrays(0)
		var points: PackedVector3Array = glass_arrays[Mesh.ARRAY_VERTEX]
		if _pristine_glass.is_empty():
			_pristine_glass = points.duplicate()
		for i in points.size():
			points[i] = _job._crush_point(_pristine_glass[i],points[i],center,outward,radius,crush)
		glass_arrays[Mesh.ARRAY_VERTEX] = points
		var glass_normals: PackedVector3Array = glass_arrays[Mesh.ARRAY_NORMAL]
		for i in range(0,points.size(),3):
			var normal := (points[i+2]-points[i]).cross(points[i+1]-points[i]).normalized()
			if normal.length_squared()>.5:
				glass_normals[i]=normal
				glass_normals[i+1]=normal
				glass_normals[i+2]=normal
		glass_arrays[Mesh.ARRAY_NORMAL] = glass_normals
		var glass_mesh := ArrayMesh.new()
		glass_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,glass_arrays)
		panes.mesh = glass_mesh
	for light in _brake_lamps + _rev_lamps + _lights + _halos:
		if not light.has_meta("undamaged_position"):
			light.set_meta("undamaged_position", light.position)
		var front_lamp: bool = light is SpotLight3D or light.has_meta("head")
		if front_lamp:
			var local_hit: Vector3 = light.get_meta("undamaged_position") - center
			local_hit.y *= 1.55
			if local_hit.length() >= radius * 0.62:
				continue
			var tick := Engine.get_physics_frames()
			if tick - int(light.get_meta("impact_tick", -10000)) < 24:
				continue
			light.set_meta("impact_tick", tick)
			var hits := int(light.get_meta("impact_count", 0)) + 1
			light.set_meta("impact_count", hits)
			if hits < 3:
				continue
		light.position = _job._crush_point(light.get_meta("undamaged_position"), light.position, center, outward, radius, crush)
		# A lamp inside the crushed patch is smashed: its beam, glow and lit lens go out for good.
		var off: Vector3 = Vector3(light.get_meta("undamaged_position")) - center
		off.y *= 1.55
		if off.length() < radius * 0.62:
			light.set_meta("broken", true)
			_rear_state = -1
			light.visible = false
	if _cockpit.get("nose"):
		_job.scuttle = _cockpit["nose_clip"]
	if state.hits >= 3 and state.load >= 33.:
		if zone in ["right","left"] and state.hits >= 4 and state.load >= 47. and z > .1:
			_lose_mirror("mr" if x>0 else "ml",signf(x))
		if not loose_panels.has(zone):
			var panel := PanelCut.new()
			if panel.configure(stats.style,zone,CarModel.shape(stats.style)):
				panel.twist = clampf(x/half_wid,-1.,1.)*.024
				panel.material_override = shell.material_override
				shell.add_child(panel)
				panel.set_meta("awaiting_skin",true)
				loose_panels[zone] = panel
			else:
				panel.free()
	if _wing_skin:
		_wing_skin.missing_tip = _broken_tip
		_cut_targets.append(_wing_skin)
	_cut_targets.append_array(loose_panels.values())
	for target in _cut_targets:
		_job.seams.append(target.snapshot())
	_job.ready.connect(_install_damage,CONNECT_ONE_SHOT)
	_job.start()


func damage_vertex_count() -> int:
	return _pristine_shell.size()


func damage_pending() -> int:
	return _pending_hits.size()+int(_job!=null)


func _install_damage() -> void:
	var began := Time.get_ticks_usec()
	damage_worker_us += _job.worker_us
	_shell_arrays = _job.arrays
	_pristine_shell = _job._pristine_shell
	var shell := _body.get_child(0) as MeshInstance3D
	var dented := ArrayMesh.new()
	dented.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,_job.fixed)
	shell.mesh = dented
	if _job.nose:
		_cockpit["nose"].mesh = _job.nose.mesh(true)
	if _job.moved:
		_pipe_bent = true
		if _smoke:
			_smoke.position += DamageJob.PIPE_SHIFT
		if _flame:
			_flame.position += DamageJob.PIPE_SHIFT
	var panes := _model.glazing as MeshInstance3D
	if panes:
		_whole_glass = panes.mesh
	for i in _cut_targets.size():
		var panel := _cut_targets[i] as PanelCut
		var moving: Array = _job.seams[i].moving
		if not moving[Mesh.ARRAY_VERTEX].is_empty():
			var lid := ArrayMesh.new()
			lid.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,moving)
			panel.mesh = lid
		if panel.has_meta("awaiting_skin"):
			panel.remove_meta("awaiting_skin")
			panel.fit_window(stats.style,CarModel.shape(stats.style),stats.body,_model)
		if panel.side_glass:
			panes.mesh = panel.remove_fixed_pane(panes.mesh)
	_cut_targets.clear()
	_job = null
	while not _pending_hits.is_empty() and not _job:
		_apply_hit.callv(_pending_hits.pop_front())
	var elapsed := Time.get_ticks_usec()-began
	damage_apply_us += elapsed
	damage_peak_us = maxi(damage_peak_us,elapsed)


## The in-car view rig (dashboard, wheel, rev needle), shown only in the cockpit camera.
var _screen_cracks: WindscreenCracks
var _screen_weather: WindscreenWeather
var _pace_notes: CarModel.PaceNotes
var _screen_hits: Array = []   # Vector3(u, v, power) per hit that cracked the windscreen


## A hard hit on the front cracks the windscreen at the place where it was struck.
func _crack_screen(x: float, strength: float) -> void:
	if _screen_hits.size() >= 5:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 91 + _screen_hits.size() * 17
	var u := clampf(0.5 + x / (half_wid * 2.0) * 0.8 + rng.randf_range(-0.05, 0.05), 0.12, 0.88)
	var v := clampf(rng.randf_range(0.3, 0.65) + (strength - 10.0) * 0.01, 0.2, 0.8)
	_screen_hits.append(Vector3(u, v, strength))
	if is_player:
		Sfx.glass_crack()
	if _screen_cracks:
		_screen_cracks.set_hits(_screen_hits)


func glass_state() -> String:
	return _screen_weather.state_text() if _screen_weather else "none"


func set_glass_rain(t: float) -> void:
	if _screen_weather != null:
		_screen_weather.set_rain_amount(t)


func has_glass_weather() -> bool:
	return _screen_weather != null


## Benchmark switches: the car's own real lights off (beams and glows still drawn), or the car casting no shadow at all.
func _apply_test_switches() -> void:
	var real := bool(Settings.g("car_real_lights"))
	var shadow := bool(Settings.g("car_shadows"))
	if real and shadow:
		return
	if not real:
		for n in find_children("*", "Light3D", true, false):
			(n as Light3D).light_cull_mask = 0
	if not shadow:
		for m in find_children("*", "MeshInstance3D", true, false):
			(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func cockpit(show: bool) -> void:
	_apply_test_switches.call_deferred()
	if show and _cockpit.is_empty():
		_cockpit = CarModel.build_cockpit(stats, _model, stage.cockpit_material() if stage != null else _mat)
		_body.add_child(_cockpit["root"])
		if _cockpit.pace_at != Transform3D.IDENTITY:
			_pace_notes = CarModel.PaceNotes.new()
			_pace_notes.transform = _cockpit.pace_at
			(_cockpit["root"] as Node3D).add_child(_pace_notes)
			_pace_notes.setup(stats["style"], stats, stage.track.notes if stage != null else [], stage.cockpit_material() if stage != null else _mat)
		if not (_cockpit["screen"] as Dictionary).is_empty():
			_screen_cracks = WindscreenCracks.new()
			_screen_cracks.setup(_cockpit["screen"])
			(_cockpit["root"] as Node3D).add_child(_screen_cracks)
			if DevArgs.has("--crack"):
				_screen_hits = [Vector3(0.35, 0.45, 12.0), Vector3(0.72, 0.3, 9.0), Vector3(0.55, 0.7, 16.0)]
			_screen_cracks.set_hits(_screen_hits)
			var wx_kind := stage.kind() if stage != null else "dry"
			var demo_rain := DevArgs.has("--glassrain")
			var demo_dust := DevArgs.has("--glassdust")
			var rain_amt := 1.0 if (wx_kind == "rain" or demo_rain) else (0.35 if wx_kind == "snow" else 0.0)
			var dust_amt := 0.62 if ((wx_kind == "dry" or demo_dust) and not demo_rain) else 0.0
			if (rain_amt > 0.0 or dust_amt > 0.0) and bool(Settings.g("glass_fx")):
				_screen_weather = WindscreenWeather.new()
				_screen_weather.car = self
				var dcol := Color(stage.def["pal"]["road"]).lerp(Color(0.82, 0.7, 0.5), 0.5) if stage != null else Color(0.8, 0.66, 0.46)
				_screen_weather.cold = wx_kind == "snow" or (stage != null and float(stage._winter) > 0.5)
				_screen_weather.setup(_cockpit["screen"], rain_amt, dust_amt, dcol)
				(_cockpit["root"] as Node3D).add_child(_screen_weather)
		CockpitLamps.sort_layers(_body, _cockpit["root"], _cockpit["nose"])
	_seated = show and not _cockpit.is_empty()
	if not show and _has_pending:
		_has_pending = false   # leaving the cockpit mid-reach: just let the lamps change
		_apply_headlight_level(_pending_raw)
	if not show:
		_flick_t = -1.0
		_flick_kind = 0
		_lever_t = 0.0
		_arm_gear = gear
		if not _cockpit.is_empty():
			_cockpit.light_button.position = _cockpit.light_at
	if not _cockpit.is_empty():
		_cockpit["root"].visible = show
		if show and bool(Settings.g("interior_simple")):
			# Only the big shell and fascia shade the cabin; the wheel, arms and small fittings cast no sun shadow.
			for g: Node in (_cockpit["root"] as Node).find_children("*", "GeometryInstance3D", true, false):
				var gi := g as GeometryInstance3D
				var sz := gi.get_aabb().size
				if maxf(sz.x, maxf(sz.y, sz.z)) < 1.2:
					gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if stage != null:
		stage.set_cockpit_view(show)
	_exterior_cabin.visible = not show
	# The open buggy's cage, exposed wheels and nose are visible from its seat.
	var exterior_visible: bool = not show or stats["style"] in ["buggy", "scorpion", "sandrail"]
	for part in _exterior_meshes:
		if is_instance_valid(part) and part.get_parent() == _body:
			part.visible = exterior_visible and not part.has_meta("lost")
	for i in _wheels.size():
		(_wheels[i] as Node3D).visible = exterior_visible or (i < 2 and CarModel.has_open_wheels(stats["style"]))
	for lamp: Variant in _lights + [_brake_light, _rev_light, _disc_light]:
		CockpitLamps.inside_only(lamp, _seated)
	if not _lights.is_empty():
		_apply_headlight_level(_last_level)   # one beam from the seat, every lamp again from outside


## Where the driver's eyes are (for the cockpit camera).
func eye_transform() -> Transform3D:
	if _cockpit.is_empty():
		var eye: Vector3 = _model["head"] + Vector3(0.0, 0.018, -0.205)
		return global_transform * _body.transform * Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -0.16), eye)
	var wheel_pos := (_cockpit["wheel"] as Node3D).position
	return global_transform * _body.transform * CarModel.cockpit_eye(_model["head"], wheel_pos, stats["style"])


## Bonnet camera mount: above the front of the bonnet, ahead of any lamp pod.
func bonnet_transform() -> Transform3D:
	var lamp: Vector3 = _model["lamp"]
	var mount := Vector3(0.0, lamp.y + 0.75, lamp.z - 0.25)
	return global_transform * _body.transform * Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -0.06), mount)


func place_at(s_pos: float, lateral: float) -> void:
	s_pos = track.route_station(s_pos)
	var i := track.index_at(s_pos)
	pos = track.point_at(s_pos) + track.nrm[i] * lateral
	h = track.heading_at(i)
	vel = Vector2.ZERO
	yaw_rate = 0.0
	track_i = i
	s = s_pos
	lat = lateral
	on_road = track.on_road_at(s, lat)
	_s_height = s_pos
	_has_prev_gh = false
	y = track.surface_height(pos, s_pos, lateral)
	vy = 0.0
	longitudinal_accel = 0.0
	rear_lock = 0.0
	_suspension_offset = Vector2.ZERO
	_suspension_velocity = Vector2.ZERO
	_suspension_pose = Vector3.ZERO
	_previous_pose = Vector3.ZERO
	_reverse_hold = 0.0
	service_brake = 0.0
	contact_pitch = track.grade_along(pos,s,lat,fwd())
	gear = 1
	_transmission_ratio = 1.0
	rpm = 900.0
	acoustic_rpm = 900.0
	v_long = 0.0
	slip = 0.0
	_prev_gh = y
	_has_prev_gh = false
	air_time = 0.0
	airborne = false
	wheel_height.fill(y)
	_sync_visual(0.0)


func reset_to_track() -> void:
	var hit: Array = track.project(pos, track_i, y)
	var back := float(hit[1]) - 4.0
	place_at(back if track.circuit else maxf(back, 2.0), 0.0)


func fwd() -> Vector2:
	return Vector2(sin(h), cos(h))


func right_axis() -> Vector2:
	return Vector2(cos(h), -sin(h))


func speed() -> float:
	return vel.length()


func _is_buggy() -> bool:
	return str(stats["style"]) in ["buggy", "scorpion", "sandrail"]


func top_speed() -> float:
	return BASE_TOP * SPEED_BOOST * float(stats["top"])


## Wheel forces are expressed as acceleration per unit vehicle mass.
var wheel_grip := PackedFloat32Array([1,1,1,1])
var _tyre_dirt := 0.0   # 0..1: how much loose surface the tyres carry onto tarmac
var wheel_load := PackedFloat32Array([0.25,0.25,0.25,0.25])
var wheel_height := PackedFloat32Array([0,0,0,0])
var wheel_loose := PackedByteArray([0,0,0,0])
var longitudinal_force := Vector2.ZERO
var lateral_capacity := Vector2.ZERO
var axle_demand := Vector2.ZERO
var axle_slip := Vector2.ZERO
var longitudinal_accel := 0.0
var wheel_surface := PackedStringArray(["road", "road", "road", "road"])
var front_weight := 0.53
var lateral_force := Vector2.ZERO
var service_brake := 0.0
var _reverse_hold := 0.0
var contact_pitch := 0.0
var contact_roll := 0.0   # side-to-side tilt of the ground under the wheels (a banked corner, a camber)
var _roll := 0.0
var rear_lock := 0.0
var traction_yaw := 0.0
var suspension_travel := 0.15
var _arch_room := [0.06, 0.06]   # front, rear: how far a tyre may rise above its rest height before it shows through the arch
# Most bodies leave 7.5 cm above the tyre, so the tyre may rise 6 cm. These cars have tighter arches, rear skirts over the tyre or
# fender flares, measured per axle (rest gap minus a 1.5 cm margin). INF = open wheel, nothing to hide behind.
const ARCH_ROOM := {
	"mirage": [0.006, 0.006], "summit": [0.009, 0.011], "strega": [0.06, 0.027], "stiletto": [0.027, 0.02],
	"wraith": [0.039, 0.02], "halcyon": [0.048, 0.042], "badger": [0.03, 0.03], "mule": [0.03, 0.03],
}
var era: Dictionary = CarEraProfile.resolve(CarEraProfile.WRC)   # chassis, tyre and drivetrain tuning for the car's era (see car_era_profile.gd)
var _roll_ang := 0.0   # body roll (rad) on its springs and anti-roll bar; positive = the +x side is loaded
var _roll_vel := 0.0
var _wheel_spin := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var wheel_gap := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])    # how far the ground is below each wheel's mounting, with the body's roll and pitch
var wheel_lift := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])   # 0 planted .. 1 hanging at full droop (its grip is gone and it spins freely)
var _bump_cooldown := 0.0
var telemetry_enabled := false
signal handling_sample(data: Dictionary)

func drive_split() -> float:
	match stats.drive:
		"fwd": return 1.0
		"rwd": return 0.0
	return float(stats.get("front_split", 0.48))

func profile_acceleration() -> float:
	var split := drive_split()
	var traction := BASE_MU * stage.grip() * float(stats.grip)
	return minf(BASE_ACC * float(stats.accel), traction * float(era.grip_peak) * (0.52 if split == 1.0 else (0.56 if split == 0.0 else 1.0)))

func profile_braking() -> float:
	return minf(BRAKE, BASE_MU * stage.grip() * float(stats.grip) * float(era.grip_peak))


func _sample_wheels(dt: float) -> void:
	var forward := fwd()
	var right := right_axis()
	var course := track.tang[track_i]
	var normal := track.nrm[track_i]
	var wheelbase := 2.0 * _wheel_base[0].z
	# Braking and acceleration shift weight in proportion to the height of the centre of mass.
	front_weight = clampf(0.53 - longitudinal_accel * float(era.com_h) / (9.81 * wheelbase), 0.28, 0.76)
	var cornering := -yaw_rate * v_long   # sideways acceleration; its sign says which side of the car is the outside
	var roll_load := clampf(cornering * 0.013 * float(era.com_h) / 0.46, -0.30, 0.30)
	# The body rolls on its springs and anti-roll bar: a soft old chassis leans far, slowly and overshoots; a modern one barely moves.
	var roll_target := 0.0 if airborne else clampf(cornering / BASE_MU, -1.5, 1.5) * float(era.roll_grad)
	var roll_w: float = era.roll_freq
	_roll_vel += (roll_w * roll_w * (roll_target - _roll_ang) - 2.0 * float(era.roll_zeta) * roll_w * _roll_vel) * dt
	var roll_stop: float = float(era.lift_roll) * 1.35   # the outside bump stop: the body cannot roll further than this
	_roll_ang = clampf(_roll_ang + _roll_vel * dt, -roll_stop, roll_stop)
	for i in 4:
		var point: Vector3 = _wheel_base[i]
		var offset := forward * point.z + right * point.x
		var station := clampf(track.route_station(s + offset.dot(course)), 0.0, track.length)
		var lateral := lat + offset.dot(normal)
		var loose := not track.on_road_at(station, lateral, 0.0)
		var patch := track.patch_at(station, lateral)
		var label: String = patch.get("kind", "verge" if loose else "road")
		if label == "verge":
			var bank := stage.edge_banks.bank_surface(station, lateral)
			if not bank.is_empty():
				label = bank
				patch = {"kind": bank}
		wheel_surface[i] = label
		wheel_loose[i] = int(loose or label in ["mud", "gravel", "deep snow", "ice", "sand", "fine_gravel", "coarse_gravel"])
		wheel_grip[i] = stage.grip() * (lerpf(0.72, 0.95, stats.offroad) if loose else 1.0) * _patch_grip(patch, lateral)
		wheel_height[i] = track.surface_height(pos + offset, station, lateral)
		if label == "mud":
			wheel_height[i] += Track.rut_height(station,lateral)
		if loose and not airborne and not in_water and not frozen and y - wheel_height[i] < 0.48:
			stage.edge_banks.compact_snow_bank(station, lateral, vel.length())

	var front_h := (wheel_height[0] + wheel_height[1]) * 0.5
	var rear_h := (wheel_height[2] + wheel_height[3]) * 0.5
	var ground_pitch := clampf((front_h - rear_h) / wheelbase, -0.55, 0.55)
	contact_pitch = lerpf(contact_pitch, ground_pitch, minf(dt * 18.0, 1.0))
	# Roll to match the ground across the car: a banked corner leans the whole car with the road instead of staying level.
	var right_h := 0.0
	var left_h := 0.0
	for i in 4:
		if _wheel_base[i].x > 0.0:
			right_h += wheel_height[i] * 0.5
		else:
			left_h += wheel_height[i] * 0.5
	var gauge := maxf(2.0 * absf(_wheel_base[0].x), 0.5)
	contact_roll = lerpf(contact_roll, clampf(atan((right_h - left_h) / gauge), -0.3, 0.3), minf(dt * 9.0, 1.0))
	_previous_pose = _suspension_pose
	_step_suspension(Vector2(front_h, rear_h) - Vector2.ONE * y, wheelbase, dt)

	# On a banked road the body leans with the cross-slope, so the low-side wheels stay loaded.
	var cross_slope := track.bank_slope(track_i) * right.dot(normal)
	for i in 4:
		var point: Vector3 = _wheel_base[i]
		# Rolling presses the outside wheel into its arch and lets the inside one drop away; past the suspension's droop
		# limit the inside wheel hangs, and its grip and share of the car's weight fade to nothing.
		var gap := y + _suspension_pose.x + point.z * (contact_pitch - _suspension_pose.y) + point.x * (cross_slope - _roll_ang) - wheel_height[i]
		var support := (1.0 - smoothstep(suspension_travel * 0.25, suspension_travel, gap)) * clampf(1.0 - gap * 1.2, 0.82, 1.20)
		wheel_lift[i] = smoothstep(suspension_travel * 0.25, suspension_travel, gap)
		wheel_gap[i] = gap
		# Past the era's roll limit the inside wheels leave the road for good: the front one first, then the rear.
		if signf(point.x) != signf(_roll_ang):
			var limit: float = float(era.lift_roll) * (1.0 if i < 2 else float(era.lift_rear))
			var rolled := smoothstep(limit * 0.8, limit, absf(_roll_ang))
			wheel_lift[i] = maxf(wheel_lift[i], rolled)
			support *= 1.0 - rolled
		var axle_weight := front_weight if i < 2 else 1.0 - front_weight
		wheel_load[i] = support * axle_weight * (0.5 + signf(point.x) * roll_load)
	_suspension_pose.z = -_roll_ang


func _step_suspension(ground: Vector2, wheelbase: float, dt: float) -> void:
	var travel := suspension_travel
	var static_pitch := contact_pitch * wheelbase * 0.5
	var weight_shift := (front_weight - 0.53) * 0.14 * float(era.pitch_gain) * (float(stats.get("launch_lean", 1.0)) if front_weight < 0.53 else 1.0)   # buggies squat harder than they dive
	var target := ground - Vector2(static_pitch + weight_shift, -static_pitch - weight_shift)
	_bump_cooldown = maxf(0.0, _bump_cooldown - dt)
	for axle in 2:
		var desired := clampf(target[axle], -travel, travel)
		var offset := _suspension_offset[axle]
		var velocity := _suspension_velocity[axle]
		var damping: float = era.bump_damp if velocity > 0.0 else era.rebound_damp
		var stop := maxf(absf(offset) - travel * 0.67, 0.0) * signf(offset)
		velocity += ((desired - offset) * (23.0 * float(era.spring) / travel) - damping * velocity - stop * float(era.bump_stop)) * dt
		var next := clampf(offset + velocity * dt, -travel, travel)
		_suspension_offset[axle] = next
		_suspension_velocity[axle] = (next - offset) / dt
		if not airborne and velocity > 0.68 and desired > travel * 0.48 and _bump_cooldown <= 0.0:
			compressed.emit(clampf(velocity * 0.19, 0.13, 0.46))
			_bump_cooldown = 0.28
	_suspension_pose.x = (_suspension_offset.x + _suspension_offset.y) * 0.5
	_suspension_pose.y = clampf((_suspension_offset.y - _suspension_offset.x) / wheelbase, -0.11, 0.11)


func _axle_forces(vl: float, thr: float, brk: float, hb: float, dt: float) -> float:
	var split := drive_split()
	_transmission_ratio = move_toward(_transmission_ratio, float(GEAR_TORQUE[gear]), dt * 2.0)
	var ratio := _transmission_ratio
	var torque := 0.87 + 0.21*sin(PI*clampf((rpm-900.0)/6300.0,0.0,1.0))
	var drive := BASE_ACC * SPEED_BOOST * float(stats.accel) * ratio * torque * thr * clampf(1.0-pow(maxf(vl,0.0)/top_speed(),2.0),0.0,1.0)
	if brk > 0.08 and thr < 0.05 and absf(vl) < 0.65:
		_reverse_hold += dt
	elif brk <= 0.08 or thr >= 0.05 or vl >= 0.65:
		_reverse_hold = 0.0
	var reverse := _reverse_hold >= 0.22 and vl <= 0.12
	if reverse:
		drive = -brk * 8.0 * clampf(1.0 + vl / 9.0, 0.0, 1.0)
	service_brake = 0.0 if reverse else brk
	if service_brake > 0.0:
		drive = 0.0
	if vl > 1.0 and thr < 0.05 and service_brake == 0.0:
		drive -= ratio * 1.3
	rear_lock = move_toward(rear_lock,hb,dt*(12.0 if hb>rear_lock else 3.8))
	# Open or weak limited-slip diffs (old cars) hand the torque to whichever wheel has least grip: with the inside wheel hanging
	# in the air the axle can deliver almost nothing, and the free wheel spins up. Modern active diffs keep both wheels pulling.
	var bias := float(stats.get("differential_bias", era.diff_awd if stats.drive == "awd" else era.diff_2wd))   # the catalog fills this from the era preset
	traction_yaw = 0.0
	var limits := Vector2.ZERO
	var capacities := Vector4.ZERO
	var aero := 1.0 + float(era.aero) * clampf(pow(absf(vl) / top_speed(), 2.0), 0.0, 1.2)   # downforce presses the tyres down at speed
	for i in 4:
		# Tyre load sensitivity: a heavily loaded tyre gives less than its share, and a nearly unloaded one gives almost nothing,
		# so weight transfer in a corner costs total grip (and a wheel at full droop contributes none).
		var share := wheel_load[i] / 0.25
		var effective := 0.25 * pow(maxf(share, 0.0), float(era.load_exp)) * CarEraProfile.unload_factor(era, share)
		capacities[i] = effective * wheel_grip[i] * BASE_MU * float(stats.grip) * float(era.grip_peak) * aero
	for axle in 2:
		var right := capacities[axle * 2]
		var left := capacities[axle * 2 + 1]
		limits[axle] = minf(right + left, minf(right, left) * (1.0 + bias) + float(era.diff_preload) * (right + left))
	var engine_demand := Vector2(split, 1.0 - split) * drive
	if split > 0.0 and split < 1.0:
		# Limited centre transfer sends some surplus torque to the axle with
		# reserve grip, while the sum of both demands stays at engine output.
		var spare := limits - engine_demand.abs()
		var transfer := clampf(spare.y, 0.0, maxf(0.0, -spare.x)) - clampf(spare.x, 0.0, maxf(0.0, -spare.y))
		engine_demand -= Vector2(transfer, -transfer) * signf(drive) * 0.48
	for axle in 2:
		var a := capacities[axle * 2]
		var b := capacities[axle * 2 + 1]
		var engine := engine_demand[axle]
		var axle_limit := limits[axle]
		var service := service_brake * BRAKE * (0.64 if axle == 0 else 0.36) * signf(vl) if absf(vl) > 0.03 else 0.0
		# The handbrake locks the rears for rotation, not for stopping: a modest drag lets slides carry speed.
		var parking := rear_lock * HANDBRAKE_DRAG * signf(vl) if axle == 1 and absf(vl) > 0.2 else 0.0
		axle_demand[axle] = engine-service-parking
		var transmitted := clampf(engine,-axle_limit,axle_limit)
		# Start with equal wheel torque. An LSD can transfer unmet torque to
		# the wheel with more grip, up to the axle torque-bias limit above.
		var right_force := clampf(transmitted*0.5,-a,a)
		var left_force := clampf(transmitted-right_force,-b,b)
		right_force = clampf(transmitted-left_force,-a,a)
		right_force = clampf(right_force-(service+parking)*0.5,-a,a)
		left_force = clampf(left_force-(service+parking)*0.5,-b,b)
		longitudinal_force[axle] = right_force+left_force
		traction_yaw += (left_force-right_force)*half_wid / ((half_len*half_len+half_wid*half_wid)/3.0)
		axle_slip[axle] = clampf(absf(axle_demand[axle]-longitudinal_force[axle])/maxf(1.0,a+b),0,1)
		# The friction circle: drive force spent on a tyre is grip it no longer has for cornering. Modern tyres and torque-vectoring diffs let
		# a powerful car do both at once, so only part of the drive force counts against the lateral grip (the era's circle_relief).
		var charged := 1.0 - float(era.circle_relief) * clampf(thr, 0.0, 1.0)
		var rf := right_force * charged
		var lf := left_force * charged
		lateral_capacity[axle] = sqrt(maxf(0.0,a*a-rf*rf))+sqrt(maxf(0.0,b*b-lf*lf))
		# Without ABS a wheel braked beyond its grip locks, and a locked wheel cannot steer or hold the car in line.
		if service_brake > 0.3 and absf(vl) > 3.0:
			lateral_capacity[axle] *= 1.0 - 0.5 * (1.0 - float(era.abs)) * clampf(axle_slip[axle] * 2.5, 0.0, 1.0)
		if axle==1:
			lateral_capacity.y *= 1.0-0.85*rear_lock
	return longitudinal_force.x+longitudinal_force.y


var _dirt_shown := -1.0
var _wet_shown := -1.0


## The same mud and dust the splat decals show, also painted into the car paint so it spreads over the whole body.
## The material of the car's separately baked fittings, which carry their own copy of the dirt.
func _dirt_finish() -> ShaderMaterial:
	var key := "hopper_exterior" if _hopper_tail else "fleet_exterior"
	return _mat.get_meta(key) if _mat.has_meta(key) else null


func _sync_dirt_shader(amount: float, wet := 1.0) -> void:
	if absf(amount - _dirt_shown) < 0.01 and absf(wet - _wet_shown) < 0.02:
		return
	_dirt_shown = amount
	_wet_shown = wet
	if _mat is ShaderMaterial:
		_mat.set_shader_parameter("dirt", amount)
		_mat.set_shader_parameter("dirt_wet", wet)
		var finish := _dirt_finish()
		if finish != null:
			finish.set_shader_parameter("dirt", amount)
			finish.set_shader_parameter("dirt_wet", wet)


func step(dt: float) -> void:
	_impact_clock += dt
	var hit: Array = track.project(pos, track_i, y)
	track_i = hit[0]
	s = hit[1]
	lat = hit[2]
	on_road = track.on_road_at(s, lat)
	var wgrip := stage.grip()
	if track.rx:
		wgrip = lerpf(1.0, wgrip, 0.5)   # lap wetness already models the damp; don't count rain twice
	var offroad: float = stats.get("offroad", 0.3)
	surface = wgrip * (1.0 if on_road else lerpf(0.8, 0.97, offroad))
	# Loose surface patches (gravel / mud / ice / deep snow).
	var patch := track.patch_at(s, lat)
	var patch_drag := 0.0
	var patch_cap := 0.0
	patch_kind = ""
	if not patch.is_empty():
		patch_kind = patch["kind"]
		_rx_grip = move_toward(_rx_grip, _patch_grip(patch, lat), dt / 0.15 * 0.4) if patch.get("rx", false) else 1.0
		surface *= _rx_grip if patch.get("rx", false) else _patch_grip(patch, lat)
		patch_drag = float(patch["drag"])
		patch_cap = float(patch.get("cap", 0.0))
		patch_drag *= lerpf(1.0, 0.4, offroad)
		if patch.get("rx", false):
			# Dirty tyres: leaving loose ground onto tarmac starts at 0.88 grip and recovers over seconds.
			var loose_rx: bool = patch["kind"] != "tarmac"
			_tyre_dirt = move_toward(_tyre_dirt, 1.0 if loose_rx else 0.0, dt / (0.4 if loose_rx else 3.2))
			if not loose_rx:
				surface *= 1.0 - 0.12 * _tyre_dirt
	# Water splash: heavy drag, a burst of spray.
	var water := track.inside_ford(pos, s)
	if water and not in_water and speed() > 1.0:
		splashed.emit(absf(vel.dot(fwd())))
	in_water = water
	_ford_depth = maxf(0.0,float(track.feature_at(s,"splash",3.0).water_y)-track.surface_height(pos,s,lat)-Stage.ROAD_Y) if water else 0.0
	if water:
		_water_level = float(track.feature_at(s, "splash", 3.0).get("water_y", y))
	# Vertical: follow the road over crests and ramps; leave it when it falls away faster than gravity.
	# The station used for road height follows the projected station smoothly: inside a tight hairpin the
	# projection stalls and then jumps, which would otherwise step the road height under the car.
	var dsh := s - _s_height
	if track.circuit:
		dsh = wrapf(dsh, -track.length * 0.5, track.length * 0.5)
	# Only a real teleport (respawn, grid placement) resets the height station. On a wide Joker lane the projected
	# station can jump a few metres in one frame; following it at a limited rate keeps the ground height continuous.
	if not _has_prev_gh or absf(dsh) > 40.0:
		_s_height = s
	else:
		var reach := (absf(v_long) * 1.35 + 0.6) * dt
		_s_height += clampf(dsh, -reach, reach)
	var gh := track.surface_height(pos, _s_height, lat)
	var ground_vy := (gh - _prev_gh) / dt if _has_prev_gh else 0.0
	_prev_gh = gh
	_has_prev_gh = true
	if airborne:
		air_time += dt
		# Air drag on the horizontal speed, and stronger gravity on long flights.
		vel *= 1.0 - 0.12 * dt
		vy -= GRAVITY * dt * (1.0 if air_time < 0.8 else 1.8) * (0.72 if _is_buggy() else 1.0)
		y += vy * dt
		if y <= gh:
			var hit_v := ground_vy - vy
			y = gh
			vy = ground_vy
			airborne = false
			if air_time > 0.12:
				landed.emit(hit_v)
				_suspension_velocity -= Vector2.ONE * clampf(hit_v * 0.10, 0.0, 1.0)
	else:
		# Ballistic if the ground drops away faster than gravity can pull the car down.
		var predicted := y + vy * dt - 0.5 * GRAVITY * dt * dt
		# (Margins keep ordinary steep grades and small kinks from throwing the car into the air; real
		# ramps and crests drop away by several metres a second.)
		if gh < predicted - 0.03 and vy > ground_vy + 1.4:
			airborne = true
			air_time = 0.0
			# Cap the launch so ramps and crests give a short, controlled hop, never a fling.
			vy = minf(vy, (RX_LAUNCH_VY if track.rx else MAX_LAUNCH_VY) * (1.2 if _is_buggy() else 1.0))
			vy -= GRAVITY * dt
			y += vy * dt
		else:
			vy = ground_vy
			y = gh
	var grounded := 0.0 if airborne else 1.0
	var f := fwd()
	var r := right_axis()
	var vl := vel.dot(f)
	var vt := vel.dot(r)
	var thr := 0.0 if frozen else throttle
	var brk := 0.0 if frozen else brake
	var hb := 1.0 if frozen else handbrake
	_sample_wheels(dt)
	var a := _axle_forces(vl, thr, brk, hb, dt)
	a -= vl * 0.045 + signf(vl) * 0.5
	if not on_road:
		a -= vl * lerpf(0.55, 0.12, offroad)
	if in_puddle:
		a -= vl * 0.5
	if water:
		a -= vl * 1.1
	var rolling := 0.
	for i in 4:
		var material: Vector3 = LOOSE_RESPONSE.get(wheel_surface[i],Vector3(1,0,1))
		rolling += material.y*.25
		lateral_capacity[i/2] *= sqrt(material.z)
	a -= vl * (patch_drag+rolling)
	if patch_cap > 0.0 and vl > patch_cap:
		a -= (vl - patch_cap) * 6.0   # deep loose going: nothing runs faster than the lane's cap
	# Gravity along the slope: climbs cost speed, descents add it.
	if grounded > 0.0:
		a -= 9.0 * clampf(track.grade_along(pos, s, lat, f) , -0.4, 0.4)
	# A minimum crawl on any surface, after grade and drag. Leave braking,
	# airborne motion and subsequent obstacle resolution in control.
	if grounded > 0.0 and not frozen and hb <= 0.0 and absf(vl) < 2.0:
		if thr > 0.0 and brk <= 0.0:
			a = maxf(a, thr * lerpf(.85, 1.65, clampf(surface, 0., 1.)))
		elif _reverse_hold >= .22 and brk > .08 and vl < .5:
			a = minf(a, -1.6)
	longitudinal_accel = lerpf(longitudinal_accel,a,minf(dt*10.0,1.0))
	var nvl := vl + a * dt
	if vl != 0.0 and signf(nvl) != signf(vl):
		nvl = 0.0
	if absf(nvl) < 0.15 and thr == 0.0 and brk == 0.0:
		nvl = 0.0
	vl = nvl
	vel = f * vl + r * vt
	# Steering: yaw rate target falls off with speed; reverses when reversing.
	var sp := absf(vl)
	var sf := clampf(sp / 4.0, 0.0, 1.0)
	var lim := float(stats["steer"]) * 2.5 / (1.0 + sp / 24.0)
	var balance := (lateral_capacity.x - lateral_capacity.y) / maxf(2.0,lateral_capacity.x+lateral_capacity.y)
	var target_w := -steer * lim * sf * (1.0 if vl >= 0.0 else -1.0) * clampf(1.0+balance*0.32,0.70,1.30)
	if hb > 0.0 and not frozen:
		target_w *= 1.0 + 0.95 * hb * smoothstep(2.0, 9.0, sp)
	var resp := clampf(dt * (5.0 + 4.0 * surface), 0.0, 1.0) * clampf((wheel_load[0]+wheel_load[1])*2.4,0.0,1.0)
	yaw_rate = lerpf(yaw_rate, target_w, resp) + traction_yaw*dt
	h += yaw_rate * dt
	# Lateral friction (limited) in the new frame.
	f = fwd()
	r = right_axis()
	vl = vel.dot(f)
	vt = vel.dot(r)
	if track.rx and grounded > 0.0:
		# Banking: gravity pulls the car down the cross-slope, so a banked corner asks less of the tyres.
		var downhill := -track.nrm[track_i] * 9.0 * clampf(track.bank_slope(track_i), -0.25, 0.25)
		vt += downhill.dot(r) * dt
		if thr > 0. and brk <= 0. and hb <= 0. and absf(vl)<2.:
			# Cross-slope gravity must not cancel the crawl when facing uphill.
			vl += maxf(0., downhill.dot(f)) * dt
		else:
			vl += downhill.dot(f) * dt
	if _is_buggy():
		# Light and narrow: corner too hard and the inside wheels lift. The tyres lose some bite and the car scrubs speed
		# until you ease the steering or the throttle, and it settles back down.
		var used := absf(lateral_force.x + lateral_force.y)
		var cap := maxf(lateral_capacity.x + lateral_capacity.y, 1.0)
		var want := smoothstep(0.80, 0.97, used / cap) * smoothstep(5.0, 9.0, used) if grounded > 0.0 else 0.0
		lean = move_toward(lean, want, dt * (4.0 if want > lean else 2.2))
		if used > 1.0:
			_lean_dir = signf(lateral_force.x + lateral_force.y)
		lateral_capacity *= 1.0 - 0.2 * lean
		vl *= 1.0 - 0.25 * lean * dt
	else:
		lean = 0.0
	# Tyre slip-angle curve: full force up to the era's peak slip angle, then a gentle (old bias-ply) or abrupt (modern radial) fall-off.
	lateral_capacity *= CarEraProfile.slip_curve(era, atan2(absf(vt), maxf(absf(vl), 3.0)))
	var lateral_wish := vt / dt
	var applied_front := clampf(lateral_wish * front_weight, -lateral_capacity.x, lateral_capacity.x)
	var applied_rear := clampf(lateral_wish - applied_front, -lateral_capacity.y, lateral_capacity.y)
	lateral_force = Vector2(clampf(lateral_wish - applied_rear, -lateral_capacity.x, lateral_capacity.x), applied_rear)
	var removed := (lateral_force.x + lateral_force.y) * dt
	vt -= removed
	vt *= 1.0 - clampf(dt * lerpf(0.6, 0.30, hb), 0.0, 1.0)
	# Sliding scrubs speed; a little lateral energy carries forward (rally momentum).
	slip = clampf(absf(vt) / maxf(absf(vl), 4.0), 0.0, 1.0)
	# A sideways slide scrubs speed, but a powerful car on the throttle drives through it: the era's corner_hold share of the scrub is
	# cancelled at full throttle (scaled by how strong the car is), so hard cornering in a modern car does not feel like losing power.
	var power_k := clampf((float(stats.accel) - 0.85) / 0.45, 0.3, 1.0)
	var hold := float(era.corner_hold) * power_k * (0.0 if frozen else throttle) * (1.0 if brk <= 0.0 else 0.0)
	vl *= 1.0 - slip * 0.35 * (1.0 - hold) * dt
	vl += absf(removed) * 0.12 * signf(vl)
	vel = f * vl + r * vt
	v_long = vl
	pos += vel * dt
	_update_gear(vl, thr)
	if telemetry_enabled:
		handling_sample.emit({"throttle": thr, "brake": brk, "service_brake": service_brake, "steer": steer,
			"handbrake": hb, "surface": wheel_surface.duplicate(), "load": wheel_load.duplicate(),
			"grip": wheel_grip.duplicate(), "demand": axle_demand, "force": longitudinal_force,
			"slip": axle_slip, "lateral": lateral_force, "suspension": _suspension_offset})


func _update_gear(vl: float, thr: float) -> void:
	var v := absf(vl)
	var g := 1
	for i in range(1, GEARS.size()):
		if v >= GEARS[i] * SPEED_BOOST * float(stats["top"]) * (0.90 if gear > i else 1.0):
			g = i + 1
	g = clampi(g, 1, 5)
	if vl < -0.5:
		g = 0
	if g != gear and not frozen:
		var previous := gear
		gear = g
		gear_changed.emit(g, previous)
		if g > previous and thr > 0.75 and _backfire_capable() and randf() < 0.5:
			backfire(0.6)   # a flame on the upshift under full throttle
	var lo: float = GEARS[maxi(gear - 1, 0)] * SPEED_BOOST * float(stats["top"])
	var hi: float = (GEARS[gear] if gear < GEARS.size() else GEARS[-1] + 6.0) * SPEED_BOOST * float(stats["top"])
	var t := clampf((v - lo) / maxf(hi - lo, 1.0), 0.0, 1.0)
	var target := 1100.0 + t * 5800.0
	if frozen:
		target = 900.0 + thr * 5500.0
	if slip > 0.3:
		target += slip * 900.0
	rpm = lerpf(rpm, target, 0.2)
	# Exhaust pitch follows a fixed ratio in each gear. A shift drops to the
	# next ratio, while the handling model keeps its original torque curve.
	var speed_at_redline := GEARS[1] if gear == 0 else float(GEARS[gear])
	var coupled := 6900.0 * v / (speed_at_redline * SPEED_BOOST * float(stats.top))
	var free_rev := 900.0 + thr * 5500.0
	var clutch := smoothstep(1.0, 4.0, v)
	var driven_rpm := clampf(lerpf(minf(free_rev, 2500.0), coupled, clutch), 900.0, 7600.0)
	acoustic_rpm = lerpf(acoustic_rpm, free_rev if frozen else driven_rpm, 0.20)


func _process(delta: float) -> void:
	_sync_visual(delta)


# Exact critically damped response for a held input. Keep this running outside
# cockpit view too, so camera changes never restore a stale steering pose.
func _advance_open_steering(delta: float) -> void:
	const RATE := 36.0
	var error := _wheel_vis - steer
	var slope := _wheel_vis_rate + RATE * error
	var decay := exp(-RATE * delta)
	_wheel_vis = steer + (error + slope * delta) * decay
	_wheel_vis_rate = (_wheel_vis_rate - RATE * slope * delta) * decay


# The index lands first, then follows the cap through its six millimetres
# of travel. Always show the bottom of the stroke for at least one frame.
const CONTACT := 0.42
const CLICK := 0.49
const RELEASE := 0.56
const RETRACT := 0.63
const PRESS_END := RETRACT + CONTACT


func _update_driver(delta: float) -> void:
	var flick: Node3D = _cockpit.flick
	var reach := 0.0
	var stroke := 0.0
	var commit := false
	# One right hand. A shift that starts during a reach waits for the return.
	if _flick_t < 0.0 and gear != _arm_gear:
		_arm_gear = gear
		_lever_t = 0.5
	_lever_t = maxf(_lever_t - delta, 0.0)
	_flick_next -= delta
	if _flick_t < 0.0 and _lever_t <= 0.0:
		if _has_pending:
			_flick_kind = 1
			_flick_t = 0.0
		elif flick != null and _flick_next <= 0.0 and absf(steer) < 0.12 and v_long > 8.0:
			_flick_kind = 0
			_flick_t = 0.0
		_flick_done = false
	if _flick_t >= 0.0:
		_flick_t += delta
		var pressing := _flick_kind == 1
		var duration := PRESS_END if pressing else 1.3
		if pressing:
			if not _flick_done and _flick_t >= CLICK:
				_flick_t = CLICK
				_flick_done = true
				commit = _has_pending
			reach = clampf(minf(_flick_t, PRESS_END - _flick_t) / CONTACT, 0.0, 1.0)
			stroke = smoothstep(CONTACT, CLICK, _flick_t) - smoothstep(RELEASE, RETRACT, _flick_t)
		else:
			reach = sin(PI * clampf(_flick_t / duration, 0.0, 1.0))
			if _flick_t >= 0.65 and not _flick_done:
				_flick_done = true
				_flick_up = not _flick_up
		if _flick_t >= duration:
			_flick_t = -1.0
			_flick_kind = 0
			reach = 0.0
			_flick_next = 0.8 if DevArgs.has("--flick") else randf_range(18.0, 40.0)
	if flick != null:
		flick.rotation.x = lerpf(flick.rotation.x, 0.5 if _flick_up else -0.5, 1.0 - exp(-delta * 18.0))
	var cap: MeshInstance3D = _cockpit.light_button
	var target: Vector3 = _cockpit.light_at + Vector3.BACK * (stroke * CarModel.BUTTON_TRAVEL)
	if cap.position != target:
		cap.position = target
	var shift := sin(PI * (1.0 - _lever_t / 0.5)) if _lever_t > 0.0 else 0.0
	CarModel.update_rig(_cockpit.rig, _cockpit.wheel, shift, reach, target if _flick_kind == 1 else _cockpit.flick_at, _flick_kind == 1)
	if commit:
		_has_pending = false
		_apply_headlight_level(_pending_raw)


func _sync_visual(delta: float) -> void:
	if not _dirt_nodes.is_empty() or _body != null:
		_update_dirt(delta)
	if _brake_light:
		_update_rear_lamps()
	position = Vector3(pos.x, y + (Stage.ROAD_Y if on_road else 0.0), pos.y)
	if _contact:
		_update_contact()
	if _body == null:
		return
	# The whole car (body and wheels together) follows the slope, so nothing separates on hills.
	var slope_t := 0.0
	if airborne:
		slope_t = clampf(-vy * 0.03, -0.25, 0.25)
	else:
		slope_t = -atan(contact_pitch)
	_slope = lerpf(_slope, slope_t, clampf(delta * 8.0, 0.0, 1.0))
	_roll = lerpf(_roll, 0.0 if airborne else contact_roll * (0.6 if mounted_view else 1.0), clampf(delta * 8.0, 0.0, 1.0))
	rotation = Vector3(_slope, h, _roll)
	# Body on its springs: small roll and pitch about the axle line, plus compression on landings.
	var pose := _previous_pose.lerp(_suspension_pose, render_fraction)
	# On a hard landing the body must not sink so far that the wheels pass up through the bodywork: the arches only have so much room.
	pose.x = maxf(pose.x, -0.05)
	pose.z *= 0.5 if mounted_view else 1.0   # a soft chassis leans a lot: keep the cockpit and bonnet views steadier than the outside ones
	# The cockpit and bonnet cameras ride on the body, so the full roll tips the whole view: keep it to a hint there.
	_lean_vis = lerpf(_lean_vis, lean * _lean_dir * (0.08 if mounted_view else 0.34), clampf(delta * 12.0, 0.0, 1.0))
	pose.z += _lean_vis
	var pivot := Vector3(0, wheel_r, 0)
	var bb := Basis.from_euler(Vector3(pose.y, 0.0, pose.z))
	_body.transform = Transform3D(bb, pivot - bb * pivot + Vector3(0, pose.x, 0))
	var fans: Array = _model["fans"]
	if not fans.is_empty():
		var engine_load := clampf((acoustic_rpm - 900.0) / 6700.0, 0.0, 1.0)
		var effort := engine_load * .72 + (0.0 if frozen else throttle) * .28
		_fan_speed = lerpf(_fan_speed, lerpf(3.0, 61.0, effort), 1.0 - exp(-delta * 2.8))
		_fan_angle = fposmod(_fan_angle + _fan_speed * delta, TAU)
		for i in fans.size():
			(fans[i] as Node3D).rotation.z = _fan_angle * (1.0 if i == 0 else -1.0)
	_spin += v_long * delta / wheel_r
	# A wheel hanging at full droop spins up freely when the engine drives it (the open differential sends it the torque).
	var driven := Vector2(1.0 if drive_split() > 0.0 else 0.0, 1.0 if drive_split() < 1.0 else 0.0)
	for wi in 4:
		var free_spin := 0.0 if frozen else wheel_lift[wi] * throttle * driven[wi >> 1] * (1.0 - brake)
		_wheel_spin[wi] += (v_long / wheel_r + free_spin * 55.0) * delta
	if _open_steering:
		_advance_open_steering(delta)
	if not _cockpit.is_empty() and _cockpit["root"].visible:
		# The wheel eases toward the steering input (a hand turning it) instead of snapping with every input change.
		if not _open_steering:
			_wheel_vis = lerpf(_wheel_vis, steer, 1.0 - exp(-delta * 7.5))
		(_cockpit["wheel"] as Node3D).rotation.z = _wheel_vis * 1.6
		_update_driver(delta)
		(_cockpit["needle"] as Node3D).rotation.z = lerpf(-2.2, 1.8, clampf(acoustic_rpm / 7500.0, 0.0, 1.0))
		# Dial and map lights come up as the light fades (not in daylight, so they never wash out the dials).
		var dark_k := smoothstep(0.25, 0.8, _last_level) if _last_level > 0.0 else smoothstep(0.0, 1.0, 1.0 - (stage.wx["exposure"] as float) if stage != null and stage.tod == 2 else 0.0)
		if stage != null and stage.tod == 2:
			dark_k = maxf(dark_k, 0.9)
		var lit := clampi(1 + floori((acoustic_rpm - 4200.0) / 525.0), 0, 5) if gear > 0 else 0
		var now := Time.get_ticks_msec()
		var blink := lit < 5 or now % 140 < 70
		var flags := 3 if frozen else 0
		if handbrake > 0.3:
			flags |= 4
		if service_brake > 0.85 and speed() > 12.0 and now % 180 < 90:
			flags |= 8
		if lights_on():
			flags |= 16
		CarModel.update_instruments(_cockpit, dark_k, lit, blink, flags)
		var gear_readout: Label3D = _cockpit["gear_readout"]
		if gear_readout:
			if gear != _cockpit.last_gear:
				_cockpit.last_gear = gear
				gear_readout.text = str(gear) if gear > 0 else "R"
			var speed_readout: Label3D = _cockpit["speed_readout"]
			var mph := int(Settings.g("units")) == 1
			var reading := roundi(speed() * (DISPLAY_MPH if mph else DISPLAY_KPH))
			if reading != _cockpit.last_speed:
				_cockpit.last_speed = reading
				speed_readout.text = str(reading)
				for display: ShaderMaterial in _cockpit.displays:
					display.set_shader_parameter("speed", reading)
			var rpm_readout: Label3D = _cockpit.get("rpm_readout")
			if rpm_readout:
				rpm_readout.text = "%s    %04d RPM" % ["MPH" if mph else "KM/H", roundi(acoustic_rpm)]
				var dash: ShaderMaterial = _cockpit.displays[0]
				dash.set_shader_parameter("speed_fraction", speed() * DISPLAY_KPH / 320.0)
				dash.set_shader_parameter("rpm", acoustic_rpm)
		var trip_display: Label3D = _cockpit["trip_display"]
		var distance := floori(maxf(s, 0.0) / 10.0)
		if trip_display and distance != _trip_centikm:
			_trip_centikm = distance
			trip_display.text = "%.2f" % (distance * 0.01)
			if _pace_notes != null:
				_pace_notes.advance(s)
		var speed_hand: Node3D = _cockpit["speed_hand"]
		if speed_hand:
			speed_hand.rotation.z = lerpf(2.2, -1.8, clampf(speed() * DISPLAY_KPH / 240.0, 0.0, 1.0))
	# Suspension travel: wheels droop in the air and jiggle over rough ground, within the arches.
	for i in _wheels.size():
		var wnode: Node3D = _wheels[i]
		# The wheel droops after the ground as the body rolls away from it, and hangs once it reaches full droop. A wheel the roll limit
		# has lifted hovers a hand's breadth above the road.
		var travel := clampf(-wheel_gap[i], -suspension_travel, suspension_travel * 0.62) if i < 4 else clampf(wheel_height[i] - y - contact_pitch * _wheel_base[i].z, -suspension_travel, suspension_travel * 0.62)
		if i < 4:
			travel += wheel_lift[i] * 0.12
		var wheel_y := lerpf(wnode.position.y, float(_wheel_base[i].y) + travel, clampf(delta * 12.0, 0.0, 1.0))
		# The tyre never rises past the top of its arch: the body's own roll, pitch and heave bring the arch down towards the
		# wheel as well, so the limit is measured from where the arch is now, not from where it sits at rest.
		var arch := _body.transform * _wheel_base[i]
		wnode.position.y = minf(wheel_y, arch.y + float(_arch_room[0 if i < 2 else 1]))
		if i < 2:
			wnode.rotation.y = -(_wheel_vis if _open_steering else steer) * 0.45
		wnode.get_child(0).rotation.x = _wheel_spin[i] if i < 4 else _spin
		if _rim_runout[i]>0.:
			wnode.rotation.z = sin(_spin)*_rim_runout[i]
	if _model.has("suspension"):
		_model.suspension.pose(_body.transform, _wheels)
	# Wing flaps: tip up as an air brake under braking, lie flat at speed to cut drag.
	var flaps: Array = _model.get("flaps", [])
	if not flaps.is_empty():
		var airbrake := clampf(brake * 1.4, 0.0, 1.0)
		var flap_target := airbrake * 0.55 - clampf(speed() / 50.0, 0.0, 1.0) * 0.08 * (1.0 - airbrake)
		for flap: Node3D in flaps:
			flap.rotation.x = lerpf(flap.rotation.x, flap_target, clampf(delta * 9.0, 0.0, 1.0))
	_update_plumes()
	_update_wheel_debris()
	_update_stones(delta)
	_update_parts(delta)
	for key in _mounts:
		_mounts[key].tick(delta,speed(),_suspension_velocity.length())
	if not _lamp_hits.is_empty() or not _dragging.is_empty():
		_update_mechanical()
	if not loose_panels.is_empty():
		for panel in loose_panels.values():
			panel.rattle(delta,speed(),_suspension_velocity.length(),yaw_rate*vel.dot(fwd()))
	_update_backfire(delta)
	_update_beam_dust()
	_update_wake(delta)
	if is_player and DevArgs.has("--crowndemo") and Engine.get_process_frames() % 12 == 5:
		spray(22.0)
	if _smoke:
		_smoke_t -= delta
		# Launch smoke and backfire smoke.
		_smoke.emitting = not in_water and (_smoke_t > 0.0 or (throttle > 0.8 and absf(v_long) < 6.0 and not frozen))
