// Lab: procedural timber: growth rings bent by a slow warp, pores, and a satin finish. Idea from 3d-wood-material.
shader_type spatial;
varying vec3 op;
void vertex() { op = VERTEX; }
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h21(i), h21(i+vec2(1,0)), f.x), mix(h21(i+vec2(0,1)), h21(i+vec2(1,1)), f.x), f.y); }
void fragment() {
	vec2 q = op.xz * 3.0;
	float warp = vn(q * 0.8 + op.y * 0.3) * 1.4;
	float r = length(vec2(q.x * 0.35 + warp, q.y)) * 6.0;
	float ring = smoothstep(0.35, 0.8, abs(fract(r) - 0.5) * 2.0);
	float pores = step(0.82, vn(vec2(op.y * 50.0, q.x * 6.0)));
	vec3 light = vec3(0.78, 0.55, 0.30);
	vec3 dark = vec3(0.44, 0.26, 0.12);
	vec3 col = mix(light, dark, ring * 0.7);
	col *= 1.0 - pores * 0.25;
	ALBEDO = col;
	ROUGHNESS = 0.45 + ring * 0.2;
	SPECULAR = 0.5;
}
