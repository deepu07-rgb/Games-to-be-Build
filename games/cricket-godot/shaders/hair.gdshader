shader_type spatial;
render_mode cull_disabled, alpha_to_coverage;
// Hair, eyebrows and eyelashes: strands cut out of a photograph, in the player's hair colour
uniform sampler2D bits : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 hair_c;
varying flat float lash;
varying float ao;

void vertex() {
	lash = step(CUSTOM0.w, 4.9);
	ao = CUSTOM1.x;
}

void fragment() {
	vec4 t = texture(bits, UV);
	vec3 c = mix(hair_c * (t.g / .42) * 1.15 + .002, vec3(.006), lash);
	float near = smoothstep(7., 1.5, -VERTEX.z);
	ALBEDO = c * mix(.35, 1., ao);
	AO = ao;
	ROUGHNESS = .52;
	SPECULAR = .35;
	ALPHA = clamp(t.a * mix(1.5, 1.15, near), 0., 1.);
	ALPHA_SCISSOR_THRESHOLD = .38;
	ALPHA_ANTIALIASING_EDGE = .22;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(bits, 0));
}
