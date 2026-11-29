// Lab: a stage card with a torn, deckled paper edge: the outline is cut from noise, a pale fibre rim shows along the tear,
// and the sheet casts a soft shadow. Idea from sparx1981/Skills (3d-paper-material).
shader_type canvas_item;
uniform sampler2D art : filter_linear;
uniform vec2 size = vec2(400.0, 260.0);
uniform vec3 paper : source_color = vec3(0.96, 0.92, 0.82);
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h21(i), h21(i+vec2(1,0)), f.x), mix(h21(i+vec2(0,1)), h21(i+vec2(1,1)), f.x), f.y); }
float fbm(vec2 p) { return 0.5*vn(p) + 0.25*vn(p*2.1+3.7) + 0.125*vn(p*4.3+9.1) + 0.0625*vn(p*8.7); }
void fragment() {
	vec2 px = UV * size;
	// distance inside the rectangle (positive inside), with a torn edge on the left and bottom, a cut edge on top and right
	float dl = px.x;
	float db = size.y - px.y;
	float dt = px.y;
	float dr = size.x - px.x;
	float tear_l = (fbm(vec2(px.y * 0.045, 1.0)) - 0.5) * 22.0 + (vn(vec2(px.y * 0.4, 5.0)) - 0.5) * 5.0;
	float tear_b = (fbm(vec2(px.x * 0.04, 9.0)) - 0.5) * 24.0 + (vn(vec2(px.x * 0.35, 2.0)) - 0.5) * 5.0;
	float inside = min(min(dl - 14.0 - tear_l, db - 14.0 - tear_b), min(dt - 6.0, dr - 6.0));
	float fray = (vn(px * 0.9) - 0.5) * 3.0;
	float edge = inside + fray;
	float a = smoothstep(0.0, 1.5, edge);
	if (edge < -9.0) { COLOR = vec4(0.0); }
	else {
		vec3 img = texture(art, UV).rgb;
		// a pale fibre rim along the tears where the paper's core shows
		float rim = 1.0 - smoothstep(0.0, 9.0, edge);
		vec3 col = mix(img, paper * (0.93 + 0.07 * vn(px * 1.7)), clamp(rim * 1.1, 0.0, 1.0));
		// printed margin: the picture stops a little short of the edge
		col = mix(col, paper, 1.0 - smoothstep(10.0, 13.0, edge));
		col *= 0.94 + 0.08 * fbm(px * 0.6);
		float shade = 1.0 - 0.35 * smoothstep(40.0, 0.0, px.y) * 0.0;
		COLOR = vec4(col * shade, a);
	}
}
