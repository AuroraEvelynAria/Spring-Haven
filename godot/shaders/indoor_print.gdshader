shader_type spatial;
render_mode specular_disabled;
instance uniform float wall_opacity = 1.0;

// 书里的河与桥，印在床头的木版画上。
void fragment() {
	vec2 p = vec2(UV.x, 1.0 - UV.y);
	vec3 ink = mix(vec3(1.0, 0.79, 0.56), vec3(0.82, 0.45, 0.47), p.y);
	if (length((p - vec2(0.71, 0.69)) * vec2(1.37, 1.0)) < 0.15) ink = vec3(1.0, 0.93, 0.72);
	if (p.y < 0.56 + 0.095 * cos(8.0 * p.x) + 0.033 * sin(19.0 * p.x)) ink = vec3(0.50, 0.56, 0.56);
	if (p.y < 0.42 + 0.09 * sin(6.0 * p.x + 2.0)) ink = vec3(0.17, 0.38, 0.41);
	if (p.y < 0.30) {
		ink = vec3(0.39, 0.65, 0.67);
		if (abs(p.x - 0.71 + 0.041 * sin(p.y * 141.0)) < 0.065 + 0.06 * sin(p.y * 62.0)) {
			ink = vec3(0.96, 0.83, 0.61);
		}
	}
	float arc = length(vec2((fract(p.x * 4.0) - 0.5) * 0.34, (p.y - 0.237) * 0.8));
	if (p.y > 0.24 && p.y < 0.45 && arc > 0.147) ink = vec3(0.12, 0.21, 0.33);
	if (p.y > 0.461 && p.y < 0.521 && p.x > 0.15 && p.x < 0.45) {
		ink = p.y > 0.476 && p.y < 0.504 && fract(p.x * 31.0) < 0.7 ?
			vec3(1.0, 0.85, 0.53) : vec3(0.66, 0.23, 0.16);
	}
	if (abs(p.y - 0.45) < 0.009) ink = vec3(0.12, 0.21, 0.33);
	if (abs(p.x - 0.5) > 0.44 || abs(p.y - 0.5) > 0.425) ink = vec3(0.96, 0.91, 0.8);
	ALBEDO = OUTPUT_IS_SRGB ? ink : pow(ink, vec3(2.2));
	ROUGHNESS = 1.0;
	ALPHA = PROJECTION_MATRIX[3][3] > 0.5 ? wall_opacity : 1.0;
}
