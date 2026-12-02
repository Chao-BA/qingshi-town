// 草地 gentle 噪波色斑：世界坐标连续色斑 + 手绘瓦片小草保护 + 轻微融合
// 只替换精确底色 (108,149,85)，装饰色（小草/花）识别后不动，仅按色斑档位做轻微亮度融合。
shader_type canvas_item;
render_mode unshaded;

uniform float u_scale = 0.19;      // 噪声频率：越小色斑越大块
uniform vec2  u_offset = vec2(11.3, 7.7);
uniform float u_th_dark = 0.44;    // < 此值为深斑
uniform float u_th_light = 0.60;   // > 此值为浅斑
uniform vec3  u_base = vec3(0.423529, 0.584314, 0.333333); // (108,149,85)/255
uniform vec3  u_dark = vec3(0.368627, 0.517647, 0.266667); // (94,132,68)/255
uniform vec3  u_light = vec3(0.470588, 0.623529, 0.372549);// (120,159,95)/255
uniform float u_fuse = 0.14;       // 装饰融合强度：0=完全不动，越大越跟随色斑
uniform float u_edge = 0.05;       // 边界抖动强度

// 顶点把世界坐标传给片元：色斑固定在地图上，不随相机缩放/移动滑动
varying vec2 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float s = 0.0, amp = 0.5, freq = 1.0, norm = 0.0;
	for (int i = 0; i < 4; i++) {
		s += vnoise(p * freq) * amp;
		norm += amp;
		amp *= 0.5;
		freq *= 2.0;
	}
	return s / norm;
}

// Bayer 4x4 有序抖动：把色斑边界打成像素颗粒渐渐淡出
float bayer4(vec2 p) {
	vec2 q = mod(floor(p), 4.0);
	float x = q.x, y = q.y;
	// 4x4 bayer matrix via bit-less arithmetic
	float b = 0.0;
	if (y < 1.0)      { b = x < 1.0 ? 0.0 : (x < 2.0 ? 8.0  : (x < 3.0 ? 2.0  : 10.0)); }
	else if (y < 2.0) { b = x < 1.0 ? 12.0: (x < 2.0 ? 4.0  : (x < 3.0 ? 14.0 : 6.0)); }
	else if (y < 3.0) { b = x < 1.0 ? 3.0 : (x < 2.0 ? 11.0 : (x < 3.0 ? 1.0  : 9.0)); }
	else              { b = x < 1.0 ? 15.0: (x < 2.0 ? 7.0  : (x < 3.0 ? 13.0 : 5.0)); }
	return b / 16.0 - 0.5;
}

void fragment() {
	vec3 src = COLOR.rgb;

	// 等距逆变换还原格子坐标 gx=(x+2y)/64, gy=(2y-x)/64，色斑顺菱形延展且跨格连续
	vec2 gp = vec2(v_world.x / 64.0 + v_world.y / 32.0,
	               v_world.y / 32.0 - v_world.x / 64.0);
	float n = fbm(gp * u_scale + u_offset);
	float dither = bayer4(FRAGCOORD.xy) * u_edge;
	float t = n + dither;

	// 三档色斑
	vec3 patch = u_base;
	if (t < u_th_dark)      patch = u_dark;
	else if (t > u_th_light) patch = u_light;

	// 与草地主色的色差（输出 0~1 空间的差值放大到 0~255 判断）
	float dist = distance(src, u_base) * 255.0;

	if (dist < 10.0) {
		// 纯底色像素：直接换成色斑色，手绘瓦片本身的底色被替换
		COLOR.rgb = patch;
	} else if (src.g > src.r + 8.0 / 255.0 && src.g > src.b + 8.0 / 255.0) {
		// 绿色系装饰像素（小草/花）：不改色相，只按所在色斑档位做一点点亮度融合，
		// 让它像长在色斑上而不是贴纸浮着。色差 >=10 已排除花色误伤。
		float lumRatio = dot(patch, vec3(0.299, 0.587, 0.114)) /
		                 dot(u_base, vec3(0.299, 0.587, 0.114));
		float k = 1.0 + (lumRatio - 1.0) * u_fuse;
		COLOR.rgb = clamp(src * k, 0.0, 1.0);
	}
	// 其它像素（石板路 / 沙地 / 树 / 房子等）完全不碰
}
