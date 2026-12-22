shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled, ambient_light_disabled, fog_disabled;
// Wet asphalt and paving. A mirrored copy of the street stands underneath, and this lets it
// through where the ground is wet and seen at a low angle.

#include "film.gdshaderinc"

const float DECODE = 1.6;
uniform sampler2D t_light : filter_linear, repeat_disable;
uniform vec4 beams[2];   // Headlights: x, z, direction, strength

varying vec3 wpos;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	vec2 p = wpos.xz;
	bool road = wpos.y < -0.06;
	float wet;
	float puddle = vnoise(p * vec2(0.35, 0.8) + 3.0) * 0.65 + vnoise(p * vec2(1.1, 2.3)) * 0.35;
	if (road) {
		base *= 0.75 + 0.5 * vnoise(p * 34.0) * vnoise(p * 7.0);
		wet = mix(0.42, 1.0, smoothstep(0.5, 0.62, puddle));
	} else {
		// Paving slabs.
		vec2 g = vec2(p.x / 0.9 + mod(floor(p.y / 0.6), 2.0) * 0.5, p.y / 0.6);
		vec2 w = fwidth(g);
		vec2 f = min(fract(g), 1.0 - fract(g));
		float joint = 1.0 - smoothstep(0.004, 0.012 + w.x, f.x) * smoothstep(0.006, 0.02 + w.y, f.y);
		base *= 0.8 + 0.4 * hash(floor(g));
		base *= 1.0 - 0.6 * joint * clamp(1.4 - w.y * 2.0, 0.0, 1.0);
		wet = mix(0.18, 0.85, smoothstep(0.55, 0.68, puddle));
	}
	vec3 light = texture(t_light, UV).rgb;
	light *= light * DECODE;
	for (int i = 0; i < 2; i++) {
		vec2 d = (p - beams[i].xy) * vec2(beams[i].z, 1.0);
		float along = d.x;
		float wide = 0.35 + max(along, 0.0) * 0.22;
		light += vec3(1.0, 0.9, 0.7) * beams[i].w * smoothstep(0.0, 1.2, along) * exp(-along * 0.28) * exp(-d.y * d.y / (wide * wide));
	}
	vec3 v = normalize(CAMERA_POSITION_WORLD - wpos);
	float fres = 0.05 + 0.95 * pow(1.0 - clamp(v.y, 0.0, 1.0), 3.2);
	float grit = 0.75 + 0.5 * vnoise(vec2(p.x * 9.0, p.y * 26.0));
	ALBEDO = finish(base * (light + vec3(0.01, 0.014, 0.03)));
	ALPHA = 1.0 - clamp(wet * fres * grit * 0.95, 0.0, 0.9);
}
