// From light to screen. The Compatibility renderer takes a shader's colour as display
// values, runs an approximate sRGB round trip on it and loses everything below about 4%
// grey, which is most of a dark room. So the film curve is done here, and `show` undoes
// what the renderer is about to do. The environment must keep a linear tonemap, exposure 1.

uniform float exposure = 1.0;

vec3 show(vec3 y) {
	vec3 l = pow((clamp(y, 0.0, 1.0) + 0.055) / 1.055, vec3(2.4));
	vec3 c = sqrt(l / 0.75 + 0.0001);
	for (int i = 0; i < 3; i++) {
		vec3 f = c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878) - l;
		c -= f / max(c * (c * 0.915918033 + 1.364342222) + 0.012522878, vec3(0.001));
	}
	return max(c, vec3(0.0));
}

// A soft film curve with its gamma built in; bright colours drift towards white.
vec3 film(vec3 x) {
	x = max(x * exposure, vec3(0.0));
	float l = dot(x, vec3(0.3, 0.55, 0.15));
	x = mix(x, vec3(l), 0.35 * smoothstep(0.4, 3.0, l));
	return x / (x + 0.155) * 1.019;
}

vec3 finish(vec3 light) {
	return show(film(light));
}
