// Soft realistic puffs (dust, smoke, spray): camera-facing sprites cut from a Blender-baked atlas
// (tools/blender/make_fx.py). The atlas holds a lumpy view-space normal, so each puff is lit like a volume
// with the same wrap / leak model as the paper world. Row 0 = dust and smoke, row 1 = water mist.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;

uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float row = 0.0;
varying vec2 rotation;
varying vec2 cell_uv;
varying float view_dist;

void vertex() {
	float span = max(length(MODEL_MATRIX[0].xyz), max(length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz)));
	float ang = INSTANCE_CUSTOM.x;
	rotation = vec2(cos(ang), sin(ang));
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
	vec2 xy = (t.rg - 0.5) * 2.0;
	NORMAL = normalize(vec3(mat2(vec2(rotation.x,-rotation.y), rotation.yx) * xy, 1.0));
	float feather = 1.0 - smoothstep(0.26, 0.5, length(UV - 0.5));
	float distance_fade = smoothstep(0.75, 2.5, view_dist) * (1.0 - smoothstep(40.0, 95.0, view_dist));
	ALBEDO = tint * COLOR.rgb * (0.86 + 0.14 * t.b);
	ROUGHNESS = 1.0;
	ALPHA = t.a * clamp(COLOR.a, 0.0, 1.0) * feather * distance_fade;
}

void light() {
	// A broad diffuse lobe plus forward scatter when looking towards a source.
	float wrap = 0.62 + 0.30 * dot(NORMAL, LIGHT);
	float forward = pow(max(dot(-VIEW, LIGHT), 0.0), 5.0);
	float scatter = wrap + 0.58 * forward;
	DIFFUSE_LIGHT += LIGHT_COLOR * scatter * ATTENUATION / PI;
}
