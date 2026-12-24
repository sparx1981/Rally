// Rain drops, a dust film and a wiper sweep, all drawn in the plane of the windscreen. Positions are metres across and
// up the glass, so the drops sit and slide at the glass's own rake, and the view through each drop bends along the
// glass axes projected into the camera.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
//DEFINES

// PAINTED: drops, mist and frost take their colour from the sky instead of bending the picture behind them. Reading that picture makes a
// phone copy the whole screen in the middle of the frame, which cost more than everything else in the cockpit view.
#ifdef PAINTED
uniform vec3 air = vec3(0.6, 0.65, 0.7);     // the colour of the sky near the horizon, as it shows on screen
vec3 sky_tint(vec2 uv) { return air * mix(1.0, 0.62, smoothstep(0.35, 0.7, uv.y)); }
#define BEHIND_GLASS(uv, lod) sky_tint(uv)
#else
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
#define BEHIND_GLASS(uv, lod) textureLod(screen_tex, uv, lod).rgb   // a macro: the screen can only be read inside fragment()
#endif
uniform float spd01 = 0.0;      // 0 standing, 1 flat out: at speed the air carries drops up and outwards along the glass
uniform vec2 glass = vec2(1.2, 0.5);        // width, height of the glass (m)
uniform vec3 ex_dir = vec3(1.0, 0.0, 0.0);  // across the glass, model space
uniform vec3 ey_dir = vec3(0.0, 1.0, 0.0);  // up the slope, model space
uniform float rain = 0.0;
uniform float dust = 0.0;
uniform float frost = 0.0;       // 0..1: ice crystals creeping in from the edges of the glass (cold stages)
uniform vec3 dust_col : source_color = vec3(0.80, 0.66, 0.46);
uniform float clock = 0.0;
uniform float wip = -1.1;          // blade angle (rad, 0 = straight up the glass)
uniform float wip_start = -1.1;    // where this stroke began
uniform float wip_age = 99.0;      // seconds since the stroke ended
uniform float omega = 2.75;        // blade speed (rad/s)
uniform float regrow = 1.4;        // seconds for the cleared glass to get wet or dusty again
uniform float blade_on = 0.0;
uniform vec2 pivot = vec2(0.6, -0.16);

varying vec2 st;
varying vec2 ex_s;
varying vec2 ey_s;

void vertex() {
	st = UV;
	bool side = abs(UV2.x) > 1.0;
	vec3 ex_v = (MODELVIEW_MATRIX * vec4(side ? vec3(0.,0.,1.) : ex_dir, 0.0)).xyz;
	vec3 ey_v = (MODELVIEW_MATRIX * vec4(side ? vec3(0.,1.,0.) : ey_dir, 0.0)).xyz;
	float depth = max(-(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z, 0.2);
	vec2 k = vec2(0.5 * PROJECTION_MATRIX[0][0], -0.5 * PROJECTION_MATRIX[1][1]) / depth;
	ex_s = ex_v.xy * k;
	ey_s = ey_v.xy * k;
}

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return 0.5 * vn(p) + 0.25 * vn(p * 2.03 + 7.1) + 0.125 * vn(p * 4.1 + 3.3); }

