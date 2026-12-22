shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, ambient_light_disabled, fog_disabled;
// Everything that stands still in the office: vertex colour times the baked light layers,
// plus people's shadows, highlights from the lamps and, on the floor, planks and reflections.

#include "light.gdshaderinc"
#include "film.gdshaderinc"

uniform sampler2D t_lamps : filter_linear, repeat_disable;
uniform sampler2D t_a : filter_linear, repeat_disable;  // laptop, wallboard, Dev's screen
uniform sampler2D t_b : filter_linear, repeat_disable;  // night, dawn, servers
uniform int surface = 0;  // 0 props and walls, 1 floor, 2 water bottle
uniform float tile_edge = -6.05;
uniform float back_z = -6.4;
uniform vec4 mirrors[4];      // Bright things on the back wall: x, y, half width, half height
uniform vec4 mirror_col[4];

varying vec3 wpos;
varying vec3 wnrm;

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

float soft_box(vec2 p, vec2 half_size, float blur) {
	vec2 d = smoothstep(half_size + blur, half_size - blur, abs(p));
	return d.x * d.y;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	float gloss = COLOR.a;
	float rough = 0.5;
	if (surface == 1) {
		if (wpos.z < back_z) {
			base = vec3(0.045, 0.055, 0.08);
			gloss = 0.35;
		} else if (wpos.x < tile_edge) {
			// Kitchen tiles, half a metre square.
			vec2 g = wpos.xz / 0.5;
			vec2 c = floor(g);
			vec2 f = abs(fract(g) - 0.5);
			float px = max(fwidth(g.x), fwidth(g.y));
			float grout = smoothstep(0.488 - px, 0.488 + px, max(f.x, f.y));
			float tone = mod(c.x + c.y, 2.0);
			base = mix(vec3(0.115, 0.14, 0.2), vec3(0.075, 0.092, 0.14), tone) * (0.92 + 0.16 * hash(c));
			base *= 0.93 + 0.12 * vnoise(wpos.xz * 9.0);
			base = mix(base, vec3(0.035, 0.04, 0.055), grout * 0.8);
			gloss = 0.55 * (1.0 - grout);
			rough = 0.35;
		} else {
			// Floorboards: staggered, each its own tone, with a little grain.
			float row = floor(wpos.z / 0.17);
			float shift = hash(vec2(row, 7.0)) * 2.2;
			vec2 g = vec2((wpos.x + shift) / 2.2, wpos.z / 0.17);
			vec2 c = floor(g);
			vec2 f = fract(g);
			float tone = hash(c + 3.1);
			vec2 w = fwidth(g);
			float seam = max(1.0 - smoothstep(0.0, 0.035 + w.y, min(f.y, 1.0 - f.y)),
					1.0 - smoothstep(0.0, 0.003 + w.x, min(f.x, 1.0 - f.x)));
			float grain = vnoise(vec2(wpos.x * 2.5 + tone * 40.0, wpos.z * 60.0));
			float grain2 = vnoise(vec2(wpos.x * 9.0 + tone * 90.0, wpos.z * 160.0));
			base = mix(vec3(0.165, 0.083, 0.042), vec3(0.245, 0.135, 0.072), tone);
			base *= 0.82 + 0.26 * grain + 0.12 * grain2;
			base = mix(base, base * 0.3, seam * 0.75);
			gloss = 0.5 * (1.0 - seam * 0.8);
			rough = 0.4 + 0.25 * grain;
		}
	} else {
		base *= 0.96 + 0.08 * vnoise(wpos.xy * 7.0 + wpos.zz * 5.0);
	}

	vec3 lamps = texture(t_lamps, UV).rgb;
	vec3 a = texture(t_a, UV).rgb;
	vec3 b = texture(t_b, UV).rgb;
	lamps *= lamps * DECODE;
	a *= a * DECODE;
	b *= b * DECODE;

	// The people in the room block the lamps, and darken what they stand on.
	float contact = 1.0;
	for (int k = 0; k < PEOPLE; k++) {
		if (people[k].w > 0.0) {
			contact *= person_contact(wpos, n, people[k]);
		}
	}
	float open = lamps_at(wpos, n).w;
	vec3 light = lamps * k_lamps * mix(1.0, open, 0.8);
	light += a.r * k_laptop + a.g * k_board + a.b * k_dev;
	light += b.r * k_night + b.g * k_dawn + b.b * k_servers;
	light = (light + k_ambient) * contact;
	vec3 col = base * light;

	// Highlights from the lamps on anything with a shine.
	vec3 v = normalize(CAMERA_POSITION_WORLD - wpos);
	vec3 r = reflect(-v, n);
	float fres = 0.04 + 0.5 * pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 4.0);
	if (gloss > 0.02) {
		float p = mix(12.0, 180.0, gloss * gloss);
		for (int i = 0; i < LAMPS; i++) {
			vec3 l = lamp_pos[i].xyz - wpos;
			float q = dot(l, l);
			vec3 h = normalize(l / sqrt(q) + v);
			float s = pow(clamp(dot(n, h), 0.0, 1.0), p) * (p + 8.0) * 0.012;
			col += lamp_col[i].rgb * lamp_pos[i].w * k_lamps * s * gloss * (surface == 1 ? 0.35 : 0.8) / (q + 0.5) * open;
		}
	}
	if (surface == 1 && r.z < -0.02) {
		// Polished floors pick up the window, the wallboard, the kitchen and the servers.
		float t = (back_z - wpos.z) / r.z;
		vec2 hit = (wpos + r * t).xy;
		hit.x += (vnoise(wpos.xz * 22.0) - 0.5) * 0.12 * rough * t;
		float blur = 0.06 + rough * 0.26 * t;
		vec3 mir = vec3(0.0);
		for (int i = 0; i < 4; i++) {
			mir += mirror_col[i].rgb * soft_box(hit - mirrors[i].xy, mirrors[i].zw, blur);
		}
		col += mir * fres * gloss * 1.5 * contact;
	}
	if (surface == 2) {
		float rim = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 2.0);
		col = mix(vec3(0.05, 0.14, 0.24), vec3(0.45, 0.7, 0.95), rim) * (light + 0.02) * 1.6;
	}
	ALBEDO = finish(col);
}
