shader_type sky;
uniform float golden = 1.0;
uniform float night = 0.0;

void sky() {
	float h = smoothstep(-0.1,0.54,EYEDIR.y);
	vec3 sky_top = mix(vec3(0.31,0.67,1.0),vec3(0.52,0.46,0.9),golden);
	vec3 bottom = mix(vec3(1.0,0.94,0.78),vec3(1.0,0.68,0.38),golden);
	vec3 c = mix(bottom,sky_top,h);
	c = mix(c,mix(vec3(0.68,0.43,0.73),vec3(0.09,0.14,0.34),h),night);
	float x = atan(EYEDIR.x, -EYEDIR.z);
	float ridge = 0.026*sin(x*13.0)+0.018*cos(x*27.0)-0.015;
	vec3 hills = mix(vec3(0.55,0.5,0.68),vec3(0.25,0.22,0.43),night);
	c = mix(hills,c,smoothstep(ridge,ridge+0.003,EYEDIR.y));
	float sun = distance(EYEDIR,normalize(vec3(0.17,0.13+0.42*(1.0-golden),-1.0)));
	c += (1.0-night)*vec3(0.7,0.54,0.32)*(exp(-sun*7.0)+1.0-smoothstep(0.036,0.039,sun));
	COLOR = pow(c,vec3(2.2));
}
