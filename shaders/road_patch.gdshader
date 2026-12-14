// A loose-surface sector laid over the road (mud, gravel, ice, deep snow, bare road, rallycross clay and chalk).
// Vertex colour = the sector's tint, vertex alpha = how much of the sector there is at this point (1 inside, 0 at its fringe).
// Instead of fading colour in a straight gradient, the alpha is broken up by noise so the sector frays into the road with a
// ragged, wandering edge, and its surface grain comes from the same baked atlas as the road underneath, so the two read as
// one printed material rather than a flat overlay.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert;

uniform vec3 leak : source_color = vec3(0.627, 0.376, 0.172);
uniform float wrap = 0.3;
uniform sampler2D noise : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D surf_tex : hint_default_white, filter_linear_mipmap, repeat_enable;   // R gravel, G tarmac, B mud, A wash
uniform float surf_amount = 0.0;
uniform sampler2D relief_tex : hint_default_white, filter_linear_mipmap, repeat_enable;   // baked relief (tools/blender/make_relief.py): RG normal, B cavity
uniform float relief_k = 0.0;
uniform float mud_parallax = 0.0;
uniform float kind = 0.0;          // 0 gravel / chalk / clay, 1 mud, 2 snow, 3 ice, 4 bare road
uniform float wet = 0.0;
uniform float raggedness = 1.0;
uniform int dbg = 0;               // diagnosis only: 1 raw fade, 2 fade without noise, 3 mesh extent, 4 no fade, 5 always on top    // 0 on Low: a plain gradient

#include "res://shaders/track_depth.gdshaderinc"

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// The overlay sits only 4.5 cm over the road, which the phone's depth buffer cannot resolve at a distance (it flickers in and out
	// of the road, so the surface seemed to change as the car rolled closer). Pull it towards the camera along the view ray: nothing
	// moves on screen, only its depth, and the pull grows with distance in step with the depth buffer's coarseness.
	vec4 vv = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vv.xyz *= 0.996;
	POSITION = PROJECTION_MATRIX * vv;
	if (dbg == 5) { POSITION.z = -POSITION.w * 0.999; }   // diagnosis: ignore the road's depth entirely
}

