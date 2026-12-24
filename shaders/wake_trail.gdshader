// A wake built from the car's recorded path through the water. Each trail point (x, z, age) sheds a ring that widens and
// fades with age, so the wake bends with the turn. Drawn as a translucent sheet just above the water.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 trail[28];
uniform int laid = 0;   // how many of them are in use
uniform vec3 foam : source_color = vec3(0.93, 0.97, 1.0);
uniform sampler2D foam_tex : filter_linear_mipmap, repeat_enable;   // baked bubbles and streaks (tools/blender/make_fx.py)
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float H(vec2 p) {
	float h = 0.0;
	for (int i = 0; i < laid; i++) {
		float age = trail[i].z;
		float d = distance(p, trail[i].xy);
		float r = 1.1 + age * 0.95;
		float w = 0.9 + age * 0.3;
		h += exp(-pow((d - r) / w, 2.0)) * 0.06 * exp(-age * 0.5) * (0.7 + 0.3 * sin((d - r) * 2.4));
		h += exp(-pow(d / 0.8, 2.0)) * 0.05 * exp(-age * 1.3);
	}
	return h;
}
void fragment() {
	float h = abs(H(wp.xz));
	float f1 = texture(foam_tex, wp.xz * 0.21).r;
	float f2 = texture(foam_tex, wp.xz * 0.53 + vec2(0.37, 0.19)).r;
	float f = f1 * 0.6 + f2 * 0.4;
	float body = clamp(h * 9.0, 0.0, 1.0);
	// Bubbly foam breaks the smooth ring up: dense in the thick of the wake, ragged at its edges.
	float flecks = f * (0.55 + 0.9 * body);
	float rim = fwidth(flecks) + 0.05;
	float a = body * smoothstep(0.40 - rim, 0.40 + rim, flecks) * 0.80 + body * 0.14;   // cut-out flecks, like the foam on the bank
	ALBEDO = mix(foam * 0.9, foam, f2);
	ALPHA = clamp(a, 0.0, 0.72);
}
