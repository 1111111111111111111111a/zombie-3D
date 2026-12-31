shader_type canvas_item;
// v0.58 全局调色（叠在 3D 画面上、HUD 之下）：对比/去饱和/冷暗部暖亮部分色调色/抬黑/暗角/动态胶片颗粒
// GL Compatibility 下无 SSAO/Glow/色彩校正管线，用 2D 后处理把“塑料平光感”压下去
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;

uniform float saturation : hint_range(0.0, 1.5) = 0.97;
uniform float contrast : hint_range(0.5, 1.6) = 1.09;
uniform float lift : hint_range(0.0, 0.1) = 0.012;
uniform vec3 shadow_tint : source_color = vec3(0.86, 0.96, 1.10);
uniform vec3 high_tint : source_color = vec3(1.04, 1.00, 0.94);
uniform float split_amount : hint_range(0.0, 1.0) = 0.65;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.34;
uniform float vignette_start : hint_range(0.0, 1.0) = 0.36;
uniform float vignette_end : hint_range(0.5, 1.4) = 0.86;
uniform float grain_strength : hint_range(0.0, 0.2) = 0.022;
uniform float edge_desat : hint_range(0.0, 1.0) = 0.35;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 c = texture(screen_tex, uv).rgb;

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

	// 动态胶片颗粒（24fps 跳变，像老旧镜头底噪）
	float ft = floor(TIME * 24.0);
	float n = hash21(uv * vec2(960.0, 540.0) + vec2(ft * 17.31, ft * 9.13));
	c += (n - 0.5) * grain_strength;

	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
