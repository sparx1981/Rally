// Fog banks and valley mist: tall soft sprites cut from a Blender-baked bank texture (tools/blender/make_fx.py), turned
// to face the camera about the vertical axis only, so they stand on the ground. They fade out close to the camera and in
// the distance, and drift slowly sideways.
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D bank : filter_linear_mipmap, repeat_disable;
uniform vec3 col : source_color = vec3(0.94, 0.93, 0.9);
uniform float density = 0.6;
uniform float near_fade = 14.0;
uniform float far_fade = 420.0;

varying float cam_dist;
varying float phase;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 back = INV_VIEW_MATRIX[2].xyz;
	back.y = 0.0;
	back = normalize(back + vec3(0.0001, 0.0, 0.0));
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), back));
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 world = origin + right * VERTEX.x * sx + vec3(0.0, 1.0, 0.0) * VERTEX.y * sy;
	cam_dist = length(world - INV_VIEW_MATRIX[3].xyz);
	phase = INSTANCE_CUSTOM.x;
	POSITION = (sx > 0.01 && sx < 400.0) ? PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0) : vec4(2.0, 2.0, 2.0, 1.0);
}

void fragment() {
	vec2 uv = vec2(UV.x + sin(TIME * 0.05 + phase * 6.28) * 0.02, UV.y);
	vec4 t = texture(bank, uv);
	float a = t.a * density;
	a *= smoothstep(near_fade, near_fade * 3.0, cam_dist) * (1.0 - smoothstep(far_fade * 0.7, far_fade, cam_dist));
	ALBEDO = col * t.r;
	ALPHA = clamp(a, 0.0, 0.85);
}
