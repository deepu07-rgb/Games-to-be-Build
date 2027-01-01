shader_type spatial;
render_mode cull_disabled;
// Skin, kit and equipment for one player in a single material. The mesh carries its unposed position and part number,
// how much sky each point sees and how close it is to a hem.
uniform sampler2D skin_photo : source_color, filter_linear_mipmap_anisotropic; // evened out so that the average is .35
uniform sampler2D skin_mask : filter_linear_mipmap_anisotropic;  // pores and creases, beard, scalp
uniform sampler2D cloth : filter_linear_mipmap_anisotropic;      // folds of shirt and trousers, and their shade
uniform sampler2D knit : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bits : source_color, filter_linear_mipmap_anisotropic; // the shoe is in here
uniform sampler2D decal : source_color, filter_linear_mipmap, repeat_disable, hint_default_transparent;
uniform vec3 cols[19];
uniform vec3 k2;
uniform vec3 k3;
uniform vec3 hair_c;
uniform float beard = 0.4;
uniform int beard_style = 0; // 0 all, 1 moustache, 2 goatee, 3 chin strap, 4 moustache over stubble
uniform int pattern = 0;
uniform bool stripe = false;
uniform bool blue_eyes = false;
const float SLEEVE = .195;
varying vec3 rest;
varying float rest_nz;
varying flat float part;
varying vec2 shade;

