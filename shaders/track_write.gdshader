// Writes the depth profile of a tyre track into the track map. Additive, so a second pass over the same track is deeper.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, depth_test_disabled;

void fragment() {
	float x = (UV.x - 0.5) * 2.0;
	float ax = abs(x);
	float trough = 1.0 - smoothstep(0.38, 0.66, ax);
	float rim = exp(-pow((ax - 0.82) / 0.15, 2.0));
	ALBEDO = vec3(trough * 0.5, rim * 0.5, 0.0);
}
