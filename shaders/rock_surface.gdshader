shader_type spatial;
render_mode depth_prepass_alpha, cull_disabled;
// 岩石/石矿表面材质（去塑料）：与项目 shaders/decay_mottle.gdshader 同一套写法，
// 基于局部坐标的 3D 值噪声 fbm，不依赖 UV 展开，网格顶点色作为基础块面色阶。
// ① 矿物细颗粒与石英晶点 ② 风化色晕染（暖褐 / 冷灰）③ 节理细裂隙线网 ④ 朝面积尘、凹处暗苔
// ⑤ 屏幕空间导数伪凹凸 + 粗糙度微变化；粗糙度高、金属度 0，不反光发油。
// 可选 detail_tex：如果 GLB 已内嵌岩石细节贴图，可设 use_detail_tex = true 叠加采样。
// 注意：Godot 内置 StandardMaterial3D 需勾选 Vertex Color > Use as Albedo 才能保留顶点色块面明暗。

uniform vec4 base_color : source_color = vec4(1.0);
uniform float roughness : hint_range(0.5, 1.0) = 0.95;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float alpha : hint_range(0.0, 1.0) = 1.0;

uniform bool use_vertex_color = true;      // 乘上 GLB 顶点色（块面明暗）
uniform bool use_detail_tex = false;       // 是否叠加细节贴图（需配合 UV）
uniform sampler2D detail_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float detail_tex_strength : hint_range(0.0, 1.0) = 1.0;

uniform float mottling : hint_range(0.0, 1.5) = 0.85;     // 风化晕染强度
uniform float grain : hint_range(0.0, 1.5) = 0.32;        // 细颗粒强度
uniform float crack_amount : hint_range(0.0, 1.5) = 0.28; // 节理裂隙线强度
uniform float dust_amount : hint_range(0.0, 1.0) = 0.32;  // 朝面积尘强度
uniform float bump_strength : hint_range(0.0, 3.0) = 0.40; // 伪凹凸强度
uniform float scale : hint_range(0.5, 20.0) = 3.4;        // 噪声频率（1m 对应单位）
uniform vec3 seed : source_color = vec3(0.0, 0.0, 0.0);   // 错开相邻石头花纹

uniform vec3 warm_tint : source_color = vec3(1.12, 1.03, 0.90);  // 风化暖灰褐
uniform vec3 cool_tint : source_color = vec3(0.88, 0.95, 1.04);  // 阴冷灰蓝
uniform vec3 dust_tint : source_color = vec3(1.18, 1.10, 0.96);  // 顶面积尘浅土色

varying vec3 v_pos;
varying vec3 v_col;
varying vec3 v_wnorm;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(hash31(i + vec3(0.0, 0.0, 0.0)), hash31(i + vec3(1.0, 0.0, 0.0)), f.x);
	float b = mix(hash31(i + vec3(0.0, 1.0, 0.0)), hash31(i + vec3(1.0, 1.0, 0.0)), f.x);
	float c = mix(hash31(i + vec3(0.0, 0.0, 1.0)), hash31(i + vec3(1.0, 0.0, 1.0)), f.x);
	float d = mix(hash31(i + vec3(0.0, 1.0, 1.0)), hash31(i + vec3(1.0, 1.0, 1.0)), f.x);
	return mix(mix(a, b, f.y), mix(c, d, f.y), f.z);
}

float fbm4(vec3 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec3(11.3, 7.1, 3.7);
		a *= 0.5;
	}
	return s;
}

