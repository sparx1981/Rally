// The rally road: a printed strip with a dark cut edge, a pale verge lip, wheel ruts and gravel
// speckle. UV.x runs across the road (0..1), UV.y along it in road widths.
shader_type spatial;
//DEFINES
#ifdef SSR
// The SSR road is drawn with the transparent things, which do not write depth by default: the far side of a crest then showed
// through the near side as a grey band. Writing depth lets the near road hide what lies behind it.
render_mode diffuse_lambert, depth_draw_always;
#else
render_mode diffuse_lambert;
#endif
#ifdef SSR
uniform sampler2D scr : hint_screen_texture, filter_linear;
#endif

uniform vec3 leak : source_color = vec3(0.627, 0.376, 0.172);
uniform float wrap = 0.3;
uniform vec3 road : source_color = vec3(0.79, 0.67, 0.49);
uniform vec3 rut : source_color = vec3(0.66, 0.54, 0.38);
uniform vec3 edge_col : source_color = vec3(0.3, 0.2, 0.12);
uniform vec3 verge_col : source_color = vec3(0.5, 0.45, 0.3);
uniform vec3 verge_grass : source_color = vec3(0.42, 0.51, 0.27);
uniform float verge_grass_amount = 0.0;
uniform float verge_mix = 0.0;      // 1 on rally stages: the road edge frays into the surrounding ground instead of a printed line
uniform sampler2D noise : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D fibre : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float fibre_amount = 0.09;
uniform sampler2D surf_tex : hint_default_white, filter_linear_mipmap, repeat_enable;   // baked detail atlas (tools/blender/make_textures.py): R gravel, G tarmac, B mud, A wash
uniform sampler2D decal_tex : hint_default_black, filter_linear_mipmap, repeat_enable;   // baked wear atlas (tools/blender/make_fx.py): R cracks, G patch repairs, B oil stains, A scuffing
uniform float surf_amount = 0.0;   // 0 = off (Low): the old procedural speckle is used instead
uniform float wet = 0.0;
uniform sampler2D relief_tex : hint_default_white, filter_linear_mipmap, repeat_enable;   // baked relief (tools/blender/make_relief.py): RG normal, B cavity, A height; tarmac or gravel
uniform float relief_k = 0.0;      // strength of the baked relief normal; 0 = no relief map bound
uniform sampler2D mud_relief_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float clay_enabled = 0.0;
uniform sampler2D clay_maps : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float mud_relief_k = 0.0;
uniform float parallax = 0.0;      // 1 on High and Ultra: the baked height shifts the lookup close up, so stones and joints slide against each other
uniform float relief = 0.0;        // fine surface relief: tarmac aggregate and loose gravel
uniform float tarmac = 0.0;        // 1 on a sealed road, 0 on gravel and dirt
uniform float cobble = 0.0;        // 1 on cobbled streets: a relief of rounded setts that headlights rake across and rain pools between
uniform vec3 lamp_pts[8];
uniform vec3 lamp_tint : source_color = vec3(1.0,0.82,0.55);
uniform int lamp_n = 0;
uniform float refl = 0.0;
uniform float rings = 0.0;           // 1 on Ultra: raindrops draw expanding rings on the puddles
uniform float streak = 0.0;          // 1 on Ultra: lamp reflections stretch into long streaks toward the camera
uniform vec3 tail_pts[2];            // the player's tail lamps, mirrored in the wet road
uniform float tail_k = 0.0;
uniform vec3 sky_tint : source_color = vec3(0.7, 0.78, 0.88);

#include "res://shaders/track_depth.gdshaderinc"
#include "res://shaders/variation.gdshaderinc"
uniform float variation = 1.0;   // 0 = off (Low); breaks up repeating grain and flat tone
uniform float winter = 0.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Height of a field of rounded setts: rows offset like brickwork, each stone a soft dome with a deep joint round it.
float sett_h(vec2 p) {
	vec2 g = p * vec2(2.6, 3.6);
	float row = floor(g.y);
	g.x += mod(row, 2.0) * 0.5 + (fract(sin(row * 12.9898) * 43758.5453) - 0.5) * 0.4;
	vec2 cell = floor(g);
	vec2 f = fract(g) - 0.5;
	float jit = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	vec2 q = abs(f) * vec2(1.0, 1.15) * (1.0 + 0.1 * jit);
	float edge = max(q.x, q.y);
	return (1.0 - smoothstep(0.30, 0.50, edge)) * (0.85 + 0.15 * jit);
}

