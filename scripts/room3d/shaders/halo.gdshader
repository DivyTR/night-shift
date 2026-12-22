shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, ambient_light_disabled, fog_disabled;
// A soft glow around a light, on a quad: `core` is the bright shape's half size (0-1 of the quad).

#include "film.gdshaderinc"

uniform vec3 power = vec3(0.1);
uniform vec2 core = vec2(0.0);

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	vec2 d = max(p - core, vec2(0.0)) / max(1.0 - core, vec2(0.001));
	float f = clamp(1.0 - length(d), 0.0, 1.0);
	ALBEDO = show(power * f * f * f);
}
