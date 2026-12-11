// A shallow, noisy fog volume clipped by the actual opaque terrain.
shader_type spatial;
render_mode unshaded, fog_disabled, cull_front, depth_test_disabled, depth_draw_never;

uniform sampler2D noise : hint_default_white, filter_linear, repeat_enable;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest;
uniform vec3 col : source_color = vec3(0.83, 0.85, 0.86);
uniform vec3 radius = vec3(25.0, 6.0, 25.0);
uniform float seed = 0.0;
varying vec3 world_point;
varying flat vec3 centre;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	centre = MODEL_MATRIX[3].xyz;
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 ray = normalize(world_point - eye);
	vec3 p = (eye - centre) / radius;
	vec3 d = ray / radius;
	float a = dot(d, d);
	float b = dot(p, d);
	float discr = b * b - a * (dot(p, p) - 1.0);
	if (discr <= 0.0) {
		discard;
	}
	float root = sqrt(discr);
	float entry = max((-b - root) / a, 0.0);
	float exit_t = (-b + root) / a;
	float depth = texture(scene_depth, SCREEN_UV).r;
	if (depth > 0.0) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
		vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
		vec4 solid = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
		exit_t = min(exit_t, length(solid.xyz / solid.w));
	}
	float step_len = (exit_t - entry) / 5.0;
	if (step_len <= 0.0) {
		discard;
	}
	float density = 0.0;
	for (int i = 0; i < 5; i++) {
		float t = entry + (float(i) + 0.5) * step_len;
		vec3 local_p = p + t * d;
		vec3 w = eye + ray * t;
		vec2 uv = w.xz * 0.023 + vec2(w.y * 0.035 + seed, TIME * 0.007);
		float cloud = texture(noise, uv).r * 0.72 + texture(noise, uv * 2.1 - TIME * 0.003).r * 0.28;
		float edge = 1.0 - dot(local_p, local_p);
		density += smoothstep(0.08, 0.62, edge + (cloud - 0.58) * 0.55) * (0.43 - local_p.y * 0.17);
	}
	ALBEDO = col;
	ALPHA = min(0.76, 1.0 - exp(-density * step_len * 0.095));
}
