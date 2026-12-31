float hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise2(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3. - 2. * f);
	return mix(mix(hash2(i), hash2(i + vec2(1, 0)), f.x), mix(hash2(i + vec2(0, 1)), hash2(i + vec2(1, 1)), f.x), f.y);
}
// anti-aliased painted line of half width w
float line(float d, float w) { float a = fwidth(d) * 1.1 + 1e-4; return 1. - smoothstep(w - a * .5, w + a, abs(d)); }
