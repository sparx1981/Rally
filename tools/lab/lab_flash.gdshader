// Lab: a pointer (or phone-tilt) flashlight across a group of cards: it warms the paper surface and lights the nearest
// stretch of each card's border, including borders on the far side of a gutter. Idea from sparx1981/Skills
// (gradient-border-flashlight).
shader_type canvas_item;
uniform vec2 size = vec2(300.0, 200.0);
uniform vec2 light_px = vec2(0.0);       // light position in this card's pixels (may be outside the card)
uniform float radius = 260.0;
uniform vec3 paper : source_color = vec3(0.953, 0.914, 0.839);
uniform vec3 ink : source_color = vec3(0.353, 0.227, 0.133);
uniform vec3 glow : source_color = vec3(1.0, 0.86, 0.55);
float sd_round(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
void fragment() {
	vec2 px = UV * size;
	float d = sd_round(px - size * 0.5, size * 0.5 - 2.0, 14.0);
	float a = 1.0 - smoothstep(-1.0, 1.0, d);
	float border = (1.0 - smoothstep(0.0, 2.0, abs(d + 3.0)));
	float near = 1.0 - smoothstep(0.0, radius, distance(px, light_px));
	vec3 col = paper * (0.94 + 0.06 * near) + glow * pow(near, 2.0) * 0.20;
	col = mix(col, ink, border * (0.55 - 0.35 * near));
	// the rim catches the light: a bright warm edge where the border is near the lamp
	col += glow * border * pow(near, 1.4) * 1.1;
	COLOR = vec4(col, a);
}
