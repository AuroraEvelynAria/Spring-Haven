shader_type spatial;
render_mode specular_disabled, depth_draw_never;

// 仅用于俯视过渡。与 home_surface 的纯色墙面、木饰和小灯使用一致的光照。
uniform vec4 tint : source_color = vec4(1.0);
uniform bool glowing = false;
uniform float wall_opacity : hint_range(0.0, 1.0) = 1.0;
varying float world_y;

void vertex() {
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	ALBEDO = tint.rgb * mix(0.67, 1.0, smoothstep(0.0, 0.55, world_y));
	if (glowing) EMISSION = vec3(1.0, 0.52, 0.14) * 1.35;
	ROUGHNESS = 0.9;
	ALPHA = wall_opacity;
}
