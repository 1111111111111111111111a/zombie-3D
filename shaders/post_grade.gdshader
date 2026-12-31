shader_type canvas_item;
// v0.58 全局调色（叠在 3D 画面上、HUD 之下）：对比/去饱和/冷暗部暖亮部分色调色/抬黑/暗角/动态胶片颗粒
// v0.64 加：亮部泛光近似（bloom，GL Compatibility 没有真 bloom）+ 移轴边缘虚化（微缩镜头感）
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;

uniform float saturation : hint_range(0.0, 1.5) = 0.90;
uniform float contrast : hint_range(0.5, 1.6) = 1.05;
uniform float lift : hint_range(0.0, 0.1) = 0.011;
uniform vec3 shadow_tint : source_color = vec3(0.86, 0.96, 1.10);
uniform vec3 high_tint : source_color = vec3(1.04, 1.00, 0.94);
uniform float split_amount : hint_range(0.0, 1.0) = 0.65;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.26;
uniform float vignette_start : hint_range(0.0, 1.0) = 0.36;
uniform float vignette_end : hint_range(0.5, 1.4) = 0.86;
uniform float grain_strength : hint_range(0.0, 0.2) = 0.022;
uniform float edge_desat : hint_range(0.0, 1.0) = 0.35;

// —— v0.64 泛光近似（亮部超阈值 → 两圈环采样加色叠回） ——
uniform float bloom_threshold : hint_range(0.0, 1.5) = 0.58;
uniform float bloom_strength : hint_range(0.0, 2.0) = 0.70;
uniform float bloom_radius : hint_range(0.0, 0.05) = 0.0105;
// —— v0.64 移轴虚化（屏幕中部清晰，四周按椭圆距离渐糊） ——
uniform float tilt_strength : hint_range(0.0, 1.0) = 0.90;
uniform float tilt_start : hint_range(0.0, 0.8) = 0.30;
uniform float tilt_end : hint_range(0.3, 1.2) = 0.66;
uniform float tilt_radius : hint_range(0.0, 0.03) = 0.0052;

const float ASP = 1.7778;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec3 bright_pass(vec3 c) {
	float l = max(c.r, max(c.g, c.b));
	return c * smoothstep(bloom_threshold, bloom_threshold + 0.55, l);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 c = texture(screen_tex, uv).rgb;

	// —— 泛光：两圈共 10 个环向采样，只取亮部，叠成柔光晕 ——
	vec3 bl = vec3(0.0);
	for (int i = 0; i < 5; i++) {
		float a = float(i) * 1.25664 + 0.31;
		vec2 o = vec2(cos(a), sin(a) / ASP);
		bl += bright_pass(texture(screen_tex, uv + o * bloom_radius).rgb) * 0.60;
		bl += bright_pass(texture(screen_tex, uv + o * bloom_radius * 2.5).rgb) * 0.40;
	}
	bl /= 5.0;

	// —— 移轴：四周按椭圆距离混合一个 8 向模糊 ——
	vec2 q0 = uv - 0.5;
	float tr = length(vec2(q0.x * 1.18, q0.y * 1.42));
	float tw = smoothstep(tilt_start, tilt_end, tr) * tilt_strength;
	if (tw > 0.002) {
		vec3 bu = vec3(0.0);
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.7854 + 0.39;
			vec2 o = vec2(cos(a), sin(a) / ASP);
			bu += texture(screen_tex, uv + o * tilt_radius * (0.6 + 0.9 * tw)).rgb;
		}
		bu /= 8.0;
		c = mix(c, bu, tw);
	}

	// 以中灰为轴的对比度
	c = (c - 0.5) * contrast + 0.5;

	// 饱和度（先把亮度单独取出来，后面分色调色复用）
	float l = dot(clamp(c, 0.0, 1.0), vec3(0.2126, 0.7152, 0.0722));
	c = mix(vec3(l), c, saturation);

	// 分离色调：暗部偏冷青蓝、亮部偏暖黄，避开“全画面同一种光照色”的塑料感
	float w = smoothstep(0.06, 0.72, l);
	vec3 tint = mix(shadow_tint, high_tint, w);
	c *= mix(vec3(1.0), tint, split_amount);

	// 抬黑：暗部不死黑但不发灰
	c = c + lift * (1.0 - c);

	// 暗角（把视线压向屏幕中部的角色）；暗角区顺便去一点饱和显得脏旧
	vec2 q = uv - 0.5;
	q.x *= 1.18;
	float v = smoothstep(vignette_start, vignette_end, length(q) * 1.42);
	float lv = dot(clamp(c, 0.0, 1.0), vec3(0.2126, 0.7152, 0.0722));
	c = mix(c, vec3(lv) * vec3(0.96, 0.98, 1.02), v * edge_desat);
	c *= 1.0 - v * vignette_strength;

	// 泛光叠回（调色之后加，亮部自带暖调晕开）
	c += bl * bloom_strength;

	// 动态胶片颗粒（24fps 跳变，像老旧镜头底噪）
	float ft = floor(TIME * 24.0);
	float n = hash21(uv * vec2(960.0, 540.0) + vec2(ft * 17.31, ft * 9.13));
	c += (n - 0.5) * grain_strength;

	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
