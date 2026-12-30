shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
global uniform sampler2D world_noise : repeat_enable, filter_linear_mipmap;
instance uniform vec4 tint : source_color = vec4(0.4, 0.85, 1.0, 1.0);
void fragment() {
	vec2 u = vec2(floor(UV.x * 64.0) / 64.0, floor(UV.y * 40.0) / 40.0);
	float n = texture(world_noise, vec2(u.x * 2.0, u.y * 0.12 + TIME * 0.16)).r;
	ALBEDO = tint.rgb * 1.5; ALPHA = smoothstep(0.35, 0.75, n) * pow(clamp(1.0 - UV.y, 0.0001, 1.0), 1.7) * 0.8 + pow(clamp(1.0 - UV.y, 0.0001, 1.0), 14.0);
}
