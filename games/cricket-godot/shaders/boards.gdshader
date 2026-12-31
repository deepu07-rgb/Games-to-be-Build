shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
// One ring of LED boards that scrolls through the sponsors, or flashes a message
uniform sampler2D ads : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D message : source_color, filter_linear_mipmap, repeat_enable;
uniform float show = 0.;
uniform float time = 0.;
uniform float bright = .62;
varying vec2 u;

void vertex() { u = UV; }

void fragment() {
	float x = u.x * 36., cyc = time / 9.;
	float slide = smoothstep(.93, 1., fract(cyc));
	float id = mod(floor(cyc) + floor(x), 8.);
	float k = mix(id, mod(id + 1., 8.), step(1. - slide, u.y));
	vec2 q = vec2((fract(x) + floor(k / 4.)) * .5, (mod(k, 4.) + u.y) / 4.);
	vec3 c = textureGrad(ads, q, dFdx(vec2(x * .5, u.y * .25)), dFdy(vec2(x * .5, u.y * .25))).rgb;
	if (show > 0.) c = mix(c, texture(message, vec2(x * .5 - time * .25, u.y)).rgb, show);
	ALBEDO = c * bright;
}
