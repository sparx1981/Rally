// The printed ground sheet: pale, low-saturation washes in 3 tones, a fibre tooth, drifting
// cloud shadows tinted with the world's leak colour. Same paper lighting as the cards.
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform vec3 leak : source_color = vec3(0.627, 0.376, 0.172);
uniform float wrap = 0.3;
uniform vec3 g0 : source_color = vec3(0.86, 0.84, 0.68);
uniform vec3 g1 : source_color = vec3(0.81, 0.79, 0.6);
uniform vec3 g2 : source_color = vec3(0.9, 0.86, 0.72);
uniform vec3 verge_grass : source_color = vec3(0.42, 0.51, 0.27);
uniform float verge_grass_amount = 0.0;
uniform sampler2D noise : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D fibre : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float fibre_amount = 0.09;
uniform sampler2D surf_tex : hint_default_white, filter_linear_mipmap, repeat_enable;   // baked detail atlas (tools/blender/make_textures.py): R dirt, G sand, B rock, A bark
uniform float surf_amount = 0.0;   // 0 = off (Low)
uniform float cloud_amount = 0.18;
uniform sampler2D cloud_tex : filter_linear_mipmap, repeat_enable;   // baked soft cloud map (tools/blender/make_fx.py)
uniform int chapter_style = 0;
uniform vec3 chapter_first = vec3(1.0);
uniform vec3 chapter_middle = vec3(1.0);
uniform vec3 chapter_last = vec3(1.0);
// Coast: steep faces print as layered rock, and a sand band runs along the waterline.
uniform float rock_amount = 0.0;
uniform vec3 rock : source_color = vec3(0.78, 0.74, 0.66);
uniform float sea_y = -10000.0;
uniform vec3 sand : source_color = vec3(0.9, 0.84, 0.68);

#include "res://shaders/track_depth.gdshaderinc"
#include "res://shaders/variation.gdshaderinc"
uniform float variation = 1.0;   // 0 = off (Low); breaks up repeating grain and flat tone

