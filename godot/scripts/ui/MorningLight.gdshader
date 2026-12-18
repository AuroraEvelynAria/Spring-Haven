shader_type canvas_item;
render_mode unshaded;

uniform float seconds;
uniform int period;
uniform bool rain;

float pool(vec2 p, vec2 at, vec2 radii) {
	return 1.0 - smoothstep(0.05,1.0,length((p-at)/radii));
}

// Steam rises in two narrow ribbons, thinning out in the breeze.
float steam(vec2 p, float phase) {
	float h = -p.y;
	float ribbon = sin(h*10.0 - seconds*2.5 + phase);
	float x = p.x - 0.1*ribbon - 0.18*h*sin(seconds*1.65 + phase - h*4.5);
	float alpha = smoothstep(0.0,0.12,h) * (1.0-smoothstep(0.36,1.0,h));
	return alpha*(1.0 - smoothstep(0.0,0.09+0.12*h,abs(x)));
}

void fragment() {
	vec2 p = UV*vec2(1672.0,941.0);
	vec3 paint = COLOR.rgb;
	float t = seconds*0.47;
	float table = pool(p,vec2(1240.,766.),vec2(730.,336.));
	if (rain) {
		// The hills recede in moving banks of mist. Light from the room stays warm.
		float distance_mask = smoothstep(725.,855.,p.x)*(1.0-smoothstep(1215.,1320.,p.x))
			*(1.0-smoothstep(384.,442.,p.y));
		float overcast = 1.0-smoothstep(120.,291.,p.y);
		float fog_bank = 0.09*sin(p.x*0.014+t*0.52+p.y*0.021)+0.044*sin(0.024*p.x-0.049*p.y+t*0.82);
		float luma = dot(paint,vec3(0.299,0.587,0.114));
		vec3 diffuse = vec3(luma)*vec3(0.68,0.84,0.94)+vec3(0.02,0.055,0.075);
		vec3 haze = vec3(0.61,0.72,0.81);
		float balance = 0.56;
		if (period==3) {
			diffuse *= vec3(0.61,0.71,0.86);
			haze = vec3(0.128,0.205,0.35);
			balance = 0.31;
			float halo = pool(p,vec2(946.,111.),vec2(104.,94.));
			paint = mix(paint,haze,halo*0.94);
			diffuse = mix(diffuse,haze,halo*0.94);
		} else if (period==2) {
			diffuse *= vec3(0.82,0.78,0.86);
			haze = vec3(0.54,0.43,0.56);
			float sunset = pool(p,vec2(1121.,235.),vec2(127.,68.));
			paint = mix(paint,haze,sunset*0.86);
			diffuse = mix(diffuse,haze,sunset*0.86);
		} else if (period==1) {
			haze = vec3(0.47,0.61,0.69);
			balance = 0.55;
		}
		paint = mix(paint,diffuse,clamp(balance+0.15*distance_mask-0.36*table,0.0,1.0));
		float fog = 0.27+0.39*overcast+fog_bank;
		paint = mix(paint,haze,distance_mask*fog);
		paint += table*vec3(0.074,0.04,0.0)*(0.87+0.13*sin(1.2*t));
	} else if (period==3) {
		float lamp = 0.044*sin(t*2.3)+0.022*cos(4.2*t);
		paint += vec3(1.0,0.73,0.37)*lamp*table;
	} else {
		float direction = period==2 ? 0.78 : (period==1 ? 0.12 : 0.53);
		float u = UV.x+direction*UV.y + 0.032*sin(t);
		float rays = smoothstep(0.55,0.98,sin(35.0*u+cos(t*0.75)+sin(u*71.0)));
		float shafts = (1.0-smoothstep(0.05,0.39,abs(u-0.85)))*rays;
		float dapples = sin(p.x*0.036+sin(t)*1.5)+sin(p.y*0.074+t)
			+ sin(0.06*p.x+0.037*p.y+sin(1.7*t));
		float shade = smoothstep(0.2,2.6,dapples)*smoothstep(0.48,0.81,UV.y);
		paint *= vec3(1.0)-shade*vec3(0.082,0.089,0.073)*(period==1 ? 1.8 : 1.0);
		paint += (vec3(1.0)-paint)*vec3(1.0,0.81,0.48)*(shafts*0.24+0.025*sin(t));
		if (period==2) {
			paint += vec3(1.0,0.54,0.26)*pool(p,vec2(1122.,244.),vec2(265.,224.))*(0.068+0.052*sin(t*1.65));
		}
	}
	if (period==3) {
		float candle = pool(p,vec2(1255.,576.),vec2(66.,64.));
		paint += vec3(1.0,0.59,0.18)*candle*(0.14+0.047*sin(8.7*t)+0.029*sin(13.2*t));
	}
	if (p.y>333.0 && p.y<565.0) {
		vec2 q = (p-vec2(928.0,518.0))/vec2(96.0,171.0);
		vec2 r = (p-vec2(1447.0,558.0))/vec2(92.0,149.0);
		float wisp = steam(q,0.0)+steam(q+vec2(0.12,0),2.0)+steam(r,0.8)+steam(r-vec2(0.1,0),3.6);
		paint = mix(paint,vec3(1.0,0.985,0.93),(period==3 ? 0.17 : 0.32)*wisp);
	}
	COLOR.rgb = paint;
}
