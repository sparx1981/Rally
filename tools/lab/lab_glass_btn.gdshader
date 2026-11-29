// Lab: a liquid-glass button. It bends the live backdrop through a rounded lip, with a rim highlight. Idea from
// sparx1981/Skills (refract-liquid-glass, shade-glass-button-press).
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec2 size = vec2(300.0, 150.0);
uniform float radius = 36.0;
uniform float lip = 26.0;
uniform float bend = 0.045;
uniform float press = 0.0;
uniform vec3 tint : source_color = vec3(1.0, 0.95, 0.88);
float sdf(vec2 p) { vec2 q = abs(p) - size * 0.5 + vec2(radius); return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius; }
void fragment() {
	vec2 p = (UV - 0.5) * size;
	float d = sdf(p);                       // negative inside
	if (d > 0.0) { discard; }
	float edge = clamp(-d / lip, 0.0, 1.0);   // 0 at the rim, 1 in the flat middle
	vec2 grad = normalize(vec2(sdf(p + vec2(1, 0)) - sdf(p - vec2(1, 0)), sdf(p + vec2(0, 1)) - sdf(p - vec2(0, 1))) + 1e-5);
	float lens = pow(1.0 - edge, 2.0);
	vec2 off = -grad * lens * bend * (1.0 + press * 0.6) * vec2(size.y / size.x, 1.0) * 6.0;
	vec3 sc = textureLod(screen_tex, SCREEN_UV + off, 0.0).rgb;
	vec3 blur = textureLod(screen_tex, SCREEN_UV + off, 2.5).rgb;
	vec3 col = mix(sc, blur, 0.45) * tint * (0.86 - press * 0.1);
	float rim = pow(1.0 - edge, 3.0);
	float spec = pow(clamp(dot(-grad, normalize(vec2(-0.6, -0.8))), 0.0, 1.0), 3.0) * rim;
	col += vec3(1.0) * (rim * 0.22 + spec * 0.55);
	COLOR = vec4(col, 0.96);
}
