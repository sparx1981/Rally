// Lab: a burning-paper transition. Screen A burns away to reveal screen B, with an ember edge, a charred rim and a few
// curling flecks. Idea from sparx1981/Skills (paper-cinder-transition, fire-paper-loader).
shader_type canvas_item;
uniform sampler2D a : filter_linear;
uniform sampler2D b : filter_linear;
uniform float progress = 0.5;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h21(i), h21(i+vec2(1,0)), f.x), mix(h21(i+vec2(0,1)), h21(i+vec2(1,1)), f.x), f.y); }
float fbm(vec2 p) { return 0.5*vn(p) + 0.25*vn(p*2.1+3.7) + 0.125*vn(p*4.3+9.1) + 0.0625*vn(p*8.7); }
void fragment() {
	vec2 uv = UV;
	float n = fbm(uv * vec2(5.0, 3.0));
	// the fire starts at the bottom-left and sweeps across
	float sweep = (uv.x * 0.55 + (1.0 - uv.y) * 0.45);
	float field = n * 0.55 + sweep * 0.45;
	float p = progress * 1.25 - 0.12;
	float d = field - p;                      // > 0 still paper, < 0 burnt away
	vec3 ca = texture(a, uv).rgb;
	vec3 cb = texture(b, uv).rgb;
	vec3 col = cb;
	if (d > 0.0) {
		col = ca;
		float char_w = 0.05;
		float ember_w = 0.018;
		float char = 1.0 - smoothstep(0.0, char_w, d);
		float ember = 1.0 - smoothstep(0.0, ember_w, d);
		col = mix(col, vec3(0.10, 0.06, 0.04), char * 0.9);                   // scorched edge
		vec3 glow = mix(vec3(1.0, 0.45, 0.08), vec3(1.0, 0.92, 0.55), pow(ember, 2.0));
		col = mix(col, glow, ember);                                         // glowing ember line
		col += vec3(1.0, 0.5, 0.15) * (1.0 - smoothstep(0.0, 0.14, d)) * 0.18; // heat bloom on the paper
	} else {
		// a faint shadow of ash and light on the revealed screen right behind the front
		col *= 1.0 - 0.35 * (1.0 - smoothstep(0.0, -0.06, d));
	}
	COLOR = vec4(col, 1.0);
}
