shader_type canvas_item;
// v0.88.1 迷雾屏幕层（CanvasLayer 0，压在调色层之上、HUD 之下）：漂移雾团 + 四周雾墙，像《僵尸毁灭工程》那种一眼就看得到的浓雾
uniform float density = 0.0;           // 0 = 无雾；雾线约 0.4；浓雾约 0.65
uniform vec3 fog_color : source_color = vec3(0.78, 0.82, 0.88);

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
		p = p * 2.03 + vec2(17.3, 9.1);
		a *= 0.5;
	}
	return v * 1.14;
}
void fragment() {
	vec2 q = vec2(UV.x * 1.777, UV.y);
	float t = TIME * 0.045;
	// 两层错速漂移云雾
	float n1 = fbm3(q * 1.35 + vec2(t, t * 0.30));
	float n2 = fbm3(q * 3.3 - vec2(t * 1.5, -t * 0.45) + n1 * 1.3);
	float cloud = smoothstep(0.34, 0.70, n1 * 0.68 + n2 * 0.46);
	float a = density * mix(0.03, 1.0, pow(cloud, 1.35));
	// 越往屏幕四周雾越厚（远处埋在雾里）
	float dv = distance(UV, vec2(0.5, 0.5));
	a += density * smoothstep(0.30, 0.62, dv) * 0.35;
	// 轻微纵向分层：画面上方（远处）更白一点
	vec3 col = mix(fog_color, fog_color * 1.08, clamp((0.5 - UV.y) * 1.2, 0.0, 1.0));
	COLOR = vec4(col, clamp(a, 0.0, 0.90));
}
