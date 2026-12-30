shader_type canvas_item;
// Kuwahara: each pixel takes the average of whichever neighbouring quarter is calmest. Texture noise melts into dabs, outlines stay crisp.
uniform float amount : hint_range(0.0, 1.0) = 0.8;
void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec3 sum[4]; vec3 sq[4];
	for (int q = 0; q < 4; q++) { sum[q] = vec3(0.0); sq[q] = vec3(0.0); }
	for (int y = -2; y <= 2; y++) for (int x = -2; x <= 2; x++) {
		vec3 c = textureLod(TEXTURE, UV + vec2(float(x), float(y)) * px, 0.0).rgb;
		vec3 cc = c * c;
		if (x <= 0 && y <= 0) { sum[0] += c; sq[0] += cc; }
		if (x >= 0 && y <= 0) { sum[1] += c; sq[1] += cc; }
		if (x <= 0 && y >= 0) { sum[2] += c; sq[2] += cc; }
		if (x >= 0 && y >= 0) { sum[3] += c; sq[3] += cc; }
	}
	vec3 best = vec3(0.0); float low = 1e9;
	for (int q = 0; q < 4; q++) {
		vec3 m = sum[q] / 9.0;
		float v = dot(max(sq[q] / 9.0 - m * m, vec3(0.0)), vec3(1.0));
		if (v < low) { low = v; best = m; }
	}
	COLOR = vec4(mix(textureLod(TEXTURE, UV, 0.0).rgb, best, amount), 1.0);
}
