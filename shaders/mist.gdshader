// Integrate a soft density profile through each fixed pocket of valley mist.
// All distances are relative to the bank, even on long stages far from the origin.
shader_type spatial;
render_mode unshaded, fog_disabled, cull_front, depth_test_disabled, depth_draw_never;

uniform sampler2D scene_depth : hint_depth_texture, filter_nearest;
uniform vec3 col : source_color = vec3(0.83, 0.85, 0.86);
uniform vec3 radius = vec3(25.0, 6.0, 25.0);
uniform bool road_mist = false;
uniform float seed = 0.0;
varying vec3 local_point;
varying flat vec3 local_eye;

void vertex() {
	local_point = VERTEX;
	local_eye = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
}

// The integral of (1 - r²)² along the visible part of the ray. Both
// density and its slope reach zero at the boundary, including at the ground.
float pocket(vec3 eye, vec3 ray, float limit, vec3 offset, vec3 size) {
	vec3 p = (eye - offset) / size;
	vec3 d = ray / size;
	float inv_speed = inversesqrt(dot(d, d));
	vec3 axis = d * inv_speed;
	float mid = -dot(p, axis);
	vec3 closest = p + axis * mid;
	float h2 = max(0.0, 1.0 - dot(closest, closest));
	float h = sqrt(h2);
	vec2 ends = clamp(vec2(-mid, limit / inv_speed - mid), -h, h);
	vec2 sq = ends * ends;
	vec2 integral = ends * (h2 * h2 + sq * (0.2 * sq - 0.66666667 * h2));
	return (integral.y - integral.x) * inv_speed;
}

void fragment() {
	vec3 direction = normalize(local_point - local_eye);
	float limit = length(local_point - local_eye);
	float depth = texture(scene_depth, SCREEN_UV).r;
	if (depth > 0.0) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
		vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
		vec4 solid = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
		limit = min(limit, length(solid.xyz / solid.w));
	}
	// A broad low layer with uneven wisps above it. Mirror the layout per valley.
	vec3 scale = vec3(seed < 0.5 ? -1.0 : 1.0, 1.0, fract(seed * 7.0) < 0.5 ? -1.0 : 1.0) / radius;
	vec3 eye = local_eye * scale;
	vec3 ray = direction * scale;
	float opacity;
	if (road_mist) {
		// One broad profile per road section keeps the overlapping layers cheap.
		opacity = pocket(eye, ray, limit, vec3(0.0), vec3(1.0)) * 0.008;
	} else {
		float fog = pocket(eye, ray, limit, vec3(0.0, -0.32, 0.0), vec3(1.0, 0.62, 0.98));
		fog += 0.66 * pocket(eye, ray, limit, vec3(-0.32, -0.04, 0.15), vec3(0.65, 0.56, 0.62));
		fog += 0.55 * pocket(eye, ray, limit, vec3(0.28, 0.04, -0.23), vec3(0.56, 0.47 + seed * 0.22, 0.68));
		fog += 0.48 * pocket(eye, ray, limit, vec3(0.34, -0.17, 0.43), vec3(0.62, 0.46, 0.51));
		fog += 0.35 * pocket(eye, ray, limit, vec3(-0.49, -0.21, -0.46), vec3(0.46, 0.36, 0.51));
		opacity = fog * 0.039;
	}
	ALBEDO = col;
	ALPHA = (1.0 - exp(-opacity)) * (1.0 - smoothstep(205.0, 259.0, length(local_eye)));
}