void vertex() {
	v_pos = VERTEX;
	v_col = COLOR.rgb;
	v_wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float m = clamp(mottling, 0.0, 1.5);
	float g_amt = clamp(grain, 0.0, 1.5);
	vec3 p = v_pos * scale + seed;

	vec3 col = base_color.rgb;
	if (use_vertex_color) {
		col *= v_col;
	}

	// —— ① 细颗粒与石英晶点（打破大面纯色）——
	float g1 = vnoise(p * 9.0 + vec3(5.3, 1.7, 9.1));
	float g2 = vnoise(p * 21.0 + vec3(2.9, 8.3, 4.1));
	float h_grain = (g1 - 0.5) * 0.6 + (g2 - 0.5) * 0.4;
	col *= 1.0 + h_grain * 0.20 * g_amt;
	float crystal = smoothstep(0.87, 0.96, g2) * smoothstep(0.35, 0.7, vnoise(p * 3.0));
	col += vec3(0.022, 0.022, 0.020) * crystal * g_amt;

	// —— ② 风化色晕染（暖褐/冷灰 + 大尺度明暗）——
	float hue_n = fbm4(p * 0.42 + vec3(19.0, 3.0, 7.0));
	float tone_n = fbm4(p * 0.78 + vec3(31.0, 17.0, 5.0));
	vec3 tint = mix(cool_tint, warm_tint, smoothstep(0.34, 0.66, hue_n));
	col *= mix(vec3(1.0), tint, m * 0.75);
	col *= mix(1.0 - 0.16 * m, 1.0 + 0.10 * m, tone_n);

	// —— ③ 节理细裂隙线网：ridged 噪声趋零处成细缝，局部成片出现 ——
	float cr = fbm4(p * 1.25 + vec3(7.0, 41.0, 13.0));
	float ridge = abs(cr - 0.5);
	float line_mask = smoothstep(0.40, 0.62, vnoise(p * 0.55 + vec3(3.0, 23.0, 9.0)));
	float crack = (1.0 - smoothstep(0.0, 0.009, ridge)) * line_mask;
	col *= 1.0 - crack * 0.26 * crack_amount;

	// —— ④ 顶面积尘 / 朝下面暗部积灰 ——
	float up = clamp(v_wnorm.y, 0.0, 1.0);
	float dust_n = smoothstep(0.32, 0.68, fbm4(p * 1.6 + vec3(53.0, 11.0, 29.0)));
	float dust = smoothstep(0.50, 0.88, up) * dust_amount * dust_n;
	col = mix(col, col * dust_tint * 1.10, dust);

	// —— ⑤ 伪凹凸：用颗粒+裂隙高度场的屏幕导数扰动法线（去塑料关键）——
	// 注意 fragment 中 VERTEX 与 NORMAL 同为视图空间，避免与局部坐标混用
	float height = h_grain * 0.6 * g_amt - crack * 0.9 * crack_amount + (tone_n - 0.5) * 0.25 * m;
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	float dhx = dFdx(height);
	float dhy = dFdy(height);
	vec3 r1 = cross(dpdy, NORMAL);
	vec3 r2 = cross(NORMAL, dpdx);
	float det = dot(dpdx, r1);
	if (abs(det) > 1e-10) {
		float s = det >= 0.0 ? 1.0 : -1.0;
		vec3 grad = s * (dhx * r1 + dhy * r2);
		vec3 n_new = abs(det) * NORMAL - bump_strength * 0.018 * grad;
		if (length(n_new) > 1e-6) {
			NORMAL = normalize(n_new);
		}
	}

	if (use_detail_tex) {
		vec3 tcol = texture(detail_tex, UV).rgb;
		float lum = dot(tcol, vec3(0.299, 0.587, 0.114));
		// 贴图作为「围绕 1 的调制倍率」，不改变整体明度
		// 贴图本身已归一到线性均值≈0.967，只取相对明暗调制
		float k = mix(1.0, clamp(lum / 0.967, 0.65, 1.35), detail_tex_strength);
		col *= k;
	}

	ROUGHNESS = clamp(roughness + (g1 - 0.5) * 0.10 + crack * 0.03, 0.72, 1.0);
	METALLIC = metallic;
	ALBEDO = max(col, vec3(0.0));
	ALPHA = alpha;
}
