shader_type spatial;
render_mode specular_schlick_ggx;
instance uniform vec4 tint : source_color = vec4(0.4, 0.3, 0.9, 1.0);
void fragment() {
	float f = pow(max(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 0.0001), 2.0);
	ALBEDO = tint.rgb * 0.6; EMISSION = tint.rgb * (0.55 + f * 1.6 + 0.2 * sin(TIME * 2.5)); ROUGHNESS = 0.08; SPECULAR = 0.9;
}
