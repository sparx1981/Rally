// Lab: brushed metal trim: a conductor with an anisotropic scratch pattern. Idea from 3d-metal-material.
shader_type spatial;
varying vec3 op;
void vertex() { op = VERTEX; }
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
void fragment() {
	float brush = h21(vec2(floor(op.y * 220.0), 3.0));
	float brush2 = h21(vec2(floor(op.y * 900.0), 7.0));
	vec3 base = vec3(0.86, 0.78, 0.62);   // brass
	ALBEDO = base * (0.85 + 0.15 * brush);
	METALLIC = 1.0;
	ROUGHNESS = 0.28 + brush2 * 0.22;
}
