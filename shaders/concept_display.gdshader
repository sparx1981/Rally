shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
uniform int layout_id;
uniform float rpm;
uniform int speed;
uniform float speed_fraction;
uniform bool wheel_strip;

float rect(vec2 p, vec2 half_size) {
	vec2 d = abs(p) - half_size;
	return 1.0 - smoothstep(-0.006, 0.006, max(d.x, d.y));
}

// Seven segments in local digit space, horizontal bars first.
float digit(vec2 p, int n) {
	int masks[10] = int[10](125,80,55,87,90,79,111,81,127,95);
	int mask = masks[n];
	float ink = 0.0;
	for (int i=0; i<7; i++) {
		if ((mask & (1 << i)) != 0) {
			vec2 center = i<3 ? vec2(0.,float(i-1)*.81) :
				vec2(i%2==1 ? -.44 : .44, i<5 ? -.405 : .405);
			vec2 d = abs(p-center);
			if (i>=3) {d=d.yx;}
			ink = max(ink,1.-smoothstep(.0,.065,max(d.y-.076,d.x+d.y-.424)));
		}
	}
	return ink;
}

void fragment() {
	vec2 p = UV;
	vec3 bg = vec3(.025,.055,.072);
	vec3 accent = vec3(.14,.93,.78);
	if (layout_id == 1) {bg=vec3(.018,.07,.19); accent=vec3(.22,.69,1.);}
	if (layout_id == 2) {bg=vec3(.035); accent=vec3(.96);}
	if (layout_id == 3) {bg=vec3(.68,.74,.39); accent=vec3(.13,.18,.065);}
	if (layout_id == 4) {bg=vec3(.11,.043,.023); accent=vec3(1.,.61,.12);}
	vec3 col = bg;
	float rev = clamp(rpm/7600.,0.,1.);
	if (!wheel_strip) {
		if (layout_id == 0) {
			vec2 grid = abs(fract(p*vec2(24.,9.))-.5);
			col += vec3(.015,.07,.065)*step(.45,max(grid.x,grid.y));
			float edge = rect(p-.5,vec2(.49,.487))-rect(p-.5,vec2(.48,.46));
			col = mix(col,p.x<.62 ? accent : vec3(1.,.34,.14),edge);
		}
		if (layout_id == 1) {
			vec2 q = (p-vec2(p.x<.59 ? .30 : .80,.56))*vec2(2.1,1.);
			float a = atan(q.x,-q.y+.0001)/5.1+.5;
			float arc = 1.-smoothstep(.018,.034,abs(length(q)-.34));
			float value = p.x<.59 ? speed_fraction : rev;
			if (a>=0. && a<=1. && p.y>.34) {col += accent*arc*(a<value ? .94 : .35);}
			if (p.y>.898) {col=vec3(1.,.42,.06);}
		}
		if (layout_id == 2 || layout_id == 3) {
			col=mix(col,accent,rect(p-vec2(.63,.54),vec2(.004,.29))*.7);
		}
		if (layout_id == 3) {
			for(int i=0;i<3;i++) {
				int divi = i==0 ? 100 : (i==1 ? 10 : 1);
				if (i==2 || speed>=divi) {
					vec2 dp=(p-vec2(.15+.15*float(i),.56))/vec2(.115,.265);
					col=mix(col,accent,digit(dp,(speed/divi)%10));
				}
			}
		}
		if (layout_id == 4) {
			float level=floor(p.x*24.)/24.;
			if (p.y>.87-.11*level && p.y<.89 && fract(p.x*24.)>.14) {
				col=accent*(level<rev ? 1. : .24);
			}
		}
	}
	// The wheel repeats speed only. RPM is confined to the dashboard.
	if (wheel_strip) {
		for (int i=0;i<3;i++) {
			int divisor = i==0 ? 100 : (i==1 ? 10 : 1);
			if (i==2 || speed>=divisor) {
				vec2 dp=(p-vec2(.32+.18*float(i),.5))/vec2(.13,.47);
				col=mix(col,accent,digit(dp,(speed/divisor)%10));
			}
		}
	} else if (layout_id!=1 && layout_id!=4 && abs(p.y-.085)<.021 && abs(p.x-.5)<.45) {
		col=mix(bg,accent,p.x<.05+.9*rev ? .95 : .16);
	}
	ALBEDO = OUTPUT_IS_SRGB ? col : pow(col,vec3(2.2));
}
