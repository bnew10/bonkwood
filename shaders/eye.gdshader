shader_type spatial;
render_mode specular_schlick_ggx;
// Painted on a ball facing +Z: iris, pupil, two catchlights, blinking lids.
instance uniform vec4 iris : source_color = vec4(0.25, 0.16, 0.12, 1.0);
instance uniform vec4 lid : source_color = vec4(0.5, 0.5, 0.5, 1.0);
instance uniform float seed = 0.0;
instance uniform float mood = 0.0;      // 0 open, 1 angry
instance uniform float side = 1.0;
instance uniform float flash = 0.0;
instance uniform float ghost = 0.0;
varying vec3 p;
void vertex() { p = normalize(VERTEX); }
void fragment() {
	if (ghost > 0.0 && 1.0 - ghost * 0.72 < fract(52.98 * fract(dot(floor(FRAGCOORD.xy), vec2(0.0671, 0.00584))))) discard;
	float t = TIME * 0.31 + seed * 7.0;
	float blink = smoothstep(0.955, 0.975, fract(t)) * (1.0 - smoothstep(0.985, 1.0, fract(t)));
	vec2 look = vec2(sin(floor(t * 2.3) * 2.4 + seed * 9.0), 0.0) * 0.10 * (1.0 - mood);
	vec2 q = p.xy - look - vec2(-side * 0.12, -0.02);
	float r = length(q);
	vec3 c = vec3(0.96, 0.95, 0.93) * mix(0.72, 1.0, smoothstep(0.75, -0.2, p.y));
	vec3 ic = iris.rgb * mix(1.7, 0.7, smoothstep(-0.5, 0.4, q.y));
	c = mix(c, ic * 0.35, step(r, 0.66)); c = mix(c, ic, step(r, 0.58)); c = mix(c, vec3(0.012, 0.01, 0.02), step(r, 0.37));
	float hi = max(step(length(q - vec2(-0.2, 0.26)), 0.17), step(length(q - vec2(0.2, -0.2)), 0.08));
	if (p.z < 0.0) { c = lid.rgb; hi = 0.0; }
	float top = mix(0.93 - mood * 0.5 + side * p.x * mood * 0.85, -0.55, blink);
	float bot = mix(-0.9 + mood * 0.25, -0.5, blink);
	if (p.y > top || p.y < bot) { c = lid.rgb * (p.y > top && p.y < top + 0.09 ? 0.45 : 1.0); hi = 0.0; }
	ALBEDO = mix(mix(c, vec3(1.0), hi), vec3(1.0), flash); EMISSION = vec3(hi * 0.9 + flash); ROUGHNESS = 0.22; SPECULAR = 0.5;
}