void fragment() {
	vec3 c = road;
	float rutmask = 0.0;
	// Baked relief lookup, shared by the printed grain and the lit bumps so the two always line up.
	vec2 rp = wpos.xz * 0.30;
	vec4 rl = vec4(0.5, 0.5, 0.5, 0.5);
	float relief_near = 0.0;
	float clay = 0.0;
	float verge = 0.0;
	if (relief_k > 0.0 && cobble < 0.5 && COLOR.r >= 0.5) {
		vec3 to_cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz - wpos;
		float dcam = length(to_cam);
		relief_near = 1.0 - smoothstep(40.0, 110.0, dcam);
		float mud = 0.0;
		if (mud_relief_k > 0.0 && wet > 0.0 && clay_enabled < 0.5) {
			mud = clamp(wet, 0.0, 1.0) * smoothstep(0.32, 0.63, texture(noise, wpos.xz * 0.061).r);
		}
		if (parallax > 0.0) {
			vec3 vd = to_cam / max(dcam, 0.001);
			float h0 = texture(relief_tex, rp).a - 0.5;
			if (mud > 0.0) {
				h0 = mix(h0, (texture(mud_relief_tex, rp).a - 0.5) * 1.45, mud);
			}
			rp -= vd.xz / max(vd.y, 0.12) * h0 * 0.05 * 0.30 * (1.0 - smoothstep(6.0, 26.0, dcam)) * parallax;
		}
		rl = texture(relief_tex, rp);
		if (clay_enabled > 0.0 && wet > 0.0) {
			clay = smoothstep(0.10, 0.62, wet);
			vec2 clay_uv = wpos.xz / 2.8;
			if (parallax > 0.0) {
				vec3 eye_dir = to_cam / max(dcam, 0.001);
				float clay_h = texture(clay_maps, clay_uv).a - 0.5;
				clay_uv -= eye_dir.xz / max(0.18, eye_dir.y) * clay_h * 0.023 * (1.0 - smoothstep(4.0, 23.0, dcam));
			}
			rl = mix(rl, texture(clay_maps, clay_uv), clay);
		}
		if (mud > 0.0) {
			rl = mix(rl, texture(mud_relief_tex, rp), mud);
		}
	}
	float puddle_m = 0.0;
	if (COLOR.r < 0.5) {
		c = mix(road * 0.52, verge_col * 0.9, verge_mix);
	} else {
		float u = UV.x;
		float wob = (texture(noise, vec2(UV.y * 0.05, 0.5)).r - 0.5) * 0.06;
		float r1 = 1.0 - smoothstep(0.0, 0.05, abs(u - 0.3 - wob));
		float r2 = 1.0 - smoothstep(0.0, 0.05, abs(u - 0.7 - wob));
		c = mix(c, rut, clamp(r1 + r2, 0.0, 1.0) * 0.8);
		rutmask = clamp(r1 + r2, 0.0, 1.0);
		if (surf_amount > 0.0) {
			// Baked print: gravel stones or tarmac aggregate, mud and cracks where it is wet, two scales so the tile never repeats.
			vec4 t1 = texture(surf_tex, rp);
			vec4 t2 = texture(surf_tex, wpos.xz * 0.083 + vec2(0.37, 0.61));
			float mudk = clamp(wet, 0.0, 1.0) * (1.0 - tarmac) * smoothstep(0.45, 0.65, t2.a);
			float base = mix(t1.r, t1.g, tarmac);
			float d = (mix(base, t1.b, mudk) - 0.5) * 0.8 + (mix(t2.r, t2.g, tarmac) - 0.5) * 0.45 + (t2.a - 0.5) * 0.35;
			c *= 1.0 + d * 0.6 * surf_amount;
			if (tarmac > 0.5) {
				// Road wear: cracks, sealed patches and oil stains from a baked atlas (every one multiplies the road colour, so each stage's
				// palette tints them), and the cut joints of the tarmac, one across every few metres and one down the middle.
				vec2 wob = (vec2(texture(noise, wpos.xz * 1.7).r, texture(noise, wpos.xz * 1.7 + vec2(4.1, 2.2)).r) - 0.5) * 0.012;
				vec4 dd = texture(decal_tex, wpos.xz * 0.036 + wob);
				vec4 d2 = texture(decal_tex, wpos.xz * 0.0113 + vec2(0.5, 0.25));
				float crk = max(dd.r, d2.r * 0.8);
				c *= 1.0 - crk * 0.5 * surf_amount;
				float fill = smoothstep(0.75, 0.95, dd.g);
				float seal = smoothstep(0.2, 0.45, dd.g) * (1.0 - fill);
				c = mix(c, c * 0.8, fill * 0.85 * surf_amount);
				c *= 1.0 - seal * 0.28 * surf_amount;
				float oilk = max(dd.b, d2.b * 0.7);
				c = mix(c, c * vec3(0.5, 0.52, 0.58), oilk * 0.5 * surf_amount);
				float sy = abs(fract(UV.y * 1.15) - 0.5);
				float sx = abs(UV.x - 0.5);
				float seam = (1.0 - smoothstep(0.0, 0.010, sy)) * (0.55 + 0.45 * dd.a) + (1.0 - smoothstep(0.0, 0.0045, sx)) * 0.7;
				c *= 1.0 - clamp(seam, 0.0, 1.0) * 0.22 * surf_amount;
			}
		} else {
			float sp = texture(noise, wpos.xz * 0.9).r;
			c *= 1.0 + (step(0.62, sp) * 0.08 - step(sp, 0.36) * 0.07);
		}
		// Wet patches: a darker value step, never gloss.
		float wp = smoothstep(0.55, 0.6, texture(noise, wpos.xz * 0.03 + vec2(0.2, 0.9)).r);
		c *= 1.0 - wet * wp * 0.18;
		// Standing water: it collects in the ruts and in the hollows between them, darker and mirror-flat.
		float hollow = smoothstep(0.38, 0.66, texture(noise, wpos.xz * 0.11 + vec2(0.4, 0.1)).r);
		puddle_m = clamp(rutmask * (0.35 + 0.65 * hollow) + hollow * 0.35 * (1.0 - rutmask), 0.0, 1.0) * clamp(wet, 0.0, 1.0);
		c *= 1.0 - puddle_m * 0.30;
		// A damp road is darker overall and richer in colour, building up with the rain (the standing water comes on top).
		float damp = smoothstep(0.0, 0.8, clamp(wet, 0.0, 1.0));
		c *= 1.0 - 0.13 * damp;
		c = mix(vec3(dot(c, vec3(0.299, 0.587, 0.114))), c, 1.0 + 0.14 * damp);
		puddle_m = max(puddle_m, 0.0);
		float e = min(u, 1.0 - u);
		vec3 c_in = c;
		vec3 crisp = mix(c, mix(road, vec3(1.0, 0.97, 0.9), 0.4), (1.0 - smoothstep(0.012, 0.03, e)) * 0.7);
		crisp = mix(crisp, edge_col, 1.0 - smoothstep(0.004, 0.012, e));
		c = crisp;
#ifdef VERGE_BLEND
		if (verge_mix > 0.0) {
			// Ragged, wandering transition: loose grit first, then the verge colour creeping in with a noisy front.
			// COLOR.g is 1 in open country and 0 where buildings crowd the road (crisp edge there).
			float n1 = texture(noise, wpos.xz * 0.45).r;
			float n2 = texture(noise, wpos.xz * 1.9 + vec2(3.1, 1.7)).r;
			float openness = smoothstep(0.0, 0.94, COLOR.g);
			float reach = 0.025 + 0.18 * n1 * n1 + 0.075 * n2 + 0.05 * texture(noise, wpos.xz * 0.098).r;
			verge = (1.0 - smoothstep(0.012, reach, e + (n2 - 0.5) * 0.022)) * openness;
			c = mix(crisp, c_in * (1.0 + (n2 - 0.5) * 0.16 * verge), openness);
		}
#endif
		if (fibre_amount > 0.0) {
			float f = var_fibre(fibre, noise, wpos.xz, variation);
			c *= 1.0 + (f - 0.5) * fibre_amount * 2.0;
		}
		c = var_tone(c, noise, wpos.xz, variation * 0.8);
	}
	if (winter > 0.0 && COLOR.r >= 0.5) {
		c = mix(c, vec3(0.68, 0.72, 0.82), winter * 0.55);   // packed snow with the ruts left darker
	}
	float joint_w = 0.0;
	vec3 nv_c = NORMAL;
	if (cobble > 0.0 && COLOR.r >= 0.5) {
		float e = 0.04;
		// Parallax: from a low camera (cockpit, bonnet, low chase) near the road the joints are really sunk below the stone
		// tops. The pattern is looked up where the view ray meets the stones' surface instead of where it meets the flat road, so
		// the joints slide against the tops as the car moves, which is what makes a flat texture read as a cut stone.
		vec3 cam_c = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		vec3 to_eye = cam_c - wpos;
		float eye_d = length(to_eye);
		vec3 vdir = to_eye / max(eye_d, 0.001);
		float low_cam = (1.0 - smoothstep(1.6, 6.5, to_eye.y)) * (1.0 - smoothstep(12.0, 34.0, eye_d));
		vec2 pp = wpos.xz;
		if (low_cam > 0.01) {
			vec2 step_xz = -vdir.xz / max(vdir.y, 0.10) * 0.075 * low_cam;   // sideways shift for the full joint depth (about 7 cm)
			float ray_d = 0.0;
			float surf = sett_h(pp);
			for (int i = 0; i < 6; i++) {
				if (ray_d >= 1.0 - surf) {
					break;
				}
				ray_d += 1.0 / 6.0;
				pp = wpos.xz + step_xz * ray_d;
				surf = sett_h(pp);
			}
		}
		float h0 = sett_h(pp);
		vec2 gr = vec2(sett_h(pp + vec2(e, 0.0)) - sett_h(pp - vec2(e, 0.0)), sett_h(pp + vec2(0.0, e)) - sett_h(pp - vec2(0.0, e))) / (2.0 * e);
		vec3 wn = normalize(vec3(-gr.x * 0.5, 1.0, -gr.y * 0.5));
		nv_c = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
		float joint = 1.0 - smoothstep(0.05, 0.45, h0);
		c *= 1.0 - (0.5 + 0.2 * low_cam) * joint * cobble;                         // deep, dark joints (darker still when seen from low)
		// A baked edge light: faces turned toward the sun side catch it, the far sides fall into shade, so every stone reads as a
		// raised block whatever the lighting does.
		float bevel = clamp(-dot(gr, normalize(vec2(0.55, 0.83))) * 0.05, -0.25, 0.2);
		c *= 1.0 + bevel * cobble;
		c *= 0.74 + 0.08 * smoothstep(0.1, 0.9, h0);   // overall a good deal darker: closer to the road-edge stone, not the same                                 // tops a touch lighter than the shoulders
		c *= 0.92 + 0.12 * fract(sin(dot(floor(wpos.xz * 2.6), vec2(7.1, 3.7))) * 437.5);   // each stone its own value
		joint_w = joint * clamp(wet, 0.0, 1.0);       // water lies in the joints
	}
	if (relief_near > 0.0) {
		// Lit bumps from the baked normal map (stones, aggregate, clods, cracks), fading out with distance.
		vec3 wnr = normalize((INV_VIEW_MATRIX * vec4(nv_c, 0.0)).xyz);
		vec3 tl = vec3((rl.r - 0.5) * 2.0, 0.0, (rl.g - 0.5) * 2.0);
		wnr = normalize(wnr + tl * relief_k * relief_near);
		nv_c = normalize((VIEW_MATRIX * vec4(wnr, 0.0)).xyz);
		c *= 1.0 + (rl.b - 0.5) * 1.25 * relief_k * relief_near;
	}
	if (clay > 0.0 && COLOR.r >= 0.5 && relief_near > 0.0) {
		float minerals = 0.5 + 0.5 * texture(noise, wpos.xz * vec2(0.47, 0.62)).r;
		float clay_mix = smoothstep(0.0, 0.055, min(UV.x, 1.0 - UV.x)) * relief_near;
		float damp_rut = rutmask * (0.26 + 0.40 * puddle_m);
		vec3 clay_tone = vec3(0.42, 0.30, 0.215) * (0.62 + 0.43 * rl.a + 0.24 * minerals) * (1.0 - damp_rut);
		c = mix(c, clay_tone, clay_mix * 0.66 * clay);
	}
	if (verge > 0.0) {
		vec3 shoulder = mix(verge_col, vec3(0.80, 0.85, 0.94), winter * 0.8);
		if (verge_grass_amount > 0.0) {
			shoulder = mix(shoulder, verge_grass, verge_growth(noise, wpos.xz) * verge_grass_amount * (1.0 - winter));
		}
		shoulder *= 0.89 + texture(noise, wpos.xz * 4.5).r * 0.17;
		c = mix(c, shoulder, verge);
		nv_c = normalize(mix(nv_c, NORMAL, verge));
		puddle_m *= 1.0 - verge;
	}
	vec3 nv = nv_c;
	track_shade(wpos.xz, c, nv, VIEW_MATRIX, INV_VIEW_MATRIX);
	NORMAL = nv;
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	if (wet > 0.0 && COLOR.r >= 0.5) {
		vec3 cam2 = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		float fres2 = pow(1.0 - clamp(dot(normalize(cam2 - wpos), vec3(0.0, 1.0, 0.0)), 0.0, 1.0), 3.0);
		EMISSION += sky_tint * fres2 * wet * 0.3 * (0.5 + 0.5 * smoothstep(0.35, 0.6, texture(noise, wpos.xz * 0.05 + vec2(0.7, 0.3)).r));
	}
	puddle_m = max(puddle_m, joint_w * 0.8);
	if (rings > 0.0 && puddle_m > 0.25 && wet > 0.4) {
		// Raindrop rings: each grid cell drops one drop every second or so at a random spot, and the ring grows and fades.
		vec3 camr = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		float near_r = 1.0 - smoothstep(14.0, 38.0, distance(camr, wpos));
		if (near_r > 0.0) {
			float rg = 0.0;
			for (int L = 0; L < 2; L++) {
				vec2 gp = wpos.xz * (1.7 + 0.9 * float(L)) + vec2(float(L) * 17.3, float(L) * 5.1);
				vec2 cid = floor(gp);
				vec2 f = fract(gp);
				float hh = fract(sin(dot(cid, vec2(127.1, 311.7))) * 43758.5453);
				float h2 = fract(sin(dot(cid, vec2(269.5, 183.3))) * 43758.5453);
				float ph = fract(TIME * (0.55 + 0.5 * hh) + h2);
				float rad = ph * 0.46;
				float dd = length(f - vec2(0.25 + 0.5 * hh, 0.25 + 0.5 * h2));
				rg += smoothstep(0.045, 0.0, abs(dd - rad)) * (1.0 - ph) * (1.0 - ph) * step(0.35, hh);
			}
			EMISSION += sky_tint * rg * puddle_m * clamp(wet, 0.0, 1.0) * near_r * rings * 1.5;
		}
	}
	if (puddle_m > 0.0) {
		vec3 camp = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		vec3 vp = normalize(camp - wpos);
		float fresp = pow(1.0 - clamp(dot(vp, vec3(0.0, 1.0, 0.0)), 0.0, 1.0), 2.2);
		float ripple = texture(noise, wpos.xz * 0.9 + vec2(TIME * 0.05, -TIME * 0.03)).r - 0.5;
		EMISSION += sky_tint * (0.10 + 0.55 * fresp) * puddle_m * (1.0 + ripple * 0.6);
	}
	// The player's own tail lamps leave red streaks on a wet road, brighter under braking.
	if (wet > 0.0 && tail_k > 0.0) {
		vec3 camt = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		vec3 vt = normalize(camt - wpos);
		vec3 rt = reflect(-vt, vec3(0.0, 1.0, 0.0));
		float puddle_t = 0.45 + 0.30 * smoothstep(0.35, 0.6, texture(noise, wpos.xz * 0.05 + vec2(0.7, 0.3)).r) + 1.0 * puddle_m;
		vec3 st = vec3(0.0);
		for (int i = 0; i < 2; i++) {
			vec3 dt = tail_pts[i] - wpos;
			float dd = length(dt);
			st += vec3(1.0, 0.16, 0.10) * pow(max(dot(rt, dt / max(dd, 0.01)), 0.0), 26.0) / (1.0 + dd * 0.10);
		}
		EMISSION += st * tail_k * puddle_t * clamp(wet, 0.0, 1.0) * 1.6;
	}
	// Wet night road: lamps mirrored in the water, broken up by puddle patches.
	if (refl > 0.0 && wet > 0.0 && lamp_n > 0) {
		vec3 cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		vec3 v = normalize(cam - wpos);
		vec3 rv = reflect(-v, vec3(0.0, 1.0, 0.0));
		float puddle = 0.40 + 0.35 * smoothstep(0.35, 0.6, texture(noise, wpos.xz * 0.05 + vec2(0.7, 0.3)).r) + 1.1 * puddle_m;
		rv.xz += (texture(noise, wpos.xz * 1.3 + vec2(TIME * 0.06, 0.0)).r - 0.5) * 0.10 * puddle_m;   // the water shivers
		rv = normalize(rv);
		float sp = 0.0;
		float sk = 0.0;
		vec2 vg = wpos.xz - cam.xz;
		float vgl = max(length(vg), 0.001);
		vg /= vgl;
		float graze = pow(1.0 - clamp(v.y, 0.0, 1.0), 1.6);
		for (int i = 0; i < 8; i++) {
			if (i >= lamp_n) break;
			vec3 d = lamp_pts[i] - wpos;
			// Outside the existing fade the contribution is exactly zero.
			float d2 = dot(d, d);
			if (d2 >= 1444.0 || d.y <= 0.0) continue;
			float dist = max(sqrt(d2), 0.001);
			float lamp_fade = (1.0 - smoothstep(14.0, 38.0, dist)) * smoothstep(0.0, 2.0, d.y);
			sp += lamp_fade * pow(max(dot(rv, d / dist), 0.0), 38.0) / (1.0 + dist * 0.02);
			if (streak > 0.0) {
				// A lamp's image on wet tarmac is stretched along the line of sight: narrow across, long toward the viewer.
				vec2 g = d.xz;
				float along = dot(g, vg);                         // > 0: the fragment lies between the viewer and the lamp
				float across = abs(g.x * vg.y - g.y * vg.x);
				float wd = 0.35 + 0.012 * vgl;
				float reach = 2.5 + max(d.y, 0.0) * 2.6 + 0.05 * vgl;
				float sh = exp(-(across * across) / (wd * wd) - max(along, 0.0) * 1.8 / reach) * smoothstep(-0.4, 0.5, along);
				sk += lamp_fade * sh / (1.0 + dist * 0.015);
			}
		}
		EMISSION += lamp_tint * mix(sp, sk * graze * 2.4 + sp * 0.35, streak) * refl * puddle * wet * 1.5;
	}
#ifdef SSR
	// Screen-space reflection (Ultra, rain): where the road is wet, mirror the picture already drawn. With no depth to march, the
	// reflected ray is cut off at two fixed distances and each end point is projected back onto the screen; the two samples are
	// averaged, which also softens the mirror the way rough wet tarmac does. Strongest at grazing angles and in puddles.
	if (wet > 0.05) {
		vec3 camq = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		vec3 vq = normalize(camq - wpos);
		vec3 rq = reflect(-vq, vec3(0.0, 1.0, 0.0));
		float fr = pow(1.0 - clamp(vq.y, 0.0, 1.0), 2.4);
		float dcam = distance(camq, wpos);
		vec3 acc = vec3(0.0);
		float wsum = 0.0;
		for (int q = 0; q < 2; q++) {
			float D = (q == 0 ? 7.0 : 26.0) + dcam * 0.25;
			vec4 cp = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wpos + rq * D, 1.0);
			vec2 ruv = cp.xy / cp.w * 0.5 + 0.5;
			ruv.y = 1.0 - ruv.y;
			float edge = smoothstep(0.0, 0.08, ruv.x) * smoothstep(1.0, 0.92, ruv.x) * smoothstep(0.0, 0.08, ruv.y) * smoothstep(1.0, 0.92, ruv.y);
			if (cp.w > 0.0) {
				acc += texture(scr, ruv).rgb * edge;
				wsum += 1.0;
			}
		}
		vec3 refl_c = wsum > 0.0 ? acc / wsum : vec3(0.0);
		float gloss = (0.30 + 0.70 * puddle_m) * clamp(wet, 0.0, 1.0);
		EMISSION += refl_c * fr * gloss * 0.75;
	}
#endif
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
		if (wet > 0.0) {
			float sheen = pow(max(dot(NORMAL, normalize(VIEW + LIGHT)),0.0),32.0);
			SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * sheen * wet * 0.12;
		}
	}
}
