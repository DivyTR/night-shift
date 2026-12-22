shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, ambient_light_disabled, fog_disabled;
// The title street's buildings: vertex colour times baked light, brickwork, and windows that
// pick up a little sky.

#include "film.gdshaderinc"

const float DECODE = 1.6;  // As in tools/blender/lightbake.py.
uniform sampler2D t_light : filter_linear, repeat_disable;
uniform int surface = 0;  // 0 props and stone, 1 brick
uniform float dim = 1.0;

varying vec3 wpos;
varying vec3 wnrm;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	if (surface == 1) {
		vec2 p = abs(n.z) > 0.5 ? wpos.xy : wpos.zy;
		float row = floor(p.y / 0.085);
		vec2 g = vec2(p.x / 0.24 + mod(row, 2.0) * 0.5, p.y / 0.085);
		vec2 w = fwidth(g);
		vec2 f = min(fract(g), 1.0 - fract(g));
		float joint = 1.0 - smoothstep(0.03, 0.06 + w.x, f.x) * smoothstep(0.07, 0.13 + w.y, f.y);
		float seen = clamp(1.3 - w.y * 1.6, 0.0, 1.0);  // Too far away, it blurs into a tone.
		base *= mix(1.0, 0.72 + 0.56 * hash(floor(g)), 0.35 + 0.65 * seen);
		base = mix(base, base * 1.5 + 0.012, joint * 0.55 * seen);
		base *= 0.85 + 0.3 * hash(floor(p * vec2(0.9, 0.7)));
	}
	vec3 light = texture(t_light, UV).rgb;
	light *= light * DECODE;
	vec3 col = base * (light + vec3(0.012, 0.016, 0.034));
	if (COLOR.a > 0.5) {
		vec3 v = normalize(CAMERA_POSITION_WORLD - wpos);
		vec3 r = reflect(-v, n);
		float fres = 0.05 + 0.6 * pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 3.0);
		col += mix(vec3(0.05, 0.035, 0.03), vec3(0.02, 0.03, 0.07), smoothstep(-0.1, 0.6, r.y)) * fres * COLOR.a * 2.0;
	}
	ALBEDO = finish(col * dim);
}
