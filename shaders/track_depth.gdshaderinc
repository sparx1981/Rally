// Tracks pressed into a soft surface (snow today). A top-down depth camera follows the player and writes every tyre
// track into track_map (R = how deep the trough is, G = how high the rim is). Shaders that include this bend their
// lighting around it, so the ground really shows a lit trough with raised rims, in daylight and under headlights.
uniform sampler2D track_map : filter_linear, repeat_disable;
uniform vec4 track_win = vec4(0.0, 0.0, 48.0, 0.0);   // centre x, centre z, half size (m), enabled
uniform float track_relief = 3.2;
uniform vec3 track_tint = vec3(0.80, 0.88, 1.0);     // colour of the trough floor (blue for snow, brown for wet earth)

float track_height(vec2 tuv) {
	vec4 s = texture(track_map, tuv);
	return -0.11 * clamp(s.r * 2.0, 0.0, 1.5) + 0.055 * clamp(s.g * 2.0, 0.0, 1.5);
}

// Adjusts the albedo and the view-space normal for the tracks under this world position.
void track_shade(vec2 xz, inout vec3 albedo, inout vec3 normal_view, mat4 view_m, mat4 inv_view_m) {
	if (track_win.w < 0.5) {
		return;
	}
	vec2 tuv = (xz - track_win.xy) / (2.0 * track_win.z) + 0.5;
	if (tuv.x < 0.03 || tuv.y < 0.03 || tuv.x > 0.97 || tuv.y > 0.97) {
		return;
	}
	float texel = 1.0 / 1024.0;
	float wt = 2.0 * track_win.z * texel;
	float hx = (track_height(tuv + vec2(texel, 0.0)) - track_height(tuv - vec2(texel, 0.0))) / (2.0 * wt);
	float hz = (track_height(tuv + vec2(0.0, texel)) - track_height(tuv - vec2(0.0, texel))) / (2.0 * wt);
	float trough = clamp(texture(track_map, tuv).r * 2.0, 0.0, 1.0);
	vec3 wn = normalize((inv_view_m * vec4(normal_view, 0.0)).xyz);
	wn = normalize(wn + vec3(-hx, 0.0, -hz) * track_relief);
	normal_view = normalize((view_m * vec4(wn, 0.0)).xyz);
	albedo = mix(albedo, albedo * track_tint, trough * 0.95) * (1.0 - 0.16 * trough);
}
