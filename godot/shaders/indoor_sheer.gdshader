shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
instance uniform float wall_opacity = 1.0;
uniform float evening = 0.0;
uniform float blue_hour = 0.0;

void vertex() {
	float u = UV.x;
	float v = UV.y;
	float tie = exp(-pow(abs(v - 0.62) * 6.0, 2.0));
	float ripple = cos(u * 26.0 + v * 1.3);
	float breeze = sin(TIME * 1.45 + v * 7.0 + MODEL_MATRIX[3].x) * v;
	VERTEX.x = (u - 0.5) * (0.41 - tie * 0.29 + 0.05 * v) + breeze * 0.028;
	VERTEX.y += 0.018 * ripple * v;
	VERTEX.z += ripple * 0.042 * (1.0 - tie * 0.58) + 0.048 * breeze;
}

void fragment() {
	float fold = cos(UV.x * 26.0 + UV.y * 1.3);
	vec3 lit = mix(vec3(1.0, 0.96, 0.89), vec3(1.0, 0.79, 0.57), evening);
	vec3 dim = mix(vec3(0.69, 0.71, 0.79), vec3(0.82, 0.46, 0.48), evening);
	vec3 col = mix(dim, lit, 0.56 + 0.44 * fold);
	col = mix(col, vec3(0.47, 0.42, 0.62) * (0.85 + fold * 0.14), blue_hour);
	bool hem = UV.y > 0.973 || UV.y < 0.038 || abs(UV.y - 0.62) < 0.014;
	if (abs(UV.y - 0.62) < 0.014) col *= vec3(0.84, 0.66, 0.43);
	ALBEDO = OUTPUT_IS_SRGB ? col : pow(col, vec3(2.2));
	ALPHA = hem ? 0.94 : 0.66 - fold * 0.16;
	if (PROJECTION_MATRIX[3][3] > 0.5) ALPHA *= wall_opacity;
}
