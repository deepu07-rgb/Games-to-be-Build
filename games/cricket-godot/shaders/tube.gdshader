shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
// Ball-tracking tube that grows along its length
uniform vec4 col : source_color = vec4(1.);
uniform float u = 0.;

void fragment() {
	if (UV.x > u) discard;
	ALBEDO = col.rgb * (.65 + .35 * max(0., dot(NORMAL, VIEW)));
	ALPHA = col.a;
}
