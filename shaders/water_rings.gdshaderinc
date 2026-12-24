// Shared by the sea and the streams.
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }

// Raindrops: each grid cell takes a drop every second or so, drawn as an expanding ring that fades as it grows.
float rain_rings(vec2 p, float rain, float t0) {
	float sum = 0.0;
	for (int layer = 0; layer < 2; layer++) {
		vec2 g = p * (layer == 0 ? 1.3 : 2.1) + vec2(float(layer) * 7.3, 0.0);
		vec2 cell = floor(g);
		vec2 f = fract(g) - 0.5 - (vec2(h21(cell + 3.0), h21(cell + 9.0)) - 0.5) * 0.5;
		float beat = t0 * 0.9 + h21(cell);
		float t = fract(beat);
		float on = step(1.0 - 0.55 * rain, h21(cell + 1.0 + floor(beat)));
		sum += (1.0 - smoothstep(0.0, 0.035, abs(length(f) - t * 0.42))) * (1.0 - t) * on;
	}
	return sum;
}
