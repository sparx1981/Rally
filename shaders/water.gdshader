// Short wind ripples ride on longer downstream swells. Fade the fine pattern
// with its screen footprint to keep distant water stable in chase view.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, blend_mix;

uniform vec4 paper_tint : source_color = vec4(1.0);
uniform vec3 glint_dir = vec3(0.0, 1.0, 0.0);      // world direction towards the sun or moon
uniform vec3 glint_col : source_color = vec3(1.0, 0.92, 0.74);
uniform float glitter = 0.0;
uniform float rain_k = 0.0;
uniform vec3 shallow_col = vec3(-1.0);              // the printed colour of the water's edge: it fades to the bank instead of ending in a cut line                         // 0..1: raindrops pocking the surface                        // 0 off, 1 full: a path of cut-paper sparkles on the sea
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
varying vec2 sheet;
varying vec3 across_view;
varying vec3 downstream_view;

void vertex() {
	sheet = VERTEX.xz;
	across_view = normalize((MODELVIEW_MATRIX * vec4(1., 0., 0., 0.)).xyz);
	downstream_view = normalize((MODELVIEW_MATRIX * vec4(0., 0., 1., 0.)).xyz);
}

void fragment() {
	vec2 p = sheet;
	float swell = p.y * 1.7 - TIME * 1.2 + 1.4 * sin(p.x * 0.72 + p.y * 0.17);
	float ripple = p.y * 5.2 - TIME * 3.2 + 1.8 * sin(p.x * 1.6 - p.y * 0.4);
	float detail = 1.0 - smoothstep(0.15, 1.2, fwidth(ripple));
	float slope = cos(swell) * 0.058 + cos(ripple) * 0.046 * detail;
	NORMAL = normalize(NORMAL + downstream_view * slope + across_view * 0.036 * sin(p.x * 1.3 + swell));
	float ring_w = 0.0;
	if (rain_k > 0.0) {
		// Raindrops: each grid cell takes a drop every second or so, drawn as an expanding ring that fades as it grows.
		for (int layer = 0; layer < 2; layer++) {
			vec2 g = p * (layer == 0 ? 1.3 : 2.1) + vec2(float(layer) * 7.3, 0.0);
			vec2 cell = floor(g);
			vec2 f = fract(g) - 0.5 - (vec2(h21(cell + 3.0), h21(cell + 9.0)) - 0.5) * 0.5;
			float t = fract(TIME * 0.9 + h21(cell));
			float on = step(1.0 - 0.55 * rain_k, h21(cell + 1.0 + floor(TIME * 0.9 + h21(cell))));
			float r = t * 0.42;
			float ring = (1.0 - smoothstep(0.0, 0.035, abs(length(f) - r))) * (1.0 - t) * on;
			ring_w += ring;
		}
		NORMAL = normalize(NORMAL + (downstream_view * 0.5 + across_view * 0.3) * ring_w * 0.35);
	}
	float sky = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float crest = smoothstep(0.85, 0.99, sin(ripple)) * smoothstep(0.2, 0.92, sin(swell)) * detail;
	vec3 base = COLOR.rgb * paper_tint.rgb;
	ALBEDO = mix(base, vec3(0.57, 0.69, 0.71), sky * 0.42) + crest * 0.105 + vec3(0.9, 0.95, 1.0) * ring_w * 0.22;
	if (glitter > 0.0) {
		// Cut-paper sparkles: tiny square flecks scattered over the sea that blink on and off. There are more of them
		// towards the sun (or moon), and a few everywhere so the water is never dead from any camera.
		vec3 Lv = normalize((VIEW_MATRIX * vec4(normalize(glint_dir), 0.0)).xyz);
		vec3 Vv = normalize(VIEW);
		float toward = pow(clamp(dot(normalize(Lv.xz + vec2(0.0001)), -normalize(Vv.xz + vec2(0.0001))), 0.0, 1.0), 3.0);
		vec2 g = p * 1.6;
		vec2 cell = floor(g);
		vec2 f = fract(g);
		float blink = h21(cell + floor(TIME * 1.4 + h21(cell + 3.0) * 6.0));
		float density = 0.09 + 0.34 * toward;
		float on = step(1.0 - density, blink);
		vec2 q = abs(f - vec2(0.3 + 0.4 * h21(cell + 9.0)));
		float tile = step(max(q.x, q.y), 0.14);
		float fleck = on * tile * (0.6 + 0.4 * h21(cell + 5.0));
		ALBEDO += glint_col * fleck * glitter * 1.2;
		EMISSION += glint_col * fleck * glitter * 0.9;
	}
	float sh = shallow_col.x < 0.0 ? 0.0 : 1.0 - smoothstep(0.02, 0.10, distance(COLOR.rgb, shallow_col));
	ALPHA = 1.0 - 0.72 * sh;
	ALBEDO = mix(ALBEDO, vec3(0.86, 0.90, 0.88), sh * 0.30);   // a pale wash where it thins out
	SPECULAR = 0.32;
	ROUGHNESS = 0.40;
}
