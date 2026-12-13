shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled;
uniform float bounce;
varying float bank_light;

void vertex() {
	// Combine overhead spill with a softer return from the arena floor.
	bank_light = COLOR.a * (.62 + .38 * NORMAL.y);
}

void fragment() {
	vec3 cloth = COLOR.rgb;
	if (OUTPUT_IS_SRGB) {
		cloth = sqrt(max(cloth, vec3(0.)));
	}
	vec3 wash = vec3(.32, .34, .39) + vec3(1.15, 1.06, .95) * bank_light;
	ALBEDO = cloth * mix(vec3(.82), wash, bounce);
}
