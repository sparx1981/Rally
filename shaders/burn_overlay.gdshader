// A burning-paper reveal: the old screen (a) burns away from the bottom-left, with a glowing ember edge and a scorched
// rim, uncovering whatever is underneath. Idea from the paper-cinder-transition skill.
shader_type canvas_item;
uniform sampler2D a : filter_linear;
uniform float progress = 0.0;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h21(i), h21(i+vec2(1,0)), f.x), mix(h21(i+vec2(0,1)), h21(i+vec2(1,1)), f.x), f.y); }
float fbm(vec2 p) { return 0.5*vn(p) + 0.25*vn(p*2.1+3.7) + 0.125*vn(p*4.3+9.1) + 0.0625*vn(p*8.7); }
void fragment() {
	vec2 uv = UV;
	float n = fbm(uv * vec2(5.0, 3.0));
	float sweep = uv.x * 0.55 + (1.0 - uv.y) * 0.45;
	float d = n * 0.55 + sweep * 0.45 - (progress * 1.3 - 0.14);   // > 0 still paper
	if (d <= 0.0) { COLOR = vec4(0.0); }
	else {
		vec3 col = texture(a, uv).rgb;
		float charr = 1.0 - smoothstep(0.0, 0.05, d);
		float ember = 1.0 - smoothstep(0.0, 0.018, d);
		col = mix(col, vec3(0.10, 0.06, 0.04), charr * 0.9);
		col = mix(col, mix(vec3(1.0, 0.45, 0.08), vec3(1.0, 0.92, 0.55), pow(ember, 2.0)), ember);
		col += vec3(1.0, 0.5, 0.15) * (1.0 - smoothstep(0.0, 0.14, d)) * 0.18;
		COLOR = vec4(col, 1.0);
	}
}
