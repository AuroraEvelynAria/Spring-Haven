shader_type canvas_item;
render_mode unshaded;

// Applied once to the binding and the ink drawn on it. The live window,
// controls and turning leaf are separate canvas items.
uniform int palette = 1;

void fragment() {
	if (palette != 0) {
		vec3 ink = COLOR.rgb;
		float value = dot(ink, vec3(0.299, 0.587, 0.114));
		float paper = smoothstep(0.72, 0.94, value);
		float shadow = 1.0 - smoothstep(0.20, 0.76, value);
		if (palette == 1) {
			// Pale ivory in the highlights, cool reflected light in the grain.
			ink = mix(vec3(value), ink, 0.52 - 0.17 * paper);
			ink += vec3(0.008, 0.018, 0.031) * shadow;
			ink += vec3(0.018, 0.016, 0.010) * paper;
		} else {
			// Warm, faded paper and softer blacks.
			ink = mix(vec3(value), ink, 0.35);
			ink = ink * vec3(0.96, 0.925, 0.865) + vec3(0.064, 0.055, 0.047);
		}
		COLOR.rgb = clamp(ink, vec3(0.0), vec3(1.0));
	}
}
