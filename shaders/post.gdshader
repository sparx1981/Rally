// One post pass (papercraft skill look.md 6-7): a tilt-shift macro-lens blur band driven by screen
// height, then a mild grade: white-balance tint, contrast, saturation, a hue-masked pull on
// video-game yellow-greens, shadow lift toward the world's tint, a warm vignette and light grain.
shader_type canvas_item;

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform int taps = 12;
uniform float focus_y = 0.56;
uniform float band = 0.36;
uniform float ramp = 0.3;
uniform float max_blur_px = 9.0;
uniform float near_gain = 1.5;
uniform vec4 car_window = vec4(0.0);   // the player's car on screen: centre, half size. It stays sharp wherever it sits (zero size = off)
uniform float car_sharpen = 0.0;       // 0..1: the light sharpening below, on the car alone
uniform float exposure = 1.0;
uniform float contrast = 1.1;
uniform float saturation = 0.97;
uniform vec3 tint = vec3(1.03, 0.985, 0.97);
uniform float green_pull = 0.3;
uniform vec3 shadow_tint : source_color = vec3(0.23, 0.13, 0.05);
uniform float vignette = 0.08;
uniform vec3 vig_color : source_color = vec3(0.23, 0.13, 0.05);
uniform float grain = 0.01;
uniform float shimmer = 0.0;       // 0..1: heat haze behind the exhaust
uniform vec2 shimmer_pos = vec2(0.5, 0.7);
uniform float disc_r = 0.033;          // radius of the wobble over a wheel (fraction of screen height)
uniform float disc_heat = 0.0;       // 0..1: hot brake discs after hard braking
uniform vec2 disc_a = vec2(-1.0);    // screen positions of the four wheels (negative = off)
uniform vec2 disc_b = vec2(-1.0);
uniform vec2 disc_c = vec2(-1.0);
uniform vec2 disc_d = vec2(-1.0);
uniform float road_haze = 0.0;     // 0..1: heat shimmer along the distant road on a hot day
uniform float haze_y = 0.45;       // screen height of the horizon
uniform float highlight_roll = 0.0;   // 0..1: rolls everything above ~75% brightness off towards a ceiling, so no sun or haze can blow out
uniform float glare = 0.0;        // 0..1: soft glow round the low sun when it is in view (Ultra)
uniform vec2 glare_uv = vec2(0.5, 0.3);
uniform float sharpen = 0.0;      // 0..1: light unsharp mask, only in the in-focus band (High and above)
uniform float chroma = 0.0;        // 0..1: faint colour fringing toward the screen edges at speed (High and above)
uniform float speed_blur = 0.0;   // 0..1: mild radial blur toward the screen edges (High only)
uniform float bloom = 0.0;          // glow around bright areas (used for the loading art)
uniform float bloom_px = 14.0;
uniform float bloom_cut = 0.72;
uniform int bloom_rings = 3;
uniform int bloom_n = 10;
uniform float bloom_peak = 0.0;   // >0: gameplay glow. Averages the taps and favours the brightest points so broad bright ground does not wash out
// Split-tone grade ("storybook" look): teal-leaning shadows, warm highlights and a cooler sky. All off at 0.
uniform vec3 grade_shadow = vec3(0.10, 0.30, 0.34);
uniform float grade_shadow_amt = 0.0;
uniform vec3 grade_high = vec3(1.08, 0.97, 0.80);
uniform float grade_high_amt = 0.0;
uniform float film = 0.0;               // 0..1: filmic curve (a soft toe and a per-channel shoulder, so bright colour rolls to cream like film)
uniform sampler2D lut_a : filter_linear, repeat_disable;   // colour look: 16x16x16 as a 256x16 strip (see tools/make_luts.py)
uniform sampler2D lut_b : filter_linear, repeat_disable;
uniform float lut_mix = 0.0;            // 0 = look A, 1 = look B (crossfade when the weather or light changes)
uniform float lut_amt = 0.0;            // how much of the look is applied; 0 = off
uniform float grade_sky_cool = 0.0;     // cools the top of the screen (only for views that look at the sky)
uniform float grade_sky_height = 0.42;  // fraction of the screen height the cooling fades out over

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

