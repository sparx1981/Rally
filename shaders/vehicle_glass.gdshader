shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

// Car glass: a tinted pane that mirrors the sky, with a sun glint streak so it still reads as glass at chase-camera size, and
// printed demister lines on the rear window. The panes are in car space (z forward), so a normal facing -z is the rear glass.
uniform vec3 sun_to = vec3(0.3, 0.6, 0.5);   // world direction towards the sun (the stage sets it for the paper material; the default is a plausible afternoon)
uniform float demister = 1.0;                // 0 hides the rear-window lines

varying vec3 obj_p;
varying vec3 obj_n;

void vertex() {
	obj_p = VERTEX;
	obj_n = NORMAL;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float edge = pow(1.0 - clamp(dot(n, normalize(VIEW)), 0.0, 1.0), 2.0);
	vec3 reflection = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz;
	float sky = smoothstep(-0.20, 0.65, reflection.y);
	ALBEDO = mix(vec3(0.09, 0.14, 0.17), vec3(0.50, 0.62, 0.67), sky);
	ROUGHNESS = 0.29;
	SPECULAR = 0.34;
	// A soft diagonal glint that slides across the pane as the car or camera turns, brightest where the mirrored sky meets the sun.
	float sun_d = max(dot(normalize(reflection), normalize(sun_to)), 0.0);
	float glint = pow(sun_d, 6.0) * 0.55 + pow(sun_d, 40.0) * 0.9;
	float band = 0.5 + 0.5 * sin((reflection.x * 5.0 + reflection.y * 9.0) * 1.7);
	EMISSION = vec3(1.0, 0.93, 0.80) * glint * (0.35 + 0.65 * band) * 0.5;
	float alpha = 0.34 + 0.38 * edge + sky * 0.08 + glint * 0.18;
	// Rear-window demister: thin dark horizontal lines across the pane, not near its frame.
	float rear = step(obj_n.z, -0.45) * step(abs(obj_n.x), 0.6);
	float lines = smoothstep(0.80, 0.86, fract(obj_p.y * 24.0)) * (1.0 - smoothstep(0.90, 0.97, fract(obj_p.y * 24.0)));
	float inside = 1.0 - smoothstep(0.55, 0.62, abs(obj_p.x) / max(0.001, 0.9));
	float d = lines * rear * inside * demister * (1.0 - smoothstep(0.12, 0.42, fwidth(obj_p.y) * 24.0));
	ALBEDO = mix(ALBEDO, vec3(0.03, 0.03, 0.035), d);
	alpha = max(alpha, d * 0.48);
	ALPHA = clamp(alpha, 0.0, 0.95);
}
