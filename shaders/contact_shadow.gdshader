// A soft dark pool on the ground under a prop: where it meets the earth it should look planted, with or without a real shadow.
// Unshaded black laid flat, its alpha a soft ellipse, drawn without depth writes so it only ever darkens.
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float strength = 0.5;
uniform float far_fade = 90.0;

varying float cam_dist;

void vertex() {
	cam_dist = length((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - INV_VIEW_MATRIX[3].xyz);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = 1.0 - smoothstep(0.45, 1.0, r);
	a *= a;
	a *= 1.0 - smoothstep(far_fade * 0.6, far_fade, cam_dist);
	ALBEDO = vec3(0.02, 0.015, 0.01);
	ALPHA = a * strength;
}
