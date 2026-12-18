shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform sampler2D painted : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec4 tint : source_color = vec4(1.0);

void fragment() {
	vec4 ink = texture(painted, UV) * tint;
	ALPHA = ink.a;
	ALPHA_SCISSOR_THRESHOLD = 0.46;
	ALBEDO = ink.rgb;
	// 让脸和头发在背光处保留原画的色阶。
	EMISSION = ink.rgb * (OUTPUT_IS_SRGB ? vec3(0.47, 0.40, 0.45) : vec3(0.37, 0.29, 0.36));
	ROUGHNESS = 1.0;
}

void light() {
	float band = smoothstep(-0.12, 0.13, dot(NORMAL, LIGHT));
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float gain = LIGHT_IS_DIRECTIONAL ? 0.092 : 0.31;
	DIFFUSE_LIGHT += (ALBEDO * band + rim * 0.48) * LIGHT_COLOR * ATTENUATION * gain / PI;
}
