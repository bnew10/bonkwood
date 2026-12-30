shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
global uniform sampler2D world_noise : repeat_enable, filter_linear_mipmap;
// UV.x runs along the swing, UV.y from hilt to edge. go: how far the blade has travelled, 0..1.6.
uniform float go = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.45, 1.0);
void fragment() {
	vec2 u = vec2(floor(UV.x * 70.0) / 70.0, floor(UV.y * 14.0) / 14.0);
	float behind = go - u.x;
	float tail = smoothstep(0.75, 0.0, behind) * step(0.0, behind);
	float n = texture(world_noise, vec2(u.x * 0.25 - go * 0.3, u.y * 0.9)).r;
	float a = tail * smoothstep(0.0, 0.9, u.y) * smoothstep(0.15, 0.6, n + tail * 0.55);
	a *= 1.0 - smoothstep(1.0, 1.6, go);
	a = floor(a * 6.0 + 0.5) / 6.0;
	float hot = step(0.86, u.y) * tail;
	ALBEDO = mix(tint.rgb * tint.rgb, vec3(1.0), max(hot * 0.55, tail * tail * 0.18)) * (1.5 + hot * 1.6);
	ALPHA = a;
}
