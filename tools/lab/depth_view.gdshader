// Dev only: draws the scene's linear depth as a grey image (near = black, far = white, log scale) for offline mock-ups.
shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;
uniform sampler2D dtex : hint_depth_texture, filter_nearest;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);
}

void fragment() {
	float d = texture(dtex, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV, d) * 2.0 - 1.0;
	vec4 v = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float lin = -v.z / v.w;
	float e = clamp(log(1.0 + lin) / log(1.0 + 1500.0), 0.0, 1.0);
	float hi = floor(e * 255.0) / 255.0;
	ALBEDO = vec3(hi, fract(e * 255.0), 0.0);   // red = coarse, green = fine: 16-bit depth across two channels
}
