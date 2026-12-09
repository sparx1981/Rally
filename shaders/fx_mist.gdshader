// Ground mist: flat patches lying just above the terrain, fixed in the world (no billboarding), seen from any camera angle.
// The patch outline stays put while wisps drift through it. Fades out close to the camera and in the distance, and is
// dithered so the soft ramp does not band.
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D mist : filter_linear_mipmap, repeat_enable;
uniform vec3 col : source_color = vec3(0.94, 0.93, 0.9);
uniform float density = 0.4;
uniform float near_fade = 10.0;
uniform float far_fade = 300.0;
uniform vec2 drift = vec2(0.006, 0.0035);

varying float cam_dist;
varying float phase;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sz = length(MODEL_MATRIX[1].xyz);
	phase = INSTANCE_CUSTOM.x;
	float ang = phase * 6.2831853;
	vec2 loc = vec2(VERTEX.x * sx, VERTEX.y * sz);
	vec2 rot = vec2(loc.x * cos(ang) - loc.y * sin(ang), loc.x * sin(ang) + loc.y * cos(ang));
	vec3 world = origin + vec3(rot.x, 0.0, rot.y);
	cam_dist = length(world - INV_VIEW_MATRIX[3].xyz);
	POSITION = (sx > 0.01 && sx < 400.0) ? PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0) : vec4(2.0, 2.0, 2.0, 1.0);
}

void fragment() {
	vec4 base = texture(mist, UV);
	vec2 wuv = UV * 1.6 + vec2(phase * 3.7, phase * 1.9) + drift * TIME;
	float w1 = texture(mist, wuv).r;
	float w2 = texture(mist, wuv * 0.57 - drift * TIME * 0.6 + 0.31).r;
	float wisp = clamp(0.35 + 1.1 * (w1 * 0.6 + w2 * 0.4), 0.0, 1.4);
	float a = base.a * wisp * density;
	a *= smoothstep(near_fade, near_fade * 3.5, cam_dist) * (1.0 - smoothstep(far_fade * 0.7, far_fade, cam_dist));
	float d = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
	a += (d - 0.5) / 80.0 * step(0.002, a);
	ALBEDO = col * (0.9 + 0.1 * w1);
	ALPHA = clamp(a, 0.0, 0.7);
}
