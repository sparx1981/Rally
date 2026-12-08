// Paper snow flake: a camera-facing square that the particle system turns and scales. Flakes inside the player's headlight
// beam light up, while the rest of the snow dims at night.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec4 base : source_color = vec4(0.97, 0.97, 1.0, 1.0);
uniform float dim = 1.0;
global uniform vec4 beam_o;
global uniform vec4 beam_d;
varying float lit;

void vertex() {
	vec3 center = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	float sc = length(MODEL_MATRIX[0].xyz);
	float ca = cos(INSTANCE_CUSTOM.x);
	float sa = sin(INSTANCE_CUSTOM.x);
	vec2 p = vec2(VERTEX.x * ca - VERTEX.y * sa, VERTEX.x * sa + VERTEX.y * ca) * sc;
	POSITION = PROJECTION_MATRIX * vec4(center + vec3(p, 0.0), 1.0);
	lit = 0.0;
	if (beam_d.w > 0.01) {
		vec3 rel = MODEL_MATRIX[3].xyz - beam_o.xyz;
		float dist = length(rel);
		float c = dot(rel / max(dist, 0.01), normalize(beam_d.xyz));
		lit = smoothstep(beam_o.w, beam_o.w + 0.03, c) * smoothstep(1.5, 4.5, dist) * (1.0 - smoothstep(22.0, 44.0, dist)) * beam_d.w;
	}
}

void fragment() {
	vec3 c = base.rgb * COLOR.rgb * dim;
	ALBEDO = c + (vec3(1.0, 0.93, 0.74) * 1.15 - c) * clamp(lit * 1.8, 0.0, 1.0);
}
