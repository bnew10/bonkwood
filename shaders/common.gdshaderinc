global uniform float near_fade;
global uniform sampler2D world_noise : repeat_enable, filter_linear_mipmap;
global uniform vec3 player_pos;
global uniform float outdoors;

// Drifting cloud shadows shared by ground, grass and trees so they move as one.
float cloud_shade(vec2 xz) {
	float n = texture(world_noise, xz * 0.0045 + TIME * vec2(0.0035, 0.0018)).g;
	return mix(1.0, mix(0.44, 1.0, smoothstep(0.40, 0.64, n)), outdoors);
}
// The island's colour map: big soft patches of warm, fresh and cool that ground and grass share, so a view is composed before any light falls on it.
vec3 patch_tone(vec2 xz) {
	vec4 a = texture(world_noise, xz * 0.0085 + 0.37);
	float warm = smoothstep(0.46, 0.66, a.r);
	float cool = smoothstep(0.50, 0.68, a.b);
	vec3 t = mix(vec3(1.0), vec3(1.55, 1.16, 0.42), warm);
	t = mix(t, vec3(0.55, 0.84, 0.66), cool * (1.0 - warm));
	return mix(vec3(1.0), t, outdoors);
}
// Grass is a painting first: this much shows with no light on it. Shade stays deep green instead of going grey or blue.
const vec3 SHADE = vec3(0.27, 0.36, 0.20);
// Gusts rolling over the island: x = push, y = flutter.
vec2 wind(vec2 xz) {
	float gust = texture(world_noise, xz * 0.012 - TIME * vec2(0.055, 0.03)).r;
	float flutter = sin(TIME * 3.1 + xz.x * 1.7 + xz.y * 1.3) * 0.5 + sin(TIME * 5.3 + xz.x * 3.1) * 0.25;
	return vec2(smoothstep(0.3, 0.95, gust), flutter);
}
// Trees standing between the lens and the hero open a soft window around the hero. v = view-space point.
float window(vec3 v, mat4 view) {
	vec3 h = (view * vec4(player_pos + vec3(0.0, 1.1, 0.0), 1.0)).xyz;
	h.z = min(h.z, -0.5);      // looking through the hero's own eyes, there is nothing to divide by
	float in_front = smoothstep(0.1, 0.45, v.z - h.z);
	float off = length((v.xy / -v.z - h.xy / -h.z) * vec2(1.0, 0.75));
	return mix(1.0, smoothstep(0.10, 0.24, off), in_front);
}
float bayer(vec2 p) {
	ivec2 i = ivec2(p) % 4;
	int m[16] = {0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5};
	return (float(m[i.y * 4 + i.x]) + 0.5) / 16.0;
}
// Anti-aliasing can extrapolate a dark colour below zero, and pow() of that is NaN on some GPUs: one bad pixel blooms into a white blob.
vec3 to_linear(vec3 c) { return pow(max(c, vec3(0.0001)), vec3(2.2)); }
// normalize() of a zero vector is NaN too.
vec3 unit(vec3 v, vec3 fallback) { float l = dot(v, v); return l > 1e-8 ? v * inversesqrt(l) : fallback; }
