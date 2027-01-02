shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, blend_mix, shadows_disabled;
// v0.88.1 世界空间贴地雾团（大片水平雾席，世界坐标锚定噪声 + 缓慢漂移；压在场景物体之上，像雾飘在地表和人物前面）
uniform float alpha_scale = 0.0;
uniform vec3 tint : source_color = vec3(0.80, 0.84, 0.90);
uniform float seed = 0.0;
uniform float drift_speed = 0.055;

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
	vec2 p = wpos * 0.055 + vec2(seed * 3.17, seed * 1.23);
	float t = TIME * drift_speed;
	float n1 = fbm3(p + vec2(t, t * 0.35));
	float n2 = fbm3(p * 2.3 - vec2(t * 1.4, -t * 0.5) + n1 * 1.2);
	float cloud = smoothstep(0.32, 0.68, n1 * 0.68 + n2 * 0.46);
	// 雾席边缘柔化，避免看到方形硬边
	vec2 e = abs(UV - 0.5) * 2.0;
	float edge = (1.0 - smoothstep(0.55, 1.0, e.x)) * (1.0 - smoothstep(0.55, 1.0, e.y));
	ALBEDO = tint;
	ALPHA = clamp(smoothstep(0.08, 0.95, cloud) * edge * alpha_scale, 0.0, 0.85);
}
