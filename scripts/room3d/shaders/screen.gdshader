shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, ambient_light_disabled, fog_disabled;
// A live display: one region of the shared screen texture.

#include "film.gdshaderinc"

uniform sampler2D tex : filter_linear_mipmap, repeat_disable;
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);  // x, y, w, h in the texture
uniform float power = 1.0;
uniform float edge = 0.14;  // how much darker the rim of the panel is
uniform vec3 wash = vec3(0.0);  // added on top: an alert flashing

void fragment() {
	vec2 uv = region.xy + UV * region.zw;
	vec3 c = texture(tex, uv).rgb;
	vec2 e = min(UV, 1.0 - UV);
	float vig = 1.0 - edge + edge * smoothstep(0.0, 0.12, min(e.x, e.y));
	ALBEDO = show((c * power + wash) * vig);
}
