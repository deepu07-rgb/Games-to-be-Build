shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
// The stands are a path-traced 360-degree picture (made in Blender) projected from the middle of the ground on to a simple bowl.
// Two versions of the crowd, seated and on their feet, are blended person by person as the noise rises.
uniform sampler2D calm : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D loud : source_color, filter_linear_mipmap, repeat_enable;
uniform float ready = 0.;
uniform float ready_loud = 0.;
uniform float time = 0.;
uniform float cheer = 0.;
uniform float gain = 1.;
uniform float night = 0.;
uniform float turn = 0.;
uniform float suites = 0.; // the bowl has a row of glass boxes, lit differently in the two pictures: always take them from one
varying float u;
varying vec3 w;

float h(vec2 p) { p = fract(p * vec2(.1031, .1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x); }

void vertex() { u = UV.x; w = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz; }

void fragment() {
	float v = (degrees(atan(w.y - 8., length(w.xz))) + 8.) / 33.75;
	if (ready < .5 || v > .998) discard;
	vec2 q = vec2(u + turn, max(v, .004)), t = vec2(q.x, 1. - q.y);
	vec2 gx = dFdx(t), gy = dFdy(t);
	vec4 a = textureGrad(calm, t, gx, gy);
	if (ready_loud > .5) {
		vec2 id = floor(vec2(q.x * 2100., q.y * 92.));
		float r = h(id), e = clamp(cheer, 0., 1.);
		float on = smoothstep(-.04, .04, e * 1.12 - r * .96 - .06 + sin(time * (.7 + r * 1.1) + r * 40.) * .10 * (.2 + e));
		float box = suites * step(.279, q.y) * step(q.y, .331);
		on = mix(on, 1., box);
		float bob = sin(time * (5. + 2. * h(id.yx)) + r * 30.) * .0011 * e * (1. - box);
		a = mix(a, textureGrad(loud, t - vec2(0., bob * step(.02, on)), gx, gy), on);
	}
	vec3 k = a.rgb / max(a.a, .02) * gain * 1.5;
	k = mix(vec3(dot(k, vec3(.25, .65, .1))), k, .74); // distance and haze take the edge off colours
	k *= 1. + smoothstep(1.25, 1.5, max(k.r, max(k.g, k.b))) * 3. * night;
	k += 4. * step(.99965, h(floor(vec2(u * 1500., v * 110.)) + floor(time * 7.) * 3.1)) * step(v, .80) * step(.16, v) * (.25 + cheer) * step(.4, night); // phone flashes
	ALBEDO = k;
	ALPHA = a.a;
}
