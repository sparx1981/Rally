// Depth effects, drawn as one full-screen quad on the race camera (only when Settings > Depth effects is on):
//   - ambient occlusion: soft contact darkening in creases and under objects (8 depth taps, cool dark tone)
//   - aerial perspective: distance blends toward a cool haze colour, so far scenery thins and desaturates
//   - depth of field (FX_DOF variant): blur grows with distance from the car, in front and behind, with a depth-aware spiral
// Without FX_DOF the quad is a plain overlay (no screen copy). With it, the quad redraws the opaque scene processed, before
// the transparent things (particles, glass, glows) draw on top, so those stay crisp.
shader_type spatial;
//DEFINES
#ifdef FX_DOF
// This overlay consumes the opaque depth snapshot. Leave the live depth buffer intact for
// water, road decals and glass that render afterwards, including multisampled pixel edges.
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, blend_mix;
#else
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, blend_mix;
#endif
uniform sampler2D dtex : hint_depth_texture, filter_nearest;
#ifdef FX_DOF
uniform sampler2D stex : hint_screen_texture, filter_linear;
#endif
uniform float ao_amount = 0.55;
uniform float ao_radius = 0.9;                  // metres
uniform vec3 ao_col : source_color = vec3(0.08, 0.06, 0.12);
uniform vec3 haze_col : source_color = vec3(0.66, 0.74, 0.86);
uniform float haze_density = 0.0045;
uniform float haze_start = 28.0;
uniform float haze_max = 0.42;
uniform float cam_far = 420.0;
uniform float focus_dist = 30.0;
uniform float dof_k = 0.65;
uniform float dof_max_px = 20.0;
uniform float ink_amt = 0.0;                    // FX_INK: outline strength where a nearer object overlaps a farther one (0 = off)
uniform vec3 ink_col : source_color = vec3(0.17, 0.10, 0.06);
uniform float layer_amt = 0.0;                  // FX_INK: a short crisp drop shadow cast by the nearer card onto the farther one
uniform vec3 layer_col : source_color = vec3(0.10, 0.07, 0.14);
uniform vec2 sun_dir = vec2(-0.6, -0.8);        // the direction on screen the light comes from (unit)
uniform float ink_far = 80.0;                   // metres at which the outline has faded out

