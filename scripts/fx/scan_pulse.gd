class_name ScanPulse
extends MeshInstance3D
## A survey pulse: a ring of light sweeps out across the ground from the car, lighting a faint grid as it passes. Meant
## for a course preview at the start of a stage. Idea from sparx1981/Skills (3d-survey-scan).

var _mat := ShaderMaterial.new()
var radius := 0.0
var speed := 70.0
var max_radius := 220.0
var origin := Vector3.ZERO


func setup(parent: Node, at: Vector3) -> void:
	origin = at
	var pm := PlaneMesh.new()
	pm.size = Vector2(500, 500)
	mesh = pm
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 center = vec3(0.0);
uniform float radius = 0.0;
uniform vec3 ink : source_color = vec3(0.35, 0.9, 1.0);
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float d = distance(wp.xz, center.xz);
	float front = exp(-pow((d - radius) / 1.1, 2.0));
	float behind = smoothstep(radius, radius - 26.0, d) * smoothstep(radius - 120.0, radius - 26.0, d) * 0.5;
	vec2 g = abs(fract(wp.xz / 4.0) - 0.5);
	float grid = (1.0 - smoothstep(0.0, 0.035, min(g.x, g.y)));
	float a = front * 0.9 + behind * grid * 0.5;
	ALBEDO = ink * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
"""
	_mat.shader = sh
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(self)
	add_to_group("scan_pulse")
	global_position = Vector3(at.x, at.y + 0.35, at.z)
	_mat.set_shader_parameter("center", at)


func _process(delta: float) -> void:
	radius += speed * delta
	_mat.set_shader_parameter("radius", radius)
	if radius > max_radius:
		queue_free()