vec3 lut_apply(sampler2D t, vec3 c) {
	vec3 q = clamp(c, 0.0, 1.0) * 15.0;
	float b0 = floor(q.b);
	float bf = q.b - b0;
	float b1 = min(b0 + 1.0, 15.0);
	float y = (q.g + 0.5) / 16.0;
	vec3 s0 = texture(t, vec2((b0 * 16.0 + q.r + 0.5) / 256.0, y)).rgb;
	vec3 s1 = texture(t, vec2((b1 * 16.0 + q.r + 0.5) / 256.0, y)).rgb;
	return mix(s0, s1, bf);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 suv = uv;
	if (shimmer > 0.0) {
		// A small rising column of heat above and behind the exhaust pipe, not a screen-wide wobble.
		vec2 d = (uv - shimmer_pos) * vec2(1.0, 1.6);
		float colm = exp(-dot(d - vec2(0.0, -0.035), d - vec2(0.0, -0.035)) * 520.0);
		suv.x += sin(uv.y * 160.0 + TIME * 11.0) * 0.0042 * shimmer * colm;
		suv.y += sin(uv.x * 120.0 + TIME * 7.0) * 0.0022 * shimmer * colm;
	}
	if (road_haze > 0.0) {
		float hb = exp(-pow((uv.y - haze_y - 0.025) / 0.045, 2.0));
		suv.x += (sin(uv.y * 260.0 + TIME * 3.2 + uv.x * 22.0) + 0.5 * sin(uv.y * 410.0 - TIME * 2.1)) * 0.0021 * road_haze * hb;
		suv.y += sin(uv.x * 90.0 + TIME * 2.4) * 0.0009 * road_haze * hb;
	}
	if (disc_heat > 0.0) {
		// Heat rising off each hot disc: a small wobble over the wheel, not a screen-wide effect.
		vec2 ds[4] = vec2[4](disc_a, disc_b, disc_c, disc_d);
		for (int i = 0; i < 4; i++) {
			if (ds[i].x < 0.0) { continue; }
			vec2 dd = (uv - ds[i] - vec2(0.0, -0.02)) * vec2(1.0, 1.7);
			float cm = exp(-dot(dd, dd) / (disc_r * disc_r)) * disc_heat;
			suv.x += sin(uv.y * 190.0 + TIME * 12.0 + float(i)) * 0.0022 * cm;
			suv.y += sin(uv.x * 140.0 + TIME * 8.0) * 0.0012 * cm;
		}
	}
	vec3 col = texture(screen, suv).rgb;
	float focus_w = 1.0;
	float on_car = 0.0;
	if (car_window.z > 0.0) {
		vec2 cw = (uv - car_window.xy) / car_window.zw;
		on_car = 1.0 - smoothstep(1.35, 2.2, length(cw * cw));   // a rounded box, soft at the edges
	}
	if (taps > 0) {
		float sy = uv.y - focus_y;
		float a = clamp((abs(sy) - band * 0.5) / ramp, 0.0, 1.0);
		a = a * a * (3.0 - 2.0 * a) * 0.35 + a * 0.65;
		float coc = min(a * (sy > 0.0 ? near_gain : 1.0), 1.0) * max_blur_px * (1.0 - on_car);
		focus_w = 1.0 - clamp(coc / (max_blur_px * 0.35), 0.0, 1.0);
		if (coc > 0.5) {
			vec3 acc = col;
			float wsum = 1.0;
			for (int i = 0; i < 24; i++) {
				if (i >= taps) break;
				float fi = float(i);
				float r = pow((fi + 0.5) / float(taps), 0.75) * coc;
				float ang = fi * 2.39996 + hash(uv * 311.0) * 0.6;
				vec2 o = vec2(cos(ang), sin(ang)) * r * SCREEN_PIXEL_SIZE;
				vec3 s = texture(screen, uv + o).rgb;
				float w = pow(max(r, 0.5), 0.667) * (1.0 + dot(s, vec3(0.3)) * 0.4);
				acc += s * w;
				wsum += w;
			}
			col = acc / wsum;
		}
	}
	float crisp = max(sharpen * focus_w, car_sharpen * on_car);
	if (crisp > 0.0) {
		vec2 px = SCREEN_PIXEL_SIZE;
		vec3 nb = texture(screen, suv + vec2(px.x, 0.0)).rgb + texture(screen, suv - vec2(px.x, 0.0)).rgb
			+ texture(screen, suv + vec2(0.0, px.y)).rgb + texture(screen, suv - vec2(0.0, px.y)).rgb;
		vec3 detail = col - nb * 0.25;
		col += clamp(detail, vec3(-0.08), vec3(0.08)) * crisp * 1.4;
	}
	if (chroma > 0.0) {
		vec2 cd = uv - vec2(0.5);
		float ce = smoothstep(0.25, 0.8, length(cd * vec2(1.0, 1.15)));
		vec2 co = cd * 0.0045 * chroma * ce;
		col.r = mix(col.r, texture(screen, uv + co).r, 0.8);
		col.b = mix(col.b, texture(screen, uv - co).b, 0.8);
	}
	if (speed_blur > 0.01) {
		vec2 dv = uv - vec2(0.5);
		float edge = smoothstep(0.22, 0.75, length(dv * vec2(1.0, 1.15)));
		vec3 acc2 = col;
		for (int k = 1; k <= 4; k++) {
			float kk = float(k) * 0.011 * speed_blur * edge;
			acc2 += texture(screen, uv - dv * kk).rgb;
		}
		col = mix(col, acc2 / 5.0, clamp(edge * speed_blur * 1.2, 0.0, 1.0));
	}
	if (bloom > 0.0) {
		vec3 glow = vec3(0.0);
		float step_a = 6.2832 / float(bloom_n);
		float ec = clamp((max(col.r, max(col.g, col.b)) - bloom_cut) / (1.0 - bloom_cut), 0.0, 1.0);
		for (int ring = 1; ring <= bloom_rings; ring++) {
			float rr = bloom_px * float(ring) * 0.6;
			for (int k = 0; k < bloom_n; k++) {
				float a = float(k) * step_a + float(ring) * 0.4;
				vec3 sm = texture(screen, uv + vec2(cos(a), sin(a)) * rr * SCREEN_PIXEL_SIZE).rgb;
				if (bloom_peak > 0.0) {
					float m = max(sm.r, max(sm.g, sm.b));
					float e = clamp((m - bloom_cut) / (1.0 - bloom_cut), 0.0, 1.0);
					// Only light that is brighter than this pixel spills onto it, so broad bright areas add nothing.
					glow += sm * max(e * e - ec * ec, 0.0) / float(ring);
				} else {
					glow += max(sm - vec3(bloom_cut), vec3(0.0)) / float(ring);
				}
			}
		}
		if (bloom_peak > 0.0) {
			col += glow / (float(bloom_n) * 1.5) * bloom * bloom_peak;
		} else {
			col += glow * bloom * 0.28;
		}
	}
	if (glare > 0.0) {
		// Only where the sun is really visible: the picture at the sun's position must itself be bright (not behind a tree or hill).
		vec3 at_sun = texture(screen, clamp(glare_uv, vec2(0.0), vec2(1.0))).rgb;
		float seen = smoothstep(0.62, 0.9, max(at_sun.r, max(at_sun.g, at_sun.b)));
		vec2 gd = (uv - glare_uv) * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
		float gr = length(gd);
		float halo = exp(-gr * gr * 14.0) * 0.55 + exp(-gr * 3.2) * 0.16;
		col += vec3(1.0, 0.84, 0.58) * halo * glare * seen;
	}
	col *= exposure * tint;
	if (highlight_roll > 0.0) {
		float hi = max(col.r, max(col.g, col.b));
		if (hi > 0.72) {
			float rolled = 0.72 + (1.0 - exp(-(hi - 0.72) * 2.6)) * 0.2;
			col *= mix(1.0, rolled / hi, highlight_roll);
		}
	}
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(l), col, saturation);
	col = (col - 0.42) * contrast + 0.42;
	// Pull saturated yellow-green toward a muted paper green.
	float gm = smoothstep(0.1, 0.3, col.g - col.b) * smoothstep(-0.2, -0.05, col.g - col.r) * green_pull;
	col = mix(col, mix(vec3(l), col, 0.45) * vec3(0.97, 1.0, 1.03), gm);
	col += shadow_tint * 0.03 * (1.0 - smoothstep(0.0, 0.45, l));
	if (grade_shadow_amt > 0.0 || grade_high_amt > 0.0 || grade_sky_cool > 0.0) {
		float lg = dot(col, vec3(0.2126, 0.7152, 0.0722));
		float sw = clamp(1.0 - lg * 2.2, 0.0, 1.0) * grade_shadow_amt;
		float hw = clamp((lg - 0.55) * 2.2, 0.0, 1.0) * grade_high_amt;
		col = col * (1.0 - sw) + grade_shadow * sw * (0.4 + lg);
		col = mix(col, col * grade_high, hw);
		float sk = clamp(1.0 - uv.y / grade_sky_height, 0.0, 1.0) * grade_sky_cool;
		col = mix(col, col * vec3(0.82, 0.95, 1.12), sk);
	}
	if (film > 0.0) {
		// Toe: a little deeper blacks. Shoulder: each channel rolls off on its own, so a very bright warm colour drifts toward cream.
		vec3 toe = col * col * (3.0 - 2.0 * col);
		vec3 c2 = mix(col, toe, 0.35);
		vec3 over = max(c2 - 0.68, vec3(0.0));
		c2 = min(c2, vec3(0.68)) + (1.0 - exp(-over * 3.0)) / 3.0 * 0.95;
		col = mix(col, c2, film);
	}
	if (lut_amt > 0.0) {
		vec3 la = lut_apply(lut_a, col);
		vec3 lb = lut_mix > 0.0 ? lut_apply(lut_b, col) : la;
		col = mix(col, mix(la, lb, lut_mix), lut_amt);
	}
	vec2 d = uv - 0.5;
	float v = smoothstep(0.35, 0.95, length(d * vec2(1.25, 1.0)));
	col = mix(col, vig_color, v * vignette);
	col += (hash(uv * 977.0 + fract(TIME)) - 0.5) * grain * (1.0 - l * 0.5);
	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
