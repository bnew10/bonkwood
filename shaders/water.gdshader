shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
#include "common.gdshaderinc"
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
varying vec3 wp;
float ripple(vec2 p) { return texture(world_noise, p * 0.05 + TIME * vec2(0.012, 0.009)).b * 0.55 + texture(world_noise, p * 0.031 - TIME * vec2(0.010, 0.013)).r * 0.45; }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 q = floor(wp.xz * 9.0) / 9.0;
	float far = smoothstep(25.0, 110.0, -VERTEX.z);
	float r = ripple(q); float s = mix(2.2, 0.5, far);
	vec3 n = normalize(vec3((r - ripple(q + vec2(0.35, 0))) * s, 1.0, (r - ripple(q + vec2(0, 0.35))) * s));
	float dz = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, dz, 1.0);
	float depth = max(VERTEX.z - v.z / v.w, 0.0);
	vec2 suv = SCREEN_UV + n.xz * 0.03 * clamp(depth, 0.0, 1.0);
	vec3 below = textureLod(screen_tex, suv, 0.0).rgb;
	vec3 deep = vec3(0.004, 0.085, 0.20); vec3 shoal = vec3(0.015, 0.40, 0.46);
	float k = 1.0 - exp(-depth * 0.42);
	vec3 c = mix(below * vec3(0.62, 0.95, 0.96), mix(shoal, deep, smoothstep(0.25, 0.95, k)), clamp(k * 1.15, 0.0, 0.94));
	float band = sin(depth * 5.5 - TIME * 1.5 + r * 7.0);
	float foam = step(depth, 0.16 + r * 0.22) + step(depth, 1.3) * step(0.72, band * 0.5 + r * 0.75) ;
	float glint = step(0.70, r) * step(0.62, texture(world_noise, q * 0.35 + TIME * 0.02).b) * (1.0 - far);
	foam = clamp(foam, 0.0, 1.0);
	ALBEDO = mix(vec3(0.0), vec3(0.92, 0.98, 1.0), foam * 0.85);
	EMISSION = c * (1.0 - foam * 0.85) * (0.8 + r * 0.45) + vec3(1.0, 0.95, 0.8) * glint * 0.7;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = mix(0.16, 0.6, foam); SPECULAR = 0.35;
}