// Beads and runners (ported from the MIT-licensed drop-field shader in sparx1981/Skills, build-lens-raindrops).
// p is in glass space: (across * aspect, up the glass) with the glass height normalised to 1.
uniform float phase = 0.0;      // runner travel, driven by speed and wetness
float hashCell(vec2 id) {
	vec3 h = fract(vec3(id.xyx) * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}
const float DROP_STEP = 1.0 / 1100.0;

float dropProfile(vec2 local, float seed, float radius, bool moving) {
	if (moving) local.x += 0.024 * sin(8.0 * local.y + seed * 6.28);
	vec2 head = local / vec2(radius, radius * (moving ? 1.23 : 1.0));
	float height = pow(max(0.0, 1.0 - dot(head, head)), 1.45);
	if (moving) {
		float along = clamp(local.y / 0.54, 0.0, 1.0);
		float width = radius * mix(0.34, 0.06, along);
		float thread = 1.0 - smoothstep(0.0, width, abs(local.x));
		height = max(height, 0.24 * thread * smoothstep(0.0, 0.08, local.y) * (1.0 - along));
	}
	return height;
}

// The largest tap moves 38/1100 of a cell. Both bead and runner profiles
// leave at least 0.046 clear at the boundary, so all five taps can share
// the centre cell's random parameters even when a tap crosses its edge.
float dropletLayer(vec2 p, float density, float travel, float wet, bool moving, out vec4 taps) {
	taps = vec4(0.0);
	vec2 grid = p * density;
	float column = floor(grid.x);
	grid.y += hashCell(vec2(column, 1.0)) * 8.0;
	grid.y += travel * mix(0.65, 1.35, hashCell(vec2(column, 3.0)));
	vec2 cell = floor(grid);
	float seed = hashCell(cell + 7.3);
	float coverage = smoothstep(seed, seed + 0.12, wet * (moving ? 0.74 : 0.94));
	if (coverage == 0.0) return 0.0;
	float radius = mix(0.065, 0.17, hashCell(cell + 19.0));
	vec2 center = vec2(mix(0.24, 0.76, hashCell(cell + 2.6)), moving ? 0.28 : 0.52);
	vec2 local = fract(grid) - center;
	float delta = DROP_STEP * density;
	if (abs(local.x) > radius + delta + (moving ? 0.024 : 0.0)) return 0.0;
	vec2 dx = vec2(delta, 0.0);
	vec2 dy = dx.yx;
	taps = coverage * vec4(
		dropProfile(local + dx, seed, radius, moving),
		dropProfile(local - dx, seed, radius, moving),
		dropProfile(local + dy, seed, radius, moving),
		dropProfile(local - dy, seed, radius, moving));
	return coverage * dropProfile(local, seed, radius, moving);
}

float dropHeight(vec2 p, float wet, out vec2 gradient) {
	float dir = mix(1.0, -0.3, smoothstep(0.45, 0.95, spd01));
	vec4 bead_taps;
	vec4 runner_taps;
	float beads = dropletLayer(p, 38.0, 0.0, wet, false, bead_taps);
	float runners = dropletLayer(p + vec2(0.13, 0.21), 14.0, phase * 0.35 * dir, wet * 0.55, true, runner_taps);
	vec4 taps = max(0.65 * bead_taps, runner_taps);
	gradient = (taps.xz - taps.yw) / (2.0 * DROP_STEP);
	return max(0.65 * beads, runners);
}

// Over-composite a layer (colour c, coverage a) onto the running result.
void over(inout vec3 col, inout float alpha, vec3 c, float a) {
	float oa = a + alpha * (1.0 - a);
	col = (c * a + col * alpha * (1.0 - a)) / max(oa, 1e-4);
	alpha = oa;
}

// One layer of drops. cell = grid size in metres. Returns the refracted colour, coverage and a highlight.
void drops(vec2 P, float cell, float seed, float density, out vec2 shift, out float cover, out float hl) {
	vec2 g = P / cell;
	vec2 id = floor(g);
	vec2 f = fract(g) - 0.5;
	shift = vec2(0.0); cover = 0.0; hl = 0.0;
	float h = h21(id + seed);
	if (h > density) return;
	float life = fract(clock * 0.06 + h21(id + seed + 9.0));
	float grow = smoothstep(0.0, 0.12, life) * (1.0 - smoothstep(0.82, 0.95, life));
	vec2 off = (vec2(h21(id + seed + 1.7), h21(id + seed + 3.1)) - 0.5) * 0.4;
	// a drop that has grown heavy slides down the glass (towards -v) leaving a thin trail above it
	float slide = smoothstep(0.55, 0.9, life) * h21(id + seed + 6.0) * 0.38;
	off.y -= slide;
	float rad = mix(0.11, 0.28, h21(id + seed + 5.3)) * grow;
	vec2 q = (f - off) / max(rad, 0.001);
	q.y /= 1.2;
	float d = length(q);
	float body = smoothstep(1.0, 0.85, d);
	float trail = step(0.0, f.y - off.y) * smoothstep(slide + 0.05, 0.0, f.y - off.y - 0.0) * step(0.001, slide)
		* smoothstep(rad * 0.45, rad * 0.12, abs(f.x - off.x));
	cover = max(body, trail * 0.55);
	vec2 n = q * body;
	shift = -(ex_s * n.x + ey_s * n.y) * rad * cell * 0.95;
	vec3 N = normalize(vec3(n, sqrt(max(1.0 - dot(n, n), 0.0))));
	hl = pow(clamp(dot(N, normalize(vec3(-0.35, 0.65, 0.65))), 0.0, 1.0), 20.0) * body;
}

void fragment() {
	bool side = abs(UV2.x) > 1.0;
	vec2 P = side ? vec2(abs(UV2.x), UV2.y) : st * glass;
	if (UV2.x < -1.) { P.x += 5.; }
	float border = min(min(st.x, 1.-st.x)*1.8, min(st.y, 1.-st.y));
	float ang = atan(P.x - pivot.x, P.y - pivot.y);
	float rad_p = length(P - pivot);
	float lo = min(wip_start, wip);
	float hi = max(wip_start, wip);
	float swept = step(lo, ang) * step(ang, hi) * step(rad_p, 0.95);
	float age = abs(wip - ang) / omega + wip_age;
	float clean = swept * (1.0 - smoothstep(0.0, regrow, age));
	if (side) { clean = 0.; }
	vec3 col = vec3(0.0);
	float alpha = 0.0;
	if (dust > 0.0) {
		vec3 blur = BEHIND_GLASS(SCREEN_UV, 3.0);
		float film = fbm(P * 9.0) * 0.8 + 0.3 * fbm(P * 40.0) + 0.12;
		film = smoothstep(0.30, 0.95, film) * dust * (1.0 - clean);
		float lum = dot(blur, vec3(0.3, 0.55, 0.15));
		// Dust only ever dulls and tints the view: it must never be brighter than what is behind it, or a low sun blows out.
		vec3 dusty = dust_col * clamp(0.55 + lum * 0.30, 0.0, 0.92);
		float speck = smoothstep(0.62, 0.9, vn(P * 70.0)) * dust;
		over(col, alpha, dusty, clamp(film * 0.68 + speck * 0.4, 0.0, 0.9) * (1.0 - clean));
	}
	if (rain > 0.0) {
		vec3 blur = BEHIND_GLASS(SCREEN_UV, 2.5);
		float mist = smoothstep(0.35, 0.8, fbm(P * 22.0)) * 0.30 * rain * (1.0 - clean);
		over(col, alpha, blur, mist);
		// Drops lie in the plane of the glass: the field is evaluated in glass coordinates, and the bend it causes
		// is applied along the glass axes as they appear on screen, so nothing leaks past the windscreen.
		vec2 pg0 = vec2(st.x * glass.x / glass.y, st.y) * 0.95;   // small drops: many cells across the glass
		// airflow fans out from the base of the glass, so runners follow curved paths instead of straight down the screen
		float cxp = glass.x / glass.y * 0.95 * 0.5;
		vec2 rel = pg0 - vec2(cxp, -0.2);
		float ar = clamp(rel.x * 0.55, -0.3, 0.3) * spd01;   // a slight fan, not a sweep
		vec2 pg = vec2(cos(ar) * rel.x - sin(ar) * rel.y, sin(ar) * rel.x + cos(ar) * rel.y) + vec2(cxp, -0.2);
		if (side) { pg = vec2(P.x - P.y * spd01 * .6, P.y) * 1.8; }
		float wet = clamp(rain, 0.0, 1.0) * 0.62;
		vec2 grad;
		float hgt = dropHeight(pg, wet, grad);
		vec2 shift = -(ex_s * grad.x + ey_s * grad.y) * (glass.y * 0.0011);
#ifdef PAINTED
		// A drop is a tiny lens: it shows the sky at its foot and the dark ground at its crown, and is clearest in the middle.
		float slope = length(grad);
		float tip = grad.y / max(slope, 0.0001) * smoothstep(0.5, 5.0, slope);
		vec3 rc = air * (0.80 - 0.42 * tip);
		float clear = mix(0.35, 1.0, smoothstep(1.0, 9.0, slope));
#else
		vec3 rc = BEHIND_GLASS(SCREEN_UV + shift, 0.0);
		const float clear = 1.0;
#endif
		float glint = max(0.0, dot(normalize(grad + vec2(0.0001)), vec2(-0.6, 0.8))) * smoothstep(0.0, 0.3, hgt) * 0.22;
		float cover = max(smoothstep(0.015, 0.09, hgt), smoothstep(6.0, 40.0, length(grad)));
		over(col, alpha, rc * 1.02 + glint, cover * clear * 0.8 * (1.0 - clean));
	}
	if (frost > 0.0) {
		// Frost grows inward from the rim: crystals are ridged noise lines, thicker and whiter where the ice is deeper.
		vec3 blurf = BEHIND_GLASS(SCREEN_UV, 3.5);
		float rim = min(min(st.x, 1.0 - st.x) * glass.x * 1.4, st.y * glass.y * 2.2);   // metres from the glass edge
		if (side) { rim = border * 2.2; }
		vec2 q = P * 14.0;
		float ridge = 1.0 - abs(vn(q + fbm(q * 0.5) * 2.0) - 0.5) * 2.0;
		float ridge2 = 1.0 - abs(vn(q * 2.3 + 7.0) - 0.5) * 2.0;
		float crystal = pow(clamp(ridge, 0.0, 1.0), 3.0) * 0.7 + pow(clamp(ridge2, 0.0, 1.0), 4.0) * 0.45;
		float reach = frost * 0.95;                           // metres the frost has crept in
		float front = reach - rim + (fbm(P * 6.0) - 0.5) * 0.22;
		float body = smoothstep(0.0, 0.12, front);
		float ice = clamp(body * (0.55 + crystal * 0.9), 0.0, 1.0) * (1.0 - clean);
		vec3 icec = mix(blurf, vec3(0.86, 0.94, 1.0), 0.62) + crystal * 0.18;
		over(col, alpha, icec, ice * 0.96);
	}
	// the blade and its arm, in the plane of the glass
	float arc = abs(ang - wip) * rad_p;
	float blade = blade_on * step(0.10, rad_p) * step(rad_p, 0.98) * smoothstep(0.011, 0.005, arc);
	float arm = blade_on * step(rad_p, 1.1) * smoothstep(0.005, 0.0015, arc);
	if (!side) { over(col, alpha, vec3(0.04, 0.035, 0.03), max(blade, arm * 0.7)); }
	float edge = smoothstep(0.0, 0.04, min(st.x, 1.0 - st.x)) * smoothstep(0.0, 0.06, min(st.y, 1.0 - st.y));
	// The sheet is a little bigger than the visible glass, so fade it out towards the lower edge instead of spilling over the dash.
	float behind = smoothstep(0.10, 0.34, st.y);
	if (side) {
		alpha *= mix(.16, .84, 1.-smoothstep(.015,.28,border));
		float grazing = 1.-abs(dot(normalize(cross(dFdx(VERTEX),dFdy(VERTEX))), VIEW));
		vec3 reflection = BEHIND_GLASS(vec2(SCREEN_UV.x, .94-SCREEN_UV.y*.8), 4.);
		over(col, alpha, reflection, .025 + .09*grazing*grazing);
		over(col, alpha, vec3(.075,.068,.06), .58*(1.-smoothstep(.004,.018,border)));
		edge = smoothstep(0.,.004,border);
		behind = 1.;
	}
	ALBEDO = col;
	ALPHA = alpha * edge * behind;
}
