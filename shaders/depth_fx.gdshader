// Depth effects, drawn as one full-screen quad on the race camera (only when Settings > Depth effects is on):
//   - ambient occlusion: soft contact darkening in creases and under objects (8 depth taps, cool dark tone)
//   - aerial perspective: distance blends toward a cool haze colour, so far scenery thins and desaturates
//   - depth of field (FX_DOF variant): blur grows with distance from the car, in front and behind, with a depth-aware spiral
// Without FX_DOF the quad is a plain overlay (no screen copy). With it, the quad redraws the opaque scene processed, before
// the transparent things (particles, glass, glows) draw on top, so those stay crisp.
shader_type spatial;
//DEFINES
#ifdef FX_DOF
// The depth-of-field variant reads the screen copy, after which the phone's later (see-through) passes lost the opaque scene's depth
// and painted dirt overlays, water and glows over cars. It hands the scene depth back: the quad keeps the depth test (so it only
// ever writes where the buffer is empty or equal) and writes the very depth it read.
render_mode unshaded, depth_draw_always, cull_disabled, fog_disabled, shadows_disabled, blend_mix;
#else
render_mode unshaded, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled, blend_mix;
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
uniform float near_gain = 1.4;
uniform float cam_near = 0.3;
uniform int depth_mode = 0;                     // 0 = the engine's documented depth (phones); 1 = desktop software-GL mapping (dev renders only)
uniform vec2 car_uv = vec2(0.5, 0.6);           // where the player's car is on screen
uniform float car_z = 40.0;                     // its distance in front of the camera, metres (0 = effect off)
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
	if (depth_mode == 1) {
		return d <= 0.0001 ? cam_far : min(cam_near / (d + 0.00466), cam_far);
	}
	vec4 v = inv_proj * vec4(0.0, 0.0, d * 2.0 - 1.0, 1.0);
	return -v.z / v.w;
}

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = 1.0 / VIEWPORT_SIZE;
	// Self-check: the depth under the player's car must come out close to the car's real distance. If it does not (a device whose
	// depth texture is not what we expect), the whole effect draws nothing rather than a wrong picture.
	bool ok = false;
	for (int k = 0; k < 5; k++) {
		vec2 o = k == 0 ? vec2(0.0) : (k == 1 ? vec2(20.0, 0.0) : (k == 2 ? vec2(-20.0, 0.0) : (k == 3 ? vec2(0.0, 14.0) : vec2(0.0, -14.0))));
		float zc = lin_depth(texture(dtex, car_uv + o * (1.0 / VIEWPORT_SIZE)).r, INV_PROJECTION_MATRIX);
		if (zc > car_z * 0.72 && zc < car_z * 1.35) {
			ok = true;
		}
	}
	if (!ok || car_z < 2.0) {
		ALBEDO = vec3(0.0);
		ALPHA = 0.0;
		discard;
	}
	float d0 = texture(dtex, uv).r;
	float z = lin_depth(d0, INV_PROJECTION_MATRIX);
	float focal = PROJECTION_MATRIX[1][1] * 0.5 * VIEWPORT_SIZE.y;
	bool sky = z >= cam_far * 0.97;
	vec3 base = vec3(0.0);
#ifdef FX_DOF
	base = texture(stex, uv).rgb;
	if (!sky) {
		float coc = clamp(dof_k * focal * abs(z - focus_dist) / (z * max(focus_dist, 1.0)) * (z < focus_dist ? near_gain : 1.0), 0.0, dof_max_px);
		if (coc > 0.8) {
			vec3 acc = base;
			float wsum = 1.0;
			float rot = hash12(uv * VIEWPORT_SIZE) * 6.2832;
			for (int i = 0; i < 12; i++) {
				float fi = float(i);
				float r = sqrt((fi + 0.5) / 12.0) * coc;
				float a = fi * 2.39996 + rot;
				vec2 o = vec2(cos(a), sin(a)) * r * px;
				float zt = lin_depth(texture(dtex, uv + o).r, INV_PROJECTION_MATRIX);
				float coc_t = clamp(dof_k * focal * abs(zt - focus_dist) / (zt * max(focus_dist, 1.0)), 0.0, dof_max_px);
				// A tap only spreads onto this pixel if its own blur reaches this far: sharp foreground does not smear onto the background.
				float w = clamp(coc_t / max(r, 0.75), 0.0, 1.0);
				if (zt < z - 1.5) {
					w *= clamp(coc_t / max(r, 0.75), 0.0, 1.0);
				}
				acc += texture(stex, uv + o).rgb * w;
				wsum += w;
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
			float far_n = max(max(zl, zr), max(zu, zd));
			float rel = (far_n - z) / z;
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
				float zt = lin_depth(texture(dtex, uv + o).r, INV_PROJECTION_MATRIX);
				float dz = z - zt;   // positive: the neighbour is nearer the camera, so it could shade this pixel
				occ += smoothstep(0.04 * z * 0.02 + 0.03, ao_radius * 0.5, dz) * (1.0 - smoothstep(ao_radius * 1.2, ao_radius * 3.0, dz));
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
	DEPTH = d0;
#else
	ALBEDO = c;
	ALPHA = a;
#endif
}
