shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, ambient_light_disabled, fog_disabled;
// Bulbs, LEDs and lit signs. With blink on, a colour's alpha is its place in the pattern.

#include "film.gdshaderinc"

uniform vec3 power = vec3(1.0);
uniform bool blink = false;

void fragment() {
	float on = 1.0;
	if (blink && COLOR.a > 0.01) {
		float t = TIME * (0.6 + COLOR.a * 3.0) + COLOR.a * 40.0;
		on = 0.18 + 0.82 * step(0.35, fract(sin(floor(t * 2.0) * 12.9898 + COLOR.a * 78.2) * 43758.5));
	}
	ALBEDO = finish(pow(COLOR.rgb, vec3(2.2)) * power * on);
}
