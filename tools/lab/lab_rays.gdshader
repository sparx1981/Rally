// Lab: screen-space sun shafts. Bright sky is the light source, scenery (darker) blocks it. Idea from sparx1981/Skills (3d-sky-rays).
shader_type canvas_item;
uniform sampler2D scene : filter_linear, repeat_disable;
uniform vec2 sun_uv = vec2(0.5, 0.25);
uniform float density = 0.9;
uniform float decay = 0.94;
uniform float strength = 1.6;
uniform float threshold = 0.52;
uniform vec3 tint : source_color = vec3(1.0, 0.78, 0.5);
const int SAMPLES = 40;
void fragment() {
	vec2 uv = UV;
	vec2 step = (uv - sun_uv) * density / float(SAMPLES);
	vec2 s = uv;
	float w = 1.0, sum = 0.0, ws = 0.0;
	float jitter = fract(sin(dot(uv, vec2(12.9898, 78.233))) * 43758.5453);
	s -= step * jitter;
	for (int i = 0; i < SAMPLES; i++) {
		s -= step;
		if (s.x > 0.0 && s.x < 1.0 && s.y > 0.0 && s.y < 1.0) {
			vec3 c = texture(scene, s).rgb;
			float lum = dot(c, vec3(0.3, 0.55, 0.15));
			sum += max(lum - threshold, 0.0) * w;
		}
		ws += w;
		w *= decay;
	}
	float rays = sum / max(ws, 0.0001);
	float d = distance(uv * vec2(1.777, 1.0), sun_uv * vec2(1.777, 1.0));
	rays *= exp(-d * 0.9);
	vec3 base = texture(scene, uv).rgb;
	float lum0 = dot(base, vec3(0.3, 0.55, 0.15));
	// shafts fall on the scene but stay out of bright sky itself, and are damped on near dark foreground
	COLOR = vec4(base + tint * rays * strength * (1.0 - smoothstep(0.75, 1.0, lum0)), 1.0);
}
