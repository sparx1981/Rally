// A wake built from the car's recorded path through the water. Each trail point (x, z, age) sheds a ring that widens and
// fades with age, so the wake bends with the turn. Drawn as a translucent sheet just above the water.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 trail[28];
uniform vec3 foam : source_color = vec3(0.93, 0.97, 1.0);
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float H(vec2 p) {
	float h = 0.0;
	for (int i = 0; i < 28; i++) {
		float age = trail[i].z;
		if (age > 6.0) continue;
		float d = distance(p, trail[i].xy);
		float r = 1.1 + age * 0.95;
		float w = 0.9 + age * 0.3;
		h += exp(-pow((d - r) / w, 2.0)) * 0.05 * exp(-age * 0.5) * (0.7 + 0.3 * sin((d - r) * 2.4));
		h += exp(-pow(d / 0.8, 2.0)) * 0.05 * exp(-age * 1.3);
	}
	return h;
}
void fragment() {
	float a = clamp(abs(H(wp.xz)) * 9.0, 0.0, 0.55);
	ALBEDO = foam;
	ALPHA = a;
}
