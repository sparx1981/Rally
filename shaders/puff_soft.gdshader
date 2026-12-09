// Soft realistic puffs (dust, smoke, spray): camera-facing sprites cut from a Blender-baked atlas
// (tools/blender/make_fx.py). The atlas holds a lumpy view-space normal, so each puff is lit like a volume
// with the same wrap / leak model as the paper world. Row 0 = dust and smoke, row 1 = water mist.
shader_type spatial;
render_mode blend_mix, depth_draw_never, specular_disabled, cull_disabled, unshaded;

uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
uniform vec3 leak : source_color = vec3(0.627, 0.376, 0.172);
uniform vec3 tint : source_color = vec3(1.0);
uniform float row = 0.0;
uniform float wrap = 0.85;
uniform vec3 sun_dir = vec3(0.3, 0.8, 0.5);   // world direction towards the light
uniform vec3 tone = vec3(1.0);                // light colour x strength, so puffs darken at dusk

varying vec2 cell_uv;
varying float view_dist;

void vertex() {
	float span = max(length(MODEL_MATRIX[0].xyz), max(length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz)));
	float ang = INSTANCE_CUSTOM.x;
	float frame = mod(floor(INSTANCE_CUSTOM.z * 4.0), 4.0);
	cell_uv = (UV + vec2(frame, row)) * vec2(0.25, 0.5);
	mat4 mv = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	mv = mv * mat4(vec4(cos(ang), -sin(ang), 0.0, 0.0), vec4(sin(ang), cos(ang), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	mv = mv * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	vec4 view_pos = mv * vec4(VERTEX, 1.0);
	view_dist = length(view_pos.xyz);
	// Every authored puff is under three metres; drop a corrupt or incomplete instance.
	POSITION = (span > 0.0001 && span < 4.0) ? PROJECTION_MATRIX * view_pos : vec4(2.0, 2.0, 2.0, 1.0);
}

void fragment() {
	vec4 t = texture(atlas, cell_uv);
	float a = t.a * clamp(COLOR.a, 0.0, 1.0) * 1.35;
	a *= smoothstep(0.8, 2.4, view_dist);   // never blot out the cockpit camera
	// Lighting from the baked normal: rotate the sprite normal from view space into the world.
	vec3 n_view = vec3((t.rg - 0.5) * 2.0, 1.0);
	n_view = normalize(n_view);
	vec3 n_world = normalize((INV_VIEW_MATRIX * vec4(n_view, 0.0)).xyz);
	float nl = dot(n_world, normalize(sun_dir));
	float front = clamp((nl + wrap) / (1.0 + wrap), 0.0, 1.0);
	vec3 lit = mix(leak, vec3(1.0), front) * (0.55 + 0.45 * front);
	ALBEDO = tint * lit * (0.72 + 0.28 * t.b) * tone;
	ALPHA = clamp(a, 0.0, 1.0);
}
