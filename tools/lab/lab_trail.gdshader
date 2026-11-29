// Lab: a wake built from the boat's recorded path. Each trail point (x, z, age) sheds a ring that widens and fades with age,
// so the wake bends with the turn instead of staying a straight V behind the car.
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec4 trail[32];
uniform vec3 deep : source_color = vec3(0.16, 0.30, 0.36);
uniform vec3 horizon : source_color = vec3(0.95, 0.82, 0.68);
uniform vec3 zenith : source_color = vec3(0.50, 0.62, 0.78);
varying vec3 wp;
float H(vec2 p) {
	float h = 0.0;
	for (int i = 0; i < 32; i++) {
		float age = trail[i].z;
		if (age > 8.0) continue;
		float d = distance(p, trail[i].xy);
		float r = 1.6 + age * 1.5;
		float w = 1.5 + age * 0.35;
		h += exp(-pow((d - r) / w, 2.0)) * 0.05 * exp(-age * 0.45) * (0.7 + 0.3 * sin((d - r) * 2.4));
		h += exp(-pow(d / 0.9, 2.0)) * 0.04 * exp(-age * 1.2);
	}
	return h;
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz; float e = 0.05;
	vec3 n = normalize(vec3(H(p - vec2(e, 0.0)) - H(p + vec2(e, 0.0)), 2.0 * e, H(p - vec2(0.0, e)) - H(p + vec2(0.0, e))));
	vec3 nv = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 R = reflect(normalize(VERTEX), nv);
	float ry = clamp(dot(R, up), 0.0, 1.0);
	vec3 sky = mix(horizon, zenith, pow(ry, 0.6));
	float fres = pow(1.0 - clamp(dot(-normalize(VERTEX), nv), 0.0, 1.0), 3.0);
	vec3 col = mix(deep, sky, clamp(0.25 + fres * 0.9, 0.0, 1.0));
	col += clamp(abs(H(p)) * 10.0, 0.0, 1.0) * 0.28;
	ALBEDO = col;
}
