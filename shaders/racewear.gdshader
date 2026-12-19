// Rest coordinates follow the skinned mesh. The seams stay stitched to the cloth.
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D fabric : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D weave : hint_normal, filter_linear_mipmap_anisotropic;
uniform bool sleeve;
uniform vec2 bend;
uniform vec3 piping : source_color = vec3(0.94, 0.88, 0.73);
uniform vec3 team : source_color = vec3(0.75, 0.17, 0.075);
varying float crease;

void vertex() {
	crease = 0.0;
	if (sleeve) {
		float flex = mix(bend.x, bend.y, COLOR.r);
		float along = UV2.x;
		float weight = smoothstep(0.025, 0.075, along) * (1.0 - smoothstep(0.21, 0.31, along));
		float phase = along * 132.0 + UV2.y * 42.0 + flex * 2.8;
		crease = weight * (sin(phase) + 0.38 * sin(phase * 1.73)) * (0.65 + 0.35 * flex);
		VERTEX += NORMAL * (0.0028 * crease);
	}
}

void fragment() {
	vec3 base = texture(fabric, UV).rgb;
	float u = UV2.x;
	float v = abs(UV2.y);
	float aa = clamp(fwidth(u) + fwidth(v), 0.0005, 0.003);
	if (sleeve) {
		// Contrasting twill panels with bound seams and a double stripe above the cuff.
		float seam = v - 0.014 - 0.015 * u;
		float bib = abs(u - 0.078);
		float stripe = min(abs(bib - 0.010) - 0.002, abs(seam) - 0.0015);
		base = mix(base * vec3(0.68, 0.88, 1.06), team, 0.91 * smoothstep(-aa, aa, seam));
		base = mix(base, piping, 0.92 * (1.0 - smoothstep(-aa, aa, stripe)));
		// Rib knit follows the sleeve skin through wrist rotation. Fade the
		// fine ribs out at distance to avoid shimmer.
		float cuff = 1.0 - smoothstep(0.028, 0.032, u);
		float ribs = cos(UV2.y * 1450.0) * (1.0 - smoothstep(0.001, 0.003, aa));
		float stitch = 1.0 - smoothstep(0.0005, 0.0005 + aa, abs(u - 0.028));
		base = mix(base, team * (0.62 + 0.09 * ribs + 0.22 * stitch), cuff);
		base *= 1.0 + 0.24 * crease;
		ROUGHNESS = 0.86;
	} else {
		// Leather palm, shield-shaped back panel, knuckle piping and finger pads.
		float panel = max(abs(u - 0.053) - 0.034, v + abs(u - 0.053) * 0.44 - 0.031);
		float back = smoothstep(0.03, 0.40, COLOR.g);
		float chevron = abs(u + v * 0.52 - 0.066);
		float trim = min(abs(panel) - 0.0014, chevron - 0.003);
		base = mix(base, team, back * (1.0 - smoothstep(-aa, aa, panel)) * 0.91);
		base = mix(base, piping, back * (1.0 - smoothstep(-aa, aa, trim)) * 0.92);
		float band = abs(u - 0.032 - v * 0.32);
		base = mix(base, team, 0.86 * (1.0 - smoothstep(0.010, 0.010 + aa, band)));
		base = mix(base, piping, 0.85 * (1.0 - smoothstep(0.001, 0.001 + aa, abs(band - 0.011))));
		base *= 1.0 - 0.30 * smoothstep(0.094, 0.11, u);
		ROUGHNESS = 0.63;
	}
	ALBEDO = base;
	NORMAL_MAP = texture(weave, UV).rgb;
	NORMAL_MAP_DEPTH = 1.35;
}