float hs3(vec3 p) { p = fract(p * .3183099 + .1); p *= 17.; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float ns3(vec3 x) {
	vec3 i = floor(x), f = fract(x);
	f = f * f * (3. - 2. * f);
	return mix(mix(mix(hs3(i), hs3(i + vec3(1, 0, 0)), f.x), mix(hs3(i + vec3(0, 1, 0)), hs3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hs3(i + vec3(0, 0, 1)), hs3(i + vec3(1, 0, 1)), f.x), mix(hs3(i + vec3(0, 1, 1)), hs3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float whiskers(vec2 u) { // which part of the face this beard grows on
	if (beard_style == 0) return 1.;
	float l = abs(u.y - .498);
	float m = (1. - smoothstep(.378, .398, u.x)) * (1. - smoothstep(.070, .082, l));
	float g = smoothstep(.392, .402, u.x) * (1. - smoothstep(.052, .066, l + .10 * max(0., .43 - u.x)));
	if (beard_style == 1) return m;
	if (beard_style == 2) return max(max(m, g), (1. - smoothstep(.060, .072, l)) * step(.36, u.x));
	if (beard_style == 3) return smoothstep(-.010, .010, u.x - (.437 - l * l * 2.5));
	return max(m, .34);
}
float ed(float d) { float w = fwidth(d) * .75 + 1e-5; return smoothstep(-w, w, d); }

// shirt designs: sides, yoke, sash, fade, pinstripe, centre band
vec3 kit(vec3 p, vec3 c) {
	float ax = abs(p.x);
	float ta = (ax - .185) * .66 - (p.y - 1.37) * .752;
	float arm = step(.165 + max(0., 1.29 - p.y) * .5, ax) * step(1.10, p.y);
	float sl = ed(ta + .012 + max(0., 1.30 - p.y) * .4) * arm;
	if (pattern == 1) { // a panel down each side, narrowing to the armpit, with piping
		float w = mix(.050, .012, smoothstep(.95, 1.30, p.y)), d = abs(p.z - .012 + (p.y - 1.1) * .06) - w;
		float side = (1. - arm * step(-.02, ta)) * step(.09, ax) * ed(1.335 - p.y);
		c = mix(c, k2, side * ed(-d));
		c = mix(c, k3, side * ed(.0028 - abs(d)));
	} else if (pattern == 2) {
		float y = p.y + (p.z > 0. ? ax * .35 : 0.);
		c = mix(c, k2, max(sl, ed(y - 1.300)));
		c = mix(c, k3, ed(.006 - abs(y - 1.300)) * (1. - sl));
	} else if (pattern == 3) {
		float d = p.y - 1.17 - p.x * .75;
		float front = step(0., p.z);
		c = mix(c, k2, ed(.05 - abs(d)) * (1. - sl) * front);
		c = mix(c, k3, ed(.008 - abs(abs(d) - .062)) * (1. - sl) * front);
		c = mix(c, k2, sl);
	} else if (pattern == 4) {
		float g = smoothstep(1.24, .90, p.y + .02 * sin(p.x * 60.) + .015 * sin(p.x * 23. + 2.));
		c = mix(c, k2, g * (1. - sl));
		c = mix(c, k2, sl * smoothstep(.02, .15, ta));
	} else if (pattern == 5) {
		float s = ed(.0022 - abs(fract(p.x * 22.) - .5) / 22.);
		c = mix(c, k2, s * (1. - sl) * .8);
		c = mix(c, k2, sl);
	} else if (pattern == 6) {
		c = mix(c, k2, (1. - sl) * ed(.05 - ax) * step(0., p.z));
		c = mix(c, k3, (1. - sl) * ed(.004 - abs(ax - .058)) * step(0., p.z));
	}
	return mix(c, k3, arm * ed(ta - .150));
}

void vertex() {
	rest = CUSTOM0.xyz;
	part = floor(CUSTOM0.w + .001);
	shade = CUSTOM1.xy;
	rest_nz = (CUSTOM0.w - part) * 8. - 1.;
	if (part < .5 && abs(rest.x) > .165 && rest.y > 1.05) { // keep the upper arm inside the sleeve
		float ta = (abs(rest.x) - .185) * .66 - (rest.y - 1.37) * .752;
		VERTEX -= NORMAL * .016 * smoothstep(SLEEVE, SLEEVE - .03, ta);
	} else if (part < .5 && rest.y > 1.2) { // and the chest inside the shirt
		VERTEX -= NORMAL * .02 * smoothstep(1.445, 1.40, rest.y);
	}
}

void fragment() {
	int pt = int(part + .5);
	vec3 c = cols[pt], nm = vec3(.5, .5, 1.);
	float rough = .8, spec = .5, metal = 0., ao = shade.x, dist = -VERTEX.z, depth = 1.;
	if (pt < 2) { // skin: a photograph, in this player's tone
		vec3 t = texture(skin_photo, UV).rgb / .35;
		vec4 k = texture(skin_mask, UV);
		float bd = clamp(k.b * whiskers(UV) * beard * 1.15, 0., 1.), hd = smoothstep(.1, .9, (1. - k.a) * 2.);
		c *= mix(t, vec3(dot(t, vec3(.33))), .1);
		c *= mix(1.04, .80, smoothstep(.12, .55, dot(cols[0], vec3(.3, .6, .1))));
		vec3 hc = hair_c * .8 + cols[0] * .05;
		hd *= clamp(.66 + .5 * ns3(rest * vec3(900., 260., 420.)) - .35 * (1. - smoothstep(.55, 1., hd)), 0., 1.);
		c = mix(c, hc * mix(1., .42, smoothstep(.08, .35, dot(hc, vec3(.33)))), max(bd * .82, hd * .92));
		float hairy = max(bd, hd);
		float oil = smoothstep(.035, .0, abs(rest.x)) * smoothstep(1.53, 1.58, rest.y);
		rough = mix(.50 - .07 * oil, .80, hairy);
		spec = .45;
		nm.xy = k.rg;
		depth = 1.1 * smoothstep(9., 2., dist);
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
		SSS_STRENGTH = .16 * (1. - hairy);
#endif
	} else if (pt == 2) { // eye: photograph under a wet surface, shaded by the lid
		vec3 e = texture(skin_photo, UV + vec2(blue_eyes ? .24740 : 0., 0.)).rgb;
		c = e * mix(.42, .85, ao);
		rough = .08;
		spec = .6;
	} else if (pt == 5) {
		c = hair_c * (.7 + .6 * ns3(rest * vec3(500., 90., 500.)));
		rough = .7;
	} else if (pt == 6 || pt == 8) { // knitted shirt with name and number; trousers
		vec3 f = texture(cloth, UV).rgb, w = texture(knit, UV * 62.).rgb;
		float near = smoothstep(5., 1.2, dist), crease = mix(.50, 1.18, f.b);
		if (pt == 6) {
			c = kit(rest, c);
			float hem = (1. - shade.y) * .10; // metres from the open edge
			bool sleeve = abs(rest.x) > .20 + max(0., 1.27 - rest.y) * .5 && rest.y < 1.44;
			if (sleeve) c = mix(c, k3, ed(.016 - (.10 - hem)));
			else if (rest.y > 1.36) c = mix(c, k3, ed(.014 - (.10 - hem)));
			if (abs(.10 - hem - (sleeve || rest.y > 1.36 ? .017 : .022)) < .0011) crease *= mix(1., .72, near); // stitching
			bool back = rest.z < -.005;
			vec2 q = vec2((back ? .17 - rest.x : rest.x + .17) / .34, (rest.y - 1.04) / .34);
			if (abs(rest_nz) > .25 && q.x > 0. && q.x < 1. && q.y > 0. && q.y < 1.) {
				vec4 d = texture(decal, vec2((back ? 0. : .5) + q.x * .5, 1. - q.y));
				c = mix(c, d.rgb, d.a * .96);
			}
		} else {
			float t = clamp((.913 - rest.y) / .85, 0., 1.);
			if (stripe && abs(rest.x) - mix(.108, .195, t) > .03) c = mix(c, k2, ed(.012 - abs(rest.z - .012)));
			c *= mix(vec3(1.), vec3(.86, .82, .70), smoothstep(.30, .03, rest.y) * .3 * ns3(rest * 34.)); // dust and grass
		}
		c = mix(vec3(dot(c, vec3(.25, .65, .1))), c, .86);
		c *= crease * mix(1., .80 + .32 * w.b, near);
		nm.xy = .5 + (f.rg - .5) * 1.5 + (w.rg - .5) * .5 * near;
		depth = 1.05;
		rough = mix(.72, .80, w.b);
		spec = .28;
		RIM = .12;
		RIM_TINT = .9;
	} else if (pt == 9) {
		float t = texture(bits, UV).g / .62;
		c *= .12 + .88 * t * t;
		c = mix(c, k2, .9 * ed(.010 - abs(rest.y - .050 - rest.z * .12)) * step(-.06, rest.z) * step(rest.z, .09) * step(.3, t));
		rough = .5;
	} else if (pt == 7 || pt == 11 || pt == 12) {
		float w = ns3(rest * 900.);
		c *= .92 + .16 * w * smoothstep(6., 2., dist);
		rough = .85;
		spec = .25;
	} else if (pt == 13) { rough = .30; } else if (pt == 14) { rough = .38; metal = .8; }
	else if (pt == 15 || pt == 17) { // soft leather with small scuffs
		float w = ns3(rest * 38.), f = ns3(rest * 420.);
		c *= .90 + .12 * w - .10 * smoothstep(.72, .9, f) * smoothstep(8., 2., dist);
		rough = .52 + .2 * w;
	}
	ALBEDO = min(c, vec3(.76)) * mix(.45, 1., ao);
	AO = ao;
	AO_LIGHT_AFFECT = .25;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metal;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = depth;
}
