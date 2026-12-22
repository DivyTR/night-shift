shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, ambient_light_disabled, fog_disabled;
// Window panes: a faint sheen that slides as the camera moves.

#include "film.gdshaderinc"

uniform vec3 tint = vec3(0.012, 0.018, 0.03);
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float s = wpos.x * 0.8 + wpos.y * 1.1 - CAMERA_POSITION_WORLD.x * 0.35;
	float band = smoothstep(0.55, 0.62, fract(s * 0.45)) * smoothstep(0.86, 0.8, fract(s * 0.45));
	ALBEDO = show(tint * (0.35 + band * 0.9));
}
