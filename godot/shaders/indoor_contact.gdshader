shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;

uniform float strength = 0.46;

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	// 圆角方形半影，跟随家具占地旋转。
	float r = length(max(p - 0.28, vec2(0.0)));
	ALBEDO = vec3(0.045, 0.019, 0.057);
	ALPHA = strength * (1.0 - smoothstep(0.0, 0.72, r));
}
