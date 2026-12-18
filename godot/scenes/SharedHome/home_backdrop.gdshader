shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
uniform float night = 0.0;
uniform float golden = 1.0;
varying vec2 ground;

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
}

void fragment() {
	vec2 p = SCREEN_UV-0.5;
	float r = length(p * vec2(1.24,1.05));
	vec3 paper = mix(vec3(0.80,0.86,0.76),vec3(0.94,0.73,0.62),golden);
	vec3 c = mix(paper,vec3(0.32,0.30,0.47),night);
	c = c * (1.09 - 0.37*r - 0.16*p.y);
	vec2 distance_to_house = abs(ground-vec2(0.04,0.14))-vec2(6.33,4.55);
	float shade = exp(-length(max(distance_to_house,vec2(0.0))) * 3.0);
	c *= 1.0 - shade*vec3(0.27,0.36,0.30);
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(c,vec3(2.2));
}
