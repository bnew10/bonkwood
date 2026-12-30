shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
global uniform sampler2D world_noise : repeat_enable, filter_linear_mipmap;
instance uniform vec4 tint : source_color = vec4(1.0, 0.5, 0.15, 1.0);
instance uniform float up = 1.0;      // -1: a jet, burning downwards
varying float off;
void vertex() {
	off = fract(MODEL_MATRIX[3].x * 0.37 + MODEL_MATRIX[3].z * 0.71);
	vec3 r = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	float s = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(r * s, 0.0), vec4(0.0, s * up, 0.0, 0.0), vec4(cross(r, vec3(0, 1, 0)) * s, 0.0), MODEL_MATRIX[3]);
}
void fragment() {
	vec2 u = floor(UV * vec2(20.0, 30.0)) / vec2(20.0, 30.0);
	float y = 1.0 - u.y;
	float n = texture(world_noise, vec2(u.x * 0.35 + off, u.y * 0.3 + TIME * 0.75 + off)).r;
	float x = (u.x - 0.5) * 2.0 + (n - 0.5) * y * 1.3;
	float body = 1.0 - abs(x) / mix(0.75, 0.12, pow(clamp(y, 0.0001, 1.0), 0.8));
	float f = body * 1.1 + (n - 0.5) * 1.1 - y * 0.55 - step(y, 0.06) * 0.4;
	float a = step(0.12, f);
	vec3 c = mix(tint.rgb * vec3(0.9, 0.45, 0.35), tint.rgb, step(0.3, f));
	c = mix(c, up < 0.0 ? mix(tint.rgb, vec3(1.0), 0.45) : vec3(1.0, 0.82, 0.4), step(0.55, f)); c = mix(c, vec3(1.0, 0.97, 0.8), step(0.8, f));
	ALBEDO = c * 1.25; ALPHA = a * 0.95;
}
