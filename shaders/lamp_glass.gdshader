// A car lamp seen close to: ridged clear glass with a cut-paper rim, and behind it a pleated foil bowl and a bulb. The bowl is worked out
// along the bent line of sight, so it shifts as you move round the lamp. Only for photo mode and the car choice page: too dear for a race.
// UV: across the glass, -1 to 1, or beyond that for its edge. UV2: half its width and height in metres.
// COLOR: tint of the glass; alpha: the sort of lamp (tenths) as in tools/blender/find_lamps.py.
shader_type spatial;
render_mode cull_back;

uniform vec3 horizon : source_color = vec3(0.86, 0.85, 0.82);
uniform vec3 zenith : source_color = vec3(0.45, 0.62, 0.80);
uniform float lit : hint_range(0.0, 1.0) = 0.0;
const float GLASS = 1.0 / 1.45;
const float DEEP = 0.80;            // depth of the bowl against its radius
const vec3 BULB = vec3(0.0, 0.0, -0.40);

varying vec3 at;                    // in the lamp's own directions: x across, y up, z out
varying vec3 eye;
varying mat3 own;

void vertex() {
	own = mat3(TANGENT, cross(NORMAL, TANGENT), NORMAL);
	vec3 cam = (inverse(MODEL_MATRIX) * INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	at = VERTEX * own;
	eye = cam * own;
}

vec3 sky(vec3 d) {
	vec3 up = mix(horizon, zenith, smoothstep(0.1, 0.9, d.y));
	return mix(vec3(0.30, 0.25, 0.20), up, smoothstep(-0.25, 0.12, d.y));
}

// How near a line of sight passes to the bulb.
float past_bulb(vec3 from, vec3 dir) {
	vec3 to = BULB - from;
	return length(to - dir * max(dot(to, dir), 0.0));
}

void fragment() {
	int sort = int(COLOR.a * 10.0 + 0.5);
	vec2 half_size = abs(UV2);
	float small = min(half_size.x, half_size.y);
	vec3 v = normalize(eye - at);
	bool round_one = sort == 0 || sort == 4 || sort == 5;

	// The rim: a ring of cut card with its printed dark edge.
	vec2 m = abs(UV) * half_size;
	float inside = round_one ? (1.0 - length(UV)) * small : min(half_size.x - m.x, half_size.y - m.y);
	float px = max(fwidth(inside), 0.0002);
	float rim_wide = min(small * 0.13, 0.010);
	float card = 1.0 - smoothstep(-px, px, inside - rim_wide);
	float ink = 1.0 - smoothstep(0.0, px * 1.5, abs(inside - rim_wide) - rim_wide * 0.14);

	// Long lamps are made of several cells, each with a bowl and a bulb of its own.
	vec2 cells = max(round(half_size / small), vec2(1.0));
	if (sort == 3) {
		cells = max(round(half_size / small * 0.8), vec2(1.0));
	}
	vec2 g = (UV * 0.5 + 0.5) * cells;
	vec2 cell = clamp(floor(g), vec2(0.0), cells - 1.0);
	vec2 p = (g - cell) * 2.0 - 1.0;
	float wall = max(abs(p.x) * step(1.5, cells.x), abs(p.y) * step(1.5, cells.y));

	// The shape of the glass: a dome with ridges pressed into it.
	vec2 slope = UV * 0.30;
	float pitch = 0.0;
	if (sort == 0 || sort == 1) {
		pitch = UV.x * half_size.x / 0.0125;                // upright flutes, straighter in the middle block
		float block = step(max(abs(UV.x), abs(UV.y) * 1.3), 0.42);
		slope.x += sin(pitch * TAU) * mix(0.42, 0.16, block);
		slope.y += block * sin(UV.y * half_size.y / 0.016 * TAU) * 0.22;
	} else if (sort == 4) {
		float r = length(UV);
		pitch = r * 5.0;
		slope += (fract(pitch) - 0.5) * 0.75 * UV / max(r, 0.05);   // stepped rings, as on a driving lamp
	} else {
		vec2 k = UV * half_size / 0.0105;
		pitch = max(k.x, k.y);
		slope += (abs(fract(k) - 0.5) * 2.0 - 0.5) * 0.55;          // small pyramids
	}
	slope *= mix(1.0, 0.25, smoothstep(0.35, 1.0, fwidth(pitch)));
	vec3 n = normalize(vec3(slope, 1.0));

	// Through the glass to the bowl.
	vec3 d = refract(-v, n, GLASS);
	d.z = min(d.z, -0.15);
	float a = DEEP * dot(d.xy, d.xy);
	float b = 2.0 * DEEP * dot(p, d.xy) - d.z;
	float c = DEEP * (min(dot(p, p), 0.96) - 1.0);
	float t = -2.0 * c / (b + sqrt(max(b * b - 4.0 * a * c, 0.0)));
	vec3 q = vec3(p, 0.0) + d * t;
	vec3 bowl_n = normalize(vec3(-2.0 * DEEP * q.xy, 1.0));
	// Foil folded into pleats: each side of a fold leans the other way.
	float turn = atan(q.y, q.x) / TAU * 18.0;
	float side = fract(turn) < 0.5 ? 1.0 : -1.0;
	vec2 round_it = vec2(-q.y, q.x) / max(length(q.xy), 0.05);
	bowl_n = normalize(bowl_n + vec3(round_it * side * 0.24, 0.0));
	vec3 r = reflect(d, bowl_n);
	vec3 foil = sky(r) * vec3(1.06, 1.04, 0.98) * (0.70 + 0.30 * smoothstep(0.0, 0.7, -q.z / DEEP + 0.35));
	foil += pow(max(dot(r, normalize(vec3(0.35, 0.72, 0.60))), 0.0), 14.0) * 0.55;
	float crease = abs(fract(turn * 2.0) - 0.5) * 2.0;
	foil *= 1.0 - 0.22 * smoothstep(0.82, 1.0, crease) * smoothstep(0.1, 0.3, length(q.xy));

	// The bulb, and its image going round the bowl.
	vec3 warm = vec3(1.0, 0.80, 0.46);
	float direct = 1.0 - smoothstep(0.17, 0.21, past_bulb(vec3(p, 0.0), d));
	float image = 1.0 - smoothstep(0.10, 0.42, past_bulb(q, r));
	vec3 inside_col = mix(foil, warm * 0.95, image * 0.45);
	inside_col = mix(inside_col, mix(vec3(0.99, 0.93, 0.74), vec3(0.62, 0.45, 0.24), 0.5 - 0.5 * n.y - 0.3 * d.y), direct);
	inside_col *= 1.0 - 0.55 * smoothstep(0.86, 0.98, wall);

	vec3 tint = COLOR.rgb;
	if (sort == 2 && cells.x > 1.5) {
		// Tail lamps: the reversing light is the cell nearest the number plate, an indicator the outermost.
		float inner = at.x > 0.0 ? cell.x : cells.x - 1.0 - cell.x;
		tint = inner < 0.5 ? vec3(0.96, 0.94, 0.88) : (inner > cells.x - 1.5 && cells.x > 2.5 ? vec3(1.0, 0.50, 0.10) : tint);
	}
	bool rear = sort == 2 || sort == 5 || (sort == 3 && tint.g < 0.5);
	vec3 col = inside_col * tint;
	if (rear) {
		col = mix(col, tint * 0.42, 0.35);                     // coloured glass is thicker to look through
	}
	// Every second face of the ridges is a little darker, like scored card.
	col *= 0.93 + 0.14 * clamp(n.y * 0.6 + n.x + 0.5, 0.0, 1.0);

	// The outside of the glass: sky at the edges, and a crescent of light with a cut edge that slides as you move.
	vec3 dome = normalize(vec3(UV * 0.45, 1.0));
	float graze = pow(1.0 - clamp(dot(dome, v), 0.0, 1.0), 3.0);
	col = mix(col, sky(reflect(-v, dome)), clamp(0.05 + graze * 0.7, 0.0, 0.6));
	vec2 slide = UV - v.xy * 0.30;
	float glint = round_one ? (step(length(slide - vec2(-0.06, 0.05)), 0.80) - step(length(slide - vec2(0.05, -0.08)), 0.80)) : step(abs(slide.x * half_size.x / small + slide.y * 0.7 + 0.35), 0.13);
	glint = clamp(glint, 0.0, 1.0) * step(0.0, slide.y + 0.15);
	col = mix(col, vec3(1.0, 0.99, 0.95), glint * (rear ? 0.26 : 0.42));

	col = mix(col, rear ? vec3(0.20, 0.17, 0.16) : vec3(0.90, 0.86, 0.76), card);
	col = mix(col, vec3(0.13, 0.10, 0.09), ink);
	if (UV2.x < 0.0) {
		col = rear ? vec3(0.16, 0.12, 0.11) : vec3(0.52, 0.45, 0.35);     // cut edge
		direct = 0.0;
		image = 0.0;
		card = 1.0;
	}
	ALBEDO = col;
	vec3 seen = normalize(vec3(dome.xy + n.xy * 0.25, 1.0));
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(own * seen, 0.0)).xyz);
	ROUGHNESS = mix(0.18, 0.9, card);
	SPECULAR = 0.5;
	EMISSION = (rear ? tint * 0.7 : warm * 0.55) * lit * (1.0 - card) * (0.22 + direct * 1.6 + image * 0.7);
}

void light() {
	// Card is lit softly round corners (as in paper.gdshader); glass adds a tight spark of the sun.
	float front = clamp((dot(NORMAL, LIGHT) + 0.4) / 1.4, 0.0, 1.0);
	DIFFUSE_LIGHT += front * LIGHT_COLOR * mix(0.35, 1.0, ATTENUATION) / PI;
	float spark = pow(max(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0), mix(180.0, 8.0, ROUGHNESS));
	SPECULAR_LIGHT += spark * (1.0 - ROUGHNESS) * LIGHT_COLOR * ATTENUATION * 0.6;
}
