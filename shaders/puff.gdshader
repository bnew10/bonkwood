shader_type spatial;
render_mode diffuse_lambert_wrap, shadows_disabled;
global uniform sampler2D world_noise : repeat_enable, filter_linear_mipmap;
varying float age;
varying vec3 p;
varying flat float id;
void vertex() { age = INSTANCE_CUSTOM.x; id = float(INSTANCE_ID) * 0.137; p = VERTEX; }
void fragment() {
	float n = texture(world_noise, floor((p.xy + p.zz * 0.5) * 9.0) / 9.0 * 0.45 + id).r;
	if (n < age * 1.05 - 0.12) discard;
	ALBEDO = pow(max(COLOR.rgb, vec3(0.0001)), vec3(2.2)); EMISSION = ALBEDO * 0.22; ROUGHNESS = 1.0; SPECULAR = 0.0;
}
