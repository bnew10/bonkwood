shader_type spatial;
render_mode diffuse_lambert_wrap;
#include "common.gdshaderinc"
// COLOR = grass, forest, dirt, sand; UV2 = rock, ash. Heights decide who wins at a seam, so edges are ragged, not faded.
uniform sampler2DArray mats : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
varying vec3 wp;
varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = NORMAL; }
void fragment() {
	vec3 n = normalize(wn);
	float slope = 1.0 - smoothstep(0.66, 0.78, n.y + (texture(world_noise, wp.xz * 0.11).r - 0.5) * 0.12);
	vec2 uv = wp.xz * 0.36;
	vec2 dx = dFdx(uv); vec2 dy = dFdy(uv);
	float w[6] = {COLOR.r, COLOR.g, COLOR.b, COLOR.a, UV2.x, UV2.y};
	float edge = (texture(world_noise, wp.xz * 0.09).b - 0.5) * 0.7;
	vec4 best = vec4(0.0); float top = -1.0; float layer = 0.0;
	vec3 sum = vec3(0.0); float tot = 0.0;
	for (int i = 0; i < 6; i++) {
		if (w[i] < 0.02) continue;
		vec4 t = textureGrad(mats, vec3(uv, float(i)), dx, dy);
		float s = w[i] * 1.6 + t.a * 0.6 + (i == 2 || i == 3 ? edge : 0.0);
		if (s > top) { top = s; best = t; layer = float(i); }
	}
	vec3 c = best.rgb;
	float e = 1.0 / 64.0;
	vec2 g = vec2(textureGrad(mats, vec3(uv + vec2(e, 0), layer), dx, dy).a, textureGrad(mats, vec3(uv + vec2(0, e), layer), dx, dy).a) - best.a;
	vec3 nn = normalize(n - vec3(g.x, 0.0, g.y) * 0.5);
	if (slope > 0.02) {
		vec2 cu = (abs(n.x) > abs(n.z) ? vec2(wp.z, -wp.y) : vec2(wp.x, -wp.y)) * 0.36;
		vec4 k = texture(mats, vec3(cu, 13.0));
		vec3 kc = k.rgb * mix(vec3(0.42, 0.33, 0.30), vec3(0.20, 0.15, 0.32), clamp(UV2.y, 0.0, 1.0));
		kc = mix(kc, k.rgb * vec3(0.55, 0.27, 0.16), clamp(UV2.x, 0.0, 1.0));
		if (slope > 0.75 - k.a * 0.7) { c = kc; nn = normalize(n + vec3(0.0, k.a - 0.4, 0.0) * 0.5); }
	}
	// under grass the ground is nearly flat colour, the same as the blades: a calm base coat for them to sit on
	float turf = (1.0 - step(1.5, layer)) * (1.0 - step(0.02, slope)) * outdoors;
	vec3 base = mix(pow(vec3(0.47, 0.71, 0.27), vec3(2.2)), pow(vec3(0.353, 0.627, 0.353), vec3(2.2)), step(0.5, layer)) * vec3(0.56, 0.50, 0.25);
	c = mix(c, base * (0.8 + best.a * 0.4), turf * 0.85);
	float macro = texture(world_noise, wp.xz * 0.013).r;
	c *= mix(vec3(0.86, 0.89, 0.97), vec3(1.10, 1.06, 0.95), macro);
	c *= mix(vec3(1.0), patch_tone(wp.xz), clamp(COLOR.r + COLOR.g, 0.0, 1.0) * 0.9 + 0.1);
	float wet = smoothstep(0.75, 0.1, wp.y) * outdoors;
	c *= mix(1.0, 0.55, wet);
	if (layer == 2.0) c = mix(c, vec3(dot(c, vec3(0.33))), 0.28) * 0.86;      // paths stay quieter than what walks on them
	c *= mix(0.80, 0.48, turf);
	ALBEDO = c * cloud_shade(wp.xz);
	EMISSION = ALBEDO * SHADE * turf;
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	ROUGHNESS = mix(0.93, 0.45, wet); SPECULAR = 0.2;
}
