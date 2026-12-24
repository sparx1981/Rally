// Paper card material (papercraft skill, look.md section 2 / engines.md section 2):
// diffuse only, wrap-lit soft terminator, shadows that leak the world's colour instead of going
// grey, a quiet two-scale fibre fixed to the surface. Vertex alpha 0 marks a lit (glowing) pane.
shader_type spatial;
render_mode diffuse_lambert, cull_back;
//DEFINES
#ifdef HOPPER
uniform sampler2D hopper_color : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D hopper_detail : filter_linear_mipmap, repeat_disable;
uniform float hopper_relief = 0.0;
#ifndef HOPPER_EXTERIOR
uniform float wheel_span = 0.0;
varying vec3 cockpit_map;
#endif
#endif

uniform vec3 leak : source_color = vec3(0.627, 0.376, 0.172);
uniform float wrap = 0.3;
uniform sampler2D fibre : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float fibre_amount = 0.09;
uniform float fibre_scale = 0.55;
uniform float glow = 0.0;
uniform vec3 wear_tint = vec3(1.0);   // per-stage tint of weathering (rust, moss, grime: vertex alpha 0.42 from tools/blender/make_props.py)
uniform float ao_amount = 1.0;   // strength of the ambient occlusion baked into vertex alpha by tools/blender/make_props.py (alpha = 1 - 0.45 * occlusion)
uniform float winter = 0.0;
uniform float car_relief = 0.0;      // cars only: upholstery weave and grain inside, tread blocks and sidewall ridges on the tyres
uniform float building = 0.0;        // 1 on the material that houses, barns and cabins use: brick, roof tiles and plank relief apply to nothing else
uniform float relief = 0.0;          // surface relief: roof tiles, brick courses and plank edges catch the light
uniform vec3 roof_lin : source_color = vec3(0.45, 0.09, 0.04);
uniform vec3 wall_lin : source_color = vec3(0.86, 0.77, 0.58);
uniform float edge_sheen = 0.0;      // 0..1: card edges and bevels that face the light pick up a pale sheen, fading out with distance (Ultra)
uniform float car_paint = 0.0;       // cars only: a clear-coat sheen on the paint (sky reflected at grazing angles, a tight sun glint); 0 = flat paper
uniform float dirt : hint_range(0.0, 1.0) = 0.0;   // mud and dust thrown up onto the cars (set on the car material only)
uniform vec3 dirt_col : source_color = vec3(0.36, 0.26, 0.17);   // wet mud, in the stage's own colour
uniform vec3 dust_col : source_color = vec3(0.78, 0.69, 0.54);   // the same soil dry and pale
uniform vec2 axles = vec2(100.0);   // the front and rear axles along the body: mud lands thickest just behind each wheel
uniform float dirt_wet : hint_range(0.0, 1.0) = 0.5;   // how much of what is on the car is wet mud rather than dust
uniform float stone_relief = 0.0;  // dry-stone walls and bridge stones get a real relief of rounded blocks
uniform float wet_stone = 0.0;     // rain: stone and cobbles darken and take a sheen of sky and lamp light
uniform float flutter = 0.0;      // cloth flags: a travelling ripple that grows away from the pole
uniform float backlit = 0.0;                       // thin paper glows where the sun shines through it from behind
uniform vec3 sun_to = vec3(0.3, 0.6, 0.5);          // world direction towards the sun
uniform vec3 sun_tint : source_color = vec3(1.0, 0.72, 0.42);   // 0 = the stage's own season, 1 = settled snow on every upward-facing surface
uniform vec3 rim_color : source_color = vec3(1.0, 0.85, 0.65);
uniform float sway = 0.0;         // wind sway for plants (0 = rigid)
uniform float edge_dark = 0.0;    // darkened silhouette edge for cars and big props
uniform float cockpit_flat = 0.0;   // the cockpit interior only: soften the sun's shadow edges, which crawl and flicker on thin dial rings
uniform float rim = 0.0;   // 1 on the car material only
uniform float night_lift = 0.0;   // car material only: a faint self-light at night so the car reads from overhead views, where the headlights do not reach it
uniform float car_grime = 0.5;   // cars only: a gradient of road dust and mud up from the sills and around the wheel arches, 0 = clean
uniform float pbr_amount = 1.0;   // cars baked from assets/cars/*.glb only: strength of the per-material look (UV2.y = class 0.1 paint, .2 trim, .3 metal, .4 lamp, .5 rubber)
uniform sampler2D car_detail_tex : hint_default_black, filter_linear_mipmap;   // cars baked with a detail_cell: R corner wear, G mud and splash, B crease dust, A scratches (SubCraft, tools/subcraft); 8x4 cells
uniform sampler2D rub_map : filter_linear, repeat_disable;
uniform vec4 rub_extent = vec4(0.0);
uniform float car_detail = 0.0;        // 0 = off (Low)
uniform sampler2D fleet_finish_maps : hint_default_white, filter_linear_mipmap;
uniform sampler2D marten_finish_maps : hint_default_white, filter_linear_mipmap;
uniform float car_finish = 0.0;
uniform sampler2D craft_finish : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float craft_finish_strength = 0.0;
uniform float craft_finish_scale = 1.0;
uniform bool craft_finish_world = false;
uniform bool craft_finish_tone = false;   // the finish tile is a colour ratio (RGB, 0.5 = unchanged) plus height (A), baked in SubCraft by tools/subcraft/bake_worn.py: rust, soot, brick
uniform float car_detail_bias = 0.0;   // mip bias: 1 on Medium
uniform vec3 glow_color : source_color = vec3(1.0, 0.77, 0.35);
// Car glass (recognised by its printed colour) mirrors the sky, with a faint glint of the lights at night.
uniform vec3 glass_horizon : source_color = vec3(0.86, 0.75, 0.6);
uniform vec3 glass_zenith : source_color = vec3(0.35, 0.55, 0.78);
uniform float glass_night = 0.0;
const vec3 GLASS_KEY = vec3(0.102, 0.159, 0.216);
// Timber finish: cards printed in these browns get plank seams, grain and pores (bridges, cabins, signs).
// Idea from the 3d-wood-material skill.
const vec3 WOOD_A = vec3(0.4342, 0.1329, 0.0497);
const vec3 WOOD_B = vec3(0.2423, 0.0802, 0.0395);
const vec3 WOOD_C = vec3(0.2623, 0.1384, 0.0666);

