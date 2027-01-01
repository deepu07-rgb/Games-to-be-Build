shader_type sky;
// Photographed sky, and what lights the players: sky, stands and turf as seen from the middle of the ground
uniform sampler2D photo : source_color, filter_linear, repeat_enable;
uniform sampler2D stands : source_color, filter_linear_mipmap, repeat_enable;
uniform float has_photo = 0.;
uniform float has_stands = 0.;
uniform float night = 0.;
uniform float level = 1.;
uniform float gain = 1.;
uniform float sun_az = 0.;
uniform float turn = 0.;
uniform vec3 haze : source_color = vec3(.7, .8, .9);
uniform vec3 ground : source_color = vec3(.3, .4, .2);

float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void sky() {
	vec3 v = EYEDIR;
	float el = asin(clamp(v.y, -1., 1.)), az = atan(v.x, -v.z), a = az - sun_az;
	vec3 k;
	if (night < .9) {
		k = has_photo > .5 ? textureLod(photo, vec2(a / TAU + .5, 1. - clamp((el + .0872665) / 1.6580628, .002, .998)), 0.).rgb * level : mix(haze, vec3(.16, .34, .72), smoothstep(0., .8, v.y));
		k *= 1. + pow(max(k.r, max(k.g, k.b)), 6.) * 1.6;
	} else {
		float y = max(v.y, 0.);
		k = mix(vec3(.034, .040, .055), vec3(.0045, .0075, .018), smoothstep(0., .42, y)) + vec3(.05, .052, .055) * exp(-y * 9.);
		k += step(.9985, h(floor(vec2(a * 260., el * 260.)))) * .10 * h(floor(vec2(a * 90., el * 90.))) * smoothstep(.25, .7, y);
	}
	if (AT_CUBEMAP_PASS) {
		k = min(k, vec3(6.));
		if (has_stands > .5) {
			float t = (degrees(el) + 8.) / 33.75;
			vec4 s = textureLod(stands, vec2(az / TAU + .5 + turn, 1. - clamp(t, .004, .998)), 3.);
			k = mix(k, s.rgb / max(s.a, .02) * gain * 1.5, s.a * step(t, .99));
		}
		if (night > .3) { // floodlight banks
			float b = abs(fract(az / TAU * 6. + .5) - .5) / 6. * TAU;
			k += night * 9. * step(b, .17) * step(abs(el - .36), .035);
		}
		k = mix(k, ground, smoothstep(-.10, -.15, el));
	}
	COLOR = k;
}
