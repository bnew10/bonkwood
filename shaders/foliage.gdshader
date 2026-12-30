shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, shadows_disabled;
#include "common.gdshaderinc"
// Leaf cards. COLOR = tint + occlusion, UV2.x = how freely it moves.
uniform sampler2D leaves : source_color, filter_nearest_mipmap;
varying vec3 vn;
varying vec3 tone;      // everything slow-changing is worked out per leaf corner, not per pixel: leaves overlap a lot
varying float near;
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 w = wind(wp.xz);
	float f = sin(TIME * 2.6 + wp.x * 2.1 + wp.y * 1.7) * 0.5 + 0.5;
	vec3 push = vec3(0.32, -0.06, 0.18) * w.x * UV2.x + vec3(f, f * 0.5, -f) * 0.06 * UV2.x * (0.4 + w.x);
	VERTEX += (inverse(MODEL_MATRIX) * vec4(push, 0.0)).xyz;
	if (IN_SHADOW_PASS) VERTEX = vec3(0.0);      // the solid core inside each canopy casts the shadow; thousands of leaves need not
	vec3 vp = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	near = smoothstep(3.5 * near_fade, 8.0 * near_fade, -vp.z) * window(vp, VIEW_MATRIX);
	tone = to_linear(COLOR.rgb) * mix(vec3(1.0), patch_tone(wp.xz), 0.5) * cloud_shade(wp.xz);
	vn = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
}
void fragment() {
	vec4 t = texture(leaves, UV);
	if (t.a < 0.5 || near < bayer(FRAGCOORD.xy)) discard;
	NORMAL = unit(vn, VIEW);
	vec3 c = tone * mix(vec3(0.30, 0.46, 0.30), vec3(1.05, 1.0, 0.40), smoothstep(0.35, 0.65, t.r))      /* two flat tones */;
	ALBEDO = c * 0.66;
	EMISSION = c * vec3(0.16, 0.27, 0.12);      // a painted share, as in the grass, so the shaded side stays green
	BACKLIGHT = c * vec3(0.55, 0.6, 0.2);
	ROUGHNESS = 0.9; SPECULAR = 0.1; AO = clamp(COLOR.a, 0.0, 1.0); AO_LIGHT_AFFECT = 0.6;
}
