shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

void fragment() {
	float edge = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
	vec3 reflection = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	float sky = smoothstep(-0.20, 0.65, reflection.y);
	ALBEDO = mix(vec3(0.12, 0.17, 0.19), vec3(0.55, 0.66, 0.69), sky);
	ROUGHNESS = 0.22;
	SPECULAR = 0.46;
	ALPHA = 0.29 + 0.38 * edge + sky * 0.08;
}
