shader_type spatial;
render_mode cull_disabled;
// Skin, hair, kit and equipment for one player in a single material. The mesh carries its unposed position and part number.
uniform sampler2D detail : filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D decal : source_color, filter_linear_mipmap, repeat_disable, hint_default_transparent;
uniform vec3 cols[19];
uniform vec3 k2;
uniform vec3 k3;
uniform vec3 hair_c;
uniform float beard = 0.4;
uniform int pattern = 0;
uniform bool stripe = false;
const float SLEEVE = .195;
varying vec3 rest;
varying float rest_nz;
varying flat float part;

float hs3(vec3 p) { p = fract(p * .3183099 + .1); p *= 17.; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float ns3(vec3 x) {
	vec3 i = floor(x), f = fract(x);
	f = f * f * (3. - 2. * f);
	return mix(mix(mix(hs3(i), hs3(i + vec3(1, 0, 0)), f.x), mix(hs3(i + vec3(0, 1, 0)), hs3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hs3(i + vec3(0, 0, 1)), hs3(i + vec3(1, 0, 1)), f.x), mix(hs3(i + vec3(0, 1, 1)), hs3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float gs(vec3 p, vec3 c, vec3 r) { vec3 d = (p - c) / r; return exp(-dot(d, d)); }
float ed(float d) { float w = fwidth(d) * .75 + 1e-5; return smoothstep(-w, w, d); }

// shirt designs: sides, yoke, sash, fade, pinstripe, centre band
vec3 kit(vec3 p, vec3 c) {
	float ax = abs(p.x);
	float ta = (ax - .185) * .66 - (p.y - 1.37) * .752;
	float arm = step(.165, ax) * step(1.10, p.y);
	float sl = ed(ta + .012 + max(0., 1.30 - p.y) * .4) * arm;
	if (pattern == 1) {
		c = mix(c, k2, (1. - sl) * ed(ax - .13) * ed(1.32 - p.y));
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
	rest_nz = (CUSTOM0.w - part) * 8. - 1.;
	if (part < .5 && abs(rest.x) > .165 && rest.y > 1.05) { // keep the upper arm inside the sleeve
		float ta = (abs(rest.x) - .185) * .66 - (rest.y - 1.37) * .752;
		VERTEX -= NORMAL * .016 * smoothstep(SLEEVE, SLEEVE - .03, ta);
	}
}

void fragment() {
	vec3 tx = texture(detail, UV).rgb;
	int pt = int(part + .5);
	vec3 c = cols[pt];
	float rough = .8, spec = .5, metal = 0.;
	if (pt < 2) { // skin: mottling, blood near the surface, shadowed sockets, stubble, a little oil
		vec3 p = rest, m = vec3(abs(p.x), p.yz);
		float bd = clamp(tx.b * beard, 0., 1.), dk = 1. - smoothstep(.10, .45, dot(c, vec3(.3, .6, .1)));
		float mo = ns3(p * 46.) * .55 + ns3(p * 130.) * .3 + ns3(p * 420.) * .15;
		c *= .86 + .28 * mo;
		float rd = gs(m, vec3(.045, 1.572, .128), vec3(.026, .024, .04)) * .8 + gs(p, vec3(0., 1.572, .166), vec3(.018, .018, .03)) * .9
			+ gs(m, vec3(.084, 1.60, .03), vec3(.02, .04, .05)) * .8 + gs(p, vec3(0., 1.515, .14), vec3(.03, .012, .04)) * .3
			+ step(p.y, 1.09) * step(.42, abs(p.x)) * .35 * ns3(p * 60.);
		c = mix(c, c * vec3(1.16, .80, .74), clamp(rd, 0., 1.) * mix(.85, .45, dk));
		float sh = gs(m, vec3(.030, 1.598, .136), vec3(.020, .008, .03)) * .30 + gs(m, vec3(.030, 1.622, .132), vec3(.024, .008, .03)) * .22
			+ gs(m, vec3(.030, 1.548, .140), vec3(.007, .020, .03)) * .16 + gs(p, vec3(0., 1.527, .150), vec3(.020, .0045, .02)) * .25;
		c *= 1. - sh;
		c *= mix(1., tx.r, .92);
		c = mix(c, hair_c * (.75 + .5 * tx.r), max(tx.g * .96, bd * .80) * (.80 + .35 * mo));
		float oil = gs(p, vec3(0., 1.66, .13), vec3(.05, .03, .05)) + gs(p, vec3(0., 1.585, .16), vec3(.012, .03, .03));
		rough = mix(.56 - .12 * clamp(oil, 0., 1.) + .10 * mo, .88, max(tx.g, bd));
		if (pt == 1) { c = mix(c, cols[0] * vec3(.86, .60, .56), .45); rough = .42 + .2 * mo; }
		SSS_STRENGTH = .22 * (1. - max(tx.g, bd));
	} else if (pt == 5) {
		c = hair_c * (.55 + tx.r * .95);
		rough = .62;
	} else if (pt == 6) { // shirt with name and number
		float occ = mix(max(tx.r, .88), tx.r, smoothstep(1.02, 1.14, rest.y));
		c = kit(rest, c) * (.42 + .58 * occ);
		bool back = rest.z < -.005;
		vec2 q = vec2((back ? .17 - rest.x : rest.x + .17) / .34, (rest.y - 1.04) / .34);
		if (abs(rest_nz) > .25 && q.x > 0. && q.x < 1. && q.y > 0. && q.y < 1.) {
			vec4 d = texture(decal, vec2((back ? 0. : .5) + q.x * .5, 1. - q.y));
			c = mix(c, d.rgb * (.42 + .58 * occ), d.a);
		}
	} else if (pt == 8) {
		float t = clamp((.913 - rest.y) / .85, 0., 1.);
		c *= .45 + .55 * tx.r;
		if (stripe && abs(rest.x) - mix(.108, .195, t) > .05 && abs(rest.z) < .013) c = mix(c, k2, .95);
	} else if (pt == 9) {
		c *= .5 + .5 * tx.r;
		c = mix(c, k2, step(.5, 1. - smoothstep(.0, .004, abs(rest.y - .045 - rest.z * .10) - .004)));
		rough = .55;
	} else if (pt < 5) {
		rough = .10;
		float up = smoothstep(1.606, 1.624, rest.y);
		c *= pt == 2 ? mix(.62, .30, up) : mix(1., .55, up);
	} else if (pt == 13) { rough = .32; } else if (pt == 14) { rough = .4; metal = .75; } else if (pt == 15) { rough = .62; }
	if (pt == 6 || pt == 7 || pt == 8 || pt == 11 || pt == 12) { // woven cloth
		float w = ns3(rest * 34.), f = ns3(rest * 900.) * .5 + ns3(rest * vec3(260., 1300., 260.)) * .5;
		c *= .93 + .09 * w + .07 * (f - .5) * smoothstep(9., 2., -VERTEX.z);
		c = mix(vec3(dot(c, vec3(.3, .6, .1))), c, .88);
		if (pt == 8) c *= mix(vec3(1.), vec3(.88, .84, .72), smoothstep(.30, .03, rest.y) * .35 * w);
		rough = .86;
		spec = .18;
		RIM = .22;
		RIM_TINT = .8;
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metal;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = .85;
}
