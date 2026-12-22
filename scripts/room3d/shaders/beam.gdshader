shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, ambient_light_disabled, fog_disabled;
// The cone of light under a lamp: brightest at the shade, gone before the floor.
// UV.y runs from the shade (0) to the floor (1).

#include "film.gdshaderinc"

uniform vec3 power = vec3(0.1);
varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 v = normalize(CAMERA_POSITION_WORLD - wpos);
	float face = abs(dot(normalize(wnrm.xz), normalize(v.xz)));
	float fall = pow(1.0 - UV.y, 1.7);
	ALBEDO = show(power * fall * smoothstep(0.0, 1.0, face * face));
}
