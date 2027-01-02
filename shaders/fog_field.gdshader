shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, blend_mix, shadows_disabled;
// v0.88.3 世界空间迷雾层：整张地图铺水平雾场平面（3 层），世界坐标锚定 FBM 噪声成雾。
//   · 雾在外圈到处都是（雾线较薄有缕状空隙、浓雾更厚），但不是整屏 2D 糊白；
//   · 每座已点燃的篝火会「照出一个圆圈」：圈内清空无雾，圈外是雾（软边过渡）；
//   · 未点篝火时没有清空圈，家园里也是一片雾。
uniform float alpha_scale = 0.50;
uniform float densify = 0.0;         // 0 雾线 / 1 浓雾
uniform float layer = 0.0;           // 0/1/2 三层高度错开
uniform float seed = 0.0;
uniform float drift_speed = 0.022;
uniform vec3 fog_color : source_color = vec3(0.54, 0.60, 0.68);
// 已点燃篝火的位置（世界 xz），最多 8 座；篝火照亮圈内无雾、圈外有雾
uniform vec2 fire_pos[8];
uniform float fire_count = 0.0;
uniform float fire_clear_r = 7.0;
uniform float fire_soft = 2.0;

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
	vec2 p = wpos * 0.036 + vec2(seed * 5.3 + layer * 2.7, seed * 2.1 - layer * 1.9);
	float t = TIME * drift_speed * (1.0 + layer * 0.45);
	float n1 = fbm3(p + vec2(t, t * 0.30));
	float n2 = fbm3(p * 2.5 - vec2(t * 1.25, -t * 0.42) + n1 * 0.95 + 9.0);
	float f = n1 * 0.68 + n2 * 0.42;
	// 雾线：大部分地方有雾、夹着缕状空隙；浓雾：几乎连成整片
	float th = mix(0.34, 0.20, densify);
	float bank = smoothstep(th, th + 0.11, f);
	float wisp = smoothstep(0.26, 0.72, n2 * 0.72 + n1 * 0.50);

	// 已点燃篝火照亮的圆圈：圈内清空（软边从半径向外 2m 淡入雾）
	float clear = 0.0;
	for (int i = 0; i < 8; i++) {
		if (float(i) < fire_count) {
			float dd = distance(wpos, fire_pos[i]);
			clear = max(clear, 1.0 - smoothstep(fire_clear_r, fire_clear_r + fire_soft, dd));
		}
	}

	float d = bank * (1.0 - clear);
	float a = d * mix(0.50, 1.0, wisp) * alpha_scale;
	ALBEDO = fog_color;
	ALPHA = clamp(a, 0.0, 0.86);
}
