shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, blend_mix, shadows_disabled;
// v0.88.2 世界空间迷雾层：整张地图铺一张水平雾场平面，世界坐标锚定 FBM 噪声形成「一片片有边缘的雾团」
//   · 雾团边界是软边的（噪声阈值 + 细碎侵蚀），边界外是清楚的，走到边缘/钻进去才看到雾
//   · 开局家园是一整团有边界的雾（campfire_lit=0 时营地圈内强制成雾）；点燃篝火后圈内清空（软边过渡）
//   · densify=0 雾线（雾团稀疏、空隙多）/ 1 浓雾（雾团更密更厚）
uniform float alpha_scale = 0.55;
uniform float home_lit = 0.0;        // 0 未点篝火（家园有雾）/ 1 已点（家园圈内清空）
uniform float densify = 0.0;         // 0 雾线 / 1 浓雾
uniform float layer = 0.0;           // 0/1/2 三层高度错开
uniform float seed = 0.0;
uniform float drift_speed = 0.022;
uniform vec3 fog_color : source_color = vec3(0.78, 0.82, 0.88);
uniform vec2 home_c = vec2(0.0, -6.0);
uniform float home_r = 18.0;
uniform vec2 bank_c = vec2(20.0, 1.5);   // 营地东侧外一道雾团（出营地就撞上它的边缘）
uniform float bank_r = 11.5;
uniform float bank_on = 1.0;

varying vec2 wpos;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm3(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 3; k++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(13.7, 7.9);
		a *= 0.5;
	}
	return v * 1.14;
}
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wpos = wp.xz;
}
void fragment() {
	// 世界坐标噪声（约 25m 的大雾团 + 细碎边）
	vec2 p = wpos * 0.036 + vec2(seed * 5.3 + layer * 2.7, seed * 2.1 - layer * 1.9);
	float t = TIME * drift_speed * (1.0 + layer * 0.45);
	float n1 = fbm3(p + vec2(t, t * 0.30));
	float n2 = fbm3(p * 2.5 - vec2(t * 1.25, -t * 0.42) + n1 * 0.95 + 9.0);
	float f = n1 * 0.68 + n2 * 0.42;
	// 雾线：只留下较浓的团块（大片清楚的空隙，团块边缘清楚可见）；浓雾：阈值降低，团块连成片
	float th = mix(0.60, 0.46, densify);
	float bank = smoothstep(th, th + 0.11, f);
	// 团块内部也有稀薄处（缕状）
	float wisp = smoothstep(0.26, 0.72, n2 * 0.72 + n1 * 0.50);

	// 家园中心距离
	float dh = distance(wpos, home_c);
	// 已点篝火：圈内清空（边缘往里 4m 渐变）
	float clear_m = home_lit * (1.0 - smoothstep(home_r - 4.0, home_r + 2.0, dh));
	// 未点篝火：家园是一整团有边界的雾（圈内强制成雾）
	float force_m = (1.0 - home_lit) * (1.0 - smoothstep(home_r - 3.0, home_r + 2.0, dh));
	float d = max(bank, force_m);
	// 营地东侧外那道示范雾团（有清晰软边）
	float db = distance(wpos, bank_c);
	float bank_force = bank_on * (1.0 - smoothstep(bank_r - 5.5, bank_r, db));
	d = max(d, bank_force);
	// 已驱雾家园圈内压掉所有雾
	d *= (1.0 - clear_m);

	float a = d * mix(0.50, 1.0, wisp) * alpha_scale;
	ALBEDO = fog_color;
	ALPHA = clamp(a, 0.0, 0.88);
}
