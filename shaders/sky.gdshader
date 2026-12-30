shader_type sky;
render_mode use_half_res_pass;
uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform vec3 zenith : source_color = vec3(0.10, 0.34, 0.74);
uniform vec3 mid : source_color = vec3(0.36, 0.66, 0.93);
uniform vec3 horizon : source_color = vec3(0.98, 0.89, 0.60);
float puff(vec2 p) {
	return texture(noise_tex, p).g * 0.55 + texture(noise_tex, p * 2.3 + 0.3).r * 0.30 + texture(noise_tex, p * 5.1).b * 0.15;
}
void sky() {
	float y = max(EYEDIR.y, 0.0);
	vec3 c = mix(horizon, mid, smoothstep(0.0, 0.2, y)); c = mix(c, zenith, smoothstep(0.12, 0.75, y));
	float s = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
	c += vec3(1.0, 0.72, 0.36) * (pow(s, 7.0) * 0.26 + pow(s, 60.0) * 0.4);
	if (!AT_CUBEMAP_PASS) c = mix(c, vec3(7.0, 5.6, 3.6), smoothstep(0.9991, 0.9995, s));
	// two worlds hanging in the daylight: a ringed giant and a small moon
	if (!AT_CUBEMAP_PASS) {
		vec3 gd = normalize(vec3(0.36, 0.085, -0.93)); vec3 gx = normalize(cross(gd, vec3(0.25, 1.0, 0.0))); vec3 gy = cross(gx, gd);
		vec2 q = vec2(dot(EYEDIR, gx), dot(EYEDIR, gy)) / 0.13; float r = length(q);
		if (dot(EYEDIR, gd) > 0.0) {
			vec3 n = vec3(q, sqrt(max(0.0, 1.0 - r * r)));
			float lit = smoothstep(-0.25, 0.8, dot(n, normalize(vec3(-0.55, 0.35, 0.6))));
			float bands = floor(texture(noise_tex, vec2(q.x * 0.03, q.y * 0.5 + 0.2)).r * 5.0) / 5.0;
			vec3 g = mix(vec3(0.42, 0.34, 0.62), vec3(0.86, 0.56, 0.6), bands);
			float ring_r = length(vec2(q.x, q.y * 4.2)); float ring = smoothstep(1.32, 1.36, ring_r) * smoothstep(2.05, 2.0, ring_r) * (0.55 + 0.45 * step(0.5, fract(ring_r * 4.0)));
			c = mix(c, vec3(1.0, 0.9, 0.78), ring * 0.55 * step(0.0, q.y) * step(1.0, r));
			c = mix(c, mix(c * 0.92, g, lit), smoothstep(1.0, 0.985, r) * 0.85);
			c = mix(c, vec3(1.0, 0.9, 0.78), ring * 0.6 * step(q.y, 0.0));
		}
		vec3 md = normalize(vec3(-0.34, 0.17, -0.92)); float mr = length(cross(EYEDIR, md)) / 0.045;
		if (dot(EYEDIR, md) > 0.0) c = mix(c, vec3(0.93, 0.95, 1.0) * (0.82 + 0.18 * texture(noise_tex, EYEDIR.xy * 1.7).r), smoothstep(1.0, 0.95, mr) * 0.7 * smoothstep(-0.9, 0.4, dot(normalize(EYEDIR - md + vec3(0.0001)), normalize(vec3(-0.6, 0.6, 0.3)))));
	}
	if (EYEDIR.y > 0.01) {
		vec2 p = EYEDIR.xz / (EYEDIR.y + 0.16) * 0.075 + TIME * vec2(0.0011, 0.0004);
		float d = puff(p); float lit = puff(p + LIGHT0_DIRECTION.xz * 0.022);
		float a = smoothstep(0.50, 0.60, d) * smoothstep(0.01, 0.13, EYEDIR.y);
		float shade = clamp((d - lit) * 5.0 + 0.58, 0.0, 1.0);
		shade = mix(shade, floor(shade * 4.0 + 0.5) / 4.0, 0.7);
		vec3 cc = mix(vec3(0.55, 0.60, 0.82), vec3(1.12, 1.04, 0.95), shade) + vec3(1.0, 0.7, 0.4) * pow(s, 10.0) * 0.4;
		c = mix(c, cc, a * 0.95);
	}
	COLOR = c;
}
