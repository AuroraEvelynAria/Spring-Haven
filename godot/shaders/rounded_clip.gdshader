shader_type canvas_item;

// 主菜单「家的窗」圆角裁剪:SubViewport 的 3D 画面按窗卡圆角收边,
// 让全出血的视口内容与纸卡的圆角轮廓严丝合缝(窗卡本体是 StyleBoxFlat
// 圆角 24,视口内缩 1px 边框后取 23)。clip_size 由宿主在布局/缩放时回写。

uniform vec2 clip_size = vec2(730.0, 624.0);
uniform float corner_radius = 23.0;

void fragment() {
	vec2 point = UV * clip_size;
	vec2 half_size = clip_size * 0.5;
	vec2 corner_delta = abs(point - half_size) - (half_size - vec2(corner_radius));
	float dist = length(max(corner_delta, vec2(0.0))) + min(max(corner_delta.x, corner_delta.y), 0.0) - corner_radius;
	vec4 color = texture(TEXTURE, UV);
	color.a *= 1.0 - smoothstep(-0.5, 0.5, dist);
	COLOR = color;
}
