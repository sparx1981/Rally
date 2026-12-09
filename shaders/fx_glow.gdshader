// Additive soft light (sun shafts, lamp and headlight pools on the ground): a Blender-baked texture whose alpha is the
// intensity. Unshaded and drawn without depth writes, so it only ever adds light.
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D tex : filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0, 0.85, 0.6);
uniform float intensity = 1.0;
uniform float near_fade = 6.0;
uniform float shimmer = 0.0;
uniform float far_fade = 4000.0;
uniform float look_down_fade = 0.0;   // 1: fade out as the camera looks steeply down (sun shafts wash the picture orange from overhead views)

varying float cam_dist;

void vertex() {
	cam_dist = length((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - INV_VIEW_MATRIX[3].xyz);
}

void fragment() {
	float a = texture(tex, UV).a * intensity;
	a *= smoothstep(near_fade, near_fade * 3.0, cam_dist) * (1.0 - smoothstep(far_fade * 0.5, far_fade, cam_dist));
	a *= 1.0 - shimmer * (0.5 + 0.5 * sin(TIME * 0.6 + MODEL_MATRIX[3].x * 0.13 + MODEL_MATRIX[3].z * 0.11));
	float down = INV_VIEW_MATRIX[2].y;   // camera back vector: rises as the camera looks down
	a *= 1.0 - look_down_fade * smoothstep(0.38, 0.62, down);
	ALBEDO = tint;
	ALPHA = clamp(a, 0.0, 1.0);
}
