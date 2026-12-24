// Streams, fords and rivers: clear shallows over the gravel, printed in flat layers like cut paper, with a torn white
// edge wherever the land comes up through the water. The mesh carries the real depth, so the edge follows the ground.
// UV.x = place across the channel (-1 bank to 1 bank), UV.y = depth in metres, UV2.x = half the channel's width.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, blend_mix;
#include "res://shaders/water_rings.gdshaderinc"

uniform vec3 deep = vec3(0.12, 0.27, 0.35);   // colours as they land on screen, not lifted
uniform vec3 mid = vec3(0.24, 0.45, 0.50);
uniform vec3 shallow = vec3(0.45, 0.64, 0.64);
uniform vec3 foam = vec3(0.90, 0.93, 0.90);
uniform float rain_k = 0.0;
uniform float rich = 0.0;                      // 1 = High and Ultra: light rippling over the bed
varying vec2 sheet;

float paper_noise(vec2 q) {
	vec2 c = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(c), h21(c + vec2(1.0, 0.0)), f.x), mix(h21(c + vec2(0.0, 1.0)), h21(c + vec2(1.0, 1.0)), f.x), f.y);
}

varying vec3 across_view;
varying vec3 downstream_view;

void vertex() {
	sheet = VERTEX.xz;
	across_view = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	downstream_view = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}

void fragment() {
	vec2 p = sheet;
	// Metres of water between here and the shore, whether that is a bank or the bed rising to the surface.
	float shore = min((1.0 - abs(UV.x)) * UV2.x, UV.y * 3.2);
	float tear = (paper_noise(p * 1.3) - 0.5) * 0.34 + (paper_noise(p * 4.1 + 7.0) - 0.5) * 0.16;
	float s = shore + tear;
	float soft = fwidth(s) + 0.012;
	float inside = smoothstep(0.0, soft, s - 0.05);
	float lap = 0.06 * sin(TIME * 1.1 + p.y * 0.6);

	// Three flat layers of paper, each with its own cut line.
	float cut_mid = smoothstep(0.0, soft, s - 0.95 - lap * 0.5);
	float cut_deep = smoothstep(0.0, soft * 1.5, min(shore, UV.y * 1.9) + tear * 2.0 - 1.35);
	vec3 col = mix(mix(shallow, mid, cut_mid), deep, cut_deep);
	float a = mix(mix(0.56, 0.76, cut_mid), 0.95, cut_deep);

	// Slips of pale paper carried by the current. Fade them with their screen size, so distant water stays calm.
	vec2 g = vec2(p.x * 1.25, (p.y - TIME * 1.6) * 0.42);
	g.y += h21(vec2(floor(g.x), 3.0)) * 7.0;
	vec2 cell = floor(g);
	vec2 f = fract(g) - 0.5;
	float bend = 0.16 * sin(f.y * 6.0 + h21(cell + 5.0) * 6.0);
	float lens = 0.10 * (1.0 - 4.0 * f.y * f.y);
	float slip = step(0.62, h21(cell)) * (1.0 - smoothstep(lens * 0.6, lens, abs(f.x - bend)));
	slip *= smoothstep(0.35, 0.75, shore) * (1.0 - smoothstep(0.25, 0.9, fwidth(g.x))) * step(0.0, lens);

	float ripple = p.y * 5.2 - TIME * 3.4 + 1.8 * sin(p.x * 1.6 - p.y * 0.4);
	float swell = p.y * 1.7 - TIME * 1.4 + 1.4 * sin(p.x * 0.72);
	float detail = 1.0 - smoothstep(0.15, 1.2, fwidth(ripple));
	NORMAL = normalize(NORMAL + downstream_view * (cos(swell) * 0.05 + cos(ripple) * 0.045 * detail) + across_view * 0.036 * sin(p.x * 1.3 + swell));
	float rings = rain_k > 0.0 ? rain_rings(p, rain_k, TIME) : 0.0;

	if (rich > 0.0) {
		// A net of light on the bed, only where the water is thin enough to see it.
		vec2 q = p * 1.5 + vec2(0.0, -TIME * 0.35) + 2.6 * paper_noise(p * 0.55 + vec2(0.0, -TIME * 0.2));
		float net = abs(sin(q.x + 1.3 * sin(q.y * 0.9 + TIME * 0.7))) * abs(sin(q.y * 1.1 + 1.2 * sin(q.x * 1.2 - TIME * 0.5)));
		float light = pow(1.0 - net, 6.0) * (1.0 - 0.55 * cut_mid) * (1.0 - cut_deep) * detail * rich;
		col += light * 0.30;
		a += light * 0.10;
	}
	float sky = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	col = mix(col, vec3(0.57, 0.69, 0.71), sky * 0.42);
	a = mix(a, 0.95, sky * 0.7);

	// The torn edge: a bright strip, its thin shadow on the water, then a broken second line lapping behind it.
	float edge = 1.0 - smoothstep(0.0, soft, s - 0.24 - lap);
	float shade = (1.0 - smoothstep(0.0, 0.16, s - 0.24 - lap)) * (1.0 - edge);
	float gap = smoothstep(0.1, 0.35, sin(p.y * 1.3 + 2.0 * sin(p.x * 0.7)) + 0.35);
	float second = (1.0 - smoothstep(0.03, 0.03 + soft, abs(s - 0.52 - lap * 2.0))) * gap * detail;
	col *= 1.0 - 0.35 * shade;
	float white = max(edge, max(second * 0.75, slip * 0.55));
	ALBEDO = mix(col, foam, white) + vec3(0.9, 0.95, 1.0) * rings * 0.22;
	ALPHA = clamp(mix(a, 0.94, white) + rings * 0.2, 0.0, 1.0) * inside;
	SPECULAR = 0.32;
	ROUGHNESS = 0.40;
}
