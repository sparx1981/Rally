// A headlight beam seen through the air: only shows where there is something to catch it (rain, mist, dust), brightest
// along the axis and fading out at the edges, with distance and close to the camera. Additive and never drawn into depth.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 col : source_color = vec3(1.0, 0.93, 0.76);
uniform float k = 0.0;
uniform float boost = 1.0;   // one cone standing in for two, from the driver's seat
varying float far01;
void vertex() { far01 = 1.0 - UV.y; }
void fragment() {
	float facing = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	// Seen side-on the beam is brightest along its axis; seen along its length the sight line runs through more of it at the
	// edges, so a little of that is mixed in. The result never has a hard outline.
	float core = 0.55 * pow(facing, 1.6) + 0.45 * pow(1.0 - facing, 0.8) * smoothstep(0.0, 0.25, facing);
	float along = (0.25 + 0.75 * pow(1.0 - clamp(far01, 0.0, 1.0), 1.1)) * smoothstep(0.0, 0.05, far01) * smoothstep(1.0, 0.8, far01);
	float near_cam = smoothstep(1.5, 7.0, length(VERTEX));
	float a = along * (0.30 + 0.70 * core) * near_cam * k * 1.6 * boost;
	ALBEDO = col * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