#ifdef SHADOW_LEAN
// Android: reading the global uniform in the vertex stage crashes the Adreno compiler when shadows are on, so the same data
// arrives as an ordinary per-material uniform (Stage.set_push).
uniform vec4 car_push = vec4(0.0, 0.0, 0.0, 4.2);
#else
global uniform vec4 car_push;
#endif
//   // x, z of the player's car, z = how hard it pushes the plants (0 = not at all), w = reach in metres, set from Race

varying float coat;
varying vec3 obj_pos;
varying vec3 obj_n;
varying vec3 wp3;

#ifdef DETAIL_BLEND
// Signed end distance (positive for full detail), overlap and batch flag.
uniform vec3 detail_range;
varying float detail_mix;
#endif

void vertex() {
#ifdef DETAIL_BLEND
	detail_mix = 0.0;
#ifndef MODE_RENDER_DEPTH
	vec3 anchor = MODEL_MATRIX[3].xyz - INSTANCE_CUSTOM.xyz * detail_range.z;
	float end_m = abs(detail_range.x);
	detail_mix = smoothstep(end_m - detail_range.y + 0.1, end_m - 0.1, distance(anchor, INV_VIEW_MATRIX[3].xyz));
#endif
#endif
#ifdef HOPPER
#ifndef HOPPER_EXTERIOR
	cockpit_map = vec3(UV, 0.78);
	if (wheel_span > 0.0) {
		// Preserve the cast sides of the boss and the paddles behind the buttons.
		float face = smoothstep(0.05, 0.5, -NORMAL.z);
		cockpit_map = vec3(vec2(0.5) - VERTEX.xy / wheel_span, VERTEX.z > 0.021 ? 0.0 : face);
	}
#endif
#endif
	obj_pos = VERTEX;
	obj_n = NORMAL;
	wp3 = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#ifdef SHADOW_LEAN
	// Android: the shadow/depth passes skip the wind animation (the Adreno compiler crashed on that variant).
#ifndef MODE_RENDER_DEPTH
#ifndef L5
#ifndef NOWIND
#define ANIMATE
#endif
#endif
#endif
#else
#define ANIMATE
#endif
#ifdef ANIMATE
#ifndef NOFLUTTER
	if (flutter > 0.0) {
		vec3 fo = MODEL_MATRIX[3].xyz;
		float fph = fo.x * 0.9 + fo.z * 0.7;
		float away = smoothstep(0.08, 0.75, abs(VERTEX.x));
		float gust = 0.7 + 0.3 * sin(TIME * 0.8 + fph);
		float wave = sin(VERTEX.y * 4.2 - TIME * (6.0 + 3.0 * gust) + fph) * 0.10 + sin(VERTEX.y * 9.0 - TIME * 11.0 + fph * 2.0) * 0.035;
		VERTEX.z += wave * away * flutter * gust * 0.3;
		VERTEX.x += (sin(TIME * 3.0 + fph) * 0.04 - 0.05) * away * flutter * 0.3 * (VERTEX.y / 3.0);   // the free edge streams back and bobs
	}
#endif
#ifndef NOSWAY
	if (sway > 0.0) {
		// Bend grows with the square of height, phase comes from where the plant stands.
		vec3 origin = MODEL_MATRIX[3].xyz;
		float h = max(VERTEX.y, 0.0);
		float ph = origin.x * 0.7 + origin.z * 0.9;
		float gust = sin(TIME * 1.5 + ph) + 0.5 * sin(TIME * 3.1 + ph * 1.7);
		// Gusts roll across the land: a slow wave travelling downwind sweeps every plant in turn, on top of each one's own wobble.
		float roll = smoothstep(0.2, 1.0, sin(dot(origin.xz, vec2(0.8, 0.6)) * 0.07 - TIME * 1.3));
		gust += roll * 1.6;
		// The car shoulders plants aside as it passes: they lean away from it, more the higher up the plant, and spring back.
#ifndef NOPUSH
		vec2 pd = origin.xz - car_push.xy;   // (x, z); strength is in .z, reach in .w
		float pl = length(pd);
		float pk = car_push.z * (1.0 - smoothstep(0.6, max(car_push.w, 1.0), pl)) * smoothstep(0.0, 0.5, pl);
		if (pk > 0.0) {
			vec3 wd = vec3(pd.x, 0.0, pd.y) / max(pl, 0.01) * pk * smoothstep(0.05, 1.0, h) * min(h, 1.0) * 0.6;
#ifdef SHADOW_LEAN
			// Android: a matrix inverse in the vertex stage crashes the Adreno compiler when shadows are on. Instances are uniformly
			// scaled, so the inverse is the transpose divided by the squared scale.
			mat3 mm = mat3(MODEL_MATRIX);
			VERTEX += (transpose(mm) * wd) / max(dot(mm[0], mm[0]), 0.0001);
#else
			VERTEX += inverse(mat3(MODEL_MATRIX)) * wd;
#endif
		}
#endif
		VERTEX.x += gust * 0.004 * h * h * sway;
		VERTEX.z += sin(TIME * 1.2 + ph * 1.3) * 0.002 * h * h * sway;
	}
#endif
#endif
}

// Dirt in cut-paper layers: a haze of dust, dried mud with a pale edge, then dark wet mud in the thick of it. `soil` is how much of the
// surface is covered. The pattern slants up and back, as a wheel throws it.
vec3 soiled(vec3 c, float soil, vec3 p, sampler2D noise) {
	vec2 q = vec2(p.z + p.x * 0.8 + p.y * 0.7, p.y * 1.25 - p.z * 0.3 + p.x * 0.35);
	float broad = texture(noise, q * 0.30).r;
	float fine = texture(noise, q * 1.45 + vec2(0.31, 0.17)).r;
	float grit = texture(noise, q * 4.7 + vec2(0.07, 0.53)).r;
	float thick = broad * 0.46 + fine * 0.34 + grit * 0.20;
	float shore = mix(0.86, 0.20, soil);
	// Dust: soft, everywhere the car is dirty, and thicker towards the mud.
	c = mix(c, dust_col * (0.80 + 0.30 * grit), clamp(soil * 0.95 + (thick - shore) * 0.9, 0.0, 0.62) * min(soil * 6.0, 1.0));
	vec3 crust = mix(dust_col, dirt_col, 0.34 + 0.26 * dirt_wet);
	float dried = smoothstep(shore - 0.030, shore + 0.020, thick);
	c = mix(c, crust * (0.82 + 0.30 * grit), dried * 0.88);
	float wet = smoothstep(shore + 0.060, shore + 0.120, thick) * (0.25 + 0.65 * dirt_wet);
	c = mix(c, mix(dirt_col, crust, 0.18) * (0.74 + 0.50 * fine), wet);
	return c;
}

