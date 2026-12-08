// Developer check: can a shader on this device read the scene's depth? Writes the raw depth value as a two-channel
// number (red = whole 1/255 steps, green = the fraction) so a script can read it back and compare near and far walls.
shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;
uniform sampler2D dtex : hint_depth_texture, filter_nearest;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);
}

void fragment() {
	float e = clamp(texture(dtex, SCREEN_UV).r, 0.0, 1.0);
	float hi = floor(e * 255.0) / 255.0;
	ALBEDO = vec3(hi, fract(e * 255.0), 0.0);
	ALPHA = 0.9999;   // drawn in the transparent pass, after the scene has written its depth
}
