// Car windows seen close to (photo mode and the car choice page): vehicle_glass with the reflections cut from paper. Crisp slanted bands
// slide across the panes as you move, and the glass thickens towards grazing angles.
shader_type spatial;
render_mode cull_back;

uniform vec3 horizon : source_color = vec3(0.86, 0.85, 0.82);
uniform vec3 zenith : source_color = vec3(0.45, 0.62, 0.80);

varying vec3 obj_p;
varying vec3 obj_n;

void vertex() {
	obj_p = VERTEX;
	obj_n = NORMAL;
}

float band(float x, float from, float to) {
	float w = max(fwidth(x), 0.0005);
	return smoothstep(from - w, from + w, x) * (1.0 - smoothstep(to - w, to + w, x));
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float edge = pow(1.0 - clamp(dot(n, normalize(VIEW)), 0.0, 1.0), 2.0);
	vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz;
	float up = smoothstep(-0.20, 0.65, r.y);
	vec3 col = mix(vec3(0.09, 0.14, 0.17), vec3(0.50, 0.62, 0.67), up);
	vec3 light_in = mix(horizon, zenith, up) * smoothstep(-0.3, 0.12, r.y);
	// Across the pane, whichever way it faces, and moved along by the direction of the reflection.
	float across = mix(obj_p.x, -obj_p.z, step(0.6, abs(obj_n.x))) + obj_p.y * 0.62 + (r.x + r.z) * 0.42;
	float x = fract(across / 1.25) * 1.25;
	float sheen = band(x, 0.30, 0.52) * 0.17 + band(x, 0.56, 0.60) * 0.15 + band(x, 0.98, 1.05) * 0.09;
	sheen *= 0.45 + 0.55 * up;
	ALBEDO = col;
	EMISSION = light_in * (0.06 + edge * 0.28 + sheen);
	ROUGHNESS = 0.16;
	SPECULAR = 0.45;
	ALPHA = clamp(0.33 + 0.40 * edge + up * 0.08 + sheen * 0.8, 0.0, 0.95);
}
