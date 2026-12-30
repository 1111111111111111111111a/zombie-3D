shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// v0.45 主角虹膜着色器（虹膜椭球本地空间，正脸朝 -z，前方是 z<0）：
// 用 (x,y) 归一化半径 r 画：瞳孔（r<0.36）→ 瞳仁内圈亮环 → 放射状虹膜纤维（角度噪声）→ 外缘暗环（角膜缘）
// 另加一点高光点 + 湿润感（低粗糙度）。

uniform vec3 iris_color : source_color = vec3(0.40, 0.255, 0.135);
uniform vec3 iris_dark : source_color = vec3(0.21, 0.13, 0.070);
uniform float radius = 0.0128;
uniform float pupil_r = 0.355;

varying vec3 lp;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec2 q = lp.xy / radius;
	float r = length(q);
	float ang = atan(q.y, q.x);
	// 放射状纤维：角度×高频 + 半径拉伸
	float fib = vnoise2(vec2(ang * 9.0, r * 3.0)) * 0.6 + vnoise2(vec2(ang * 21.0 + 4.0, r * 6.0)) * 0.4;
	vec3 c = mix(iris_color, iris_dark, smoothstep(0.30, 0.95, r));
	c *= 0.72 + 0.56 * fib;
	// 瞳仁外缘内圈略亮（括约肌环）
	c = mix(c, iris_color * 1.35, (1.0 - smoothstep(0.0, 0.22, abs(r - 0.44))) * 0.35);
	// 角膜缘暗环（外缘压黑）
	c = mix(c, vec3(0.06, 0.045, 0.035), smoothstep(0.80, 1.0, r) * 0.82);
	// 瞳孔
	c = mix(c, vec3(0.012, 0.010, 0.010), 1.0 - smoothstep(pupil_r - 0.035, pupil_r + 0.03, r));
	// 高光点（左上方一点 + 右下一小点，模拟环境光反射）
	vec2 hl = q - vec2(-0.36, 0.34);
	vec2 hl2 = q - vec2(0.30, -0.30);
	float spec_pt = exp(-dot(hl, hl) / 0.012) + 0.45 * exp(-dot(hl2, hl2) / 0.008);
	ALBEDO = clamp(c, 0.0, 1.0);
	EMISSION = vec3(0.90, 0.88, 0.82) * spec_pt * 0.85;
	ROUGHNESS = 0.12;
	SPECULAR = 0.70;
}
