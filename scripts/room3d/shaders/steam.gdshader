shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, ambient_light_disabled, fog_disabled;
// Steam over a hot drink: two wisps of noise climbing a quad that always faces you.

#include "film.gdshaderinc"

uniform float strength = 0.1;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)), 0.0), vec4(0.0, 1.0, 0.0, 0.0),
		vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	float h = 1.0 - UV.y;
	float x = (UV.x - 0.5) * 2.0 + (noise(vec2(h * 3.0 - TIME * 0.7, 4.0)) - 0.5) * 1.1 * h;
	float n = noise(vec2(x * 2.5, h * 4.0 - TIME * 0.9)) * noise(vec2(x * 5.0 + 9.0, h * 7.0 - TIME * 1.3));
	float a = n * smoothstep(0.75, 0.1, abs(x)) * smoothstep(0.0, 0.15, h) * smoothstep(1.0, 0.35, h);
	ALBEDO = show(vec3(0.85, 0.9, 1.0) * a * strength * 4.0);
}