void fragment() {
	float w = clamp(COLOR.a, 0.0, 1.0);
	float n1 = texture(noise, wpos.xz * 0.37).r;
	float n2 = texture(noise, wpos.xz * 1.6 + vec2(2.3, 5.1)).r;
	// Wandering fringe: the noise only bends the middle of the fade, so a full sector stays solid and an empty one stays empty.
	float bend = sin(w * 3.14159) * raggedness * 0.22;
	float a = smoothstep(0.02, 0.98, w + ((n1 - 0.5) * 0.85 + (n2 - 0.5) * 0.35) * bend);
	// Only full-width countryside sectors supply this UV flag.
	if (UV.y > 0.5) {
		a *= smoothstep(0.008, 0.03 + n1 * 0.115 + n2 * 0.04, min(UV.x, 1.0 - UV.x));
	}
	vec3 c = COLOR.rgb;
	if (surf_amount > 0.0) {
		vec4 t1 = texture(surf_tex, wpos.xz * 0.30);
		vec4 t2 = texture(surf_tex, wpos.xz * 0.083 + vec2(0.37, 0.61));
		float d;
		if (kind < 0.5) {
			d = (t1.r - 0.5) * 0.8 + (t2.r - 0.5) * 0.45 + (t2.a - 0.5) * 0.3;
		} else if (kind < 1.5) {
			d = (t1.b - 0.5) * 0.9 + (t2.a - 0.5) * 0.6;
			c *= 1.0 - 0.18 * smoothstep(0.45, 0.7, t2.a) * clamp(wet + 0.3, 0.0, 1.0);   // wet clods, darker
		} else if (kind < 2.5) {
			d = (t2.a - 0.5) * 0.18 + (t1.g - 0.5) * 0.12;
		} else if (kind < 3.5) {
			d = (t2.a - 0.5) * 0.12;
		} else if (kind < 5.5) {
			d = (t1.g - 0.5) * 0.7 + (t2.g - 0.5) * 0.4;
		} else {
			// Sand: long soft wind ripples, no stones.
			float rip = sin(wpos.x * 2.1 + wpos.z * 0.6 + (t2.r - 0.5) * 5.0);
			d = rip * 0.10 + (t2.a - 0.5) * 0.25;
		}
		c *= 1.0 + d * 0.6 * surf_amount;
	}
	c *= 0.96 + 0.08 * n1;
	float saturation = 0.0;
	vec3 nv = NORMAL;
	float closeup = 1.0 - smoothstep(9.0, 38.0, length(wpos - INV_VIEW_MATRIX[3].xyz));
	if (kind > 0.5 && kind < 1.5) {
		saturation = smoothstep(0.32, 0.73, n1 * 0.60 + n2 * 0.40 + wet * 0.18);
		c *= mix(1.13, 0.62, saturation);
	} else if (kind < 0.5 && closeup > 0.0) {
		// Jittered stone centres, sloped tops and dark contact edges.
		vec2 grid = wpos.xz * 8.5;
		vec2 cell = floor(grid);
		vec2 jitter = fract(sin(vec2(dot(cell, vec2(21.7,13.1)),dot(cell,vec2(9.7,61.3)))) * 4217.37);
		vec2 delta = fract(grid) - 0.5 - (jitter - 0.5) * 0.40;
		float r = length(delta * vec2(1.0, 1.23)) / (0.14 + jitter.x * 0.20);
		float stone = 1.0 - smoothstep(0.54, 1.0, r);
		float rim = smoothstep(0.78, 0.96, r) * (1.0 - smoothstep(0.96, 1.16, r));
		c *= 1.0 + closeup * (stone * (jitter.y - 0.33) * 0.46 - rim * 0.18);
		nv = normalize(nv + (VIEW_MATRIX * vec4(delta.x, 0.0, delta.y, 0.0)).xyz * stone * closeup * 1.8);
	}
	if (relief_k > 0.0) {
		vec3 cam_p = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		float nr = 1.0 - smoothstep(40.0, 110.0, length(cam_p - wpos));
		vec2 rp = wpos.xz * (kind > 0.5 && kind < 1.5 ? 1.0 / 2.8 : 0.30);
		if (mud_parallax > 0.0) {
			vec3 v = normalize(cam_p - wpos);
			float height = texture(relief_tex, rp).a - 0.5;
			rp -= v.xz / max(v.y, 0.14) * height * 0.027 * (1.0 - smoothstep(5.0, 24.0, length(cam_p - wpos)));
		}
		vec4 rl = texture(relief_tex, rp);
		vec3 wn = normalize((INV_VIEW_MATRIX * vec4(nv, 0.0)).xyz);
		wn = normalize(wn + vec3(rl.r - 0.5, 0.0, rl.g - 0.5) * 2.0 * relief_k * nr);
		nv = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
		c *= 1.0 + (rl.b - 0.5) * 1.1 * nr;
	}
	track_shade(wpos.xz, c, nv, VIEW_MATRIX, INV_VIEW_MATRIX);
	NORMAL = nv;
	ALBEDO = c;
	ALPHA = a;
	if (dbg == 1) { ALBEDO = vec3(w); ALPHA = 1.0; }
	else if (dbg == 2) { ALPHA = smoothstep(0.02, 0.98, w); }
	else if (dbg == 3) { ALBEDO = vec3(1.0, 0.0, 1.0); ALPHA = 1.0; }
	else if (dbg == 4) { ALPHA = 1.0; }
	else if (dbg == 6) { ALPHA = 0.0; }   // overlay off
	ROUGHNESS = mix(0.96, 0.31, saturation);
	SPECULAR = 0.0;
	if (kind > 2.5 && kind < 3.5) {
		// Ice: a faint sheen at grazing angles.
		vec3 cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		float fr = pow(1.0 - clamp(dot(normalize(cam - wpos), vec3(0.0, 1.0, 0.0)), 0.0, 1.0), 3.0);
		EMISSION += vec3(0.55, 0.65, 0.78) * fr * 0.35 * a;
	}
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float front = clamp((nl + wrap) / (1.0 + wrap), 0.0, 1.0);
	if (LIGHT_IS_DIRECTIONAL) {
		// Patches cover the road, so they must show the same car/prop shadows the road does. A neutral, fairly light shade (not the road's
		// red-brown leak colour, which flickered) and a softened edge keep the thin overlay from shimmering.
		vec3 shadowed = mix(vec3(0.60, 0.58, 0.62), vec3(1.0), smoothstep(0.15, 0.85, ATTENUATION));
		DIFFUSE_LIGHT += front * LIGHT_COLOR * shadowed / PI;
		if (ROUGHNESS < 0.9) {
			float gloss = pow(max(dot(NORMAL, normalize(VIEW + LIGHT)),0.0), 28.0);
			SPECULAR_LIGHT += LIGHT_COLOR * gloss * (1.0 - ROUGHNESS) * 0.20 * ATTENUATION;
		}
	} else {
		DIFFUSE_LIGHT += front * LIGHT_COLOR * ATTENUATION / PI;
	}
}