float hash12(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float lin_depth(float d, mat4 inv_proj) {
	if (d <= 0.0) {
		return cam_far;
	}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 v = inv_proj * vec4(0.0, 0.0, d * 2.0 - 1.0, 1.0);
#else
	vec4 v = inv_proj * vec4(0.0, 0.0, d, 1.0);
#endif
	return max(-v.z / v.w, 0.001);
}

vec3 view_point(vec2 uv, float z, mat4 proj) {
	vec2 xy = (uv * 2.0 - 1.0 + proj[2].xy) / vec2(proj[0][0], proj[1][1]);
	return vec3(xy * z, -z);
}

float blur_radius(float z, float focal, float cap) {
	// Keep the body, its tyres and the slice of road immediately around them in focus.
	float separation = max(abs(z - focus_dist) - max(2.4, focus_dist * 0.10), 0.0);
	return clamp(dof_k * focal * separation / (z * max(focus_dist, 1.0)), 0.0, cap);
}

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = 1.0 / VIEWPORT_SIZE;
	float d0 = texture(dtex, uv).r;
	float z = lin_depth(d0, INV_PROJECTION_MATRIX);
	float focal = PROJECTION_MATRIX[1][1] * 0.5 * VIEWPORT_SIZE.y;
	bool sky = d0 <= 0.0;
	vec3 centre = view_point(uv, z, PROJECTION_MATRIX);
	vec3 dx = dFdx(centre);
	vec3 dy = dFdy(centre);
	vec3 normal = cross(dx, dy);
	normal *= inversesqrt(max(dot(normal, normal), 0.00000001));
	if (dot(normal, -centre) < 0.0) {
		normal = -normal;
	}
	vec3 base = vec3(0.0);
#ifdef FX_DOF
	base = texture(stex, uv).rgb;
	if (!sky) {
		float cap = dof_max_px * VIEWPORT_SIZE.y / 1080.0;
		float coc = blur_radius(z, focal, cap);
		if (coc > 0.8) {
			vec3 acc = base;
			float wsum = 1.0;
			float rot = hash12(uv * VIEWPORT_SIZE) * 6.2832;
			for (int i = 0; i < 12; i++) {
				float fi = float(i);
				float r = sqrt((fi + 0.5) / 12.0) * coc;
				float a = fi * 2.39996 + rot;
				vec2 o = vec2(cos(a), sin(a)) * r * px;
				vec2 tap = clamp(uv + o, px * 0.5, vec2(1.0) - px * 0.5);
				float dt = texture(dtex, tap).r;
				if (dt > 0.0) {
					float zt = lin_depth(dt, INV_PROJECTION_MATRIX);
					float tolerance = max(0.8, z * 0.035);
					float w = (1.0 - smoothstep(tolerance, tolerance * 2.0, abs(zt - z))) *
						clamp(blur_radius(zt, focal, cap) / max(r, 0.75), 0.0, 1.0);
					acc += texture(stex, tap).rgb * w;
					wsum += w;
				}
			}
			base = acc / wsum;
		}
	}
#endif
	float a_ao = 0.0;
	float a_h = 0.0;
	float a_ink = 0.0;
	float a_lay = 0.0;
	if (!sky) {
#ifdef FX_INK
		if (ink_amt > 0.0 || layer_amt > 0.0) {
			// Outline: this pixel belongs to the nearer card if a neighbour is clearly farther. Layer shadow: a nearer card sits a
			// short step toward the light, so the shadow falls on this farther surface just beside its edge.
			float lw = 1.0 + 1.2 * (1.0 - smoothstep(10.0, 60.0, z));
			vec2 ex = vec2(lw, 0.0) * px;
			vec2 ey = vec2(0.0, lw) * px;
			float zl = lin_depth(texture(dtex, uv - ex).r, INV_PROJECTION_MATRIX);
			float zr = lin_depth(texture(dtex, uv + ex).r, INV_PROJECTION_MATRIX);
			float zu = lin_depth(texture(dtex, uv - ey).r, INV_PROJECTION_MATRIX);
			float zd = lin_depth(texture(dtex, uv + ey).r, INV_PROJECTION_MATRIX);
			// Ignore the first-order depth gradient across a continuous, sloping surface.
			float edge_x = max(zl, zr) - z - max(z - min(zl, zr), 0.0);
			float edge_y = max(zu, zd) - z - max(z - min(zu, zd), 0.0);
			float rel = max(max(edge_x, edge_y) - 0.28, 0.0) / z;
			float near_fade = 1.0 - smoothstep(ink_far * 0.45, ink_far, z);
			a_ink = smoothstep(0.07, 0.18, rel) * near_fade * ink_amt;
			if (layer_amt > 0.0) {
				float step_px = clamp(0.32 / z * focal, 2.0, 11.0);
				float zs = lin_depth(texture(dtex, uv + sun_dir * step_px * px).r, INV_PROJECTION_MATRIX);
				float zs2 = lin_depth(texture(dtex, uv + sun_dir * step_px * 1.8 * px).r, INV_PROJECTION_MATRIX);
				float gap = max(z - zs, z - zs2);
				a_lay = smoothstep(0.35, 1.2, gap) * (1.0 - smoothstep(6.0, 18.0, gap)) * (1.0 - smoothstep(30.0, 110.0, z)) * layer_amt;
			}
		}
#endif
		if (ao_amount > 0.0) {
			float R = clamp(ao_radius / z * focal, 3.0, 48.0);
			float rot2 = hash12(uv * VIEWPORT_SIZE + 3.7) * 6.2832;
			float occ = 0.0;
			for (int i = 0; i < 8; i++) {
				float fi = float(i);
				float r = (fi + 0.6) / 8.6;
				float a = fi * 2.39996 + rot2;
				vec2 o = vec2(cos(a), sin(a)) * r * R * px;
				vec2 tap = uv + o;
				float zt = lin_depth(texture(dtex, tap).r, INV_PROJECTION_MATRIX);
				vec3 separation = view_point(tap, zt, PROJECTION_MATRIX) - centre;
				float above = dot(normal, separation);
				occ += smoothstep(0.05, ao_radius * 0.45, above) *
					(1.0 - smoothstep(ao_radius * 0.5, ao_radius * 1.5, length(separation)));
			}
			a_ao = clamp(occ / 8.0 * 1.6, 0.0, 1.0) * ao_amount;
		}
		a_h = clamp(1.0 - exp(-max(z - haze_start, 0.0) * haze_density), 0.0, haze_max);
	}
	a_ao = 1.0 - (1.0 - a_ao) * (1.0 - a_lay);   // the layer shadow darkens the same way the occlusion does
	float a = 1.0 - (1.0 - a_ao) * (1.0 - a_h);
	vec3 c = a > 0.0001 ? (mix(ao_col, layer_col, a_lay / max(a_ao, 0.0001)) * a_ao * (1.0 - a_h) + haze_col * a_h) / a : vec3(0.0);
	if (a_ink > 0.0) {
		float a2 = a_ink + a * (1.0 - a_ink);
		c = (ink_col * a_ink + c * a * (1.0 - a_ink)) / a2;
		a = a2;
	}
#ifdef FX_DOF
	ALBEDO = mix(base, c, a);
	ALPHA = 1.0;
#else
	ALBEDO = c;
	ALPHA = a;
#endif
}
