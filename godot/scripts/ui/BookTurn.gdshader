shader_type canvas_item;
render_mode unshaded;

// TEXTURE 是翻页前的一帧。屏幕纹理来自下方刚排版好的可交互新跨页。
uniform sampler2D destination : hint_screen_texture, repeat_disable, filter_linear;
uniform float progress = 0.0;
uniform float direction = 1.0;
// 书脊、左纸边、右纸边、上纸边。底边由书脊附近纸张的高度决定。
uniform vec4 origin_page;
uniform vec4 target_page;
uniform vec2 bottoms;
// 手账开合时纸张的正面是封皮。普通跨页（含主菜单）沿用原先的两面采样。
uniform int binding = 0; // 1 打开，-1 合上
uniform sampler2D emblem : source_color, repeat_disable, filter_linear;

vec3 cloth(vec2 p) {
	float weave = sin(p.x*710.0)*cos(p.y*822.0);
	vec3 green = vec3(0.265,0.373,0.316) + 0.013*weave;
	green *= 1.0-0.21*exp(-p.x*29.0);
	float seam = min(min(p.x,1.0-p.x),min(p.y,1.0-p.y));
	vec3 thread = vec3(0.88,0.77,0.54);
	float edge = 1.0-smoothstep(0.001,0.003,abs(seam-0.044));
	float cord = 1.0-smoothstep(0.002,0.005,abs(p.x-0.10));
	green = mix(green,thread,0.65*edge+0.35*cord);
	vec2 q = (p-vec2(0.53,0.46))*vec2(1.0,1.06);
	float ring = 1.0-smoothstep(0.001,0.004,abs(length(q)-0.198));
	green = mix(green,thread,0.85*ring);
	green = mix(green,vec3(0.97,0.92,0.8),1.0-smoothstep(0.18,0.184,length(q)));
	vec4 sprout = texture(emblem,clamp(q*3.5+0.5,vec2(0.0),vec2(1.0)));
	return mix(green,sprout.rgb,sprout.a);
}

vec3 sample_page(sampler2D source, vec2 uv, bool next) {
	return next ? textureLod(destination, uv, 0.0).rgb : textureLod(source, uv, 0.0).rgb;
}

// s 始终从装订线指向纸边。换到纸背时只换采样半页，文字依然正向。
vec2 page_uv(vec4 rect, float bottom, float side, vec2 st) {
	float edge = side > 0.0 ? rect.z : rect.y;
	return vec2(mix(rect.x, edge, st.x), mix(rect.w, bottom, st.y));
}

// 内页装帧比封面大，书边之外的桌布也要跟同一条纸边移动。
vec2 desk_uv(vec2 p, vec4 paper, float bottom, vec4 rect, float foot) {
	vec2 a = paper.yw;
	vec2 b = vec2(paper.z,bottom);
	vec2 left = rect.yw;
	vec2 right = vec2(rect.z,foot);
	vec2 uv = mix(left,right,(p-a)/(b-a));
	uv = mix(uv,left*p/max(a,vec2(0.0001)),lessThan(p,a));
	return mix(uv,mix(right,vec2(1.0),(p-b)/(1.0-b)),greaterThan(p,b));
}

