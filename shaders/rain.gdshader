// Camera-facing streak of fixed size. Particle instances supply only their centre.
// Streaks inside the player's headlight beam light up: warm and bright, while the rest of the rain dims at night.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec4 ink : source_color = vec4(0.78,0.82,0.86,1.0);
uniform float dim = 1.0;            // 1 = daylight; lower at dusk and night so the lit drops stand out
global uniform vec4 beam_o;         // xyz = where the headlight beam starts, w = cosine of the beam's half angle (outer)
global uniform vec4 beam_d;         // xyz = beam direction, w = how strongly the air shows the beam (0 = lamps off)
varying float lit;

void vertex() {
	vec3 center = MODELVIEW_MATRIX[3].xyz;
	vec3 fall = (VIEW_MATRIX * vec4(-0.12,1.0,-0.05,0.0)).xyz;
	vec2 transverse = vec2(fall.y,-fall.x);
	transverse /= max(length(transverse),0.01);
	vec3 point = center + vec3(transverse*VERTEX.x,0.0) + fall*VERTEX.y;
	// Inactive CPU particles have zero scale. Near-plane streaks can occupy
	// most of a phone screen, so omit rain falling inside the lens envelope.
	float scale = length(MODEL_MATRIX[0].xyz);
	POSITION = (scale>0.01 && scale<2.0 && center.z < -1.3)
		? PROJECTION_MATRIX*vec4(point,1.0) : vec4(2.0,2.0,2.0,1.0);
	lit = 0.0;
	if (beam_d.w > 0.01) {
		vec3 rel = MODEL_MATRIX[3].xyz - beam_o.xyz;
		float dist = length(rel);
		float c = dot(rel / max(dist, 0.01), normalize(beam_d.xyz));
		lit = smoothstep(beam_o.w, beam_o.w + 0.03, c) * smoothstep(1.5, 4.5, dist) * (1.0 - smoothstep(22.0, 44.0, dist)) * beam_d.w;
	}
}

void fragment() {
	vec3 c = ink.rgb * dim;
	ALBEDO = c + (vec3(1.0, 0.93, 0.74) * 1.15 - c) * clamp(lit * 1.8, 0.0, 1.0);
}
