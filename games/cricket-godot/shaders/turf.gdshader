shader_type spatial;
#include "noise.gdshaderinc"
// Outfield: photographed grass, mowing pattern, worn bowlers' run-ups, square and fielding circle
uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float rope = 70.;
uniform float dry = 0.;
uniform bool bands = true;
const float STZ = 10.06;
varying vec2 g;

void vertex() { g = VERTEX.xz; UV = VERTEX.xz / 2.1; }

void fragment() {
	vec3 g1 = texture(grass, UV).rgb, g2 = texture(grass, UV * .137 + .31).rgb;
	float lu = dot(g1, vec3(.35, .5, .15)), l2 = dot(g2, vec3(.35, .5, .15));
	float r = length(g), dist = -VERTEX.z, far = smoothstep(12., 60., dist);
	float tx = mix(lu * 2.6, .92, far * .75) * (.80 + l2 * .62);
	float st = bands ? sin(g.y * 3.14159 / 5.2) : sin(g.x * 3.14159 / 6.) * sin(g.y * 3.14159 / 6.);
	float sw = fwidth(st) + .05, stripe = smoothstep(-sw, sw, st);
	vec3 base = mix(vec3(.056, .118, .026), vec3(.082, .160, .036), stripe);
	float n1 = noise2(g * .09), n2 = noise2(g * .6);
	base = mix(base, base * vec3(1.22, 1.10, .92), n1 * .5) * (.9 + .2 * n2);
	base = mix(base, vec3(.20, .18, .075), dry * (.25 + .4 * n1) * smoothstep(.2, .8, n2));
	float sq = (1. - smoothstep(9.5, 11., abs(g.x))) * (1. - smoothstep(12.5, 14., abs(g.y)));
	base = mix(base, mix(vec3(.135, .165, .060), vec3(.108, .150, .048), step(.5, fract(g.x / 6.1 + .25))), sq * .75);
	float wr = 2. - smoothstep(.4, 2.2, length((g - vec2(0., STZ + 2.6)) * vec2(1., .45))) - smoothstep(.4, 2.2, length((g + vec2(0., STZ + 2.6)) * vec2(1., .45)));
	base = mix(base, vec3(.25, .19, .11), clamp(wr, 0., 1.) * .45 * (.5 + n2));
	vec3 c = base * tx * 1.45;
	float circ = line(length(vec2(g.x, max(0., abs(g.y) - STZ))) - 27.43, .05);
	c = mix(c, vec3(.86), circ * .85 * step(.38, fract(atan(g.y, g.x) * 40.) + far));
	c *= 1. - .22 * smoothstep(rope + .6, rope + 1.2, r);
	ALBEDO = c;
	ROUGHNESS = .95;
	SPECULAR = .25;
	NORMAL_MAP = texture(grass_n, UV).rgb;
	NORMAL_MAP_DEPTH = .7 * (1. - smoothstep(8., 40., dist));
	AO = .75;
	AO_LIGHT_AFFECT = 0.;
}
