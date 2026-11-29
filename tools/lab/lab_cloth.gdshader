// Lab: woven banner cloth. A thread weave in the albedo and normal, a soft sheen, light coming through thin fabric,
// and wind that grows towards the free edge. Idea from sparx1981/Skills (3d-cloth-material).
shader_type spatial;
render_mode cull_disabled;
uniform vec3 base : source_color = vec3(0.78, 0.25, 0.18);
uniform float wind = 1.0;
uniform float tm = 0.0;
varying vec2 vuv;
void vertex() {
	vuv = UV;
	float free_edge = UV.x;
	float w = sin(UV.x * 7.0 - tm * 3.2 + UV.y * 2.0) * 0.18 + sin(UV.x * 13.0 - tm * 5.1) * 0.05;
	VERTEX.z += w * free_edge * wind;
	VERTEX.y += sin(UV.x * 5.0 - tm * 2.7) * 0.05 * free_edge * wind;
}
void fragment() {
	vec2 g = vuv * vec2(260.0, 150.0);
	float warp = 0.5 + 0.5 * sin(g.x * 6.2832);
	float weft = 0.5 + 0.5 * sin(g.y * 6.2832);
	float over = step(0.5, fract(floor(g.x) * 0.5 + floor(g.y) * 0.5)) ;
	float weave = mix(warp, weft, over);
	vec3 col = base * (0.78 + 0.28 * weave);
	// a printed stripe
	col = mix(col, vec3(0.96, 0.92, 0.82), smoothstep(0.46, 0.5, abs(vuv.y - 0.5)) * 0.0 + step(abs(vuv.y - 0.5), 0.09));
	ALBEDO = col;
	ROUGHNESS = 0.85;
	NORMAL_MAP_DEPTH = 0.0;
	// the sun shines through thin cloth
	vec3 L = normalize(vec3(0.3, 0.5, -0.7));
	float through = max(dot(-NORMAL, L), 0.0);
	EMISSION = col * through * 0.45 * (0.7 + 0.3 * weave);
	SPECULAR = 0.35;
	SPECULAR = 0.35;
}
