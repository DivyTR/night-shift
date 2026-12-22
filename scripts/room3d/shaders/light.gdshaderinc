// The office's light, shared by the room and the people in it.
//
// The room's own light is baked in layers (lamps in colour, the rest one channel each), and
// `k_*` says how bright and what colour each layer is right now. The people are lit by the
// same sources, worked out per pixel, and cast soft shadows on the room (capsules).

const float DECODE = 1.6;  // As in tools/blender/lightbake.py.
const int LAMPS = 5;
const int PEOPLE = 2;

uniform vec3 k_lamps = vec3(1.0);
uniform vec3 k_laptop = vec3(0.0);
uniform vec3 k_board = vec3(0.0);
uniform vec3 k_dev = vec3(0.0);
uniform vec3 k_night = vec3(0.0);
uniform vec3 k_dawn = vec3(0.0);
uniform vec3 k_servers = vec3(0.0);
uniform vec3 k_ambient = vec3(0.01);
uniform vec4 lamp_pos[LAMPS];     // xyz, and strength in w
uniform vec4 lamp_col[LAMPS];
uniform vec4 people[PEOPLE];      // feet (xyz) and height in w; 0 = not here

// How much of the light from `l` gets past a standing person, for a point at `p`.
float person_shadow(vec3 p, vec3 l, vec4 who) {
	vec3 a = who.xyz + vec3(0.0, 0.12, 0.0);
	vec3 b = who.xyz + vec3(0.0, who.w - 0.14, 0.0);
	vec3 d = l - p;
	float len = length(d);
	d /= len;
	vec3 ba = b - a;
	vec3 oa = p - a;
	float oad = dot(oa, d);
	float dba = dot(d, ba);
	float bb = dot(ba, ba);
	float oab = dot(oa, ba);
	float den = max(bb - dba * dba, 1e-4);
	float t = clamp((dba * oab - oad * bb) / den, 0.001, len);
	float s = clamp((oab - oad * dba) / den, 0.0, 1.0);
	float gap = length((p + d * t) - (a + ba * s)) - 0.17;
	return smoothstep(0.0, 1.0, clamp(4.2 * gap / t + 0.5, 0.0, 1.0));
}

// Soft darkening of a surface close to a person.
float person_contact(vec3 p, vec3 n, vec4 who) {
	float o = 0.0;
	for (int i = 0; i < 3; i++) {
		float h = 0.1 + 0.42 * float(i);
		float r = i == 0 ? 0.2 : 0.24;
		vec3 d = who.xyz + vec3(0.0, min(h, who.w - 0.2), 0.0) - p;
		float q = dot(d, d);
		o += clamp(dot(n, d) / sqrt(q), 0.0, 1.0) * clamp(r * r / q, 0.0, 1.0) * 0.62;
	}
	return 1.0 - clamp(o, 0.0, 0.85);
}

// Light from the hanging lamps, as if nothing stood in the way: rgb, and how much of the
// lamps' light the people let through in w.
vec4 lamps_at(vec3 p, vec3 n) {
	vec3 sum = vec3(0.0);
	float open = 0.02;
	float got = 0.02;
	for (int i = 0; i < LAMPS; i++) {
		vec3 d = lamp_pos[i].xyz - p;
		float q = dot(d, d);
		float nl = clamp(dot(n, d) / sqrt(q), 0.0, 1.0);
		float down = smoothstep(-0.05, 0.35, d.y / sqrt(q));  // The shades point down.
		float e = lamp_pos[i].w * nl * down / (q + 0.25);
		float s = 1.0;
		for (int k = 0; k < PEOPLE; k++) {
			if (people[k].w > 0.0 && e > 0.002) {
				s *= person_shadow(p, lamp_pos[i].xyz, people[k]);
			}
		}
		sum += lamp_col[i].rgb * e * s;
		open += e;
		got += e * s;
	}
	return vec4(sum, got / open);
}
