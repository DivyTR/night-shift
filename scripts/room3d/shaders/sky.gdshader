shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, ambient_light_disabled, fog_disabled;
// The city outside the window: a night sky that turns to dawn, a skyline in three depths
// with lit windows going on and off, and a moon.

#include "film.gdshaderinc"

uniform float dawn = 0.0;
uniform vec2 span = vec2(40.0, 16.0);  // The quad's size in metres.
uniform float horizon = 2.0;           // Metres from its bottom edge to street level.
uniform float sky_top = 14.0;          // Metres from street level to the top of the sky's colours.
uniform float streets = 1.0;           // The glow of the streets, seen from above (the office window).

uniform float grain_scale = 1.0;       // How much bigger buildings and stars are drawn.
uniform vec2 moon_at = vec2(-2.6, 5.35);
uniform float moon_size = 0.62;
uniform float moon_full = 0.0;         // 0 a crescent, 1 full

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// One row of buildings: colour in rgb, 1 in w where there is a building.
vec4 row(vec2 p, float wide, float low, float high, float seed, vec3 wall, float lit) {
	float id = floor(p.x / wide);
	float r = hash(vec2(id, seed));
	float r2 = hash(vec2(id, seed + 7.0));
	float h = mix(low, high, r * r);
	float in_x = fract(p.x / wide) * wide;
	float gap = wide * 0.06 * step(0.6, r2);
	float top = h + step(0.7, r2) * step(abs(in_x - wide * 0.5), 0.05) * 0.8;  // some have a mast
	if (p.y > top || in_x < gap) {
		return vec4(0.0);
	}
	vec3 c = wall * (0.8 + 0.4 * r2);
	vec2 cell = vec2(0.15, 0.21);
	vec2 q = vec2(in_x, p.y);
	vec2 w = floor(q / cell);
	vec2 f = fract(q / cell);
	float on = hash(w + vec2(id * 17.0, seed * 3.0));
	float swap = hash(w + vec2(id * 5.0, seed + floor(TIME * 0.05 + on * 9.0)));
	if (p.y < h - 0.25 && f.x > 0.25 && f.x < 0.8 && f.y > 0.3 && f.y < 0.8 && on * 0.7 + swap * 0.3 > 1.0 - lit) {
		vec3 warm = mix(vec3(1.0, 0.72, 0.36), vec3(0.75, 0.88, 1.0), step(0.78, fract(on * 31.0)));
		c += warm * (0.25 + 0.5 * swap) * (1.0 - dawn * 0.75);
	}
	return vec4(c, 1.0);
}

void fragment() {
	vec2 p = vec2((UV.x - 0.5) * span.x, (1.0 - UV.y) * span.y - horizon);
	float up = clamp(p.y / sky_top, 0.0, 1.0);
	vec3 night = mix(vec3(0.055, 0.058, 0.09), vec3(0.010, 0.016, 0.042), pow(up, 0.6));
	vec3 morning = mix(vec3(1.0, 0.50, 0.24), mix(vec3(0.62, 0.42, 0.45), vec3(0.16, 0.26, 0.48), smoothstep(0.25, 1.0, up)), smoothstep(0.0, 0.42, up));
	vec3 c = mix(night, morning, dawn);
	// Orange city glow near the ground, stars and the moon.
	c += vec3(0.10, 0.05, 0.022) * exp(-up * 6.0) * (1.0 - dawn);
	vec2 s = p / grain_scale;
	vec2 g = floor(s * 5.0);
	float star = step(0.9915, hash(g)) * (0.25 + 0.75 * hash(g + 9.0)) * smoothstep(0.34, 0.0, length(fract(s * 5.0) - 0.5));
	c += star * vec3(0.5, 0.55, 0.65) * (0.5 + 0.5 * sin(TIME * 1.3 + hash(g) * 40.0)) * (1.0 - dawn) * smoothstep(0.15, 0.4, up);
	vec2 m = (p - moon_at) / moon_size;
	float moon = smoothstep(1.0, 0.95, length(m)) * max(smoothstep(0.8, 0.9, length(m - vec2(0.39, 0.19))), moon_full);
	float seas = smoothstep(0.42, 0.2, length(m - vec2(-0.28, 0.25))) + smoothstep(0.34, 0.12, length(m - vec2(0.2, 0.38))) + smoothstep(0.3, 0.1, length(m - vec2(0.1, -0.35)));
	c += moon * vec3(0.95, 0.9, 0.76) * (1.0 - 0.32 * min(seas, 1.0) * moon_full) * (1.0 - dawn);
	c += vec3(0.05, 0.06, 0.09) * exp(-length(m) * 0.56) * (1.0 - dawn);
	vec4 far = row(s, 1.15, 1.4, 4.9, 1.0, mix(vec3(0.028, 0.034, 0.062), vec3(0.46, 0.32, 0.33), dawn), 0.2);
	vec4 mid = row(s + vec2(3.3, 0.0), 1.7, 0.9, 3.7, 2.0, mix(vec3(0.017, 0.021, 0.042), vec3(0.22, 0.17, 0.21), dawn), 0.27);
	vec4 near = row(s + vec2(7.7, 0.0), 2.6, 0.2, 2.3, 3.0, mix(vec3(0.008, 0.011, 0.024), vec3(0.075, 0.065, 0.095), dawn), 0.24);
	c = mix(c, far.rgb, far.a);
	c = mix(c, mid.rgb, mid.a);
	c = mix(c, near.rgb, near.a);
	// Down between the buildings: darker, over the glow of the streets.
	float down = smoothstep(0.6, -6.0, p.y);
	c = mix(c, vec3(0.085, 0.045, 0.02) * (1.0 - 0.6 * dawn) + vec3(0.10, 0.08, 0.09) * dawn, down * 0.96 * streets);
	ALBEDO = finish(c);
}
