shader_type spatial;
render_mode depth_draw_never, blend_mix;
#include "noise.gdshaderinc"
// The strip: soil photograph tinted by pitch type, live grass, footmarks, cracks and creases
uniform sampler2D soil : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(.8, .7, .5);
uniform float green = .1;
uniform float wear = 0.;
uniform float cracks = .25;
const float STZ = 10.06, CRZ = 8.84;
varying vec2 g;

void vertex() { g = VERTEX.xz; UV = VERTEX.xz / 2.4; }

void fragment() {
	float l = dot(texture(soil, UV).rgb, vec3(.3, .5, .2));
	vec3 c = tint * (.52 + l * 1.05);
	float n2 = noise2(g * 9.), ax = abs(g.x), az = abs(g.y);
	c *= .92 + .14 * noise2(g * vec2(3., 1.2));
	float gr = green * (.55 + .6 * noise2(g * vec2(5., 2.))) * (1. - smoothstep(.9, 1.5, ax) * .4);
	c = mix(c, vec3(.20, .30, .085) * (.6 + l), clamp(gr, 0., .85));
	float foot = 1. - smoothstep(.15, .75, length(vec2(ax - .62, (az - 7.4) * .45)));
	c = mix(c, c * vec3(.72, .62, .52), foot * (.25 + .75 * wear));
	c = mix(c, c * 1.07, (1. - smoothstep(.2, 1., ax)) * (1. - smoothstep(3.5, 7., abs(az - 5.))) * .6);
	float crk = 1. - smoothstep(.0, .035, abs(noise2(g * vec2(3.1, 2.2)) - .5));
	c *= 1. - crk * .5 * cracks * (.25 + .75 * wear) * step(az, 9.5);
	float w = line(az - STZ, .026) * step(ax, 1.33) + line(az - CRZ, .026) * step(ax, 1.83)
		+ line(ax - 1.32, .026) * step(CRZ, az) * step(az, 11.3) + line(ax - .89, .018) * step(CRZ, az) * step(az, STZ);
	c = mix(c, vec3(.93) * (.80 + .2 * n2), clamp(w, 0., 1.) * .93);
	ALBEDO = c * .62;
	ALPHA = (1. - smoothstep(1.50, 1.62 + n2 * .10, ax)) * (1. - smoothstep(11.6, 12.1 + n2 * .3, az));
	ROUGHNESS = .93;
	SPECULAR = .25;
	NORMAL_MAP = texture(soil_n, UV).rgb;
	NORMAL_MAP_DEPTH = .5;
	AO = .7;
	AO_LIGHT_AFFECT = 0.;
}
