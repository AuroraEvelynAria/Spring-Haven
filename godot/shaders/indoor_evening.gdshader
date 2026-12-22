shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;
instance uniform float wall_opacity = 1.0;

// 北窗之外的远景。用视线方向取景，靠近玻璃时山和太阳仍在远处。
uniform float blue_hour : hint_range(0.0, 1.0) = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 0.0;

float hash(vec2 p) {
	vec3 a = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}

float cloud_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
			mix(hash(i + vec2(0, 1)), hash(i + vec2(1)), f.x), f.y);
}

float ridge(vec2 uv, float seed) {
	vec2 p = vec2(uv.x * 10.0, seed);
	return 0.07 * cloud_noise(p) + 0.022 * cloud_noise(p * 2.6) + 0.006 * cloud_noise(p * 13.0);
}

void fragment() {
	vec3 ray = (INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz;
	vec2 uv = vec2(atan(ray.x, -ray.z), asin(clamp(ray.y, -1.0, 1.0)));
	// 俯视时窗格中保留一条远景，避免正交相机的平行视线只采到单色。
	bool overhead = PROJECTION_MATRIX[3][3] > 0.5;
	if (overhead) {
		uv = (UV - 0.5) * vec2(0.76, -0.43) + vec2(MODEL_MATRIX[3].x*0.15+0.48,0.02);
	}
	float t = blue_hour;
	vec2 sun = vec2(0.091, 0.036 - t * 0.16);
	float d = distance(uv, sun);
	vec3 low = mix(vec3(1.0, 0.72, 0.46), vec3(0.98, 0.48, 0.54), t);
	vec3 mid = mix(vec3(1.0, 0.50, 0.55), vec3(0.46, 0.36, 0.65), t);
	vec3 high = mix(vec3(0.42, 0.46, 0.80), vec3(0.12, 0.16, 0.43), t);
	vec3 col = mix(low, mid, smoothstep(-0.025, 0.13, uv.y + t * 0.10));
	col = mix(col, high, smoothstep(0.04, 0.3, uv.y + t * 0.14));
	vec2 p = uv * vec2(7.0, 34.0) + vec2(TIME * 0.012, 0);
	float n = cloud_noise(p) + 0.42 * cloud_noise(p * 2.7) + 0.16 * cloud_noise(p * 8.3);
	float cloud = n - 0.84 - 0.08 * sin(uv.x * 6.0);
	vec3 edge = mix(vec3(1.0, 0.86, 0.60), vec3(0.87, 0.61, 0.73), t);
	vec3 shade = mix(vec3(0.87, 0.47, 0.60), vec3(0.33, 0.26, 0.56), t);
	vec3 mist = mix(edge, shade, smoothstep(0.0, 0.19, cloud));
	col = mix(col, mist, smoothstep(-0.025, 0.0, cloud) * smoothstep(0.008, 0.12, uv.y + 0.03) * 0.81);
	col += vec3(0.48, 0.31, 0.085) * exp(-d * 10.0) * (1.0 - t);
	col = mix(col, vec3(1.5, 1.45, 1.1), 1.0 - smoothstep(0.019, 0.021, d));
	float hills = ridge(uv, 15.0) - 0.084;
	col = mix(col, mix(vec3(0.84, 0.52, 0.54), vec3(0.40, 0.33, 0.56), t),
			1.0 - smoothstep(hills, hills + 0.002, uv.y));
	hills = ridge(uv, 3.0) - 0.103;
	col = mix(col, mix(vec3(0.59, 0.42, 0.56), vec3(0.26, 0.25, 0.44), t),
			1.0 - smoothstep(hills, hills + 0.002, uv.y));

	// 沿河的斜屋顶和入夜后亮起的窗子。
	float x = uv.x * 26.0;
	float block = hash(vec2(floor(x), 7.2));
	float y = uv.y + 0.105 - block * 0.052;
	float roof = (0.5 - abs(fract(x) - 0.5)) * step(0.4, block) * 0.021;
	vec3 building = mix(vec3(0.42, 0.34, 0.48), vec3(0.17, 0.16, 0.32), t) + block * 0.06;
	building *= mix(1.0, 0.75, smoothstep(-0.003, 0.0, y));
	vec2 grid = vec2(x * 4.0, y * 95.0);
	if (y < -0.003 && hash(floor(grid)) > 0.80 - t * 0.26) {
		vec2 light = smoothstep(vec2(0.14), vec2(0.27), abs(fract(grid) - 0.5));
		building = mix(building, vec3(1.0, 0.79, 0.52), (1.0 - light.x) * (1.0 - light.y));
	}
	col = mix(col, building, 1.0 - smoothstep(roof, roof + 0.0015, y));
	float trees = ridge(uv * 2.7, 42.0) - 0.155 + 0.009 * cloud_noise(uv * 260.0);
	col = mix(col, mix(vec3(0.30, 0.26, 0.39), vec3(0.11, 0.12, 0.24), t),
			1.0 - smoothstep(trees, trees + 0.002, uv.y));

	// StandardMaterial 的颜色在两条渲染路径上分别以 sRGB 和线性值输入。
	ALBEDO = OUTPUT_IS_SRGB ? col : pow(col, vec3(2.2));
	ALPHA = overhead ? max(0.48,opacity) : opacity;
	if (PROJECTION_MATRIX[3][3] > 0.5) ALPHA *= wall_opacity;
}
