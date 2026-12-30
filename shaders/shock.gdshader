shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
global uniform sampler2D world_noise : repeat_enable, filter_linear_mipmap;
// A rolling wall of energy: UV.x around the ring, UV.y up from the ground.
instance uniform vec4 tint : source_color = vec4(1.0, 0.5, 0.15, 1.0);
instance uniform float fade = 1.0;
void fragment() {
	vec2 u = vec2(floor(UV.x * 220.0) / 220.0, floor(UV.y * 12.0) / 12.0);
	float n = texture(world_noise, vec2(u.x * 5.0, u.y * 0.25 - TIME * 1.1)).r;
	float a = step(u.y, 0.12 + n * 0.85 * fade);
	float hot = step(u.y, 0.05 + n * 0.35);
	ALBEDO = mix(tint.rgb, vec3(1.0, 0.95, 0.8), hot * 0.8) * 1.8;
	ALPHA = a * (1.0 - u.y * 0.7) * smoothstep(0.0, 0.25, fade);
}