void fragment() {
	// 开合前后给封皮留一点淡入和收起的时间。
	float t = progress;
	if (binding == 1) {
		t = clamp((t-0.14)/0.86,0.0,1.0);
	} else if (binding == -1) {
		t = clamp(t/0.86,0.0,1.0);
	}
	float lift = sin(PI*t);
	float reach = cos(PI*t);
	vec4 paper = mix(origin_page, target_page, t);
	float bottom = mix(bottoms.x, bottoms.y, t);
	float dx = (UV.x-paper.x)*direction;
	float y = (UV.y-paper.w)/(bottom-paper.w);
	bool uncovered = dx >= 0.0;
	float side = uncovered ? direction : -direction;
	float width = side > 0.0 ? paper.z-paper.x : paper.x-paper.y;
	float distance_from_fold = abs(dx)/width;
	// 书外的桌面和工具栏单独过渡，静止的两页没有文字叠化。
	vec3 result;
	if (distance_from_fold <= 1.0 && y >= 0.0 && y <= 1.0) {
		vec4 base = uncovered ? target_page : origin_page;
		float foot = uncovered ? bottoms.y : bottoms.x;
		result = sample_page(TEXTURE, page_uv(base,foot,side,vec2(distance_from_fold,y)),uncovered);
		float edge = abs(distance_from_fold - abs(reach));
		float contact = exp(-edge*12.0)*float(uncovered == (reach>0.0));
		float shadow = lift*(0.22*contact + 0.16*exp(-distance_from_fold*4.0));
		result *= 1.0 - vec3(0.86,0.97,1.12)*shadow;
	} else {
		vec2 u = desk_uv(UV,paper,bottom,origin_page,bottoms.x);
		vec2 v = desk_uv(UV,paper,bottom,target_page,bottoms.y);
		result = mix(sample_page(TEXTURE,u,false),sample_page(TEXTURE,v,true),smoothstep(0.22,0.78,t));
	}

	// 打开前左侧是小家。让封底与纸边同进同退，避免出现悬空的外框。
	if (binding != 0 && UV.x < paper.x && distance_from_fold<=1.0 && y>=0.0 && y<=1.0) {
		float opened = binding == 1 ? t : 1.0-t;
		vec3 room = sample_page(TEXTURE,UV,binding == -1);
		vec3 under = mix(room,vec3(0.145,0.118,0.133),0.522*smoothstep(0.22,0.78,opened));
		result = mix(under,sample_page(TEXTURE,UV,binding == 1),smoothstep(0.985,1.0,opened));
	}

	// 横截面的投影为 x(s)=s*cos(angle)-bend*s*(1-s)。
	// 越过书脊的瞬间可能同时看到正反面，取靠近眼睛的交点。
	float bend = 0.36*lift;
	float across = smoothstep(0.35,0.65,t);
	float span = mix(paper.z-paper.x,paper.x-paper.y,direction>0.0 ? across : 1.0-across);
	float x = dx/span;
	float b = reach-bend;
	float disc = b*b+4.0*bend*x;
	if (disc >= 0.0) {
		float root = sqrt(disc);
		float outer = (-b+root)/max(2.0*bend,0.00001);
		float inner = (-b-root)/max(2.0*bend,0.00001);
		float s = outer <= 1.0 ? outer : inner;
		if (bend<0.001) {
			s = x*sign(reach);
		}
		float height = lift*s*(1.0+0.45*(1.0-s));
		float v = (y-0.5+0.018*height)/(1.0+0.135*height)+0.5;
		if (s>=0.0 && s<=1.0 && v>=0.0 && v<=1.0) {
			bool verso = b+2.0*bend*s < 0.0;
			vec4 face = verso ? target_page : origin_page;
			float foot = verso ? bottoms.y : bottoms.x;
			vec2 uv = page_uv(face,foot,verso ? -direction : direction,vec2(s,v));
			float shade = 1.0-lift*(0.17+0.14*sin(PI*s+2.0*PI*t));
			if ((binding==1 && !verso) || (binding==-1 && verso)) {
				result = cloth(vec2(s,v))*shade;
			} else {
				result = sample_page(TEXTURE, uv,verso)*shade;
			}
			result += vec3(0.10,0.08,0.05)*lift*pow(s,14.0);
		}
	}
	if (binding == 1) {
		result = mix(textureLod(TEXTURE,UV,0.0).rgb,result,smoothstep(0.0,0.16,progress));
	} else if (binding == -1) {
		result = mix(result,textureLod(destination,UV,0.0).rgb,smoothstep(0.84,1.0,progress));
	}
	COLOR = vec4(result,1.0);
}
