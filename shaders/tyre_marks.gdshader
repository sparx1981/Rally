shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec4 rubber : source_color;
uniform float clock_s;
uniform bool snow = false;
uniform vec3 soft_col = vec3(0.97, 0.98, 1.0);       // the surface colour the pressed track is drawn in (snow, mud, gravel)
uniform vec3 soft_trough = vec3(0.66, 0.80, 1.0);    // how the bottom of the trough tints that colour
uniform vec3 sun_dir = vec3(0.3, 0.8, 0.5);    // world direction towards the light
uniform vec3 tone = vec3(1.0);   // light colour x strength, so tracks darken at dusk
varying vec3 mark;
varying vec3 right_w;
varying vec3 wp;
varying vec3 fwd_w;
uniform sampler2D tread_tex : filter_linear_mipmap, repeat_enable;   // baked tyre tread print (tools/blender/make_fx.py)
uniform vec4 win = vec4(0.0, 0.0, 48.0, 0.0);

void vertex() {
	mark = INSTANCE_CUSTOM.xyz; // wetness, time laid, wet strip flag
	right_w = normalize(MODEL_MATRIX[0].xyz);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	fwd_w = normalize(MODEL_MATRIX[2].xyz);
	// Marks lie a hair above the road and its surface overlay: pull them a little nearer along the view ray so the phone's depth buffer
	// never lets the overlay cut them into stair-stepped diagonal slivers (ramps, crests, bridge entrances).
	vec4 vv = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vv.xyz *= 0.994;
	POSITION = PROJECTION_MATRIX * vv;
}

// Pressed snow: a trough with raised rims. The profile is lit as if it were real geometry, so the walls facing the sun
// glow, the walls facing away fall into blue shadow, and the rims stand proud.
float snow_h(float x) {
	float ax = abs(x);
	return -0.30 * (1.0 - smoothstep(0.38, 0.66, ax)) + 0.16 * exp(-pow((ax - 0.82) / 0.15, 2.0));
}

void fragment() {
	if (snow) {
		if (win.w > 0.5 && abs(wp.x - win.x) < win.z * 0.94 && abs(wp.z - win.y) < win.z * 0.94) {
			discard;   // the depth map draws this stretch of track
		}
		float x = (UV.x - 0.5) * 2.0;
		float e = 0.02;
		float slope = (snow_h(x + e) - snow_h(x - e)) / (2.0 * e);
		vec3 up = vec3(0.0, 1.0, 0.0);
		vec3 sun = normalize(sun_dir);
		vec3 n = normalize(up - right_w * slope * 2.4);
		float d = dot(n - up, sun);                        // brighter on sun-facing walls, darker on the far wall
		float trough = 1.0 - smoothstep(0.36, 0.64, abs(x));
		float shade = clamp(0.80 + 3.4 * d, 0.38, 1.12);
		vec3 col = soft_col * shade;
		col = mix(col, col * soft_trough, trough * 0.85);   // compressed snow reads blue
		float groove = smoothstep(0.55, 0.9, abs(x)) * (1.0 - smoothstep(0.9, 1.0, abs(x)));
		col *= 1.0 - 0.10 * (1.0 - groove) * trough;
		// Tread print pressed into the trough, running continuously along the track.
		float tread = texture(tread_tex, vec2(clamp(x * 0.5 + 0.5, 0.0, 1.0), dot(wp, fwd_w) * 2.6)).r;
		col *= mix(1.0, 0.70 + 0.42 * tread, trough * 0.8);
		ALBEDO = col * tone * 1.7;
		ALPHA = 0.92 * smoothstep(0.0, 0.07, min(UV.x, 1.0 - UV.x)) * smoothstep(0.0, 0.16, min(UV.y, 1.0 - UV.y));
	} else {
		float edge = smoothstep(0.0, 0.13, min(UV.x, 1.0 - UV.x));
		float wet_alpha = mark.x * (1.0 - smoothstep(3.0, 17.0, clock_s - mark.y));
		ALBEDO = mix(rubber.rgb, vec3(0.06, 0.075, 0.08), mark.z);
		ALPHA = mix(0.60, wet_alpha * 0.53, mark.z) * edge;
	}
}
