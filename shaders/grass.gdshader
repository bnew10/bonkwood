shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, shadows_disabled;
render_mode depth_draw_opaque;
#include "common.gdshaderinc"
// One tuft per instance, COLOR = ground tint, UV.y = height up the blade.
varying float up;
varying vec3 tint;
varying vec3 vn;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = UV.y * UV.y;
	vec2 w = wind(o.xz);
	wp.xz += vec2(0.55, 0.3) * (w.x * 0.75 + w.y * 0.16) * h * 0.8;
	wp.y -= w.x * h * 0.16;
	vec2 away = o.xz - player_pos.xz;
	float d = length(away);
	float press = smoothstep(1.25, 0.2, d) * step(abs(o.y - player_pos.y), 1.2);
	wp.xz += away / max(d, 0.05) * press * 0.55 * UV.y;
	wp.y -= press * 0.3 * UV.y;
	float far = 1.0 - smoothstep(28.0, 38.0, distance(o, CAMERA_POSITION_WORLD));
	wp.y = mix(o.y - 0.1, wp.y, far);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
	vn = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	up = UV.y;
	tint = to_linear(COLOR.rgb) * patch_tone(o.xz) * cloud_shade(o.xz);
	tint = mix(tint, tint * vec3(1.55, 1.45, 1.05), w.x * UV.y);      // the gust you see roll past is a colour, not only a lean
}
void fragment() {
	NORMAL = normalize(vn);
	// mostly painted, partly lit: the painted share keeps its colour in shade, the lit share still takes the trees' shadows
	vec3 c = tint * mix(vec3(0.40, 0.42, 0.22), vec3(0.98, 0.78, 0.30), up);      // starts at the ground's own colour, so blades grow out of it
	ALBEDO = c * 0.36;
	EMISSION = c * SHADE;
	BACKLIGHT = c * up * vec3(0.30, 0.28, 0.05);
	ROUGHNESS = 0.95; SPECULAR = 0.08;
}
