shader_type spatial;
render_mode specular_disabled;
uniform vec4 tint : source_color = vec4(1.0);
uniform int finish = 0;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	vec3 col = tint.rgb;
	if (finish == 1 || finish == 2) {
		vec2 boards = world.xz / (finish == 1 ? vec2(1.64,0.223) : vec2(0.46));
		if (finish == 1) boards.x += mod(floor(boards.y),3.0)*0.333;
		vec2 d = min(fract(boards), 1.0 - fract(boards));
		vec2 seam = smoothstep(vec2(0.0), fwidth(boards)+vec2(0.004,0.015),d);
		float rand = fract(sin(dot(floor(boards),vec2(71.73,19.144)))*35461.761);
		col *= mix(0.91,1.09,rand)*mix(0.83,1.0,seam.x*seam.y);
		if (finish==1) col *= 1.0+0.018*sin(world.z*263.0+2.0*sin(world.x*4.0));
		vec2 edge = min(abs(world.xz), vec2(6.2,4.4)-abs(world.xz));
		col *= mix(0.71,1.0,smoothstep(0.0,0.45,min(edge.x,edge.y)));
	} else if (finish == 3) {
		vec2 p = abs(UV-0.5);
		float border = max(p.x,p.y);
		float pattern = step(0.80,abs(sin((UV.x+UV.y)*56.54)+cos((UV.y-UV.x)*56.54)));
		col = mix(col,vec3(0.95,0.74,0.46),0.095*pattern);
		if (abs(border-0.444)<0.007 || abs(border-0.471)<0.003) col = mix(col,vec3(1.0,0.86,0.59),0.52);
	} else {
		col *= mix(0.67,1.0,smoothstep(0.0,0.55,world.y));
	}
	if (finish == 4) EMISSION = vec3(1.0, 0.52, 0.14) * 1.35;
	ALBEDO = col;
	ROUGHNESS = 0.9;
}
