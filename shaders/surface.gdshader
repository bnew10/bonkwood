shader_type spatial;
render_mode diffuse_lambert_wrap, specular_schlick_ggx;
#include "common.gdshaderinc"
// Every prop and creature. COLOR = tint + baked occlusion, UV2 = (material layer, texture density; 0 = use UV).
uniform sampler2DArray mats : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform float fade_near = 1.0;
uniform float fade_far = 2.6;
uniform float bump = 0.55;
uniform float shine = 0.25;
instance uniform float flash = 0.0;
instance uniform float ghost = 0.0;
varying vec3 lp;
varying vec3 ln;
varying flat vec2 mat_id;
void vertex() { lp = VERTEX; ln = NORMAL; mat_id = UV2; }
void fragment() {
	float keep = smoothstep(fade_near * near_fade, fade_far * near_fade, -VERTEX.z) * (1.0 - ghost * 0.72);
	// a tree nearer than the hero gets out of the way whole: first its solid heart, then trunk and leaves together
	if (mat_id.x > 17.5) keep = IN_SHADOW_PASS ? 1.0 : (mat_id.x > 18.5 ? smoothstep(3.5 * near_fade, 7.5 * near_fade, -VERTEX.z) : smoothstep(6.0 * near_fade, 9.5 * near_fade, -VERTEX.z)) * window(VERTEX, VIEW_MATRIX);
	if (keep < 0.99 && keep < bayer(FRAGCOORD.xy)) discard;
	vec2 uv = UV; vec3 U = vec3(0.0); vec3 V = vec3(0.0); vec3 n = unit(ln, vec3(0.0, 1.0, 0.0));
	if (mat_id.y > 0.0) {
		vec3 a = abs(n);
		if (a.y > a.x && a.y > a.z) { uv = lp.xz; U = vec3(1, 0, 0); V = vec3(0, 0, 1); }
		else if (a.x > a.z) { uv = vec2(lp.z, -lp.y); U = vec3(0, 0, 1); V = vec3(0, -1, 0); }
		else { uv = vec2(lp.x, -lp.y); U = vec3(1, 0, 0); V = vec3(0, -1, 0); }
		uv *= mat_id.y;
	}
	float kind = floor(mat_id.x + 0.5);
	float layer = kind > 18.5 ? 7.0 : (kind > 14.5 ? 6.0 : kind);
	vec4 t = texture(mats, vec3(uv, layer));
	float e = 1.0 / 64.0;
	vec2 g = vec2(texture(mats, vec3(uv + vec2(e, 0), layer)).a, texture(mats, vec3(uv + vec2(0, e), layer)).a) - t.a;
	if (mat_id.y > 0.0) NORMAL = unit((VIEW_MATRIX * MODEL_MATRIX * vec4(n - (U * g.x + V * g.y) * bump, 0.0)).xyz, VIEW);
	else NORMAL = unit(NORMAL - (TANGENT * g.x + BINORMAL * g.y) * bump, VIEW);
	vec3 c = to_linear(COLOR.rgb) * t.rgb * 1.12;
	ALBEDO = mix(c, vec3(1.0), flash);
	EMISSION = vec3(1.0, 0.93, 0.8) * flash * 0.7;
	ROUGHNESS = 0.82 - shine * 0.5;
	SPECULAR = 0.2 + shine * 0.4;
	RIM = 0.45; RIM_TINT = 0.55;
	if (kind == 15.0) { EMISSION += c * 3.2; }                                   // lit windows, embers
	if (kind == 16.0) { ROUGHNESS = 0.12; SPECULAR = 0.8; EMISSION += c * 0.45; RIM = 0.9; }   // gems
	if (kind == 17.0) { ROUGHNESS = 0.32; METALLIC = 0.55; SPECULAR = 0.6; }                    // metal
	AO = clamp(COLOR.a, 0.0, 1.0); AO_LIGHT_AFFECT = 0.45;
}
