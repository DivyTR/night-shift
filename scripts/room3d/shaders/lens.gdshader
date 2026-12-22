shader_type canvas_item;
// The last touch on the 3D picture: darker corners, a breath of film grain, and a dimmer
// for dialogue and pausing.

uniform float vignette = 0.42;
uniform float grain = 0.018;

void fragment() {
	vec3 c = texture(TEXTURE, UV).rgb;
	vec2 d = UV - 0.5;
	float v = smoothstep(0.2, 0.95, dot(d, d) * 2.0);
	c *= 1.0 - v * vignette;
	float n = fract(sin(dot(floor(FRAGCOORD.xy) + fract(TIME) * 61.0, vec2(12.9898, 78.233))) * 43758.5453);
	c += (n - 0.5) * grain;
	COLOR = vec4(c, 1.0) * COLOR.a;
	COLOR.a = COLOR.a;
}