void fragment() {
#ifdef DETAIL_BLEND
#ifndef MODE_RENDER_DEPTH
	// Both meshes use the same pixel mask, with complementary coverage.
	float cutoff = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if ((detail_mix > cutoff) == (detail_range.x > 0.0)) { discard; }
#endif
#endif
	vec3 c = COLOR.rgb;
	float soil = 0.0;   // cars only: how much of this spot is covered in mud and dust
#ifdef HOPPER
#ifdef HOPPER_EXTERIOR
	vec4 finish_color = texture(hopper_color, UV);
	// Compatibility samples source_color in sRGB. The car pass expects linear
	// vertex colours and applies its own display lift later in fragment().
	if (OUTPUT_IS_SRGB) {
		finish_color.rgb = pow((finish_color.rgb + 0.055) / 1.055, vec3(2.4));
	}
	// Painted guards use the selected livery, modulated by the baked orange reference.
	float part = floor(UV2.y * 10.0 + 0.5);
	if (part == 1.0) {
		c *= clamp(finish_color.r / 0.847, 0.55, 1.18);
	} else {
		c = mix(c, finish_color.rgb, 0.72);
	}
	float mud_mask = part == 5.0 ? 0.36 : 0.19;
#else
	vec4 finish_color = texture(hopper_color, cockpit_map.xy);
	c = mix(c, finish_color.rgb, cockpit_map.z);
#endif
	float metal_mask = 0.0;
	if (hopper_relief > 0.0) {
		vec4 detail = texture(hopper_detail, UV);
		NORMAL_MAP = vec3(detail.rg, 1.0);
		NORMAL_MAP_DEPTH = hopper_relief;
#ifdef HOPPER_EXTERIOR
		mud_mask = detail.b;
#else
		metal_mask = detail.b;
#endif
		c *= mix(0.91, 1.0, detail.a);
	} else {
		NORMAL_MAP = vec3(0.5, 0.5, 1.0);
	}
#ifdef HOPPER_EXTERIOR
	soil = part == 4.0 ? 0.0 : clamp(mud_mask * (0.45 * car_grime + dirt), 0.0, 0.80);
	metal_mask = part == 3.0 ? 1.0 : 0.0;
#endif
#else
#ifndef L4
	if (craft_finish_strength > 0.0 && COLOR.a > 0.5) {
		vec3 n = abs(obj_n);
		vec3 p = craft_finish_world ? wp3 : obj_pos;
		vec2 uv = n.y > max(n.x, n.z) ? p.xz : vec2(n.x > n.z ? p.z : p.x, p.y);
		vec4 finish = texture(craft_finish, uv * craft_finish_scale);
		if (craft_finish_tone) {
			c *= max(vec3(0.0), vec3(1.0) + (finish.rgb - vec3(0.5)) * 2.0 * craft_finish_strength) * (1.0 + (finish.a - 0.5) * 0.28 * craft_finish_strength);
		} else {
			c *= 1.0 + ((finish.b - 0.5) * 1.5 + (finish.a - 0.5) * 0.28) * craft_finish_strength;
		}
	}
#endif
#endif
#ifndef L4
	if (fibre_amount > 0.0) {
		vec3 an = abs(obj_n);
		vec2 uv = (an.z > an.x && an.z > an.y) ? obj_pos.xy : ((an.x > an.y) ? obj_pos.zy : obj_pos.xz);
		float f = texture(fibre, uv * fibre_scale).r * 0.6 + texture(fibre, uv * fibre_scale * 3.73 + vec2(0.37, 0.11)).r * 0.4;
		c *= 1.0 + (f - 0.5) * fibre_amount * 2.0;
	}
#endif
	float wood = max(max(1.0 - smoothstep(0.03, 0.09, distance(COLOR.rgb, WOOD_A)), 1.0 - smoothstep(0.03, 0.09, distance(COLOR.rgb, WOOD_B))), 1.0 - smoothstep(0.03, 0.09, distance(COLOR.rgb, WOOD_C))) * step(0.5, COLOR.a);
#ifndef L2
	if (wood > 0.0) {
		vec3 an2 = abs(obj_n);
		float across = (an2.y > 0.7) ? (obj_pos.x * 0.8 + obj_pos.z * 0.6) : obj_pos.y;
		float along = (an2.y > 0.7) ? (obj_pos.z * 0.8 - obj_pos.x * 0.6) : (obj_pos.x + obj_pos.z);
		float g1 = fract(sin(dot(floor(vec2(along * 0.35, across * 11.0)), vec2(12.9898, 78.233))) * 43758.5453);
		float g2 = fract(sin(dot(floor(vec2(along * 1.4, across * 34.0)), vec2(39.346, 11.135))) * 24634.6345);
		float fp = fract(across * 1.25);
		float seam = 1.0 - smoothstep(0.0, 0.035, min(fp, 1.0 - fp));
		float grain = (g1 - 0.5) * 0.30 + (g2 - 0.5) * 0.22;
		float plank = floor(across * 1.25);
		float tone = fract(sin(plank * 12.9898) * 43758.5453) - 0.5;
		float pores = step(0.9, g2) * 0.12;
		c *= 1.0 + wood * (grain + tone * 0.14 - pores - seam * 0.16);
	}
#endif
#ifndef L2
	if (dirt > 0.0 && rim > 0.5) {
		// Mud splashed up from the wheels: heavy low down and towards the back, thinning to flecks higher up.
		float low = 1.0 - smoothstep(0.15, 0.95, obj_pos.y);
		float back = 0.55 + 0.45 * smoothstep(1.2, -1.8, obj_pos.z);
		float lamp = step(0.5, UV2.x) * step(0.35, UV2.y) * step(UV2.y, 0.45);
		vec2 aft = axles - obj_pos.zz;
		vec2 fan = smoothstep(vec2(0.10), vec2(0.38), aft) * (1.0 - smoothstep(vec2(0.45), vec2(1.25), aft + obj_pos.yy * 0.5));
		float thrown = max(fan.x, fan.y) * (1.0 - smoothstep(0.35, 1.05, obj_pos.y));
		soil = max(soil, clamp(dirt * (0.10 + 0.62 * low * back + 0.42 * thrown), 0.0, 0.92) * (1.0 - lamp));
	}
#endif
	float stone_k = 0.0;
	float stone_id = 0.0;
	float stone_j = 0.0;
#ifndef L1
	if ((wet_stone > 0.0 || stone_relief > 0.0) && COLOR.a > 0.5) {
		// Dry-stone wall and bridge stones (printed in these greys) and nothing else.
		vec3 sc[8] = vec3[8](vec3(0.3663, 0.3278, 0.2623), vec3(0.4735, 0.4233, 0.3325), vec3(0.2747, 0.2462, 0.1981), vec3(0.5457, 0.4969, 0.3916),
			vec3(0.3325, 0.2918, 0.2307), vec3(0.1878, 0.1590, 0.1274), vec3(0.6514, 0.5841, 0.4678), vec3(0.4179, 0.3515, 0.2542));
		float dmin = 1.0;
		for (int i = 0; i < 8; i++) { dmin = min(dmin, distance(COLOR.rgb, sc[i])); }
		float st = 1.0 - smoothstep(0.02, 0.06, dmin);
		stone_k = st * wet_stone;
		stone_id = st;
		c *= 1.0 - 0.28 * stone_k;
		if (st > 0.0 && stone_relief > 0.0) {
			// Rounded blocks in three dimensions, so it works on a wall running in any direction: a block is a dome in the
			// cell it fills and the joints between them are deep. Light rakes across the domes; rain collects in the joints.
			vec3 q = wp3 * vec3(2.4, 3.6, 2.4);
			vec3 cell = floor(q);
			vec3 f = fract(q) - 0.5;
			float jt = fract(sin(dot(cell, vec3(12.9, 78.2, 37.7))) * 43758.5);
			float ed = max(max(abs(f.x), abs(f.y) * 1.1), abs(f.z));
			float hgt = (1.0 - smoothstep(0.32, 0.5, ed)) * (0.8 + 0.2 * jt);
			float joint = 1.0 - smoothstep(0.05, 0.4, hgt);
			c *= (1.0 - 0.30 * joint * stone_relief) * (0.93 + 0.12 * jt);
			float eps = 0.02;
			vec3 q2;
			// finite differences of the dome height along the world axes
			float hx = (1.0 - smoothstep(0.32, 0.5, max(max(abs(fract(q.x + 0.05) - 0.5), abs(f.y) * 1.1), abs(f.z)))) - (1.0 - smoothstep(0.32, 0.5, max(max(abs(fract(q.x - 0.05) - 0.5), abs(f.y) * 1.1), abs(f.z))));
			float hz = (1.0 - smoothstep(0.32, 0.5, max(max(abs(f.x), abs(f.y) * 1.1), abs(fract(q.z + 0.05) - 0.5)))) - (1.0 - smoothstep(0.32, 0.5, max(max(abs(f.x), abs(f.y) * 1.1), abs(fract(q.z - 0.05) - 0.5))));
			vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
			wn = normalize(wn - vec3(hx, 0.0, hz) * 1.4 * stone_relief);
			NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
			stone_k = max(stone_k, 0.0);
			stone_j = joint * wet_stone;
		}
	}
#endif
#ifndef L1
	if (relief > 0.0 && building < 0.5 && COLOR.a > 0.5 && rim < 0.5) {
		// Armco: the W-beam's corrugation. Three humps up each beam catch the light, with a darker valley between them and a
		// little rust streaking the lower edge. Matches only the two printed rail greys.
		float ad = min(distance(COLOR.rgb, vec3(0.4564, 0.4793, 0.4969)), distance(COLOR.rgb, vec3(0.2051, 0.2232, 0.2384)));
		float ak = 1.0 - smoothstep(0.02, 0.05, ad);
		if (ak > 0.0) {
			float nf = 1.0 - smoothstep(30.0, 80.0, length(wp3 - (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz));
			float ph = wp3.y * 52.0;
			float ridge = sin(ph);
			vec3 wna = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
			wna = normalize(wna + vec3(0.0, cos(ph) * 0.42, 0.0) * ak * nf * relief);
			NORMAL = normalize((VIEW_MATRIX * vec4(wna, 0.0)).xyz);
			c *= 1.0 + 0.10 * ridge * ak * nf;
			float rust = smoothstep(0.55, 0.9, fract(sin(floor(wp3.x * 1.7 + wp3.z * 1.3) * 12.9898) * 43758.5)) * (1.0 - smoothstep(0.0, 0.28, fract(wp3.y * 2.2)));
			c = mix(c, c * vec3(0.78, 0.55, 0.38), rust * ak * nf * 0.5);
		}
	}
#endif
#ifndef L2
	if (car_relief > 0.0 && rim > 0.5 && COLOR.a > 0.5) {
		float cnf = 1.0 - smoothstep(14.0, 40.0, length(wp3 - (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz));
		float dt = distance(COLOR.rgb, vec3(0.0296, 0.0262, 0.0242));
		float tyre_k = 1.0 - smoothstep(0.012, 0.03, dt);
		float seat_k = 1.0 - smoothstep(0.010, 0.026, distance(COLOR.rgb, vec3(0.0273, 0.0232, 0.0212)));
		vec3 ctilt = vec3(0.0);
		if (tyre_k > 0.0) {
			// Tyres, in the wheel's own coordinates (axle along x): lugs round the tread, ridges and a moulded ring on the wall.
			float ang = atan(obj_pos.y, obj_pos.z);
			float radial_face = 1.0 - smoothstep(0.35, 0.7, abs(obj_n.x));
			float lug = smoothstep(0.35, 0.5, abs(sin(ang * 16.0))) ;
			float rr = length(obj_pos.yz);
			float ring = 0.5 + 0.5 * sin(rr * 120.0);
			c *= mix(1.0 - 0.45 * (1.0 - lug), 0.82 + 0.3 * ring, 1.0 - radial_face) * (1.0 + 0.0 * tyre_k);
			ctilt += vec3(0.0, 0.0, 0.0) + vec3(obj_n.x * 0.0, 0.0, 0.0);
		}
		if (seat_k > 0.0) {
			// Upholstery: a woven cloth cross-hatch with a leather-style pebble over it.
			vec3 q = obj_pos * 90.0;
			float weave = 0.5 + 0.5 * sin(q.x + q.z) * sin(q.y + q.x * 0.5);
			float peb = fract(sin(dot(floor(obj_pos * 38.0), vec3(12.9, 78.2, 37.7))) * 43758.5);
			c *= (0.84 + 0.22 * weave) * (0.92 + 0.12 * peb) * (1.0 + 0.0 * cnf);
		}
	}
#endif
#ifndef L1
	if (relief > 0.0 && building > 0.5 && COLOR.a > 0.5 && rim < 0.5) {
		vec3 wnr = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec3 tilt = vec3(0.0);
		float near_fade = 1.0 - smoothstep(35.0, 90.0, length(wp3 - (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz));
		float roofk = (1.0 - smoothstep(0.05, 0.12, distance(COLOR.rgb, roof_lin))) * step(0.25, wnr.y) * step(wnr.y, 0.93);
		if (roofk > 0.0) {
			// Roof tiles: rows up the slope, each tile a rounded plate lapping over the one below it.
			float rows = wp3.y * 6.0;
			float rid = floor(rows);
			float along = (obj_pos.x + obj_pos.z) * 4.2 + mod(rid, 2.0) * 0.5;
			float fx = fract(along) - 0.5;
			float fy = fract(rows);
			float plate = (1.0 - smoothstep(0.38, 0.5, abs(fx))) * smoothstep(0.0, 0.7, fy) ;
			float lap = smoothstep(0.0, 0.10, fy) * (1.0 - smoothstep(0.88, 1.0, fy));
			c *= 1.0 - 0.30 * (1.0 - lap) * near_fade * roofk - 0.12 * (1.0 - plate) * near_fade * roofk;
			c *= 1.0 + 0.10 * (fract(sin(rid * 12.9 + floor(along) * 78.2) * 43758.5) - 0.5) * near_fade * roofk;
			tilt += vec3(0.0, 0.0, 0.0) + vec3(0.0, (fy - 0.5) * 0.9, 0.0) * roofk * near_fade;
		}
		float vert = 1.0 - smoothstep(0.0, 0.25, abs(wnr.y));
		float wallk = vert * (1.0 - roofk) * (1.0 - wood);
		if (wallk > 0.0 && stone_id < 0.5) {
			// Brick courses on the lighter house walls.
			float rows = wp3.y * 9.0;
			float rid = floor(rows);
			float u = (wp3.x + wp3.z) * 5.5 + mod(rid, 2.0) * 0.5;
			float mortar_y = 1.0 - smoothstep(0.0, 0.10, abs(fract(rows) - 0.5) * 2.0 - 0.0) ;
			float mortar_y2 = smoothstep(0.86, 1.0, fract(rows)) + (1.0 - smoothstep(0.0, 0.14, fract(rows)));
			float mortar_x = smoothstep(0.90, 1.0, fract(u)) + (1.0 - smoothstep(0.0, 0.07, fract(u)));
			float mortar = clamp(mortar_y2 + mortar_x, 0.0, 1.0);
			vec3 wc[6] = vec3[6](vec3(0.6939, 0.2623, 0.1441), vec3(0.2122, 0.3663, 0.4621), vec3(0.7605, 0.5395, 0.1441), vec3(0.4735, 0.5841, 0.3231), vec3(0.8632, 0.7682, 0.5776), wall_lin);
			float wdist = 1.0;
			for (int i = 0; i < 6; i++) { wdist = min(wdist, distance(COLOR.rgb, wc[i])); }
			float on = (1.0 - smoothstep(0.05, 0.10, wdist)) * near_fade * wallk;   // only the printed house-wall colours
			c *= 1.0 - 0.26 * mortar * on;
			c *= 1.0 + 0.08 * (fract(sin(rid * 7.7 + floor(u) * 91.3) * 43758.5) - 0.5) * on;
			tilt += vec3(0.0, (mortar - 0.3) * -0.5, 0.0) * on;
		}
		if (wood > 0.0) {
			// Plank edges stand proud of their neighbours: a lit lip above each seam and a shadow line below it.
			vec3 an3 = abs(obj_n);
			float acr = (an3.y > 0.7) ? (obj_pos.x * 0.8 + obj_pos.z * 0.6) : obj_pos.y;
			float fp2 = fract(acr * 1.25);
			float lip = smoothstep(0.0, 0.08, fp2) - smoothstep(0.08, 0.2, fp2);
			float shade = smoothstep(0.92, 1.0, fp2);
			c *= 1.0 - 0.14 * shade * wood * near_fade + 0.06 * lip * wood * near_fade;
			tilt += vec3(0.0, (lip - shade) * 0.6, 0.0) * wood * near_fade;
		}
		wnr = normalize(wnr + tilt * relief);
		NORMAL = normalize((VIEW_MATRIX * vec4(wnr, 0.0)).xyz);
	}
#endif
#ifndef L2
	if (edge_dark > 0.0) {
		float fe = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
		c *= 1.0 - fe * edge_dark;
	}
#endif
#ifndef L3
	if (winter > 0.0 && rim < 0.5 && COLOR.a > 0.5) {
		vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		float lum = dot(c, vec3(0.3, 0.55, 0.15));
		c = mix(c, vec3(lum) * vec3(0.92, 0.97, 1.05), winter * 0.30);   // foliage loses its green
		c = mix(c, vec3(0.84, 0.88, 0.96), winter * smoothstep(0.35, 0.85, wn.y) * 0.92);
	}
#endif
	// The compatibility renderer lights in display space. Recover the printed paint
	// colour from linear mesh ink so dark body creases and tyre shoulders remain legible.
	if (OUTPUT_IS_SRGB && UV2.x > 0.5) {
		c = mix(c, sqrt(max(c, vec3(0.0))), 0.83);
	}
	if (cockpit_flat > 0.5 && rim > 0.5 && COLOR.a > 0.5) {
		// Cabin: daylight enters from the glass above and ahead, so the footwell and the lower seat backs sit in shade, with a fine
		// moulded-vinyl grain on the dark trim of the dash, door cards and console.
		float cab_light = mix(0.8, 1.0, smoothstep(0.15, 0.75, obj_pos.y));
		float lum_c = dot(c, vec3(0.3, 0.55, 0.15));
		float trim_k = 1.0 - smoothstep(0.12, 0.3, lum_c);
		float grain = fract(sin(dot(floor(obj_pos * 140.0), vec3(12.9, 78.2, 37.7))) * 43758.5);
		c *= cab_light * (1.0 + trim_k * (grain - 0.5) * 0.22);
	}
	float cut_grain = 0.0;
#ifdef PBR_CARS
	// Baked cars tag every vertex with its material class in UV2.y; 0 (the generator's cars, props, terrain) changes nothing.
	float mk = (UV2.x > 0.5 && rim > 0.5) ? floor(UV2.y * 10.0 + 0.5) : 0.0;
	float finish_k = (UV2.x > 1.5 && rim > 0.5 && mk != 4.0 && COLOR.a > 0.5) ? car_finish : 0.0;
	float finish_roughness = 0.28;
	float finish_cavity = 0.0;
	float road_film = 0.0;
	if (finish_k > 0.0) {
		float cell_id = floor(UV2.x - 1.5);
		vec2 offset = vec2(mod(cell_id, 8.0), floor(cell_id / 8.0));
		vec2 mapped = (offset + clamp(UV, vec2(0.003), vec2(0.997))) / vec2(8.0, 8.0);
		vec3 baked = abs(cell_id - 11.0) < 0.25 ? texture(marten_finish_maps, UV).rgb : texture(fleet_finish_maps, mapped, car_detail_bias).rgb;
		float cavity = 1.0 - baked.r;
		float edge = smoothstep(0.57, 0.83, baked.g);
		float low = 1.0 - smoothstep(0.17, 0.58, baked.b);
		float spray = smoothstep(0.38, 0.64, texture(fibre, obj_pos.xz * 0.8 + vec2(obj_pos.y, 0.0)).r);
		float wake = texture(fibre, vec2(obj_pos.z * 0.7 + obj_pos.y * 1.8, obj_pos.y * 3.0 + cell_id * 0.23)).r;
		road_film = low * clamp(car_grime * 0.55 + dirt * 0.85, 0.0, 1.0) * (0.14 + 0.32 * spray + 0.28 * wake) * (0.45 + 0.55 * smoothstep(-0.8, 1.1, -obj_pos.z));
		finish_cavity = cavity;
		finish_roughness = clamp(0.24 + road_film * 0.67 + cavity * 0.18 - edge * 0.05, 0.18, 0.70);
		float painted = mk < 1.5 ? 1.0 : 0.4;
		c *= 1.0 - cavity * (0.32 + 0.14 * painted);
		c = mix(c, mix(dirt_col, dust_col, 0.35), road_film * 0.38 * painted);
		c *= 1.0 + edge * 0.095 * painted;
	}
	float metal_rust = 0.0;   // 0..1 rust bloom on bare metal (from the baked wear and scratch masks); dulls the mirror below
	if (mk > 2.5 && mk < 3.5) {
		c *= mix(1.0, 0.72, pbr_amount);   // bare metal has almost no diffuse colour; the reflection below carries it
	} else if (mk > 4.5) {
		c *= mix(1.0, 0.85, pbr_amount);   // rubber stays dead matte
	}
	bool has_detail = car_detail > 0.0 && UV2.x > 1.5 && rim > 0.5;
	if (has_detail && COLOR.a > 0.5 && mk != 4.0) {
		// Baked masks (SubCraft) in place of the procedural spray below: mud and splash heaviest at the back, where the chase camera looks.
		float cell_i = floor(UV2.x - 1.5);
		vec2 cell = vec2(mod(cell_i, 8.0), floor(cell_i / 8.0));   // atlas: 8 x 8 cells (GRID_X, GRID_Y in tools/subcraft/build_car_detail.py)
		vec4 dm = texture(car_detail_tex, (cell + clamp(UV, vec2(0.004), vec2(0.996))) * vec2(0.125, 0.125), car_detail_bias);
		cut_grain = max(dm.r,dm.a);
		float lum_d = dot(c, vec3(0.3, 0.55, 0.15));
		float rear_d = 0.55 + 0.45 * smoothstep(-1.0, 1.0, -obj_pos.z * 0.5);
		float tyre_k = mk > 4.5 ? 1.0 : 0.0;   // tyres take mud and dust like the body (mud caked in the tread)
		float body_k = max(smoothstep(0.05, 0.2, lum_d), tyre_k * 0.75);   // other dark trim stays clean
		float mud_d = dm.g * rear_d * (car_grime * 0.65 + dirt * 0.85) * 1.3 * body_k;
		float dust_d = dm.b * (car_grime * 0.34 + dirt * 0.28) * body_k;
		// The fleet's SubCraft dust and splash masks change how the paint reflects as well as its colour.
		if (car_finish > 0.0) {
			finish_k = car_finish;
			finish_roughness = clamp(finish_roughness + mud_d * 0.62 + dust_d * 0.28, 0.18, 0.76);
			finish_cavity = max(finish_cavity, dm.b * 0.32);
		}
		if (mk > 2.5 && mk < 3.5) {
			// Bare metal: rust blooms where the corners are worn and the surface is scratched, strongest low and at the back.
			metal_rust = smoothstep(0.3, 0.85, dm.r * 0.65 + dm.a * 0.7 + dm.g * 0.35) * car_grime * (0.6 + 0.4 * rear_d);
			c = mix(c, vec3(0.34, 0.17, 0.08), metal_rust * 0.75);
		}
		float paint_k = (mk > 0.5 && mk < 1.5) ? 1.0 : 0.0;   // wear and scratches only on painted panels
		c = mix(c, vec3(0.93, 0.9, 0.82), clamp(dm.r * 0.4 + dm.a * 0.16, 0.0, 0.5) * paint_k);   // primer showing through at the corners, pale scratches
		c = mix(c, dust_col, clamp(dust_d, 0.0, 0.35));
		soil = max(soil, clamp(mud_d, 0.0, 0.6));
	}
	if (!has_detail && car_grime > 0.0 && rim > 0.5 && UV2.x > 0.5 && COLOR.a > 0.5 && mk < 4.5 && mk != 4.0) {
		// Spray from the tyres: densest low on the body, broken up by a slow noise so it looks splashed on, not painted.
		float low_k = 1.0 - smoothstep(0.10, 0.62, obj_pos.y);
		float splash = 0.55 + 0.45 * sin(obj_pos.x * 7.0 + obj_pos.z * 5.0 + sin(obj_pos.z * 11.0) * 1.7);
		float rear_k = 0.7 + 0.3 * smoothstep(-1.0, 1.0, -obj_pos.z * 0.5);
		float gr = low_k * splash * rear_k * car_grime * 0.5 * smoothstep(0.05, 0.2, dot(c, vec3(0.3, 0.55, 0.15)));   // dark tyres and trim stay clean
		soil = max(soil, clamp(gr, 0.0, 0.5));
	}
#endif
	if (soil > 0.02) {
		c = soiled(c, soil, obj_pos, fibre);
	}
	float ao_k = clamp((1.0 - COLOR.a) / 0.45, 0.0, 1.0) * step(0.5, COLOR.a);
	c *= 1.0 - 0.52 * ao_k * ao_amount;   // baked creases, eaves and wall bases
	c *= mix(vec3(1.0), wear_tint, step(0.3, COLOR.a) * step(COLOR.a, 0.5));   // weathering takes the stage's tint
	// Project in undeformed body coordinates so marks follow hinged meshes.
	// Each face uses its own strip. Keep glass, lamps, tyres and the cabin clean.
	float abrasion = 0.0;
	if (rub_extent.x > 0.0 && COLOR.a > .5 && UV2.y < .35 && obj_pos.y < 1.29) {
		vec2 relative = obj_pos.xz / rub_extent.xy;
		bool flank = abs(obj_n.x) > abs(obj_n.z);
		float edge_pos = flank ? relative.x : relative.y;
		float facing = flank ? obj_n.x : obj_n.z;
		if (abs(edge_pos) > (flank ? rub_extent.w : .68) && abs(facing) > .52) {
			float strip = (flank ? 0.0 : 2.0) + step(0.0,edge_pos);
			vec2 coord = vec2(.5+(flank ? relative.y : relative.x)/2.3,(strip+clamp((obj_pos.y-rub_extent.z)*1.875+.5,.01,.99))*.25);
			vec4 mark = textureLod(rub_map,coord,0.0);
			float depth = mark.a*(1.0+.45*cut_grain);
			abrasion = smoothstep(.035,.29,depth);
			vec3 transfer = mix(c*.5,mark.rgb/max(mark.a,.01),.82);
			vec3 primer = mix(vec3(.26,.25,.22),vec3(.66,.62,.52),smoothstep(.32,.49,depth));
			c = mix(c,mix(transfer,primer,smoothstep(.27,.42,depth)),abrasion);
			c = mix(c,vec3(.86,.73,.51),smoothstep(.70,.95,depth));
		}
	}
	ALBEDO = c;
#ifdef HOPPER
	metal_mask *= 1.0 - soil;
	ROUGHNESS = mix(finish_color.a, 0.94, soil);
	// The paper shader is diffuse. A soft grazing highlight separates brushed
	// hardware from matte fabric without replacing the game's wrap lighting.
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO += vec3(0.86, 0.91, 1.0) * (1.0 - ROUGHNESS) * (0.025 + 0.19 * metal_mask) * edge;
#else
	ROUGHNESS = 1.0;
#endif
	coat = (1.0-abrasion*.9) * step(0.55,rim) * mix(0.08,0.36,car_paint) * smoothstep(0.025,0.16,dot(ALBEDO,vec3(0.3,0.55,0.15)));
	SPECULAR = 0.0;
	float g = COLOR.a < 0.3 ? 1.0 - COLOR.a / 0.3 : 0.0;   // vertex alpha under 0.3 = a lit pane (alpha 0.55 to 1 carries baked occlusion)
	EMISSION = c * glow_color * g * (0.35 + glow);
#ifndef L2
	if (backlit > 0.0 && rim < 0.5 && COLOR.a > 0.5) {
		vec3 wnb = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		float facing_away = clamp(-dot(wnb, normalize(sun_to)), 0.0, 1.0);
		float thin = 0.55 + 0.45 * (1.0 - length(c) * 0.5);   // lighter, thinner paper lets more through
		EMISSION += c * sun_tint * backlit * pow(facing_away, 0.8) * thin * 0.9;
	}
#endif
#ifndef L1
	if (stone_k > 0.0) {
		vec3 wv = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
		float fw = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
		float streak = 0.5 + 0.5 * sin(obj_pos.x * 9.0 + obj_pos.z * 7.0 + obj_pos.y * 3.0);
		EMISSION += mix(glass_horizon, glass_zenith, clamp(wv.y * 1.4, 0.0, 1.0)) * (stone_k * (0.05 + 0.40 * fw) * (0.7 + 0.3 * streak) + stone_j * 0.30 * (0.3 + fw));
	}
#endif
#ifndef L2
	if (edge_sheen > 0.0 && rim < 0.5) {
		// The cut edge of a card catches the light: strongest on faces turned away from the camera (the bevels and thickness strips),
		// only on those that face the sun, and faded out with distance so thin edges never shimmer.
		float fr_e = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
		vec3 nw_e = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		float lit_e = smoothstep(-0.1, 0.55, dot(nw_e, normalize(sun_to)));
		float fade_e = 1.0 - smoothstep(16.0, 55.0, length(VERTEX));
		EMISSION += mix(vec3(1.0), sun_tint, 0.5) * fr_e * lit_e * fade_e * edge_sheen * 0.75;
	}
#endif
#ifndef L3
	if (car_paint > 0.0 && UV2.x > 0.5 && rim > 0.5 && COLOR.a > 0.5) {   // rim > 0.5 = the exterior car material (the cockpit copy has 0.3)
		// Clear-coated paint: the sky shows at grazing angles and a small bright glint rides the curve facing the sun. Dark
		// parts (tyres, trim, grilles) and mud-covered paint shine less, glass has its own pass below.
		vec3 rw = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
		float fr_p = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		float lum_p = dot(COLOR.rgb, vec3(0.3, 0.55, 0.15));
		float glassy = 1.0 - smoothstep(0.012, 0.035, distance(COLOR.rgb, GLASS_KEY));
		float paint = smoothstep(0.03, 0.14, lum_p) * (1.0 - glassy) * (1.0 - 0.6 * dirt);
		vec3 sky_p = mix(glass_horizon, glass_zenith, clamp(rw.y * 1.5, 0.0, 1.0));
		sky_p = mix(vec3(0.04, 0.04, 0.05), sky_p, smoothstep(-0.3, 0.12, rw.y));   // below the horizon it mirrors dark ground
		// A stylised environment mirror: a soft sky above the horizon line and darker ground below it, with a bright thin band at
		// the horizon itself that slides along the bodywork as the camera or the car turns.
		float band = exp(-pow(abs(rw.y) / 0.11, 2.0)) * 0.55;
		float env_k = 0.13 + 0.55 * fr_p;
#ifdef PBR_CARS
		if (finish_k > 0.0) {
			paint *= (mk < 1.5 ? 1.0 : 0.14) * (1.0 - finish_cavity * 0.55);
			float spread = mix(0.085, 0.24, finish_roughness);
			band = exp(-pow((rw.y - 0.027) / spread, 2.0)) * (0.84 - finish_roughness * 0.55);
			env_k = 0.22 + 0.62 * fr_p;
		}
#endif
		EMISSION += paint * car_paint * (sky_p * env_k + glass_horizon * band * 0.5);
	}
#endif
#ifdef PBR_CARS
	if (mk > 0.5 && COLOR.a > 0.5 && pbr_amount > 0.0) {
		// Indirect sky reflection. Direct highlights use the same light and shadow as the body.
		vec3 rwm = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
		float frm = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		vec3 sky_m = mix(glass_horizon, glass_zenith, clamp(rwm.y * 1.5, 0.0, 1.0));
		sky_m = mix(vec3(0.04, 0.04, 0.05), sky_m, smoothstep(-0.3, 0.12, rwm.y));
		vec3 refl = vec3(0.0);
		if (mk < 1.5) {
			refl = sky_m * (0.05 + 0.25 * frm);
			if (finish_k > 0.0) {
				refl = sky_m * (0.10 + 0.25 * frm) * (1.0 - 0.66 * finish_roughness);
				coat *= 1.0 - 0.66 * finish_roughness;
			}
		} else if (mk < 2.5) {
			refl = sky_m * 0.10 * frm;
			coat *= 0.18;
		} else if (mk < 3.5) {
			vec3 tint = mix(vec3(0.85), clamp(COLOR.rgb * 3.0, 0.0, 1.0), 0.55);
			float polish = smoothstep(0.35, 0.6, dot(COLOR.rgb, vec3(0.3, 0.55, 0.15)));
			float streak = 0.72 + 0.28 * sin(dot(obj_pos, vec3(310.0, 170.0, 230.0)) + sin(dot(obj_pos, vec3(40.0, 70.0, 55.0))) * 2.0);
			float mir = mix(0.65 * streak, 1.0, polish);
			float band_m = exp(-pow(abs(rwm.y) / 0.11, 2.0));
			refl = tint * (sky_m * (0.38 + 0.70 * frm) * mir + glass_horizon * band_m * 0.7 * mix(0.5, 1.0, polish));
			refl *= 1.0 - 0.8 * metal_rust;
			coat = mir * (1.0 - 0.8 * metal_rust) * pbr_amount;
		} else if (mk < 4.5) {
			refl = sky_m * (0.12 + 0.5 * frm) + c * glow_color * 0.30;
			coat = 0.48;
		}
		EMISSION += refl * pbr_amount;
	}
#endif
#ifndef L3
	if (rim > 0.0) {
		float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		// The brass dial bezels are thin rings that turn edge-on to the camera as the car shakes, and the edge light made
		// them flare and flicker in daylight. They keep only a faint, softened sheen.
		float brass = 1.0 - smoothstep(0.05, 0.13, min(distance(COLOR.rgb, vec3(0.479, 0.287, 0.0685)), distance(COLOR.rgb, vec3(0.144, 0.078, 0.0212))));
		float k = mix(1.0, 0.16, brass * step(0.5, COLOR.a));
		EMISSION += rim_color * mix(fr, smoothstep(0.1, 0.9, fr), brass) * rim * 0.5 * k;
		EMISSION += ALBEDO * night_lift;
	}
#endif
	float pane = (1.0 - smoothstep(0.012, 0.035, distance(COLOR.rgb, GLASS_KEY))) * step(0.5, COLOR.a);
#ifndef L3
	if (pane > 0.0) {
		vec3 refl = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
		float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
		vec3 sky = mix(glass_horizon, glass_zenith, clamp(refl.y * 1.6, 0.0, 1.0));
		sky = mix(vec3(0.05, 0.05, 0.06), sky, smoothstep(-0.35, 0.1, refl.y));
		coat = max(coat, pane * 0.52);
		EMISSION += pane * sky * (0.10 + 0.55 * fres);
	}
#endif
}

#ifdef L7
// (no custom light function: the engine's own diffuse lighting)
#else
#ifdef L6
void light() {
	DIFFUSE_LIGHT += max(dot(NORMAL, LIGHT), 0.0) * LIGHT_COLOR * ATTENUATION / PI;
}
#else
void light() {
	float nl = dot(NORMAL, LIGHT);
	if (coat > 0.0 && nl > 0.0) {
		float halfway = max(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0);
		float highlight = pow(halfway, mix(76.0,18.0,ROUGHNESS));
		SPECULAR_LIGHT += coat * highlight * nl * LIGHT_COLOR * ATTENUATION / PI;
	}
	float front = clamp((nl + wrap) / (1.0 + wrap), 0.0, 1.0);
	if (LIGHT_IS_DIRECTIONAL) {
		vec3 shadowed = mix(leak, vec3(1.0), mix(ATTENUATION, 1.0, cockpit_flat * 0.3));
		DIFFUSE_LIGHT += front * LIGHT_COLOR * shadowed / PI;
	} else {
		// Headlights and lamps: plain wrap-lit falloff (their cone and shadow are in ATTENUATION).
		DIFFUSE_LIGHT += front * LIGHT_COLOR * ATTENUATION / PI;
	}
}
#endif
#endif