uniform float winter = 0.0;
uniform sampler2D relief_tex : hint_default_white, filter_linear_mipmap, repeat_enable;   // baked relief (tools/blender/make_relief.py): RG normal, B cavity, A height; dirt or sand
uniform float relief_k = 0.0;
uniform float relief = 0.0;        // plough lines in fields and layered ledges on rock faces
uniform float plough = 0.0;        // 1 on farmland stages
uniform float ripples = 0.0;       // sand: wind ripples that catch the light, strongest on the lee side of a rise
uniform vec2 wind_dir = vec2(0.8, 0.6);
varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = wpos.xz;
	float n1 = texture(noise, p * 0.0045).r;
	float n2 = texture(noise, p * 0.011 + vec2(0.3, 0.7)).r;
	// Stepped, hand-cut looking washes instead of smooth gradients.
	float a = smoothstep(0.52, 0.56, n1);
	float b = smoothstep(0.58, 0.62, n2);
	vec3 c = mix(g0, g1, a);
	c = mix(c, g2, b * (1.0 - a * 0.5));
	// Thin darker cut line at each wash edge.
	float edge = (smoothstep(0.5, 0.52, n1) - smoothstep(0.52, 0.56, n1)) + (smoothstep(0.56, 0.58, n2) - smoothstep(0.58, 0.62, n2));
	c *= 1.0 - clamp(edge, 0.0, 1.0) * 0.08;
	if (fibre_amount > 0.0) {
		float f = var_fibre(fibre, noise, p, variation);
		c *= 1.0 + (f - 0.5) * fibre_amount * 2.0;
	}
	c = var_tone(c, noise, p, variation);
	if (surf_amount > 0.0) {
		// Baked print: soil clumps and pebbles, or sand grain and ripple on the dune stages, faded out with distance.
		float sd = length(wpos - (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
		vec4 g1t = texture(surf_tex, p * 0.21);
		vec4 g2t = texture(surf_tex, p * 0.057 + vec2(0.41, 0.23));
		float sand_k = step(0.5, ripples);
		float d = (mix(g1t.r, g1t.g, sand_k) - 0.5) * 0.8 + (mix(g2t.r, g2t.g, sand_k) - 0.5) * 0.3;
		c *= 1.0 + d * 0.42 * surf_amount * (1.0 - smoothstep(90.0, 260.0, sd));
	}
	// Stacked card contours: every 2.5 m of altitude is a new sheet, a step lighter, with a thin cut edge.
	float lay = wpos.y / 2.5;
	float fl = fract(lay);
	c *= 1.0 + (mod(floor(lay), 2.0) * 0.035);
	c *= 1.0 - (1.0 - smoothstep(0.0, 0.05, fl)) * 0.14;
	float stone_grain = 0.5;
	float face_weight = max(COLOR.b, 1.0 - smoothstep(0.50, 0.86, wnrm.y));
	if (rock_amount > 0.0) {
		float steep = 1.0 - smoothstep(0.5, 0.72, wnrm.y);
		float strata = 1.0 + (mod(floor(wpos.y / 1.2), 3.0) - 1.0) * 0.06;
		if (face_weight > 0.01) {
			// World-space projection keeps bedding at metre scale on vertical cuts.
			vec3 weights = pow(abs(wnrm), vec3(4.0));
			weights /= max(dot(weights, vec3(1.0)), 0.001);
			vec3 q = wpos * 0.24;
			stone_grain = texture(noise, q.xy).r;
			if (surf_amount > 0.0) {
				stone_grain = dot(weights, vec3(texture(surf_tex, q.zy).b,
					texture(surf_tex, q.xz).b, texture(surf_tex, q.xy).b));
			}
			float bed = fract(wpos.y * 0.84 + 0.19 * stone_grain + 0.12 * sin(dot(p, vec2(0.23,0.13))));
			float tone = (0.81 + 0.38 * stone_grain) * (0.79 + 0.21 * smoothstep(0.0, 0.09, bed));
			c = mix(c, rock * strata * tone, face_weight * max(rock_amount, 0.82));
		}
		float shore = 1.0 - smoothstep(sea_y + 1.2, sea_y + 2.2, wpos.y);
		c = mix(c, sand, shore * (1.0 - steep * 0.7));
	}
	if (chapter_style > 0) {
		float middle = smoothstep(0.30, 0.37, COLOR.r);
		float last = smoothstep(0.63, 0.72, COLOR.r);
		if (chapter_style == 1) {
			c *= mix(mix(chapter_first, chapter_middle, middle), chapter_last, last);
		} else {
			last = smoothstep(0.65, 0.72, COLOR.r);
			float steep = 1.0 - smoothstep(0.43, 0.86, wnrm.y);
			vec3 scree = c * vec3(1.06, 0.90, 0.76);
			vec3 cut = mix(c * vec3(0.70, 0.73, 0.86), c * vec3(0.44, 0.49, 0.66), steep * 0.68);
			float seam = smoothstep(0.24, 0.34, fract(wpos.y * 0.44)) * steep;
			vec3 bands = mix(c * vec3(1.16, 1.12, 1.04), c * vec3(1.33, 1.27, 1.17), seam * 0.53);
			c = mix(mix(scree, cut, middle), bands, last);
		}
	}
	// Slow cloud shadows.
	float cl = texture(cloud_tex, p * 0.0022 + vec2(TIME * 0.0035, TIME * 0.002)).r;
	float cl2 = texture(cloud_tex, p * 0.0051 + vec2(0.37 - TIME * 0.002, 0.11 + TIME * 0.0012)).r;
	float cs = smoothstep(0.30, 0.85, cl * 0.75 + cl2 * 0.25) * cloud_amount * 1.45;
	c = mix(c, c * leak * 1.3, cs);
	if (winter > 0.0) {
		float flat_ground = smoothstep(0.55, 0.88, wnrm.y);
		c = mix(c, vec3(0.80, 0.85, 0.94), winter * (0.55 + 0.4 * flat_ground));
	}
	if (COLOR.g > 0.75 && COLOR.b < 0.25) {
		// Shoulder draw surface shares the ground palette and wash. Only the first strip collects road grit.
		float ragged = UV.x + (texture(noise, p * 0.61).r - 0.5) * 0.55;
		float near_road = 1.0 - smoothstep(0.025, 0.43, ragged);
		float grain = texture(noise, p * 4.5).r;
		c *= 1.0 + near_road * (grain * 0.22 - 0.14);
		if (verge_grass_amount > 0.0) {
			float grass = verge_growth(noise, p) * verge_grass_amount * (1.0 - winter);
			c = mix(c, verge_grass, grass * (1.0 - smoothstep(0.22, 0.92, ragged)));
		}
	}
	vec3 nv = NORMAL;
	if (relief > 0.0) {
		vec3 cam_w = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		float dist_c = length(wpos - cam_w);
		vec3 wn0 = normalize((INV_VIEW_MATRIX * vec4(nv, 0.0)).xyz);
		vec3 tl = vec3(0.0);
		if (plough > 0.5 && wnrm.y > 0.93) {
			// Fields: patches of the ground sheet are ploughed in straight furrows, each field its own direction.
			float field = smoothstep(0.50, 0.56, texture(noise, p * 0.012).r) * smoothstep(0.28, 0.45, texture(noise, p * 0.004 + 3.3).r);
			float ang = floor(texture(noise, p * 0.0028 + 5.1).r * 6.0) * 0.52 + 0.3;
			vec2 dr = vec2(cos(ang), sin(ang));
			float ph = dot(p, dr) * 3.6;
			float furrow = 0.5 + 0.5 * cos(ph);
			float fk = field * (1.0 - smoothstep(30.0, 110.0, dist_c));
			c *= 1.0 - 0.20 * (1.0 - furrow) * fk;
			c = mix(c, c * vec3(1.06, 0.97, 0.88), fk * furrow * 0.5);
			tl += vec3(dr.x, 0.0, dr.y) * -sin(ph) * 0.55 * fk;
		}
		float rock_face = (rock_amount > 0.0 || chapter_style == 2) ? 1.0 - smoothstep(0.55, 0.82, wnrm.y) : 0.0;
		if (rock_face > 0.0) {
			// Rock strata: horizontal beds weather into ledges, so each bed's top face turns up to the sky and its lip stands out.
			float bed = wpos.y * 1.35 + (texture(noise, p * 0.05).r - 0.5) * 1.8;
			float ledge = fract(bed);
			float step_prof = smoothstep(0.0, 0.16, ledge) - smoothstep(0.84, 1.0, ledge);
			float lip = smoothstep(0.0, 0.05, ledge) * (1.0 - smoothstep(0.05, 0.14, ledge));
			c *= 1.0 - 0.18 * (1.0 - step_prof) * rock_face - 0.0;
			c *= 1.0 + 0.10 * lip * rock_face;
			tl += vec3(0.0, (0.5 - ledge) * 0.9, 0.0) * rock_face * (1.0 - smoothstep(60.0, 200.0, dist_c));
		}
		wn0 = normalize(wn0 + tl * relief);
		nv = normalize((VIEW_MATRIX * vec4(wn0, 0.0)).xyz);
	}
	if (relief_k > 0.0) {
		// Lit soil clumps, stones or sand ripple from the baked map, on ground that is close and not too steep.
		float flat_k = smoothstep(0.68, 0.9, wnrm.y) * (1.0 - smoothstep(25.0, 100.0, length(wpos - (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz)));
		if (flat_k > 0.0) {
			vec4 rl = texture(relief_tex, p * 0.21);
			vec3 wnb = normalize((INV_VIEW_MATRIX * vec4(nv, 0.0)).xyz);
			wnb = normalize(wnb + vec3(rl.r - 0.5, 0.0, rl.g - 0.5) * 2.0 * relief_k * flat_k);
			nv = normalize((VIEW_MATRIX * vec4(wnb, 0.0)).xyz);
			c *= 1.0 + (rl.b - 0.5) * 0.9 * flat_k;
		}
	}
	if (ripples > 0.0) {
		vec2 wd = normalize(wind_dir);
		vec2 across = vec2(-wd.y, wd.x);
		float warp = (texture(noise, p * 0.02).r - 0.5) * 9.0;
		float ph = dot(p, wd) * 5.5 + warp + sin(dot(p, across) * 0.35) * 1.6;
		float slope = 1.0 - smoothstep(0.25, 0.7, wnrm.y);
		float amp = ripples * (1.0 - slope * 0.8) * (1.0 - smoothstep(60.0, 160.0, length(wpos - (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz)));
		float d = cos(ph) * amp * 0.16;
		vec3 wn = normalize((INV_VIEW_MATRIX * vec4(nv, 0.0)).xyz);
		wn = normalize(wn + vec3(wd.x, 0.0, wd.y) * d);
		nv = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
		c *= 1.0 + 0.05 * sin(ph) * amp;
	}
	track_shade(wpos.xz, c, nv, VIEW_MATRIX, INV_VIEW_MATRIX);
	NORMAL = nv;
	ALBEDO = c;
	ROUGHNESS = mix(1.0, 0.67 + 0.29 * stone_grain, face_weight);
	SPECULAR = 0.0;
	if (winter > 0.5 && variation > 0.0) {
		vec3 cam_g = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		EMISSION += vec3(1.0, 0.97, 0.92) * snow_glint(p, length(wpos - cam_g), TIME) * 0.55 * smoothstep(0.5, 0.9, wnrm.y);
	}
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float front = clamp((nl + wrap) / (1.0 + wrap), 0.0, 1.0);
	if (LIGHT_IS_DIRECTIONAL) {
		vec3 shadowed = mix(leak, vec3(1.0), ATTENUATION);
		DIFFUSE_LIGHT += front * LIGHT_COLOR * shadowed / PI;
	} else {
		// Headlights and lamps: plain wrap-lit falloff (their cone and shadow are in ATTENUATION).
		DIFFUSE_LIGHT += front * LIGHT_COLOR * ATTENUATION / PI;
	}
}
