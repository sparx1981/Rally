// Lab: relight a painted card. A height map is taken from the painting's own luminance, so a moving light (the phone's
// tilt) slides a highlight across it. Idea from sparx1981/Skills (relight-painted-surfaces).
shader_type canvas_item;
uniform sampler2D art : filter_linear;
uniform vec2 light = vec2(0.3, 0.3);   // light position over the card, 0..1
uniform float relief = 5.0;
uniform float spec_gain = 0.5;
float lum(vec2 uv) { return dot(texture(art, uv).rgb, vec3(0.3, 0.55, 0.15)); }
void fragment() {
	vec2 uv = UV;
	vec2 px = vec2(1.0 / 420.0);
	float hx = lum(uv + vec2(px.x, 0.0)) - lum(uv - vec2(px.x, 0.0));
	float hy = lum(uv + vec2(0.0, px.y)) - lum(uv - vec2(0.0, px.y));
	vec3 n = normalize(vec3(-hx * relief, -hy * relief, 0.35));
	vec3 L = normalize(vec3(light - uv, 0.55));
	float diff = clamp(dot(n, L), 0.0, 1.0);
	float spec = pow(clamp(dot(reflect(-L, n), vec3(0.0, 0.0, 1.0)), 0.0, 1.0), 14.0);
	float falloff = exp(-distance(uv, light) * 1.6);
	vec3 base = texture(art, uv).rgb;
	COLOR = vec4(base * (0.72 + 0.55 * diff * falloff) + vec3(1.0, 0.95, 0.85) * spec * spec_gain * falloff, 1.0);
}
