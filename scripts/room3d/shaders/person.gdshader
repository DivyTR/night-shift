shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, ambient_light_disabled, fog_disabled;
// People, and things that move: lit per pixel by the same lamps, screens and window as the room.

#include "light.gdshaderinc"
#include "film.gdshaderinc"

uniform vec4 screen_pos[4];   // laptop, wallboard, Dev's screen, the window: xyz and reach in w
uniform vec4 screen_dir[4];   // which way each one faces
uniform float rim = 0.35;
uniform float bright = 1.0;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

vec3 from_screen(int i, vec3 n, vec3 col) {
	vec3 d = screen_pos[i].xyz - wpos;
	float q = dot(d, d);
	d /= sqrt(q);
	float face = clamp(dot(-d, screen_dir[i].xyz), 0.0, 1.0);
	float nl = clamp(dot(n, d) * 0.75 + 0.25, 0.0, 1.0);
	return col * nl * face * screen_pos[i].w / (q + 0.12);
}

void fragment() {
	vec3 n = normalize(FRONT_FACING ? wnrm : -wnrm);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wpos);
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	float gloss = COLOR.a;
	vec3 light = vec3(0.0);
	vec3 spec = vec3(0.0);
	for (int i = 0; i < LAMPS; i++) {
		vec3 d = lamp_pos[i].xyz - wpos;
		float q = dot(d, d);
		d /= sqrt(q);
		// Wrapped light: softer than real, which suits clay-like people.
		float nl = clamp((dot(n, d) + 0.35) / 1.35, 0.0, 1.0);
		float e = lamp_pos[i].w / (q + 0.25) * smoothstep(-0.1, 0.3, d.y);
		light += lamp_col[i].rgb * k_lamps * e * nl * nl;
		vec3 h = normalize(d + v);
		float p = mix(10.0, 120.0, gloss);
		spec += lamp_col[i].rgb * k_lamps * e * pow(clamp(dot(n, h), 0.0, 1.0), p) * (0.05 + gloss * 0.7);
	}
	// Light off the floor and walls.
	float up = n.y * 0.5 + 0.5;
	light += k_lamps * mix(vec3(0.05, 0.034, 0.024), vec3(0.05, 0.052, 0.062), up);
	// The rest of the room, in front of them: what the bake's big soft light does for walls.
	float front = clamp(dot(n, normalize(vec3(0.25, 0.45, 0.85))) * 0.6 + 0.4, 0.0, 1.0);
	light += k_lamps * vec3(0.29, 0.265, 0.245) * front * front;
	light += from_screen(0, n, k_laptop) + from_screen(1, n, k_board) + from_screen(2, n, k_dev);
	light += from_screen(3, n, k_night + k_dawn);
	light += (k_night * 0.018 + k_dawn * 0.05) + k_ambient;
	vec3 col = base * light + spec;
	// A thin cool edge lifts people off the dark wall behind them.
	float edge = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 3.0) * (0.35 + 0.65 * up);
	col += edge * rim * (k_lamps * vec3(0.10, 0.115, 0.15) + k_night * 0.05 + k_dawn * 0.08);
	ALBEDO = finish(col * bright);
}
