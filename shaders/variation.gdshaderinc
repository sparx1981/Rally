// Breaking up repetition without new art: the same grain texture is shown twice, once straight and once rotated and
// rescaled, and a slow blotchy noise decides which one you see where. The blotches use scales that never line up, so no
// tile edge, no repeat and no grid shows from the high chase camera. A second, larger blotch gently shifts tone and warmth
// so long stretches of ground and road do not read as one flat print.

float var_blot(sampler2D n, vec2 p) {
	float a = texture(n, p * 0.0071 + vec2(0.13, 0.57)).r;
	vec2 r = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)) * p;
	float b = texture(n, r * 0.0123 + vec2(0.71, 0.29)).r;
	return a * 0.6 + b * 0.4;
}

// Fine paper grain: blends the straight copy with a rotated one (about 41 degrees, slightly different scale).
float var_fibre(sampler2D f, sampler2D n, vec2 p, float amount) {
	float f1 = texture(f, p * 0.5).r * 0.6 + texture(f, p * 1.83 + vec2(0.37, 0.11)).r * 0.4;
	if (amount <= 0.0) {
		return f1;
	}
	vec2 q = mat2(vec2(0.7547, -0.6561), vec2(0.6561, 0.7547)) * p;
	float f2 = texture(f, q * 0.56 + vec2(0.61, 0.23)).r * 0.6 + texture(f, q * 2.07 + vec2(0.13, 0.77)).r * 0.4;
	float m = smoothstep(0.42, 0.58, texture(n, p * 0.021 + vec2(0.4, 0.2)).r);
	return mix(f1, f2, m * amount);
}

// Large, soft patches of slightly lighter/darker and warmer/cooler surface (about 20 to 80 m across).
vec3 var_tone(vec3 c, sampler2D n, vec2 p, float amount) {
	if (amount <= 0.0) {
		return c;
	}
	float blot = var_blot(n, p);
	float warm = smoothstep(0.40, 0.65, texture(n, p * 0.0037 + vec2(0.52, 0.18)).r);
	c *= 1.0 + (blot - 0.5) * 0.24 * amount;
	c = mix(c, c * vec3(1.05, 1.0, 0.92), warm * 0.55 * amount);
	c = mix(c, c * vec3(0.95, 0.99, 1.04), (1.0 - warm) * 0.35 * amount);
	return c;
}

float verge_growth(sampler2D n, vec2 p) {
	float patch = texture(n, p * 0.42 + vec2(0.41, 0.68)).r;
	float blade = texture(n, p * 2.6).r;
	return smoothstep(0.39, 0.64, patch * 0.72 + blade * 0.28);
}

// Snow glitter: tiny sparkles that catch the light and twinkle, only on snow, only near the camera.
float snow_glint(vec2 p, float dist, float t) {
	vec2 cell = floor(p * 14.0);
	float h = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	float on = step(0.975, h);
	vec2 f = fract(p * 14.0) - 0.5;
	float spot = 1.0 - smoothstep(0.0, 0.22, length(f));
	float tw = pow(max(sin(t * (2.0 + h * 5.0) + h * 40.0), 0.0), 6.0);
	return on * spot * tw * (1.0 - smoothstep(18.0, 55.0, dist));
}
