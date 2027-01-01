shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled;
// v0.66 道路/土路贴地条带：UV.x = 横向 0..1（0.5 为中线），UV.y = 沿路里程（米）。
// is_dirt=0 沥青公路（裂缝、磨亮轮迹、磨损中线虚线、土路肩）；is_dirt=1 土路（车辙、软噪边）。
uniform vec4 asphalt_col : source_color = vec4(0.155, 0.160, 0.176, 1.0);
uniform vec4 dirt_col : source_color = vec4(0.245, 0.190, 0.125, 1.0);
uniform vec4 line_col : source_color = vec4(0.50, 0.44, 0.30, 1.0);
uniform float is_dirt = 0.0;

varying vec3 v_world;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec2(11.7, 5.3);
		a *= 0.5;
	}
	return s;
}

// 反向 smoothstep（1 - smoothstep，避免 edge0>edge1 的未定义行为）
float inv_ss(float e0, float e1, float x) {
	return 1.0 - smoothstep(e0, e1, x);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 w = v_world.xz;
	float u = UV.x;
	float along = UV.y;
	float edge = abs(u - 0.5) * 2.0;   // 0 = 中线，1 = 条带边缘
	float n1 = fbm(w * 0.85 + vec2(2.0, 8.0));
	float n2 = fbm(w * 3.4 + vec2(9.0, 1.0));
	float n3 = fbm(w * 10.0 + vec2(4.0, 6.0));
	vec3 col;
	float alpha;
	if (is_dirt < 0.5) {
		// —— 沥青路 ——
		col = asphalt_col.rgb * (0.80 + 0.40 * n1) * (0.86 + 0.26 * n2);
		// 两条被车轮磨亮的轮迹（约在离中线 0.75m）
		float wheel = inv_ss(0.055, 0.150, abs(edge - 0.52));
		col = mix(col, col * 1.22 + vec3(0.010, 0.011, 0.013), wheel * 0.50 * (0.45 + 0.55 * n2));
		// 补丁 / 油渍
		float patch = smoothstep(0.60, 0.70, fbm(w * 0.52 + vec2(13.0, 44.0)));
		col = mix(col, col * 0.70, patch * 0.65);
		// 裂缝
		float crack = smoothstep(0.54, 0.62, fbm(w * 1.35 + vec2(31.0, 17.0)));
		col *= 1.0 - 0.42 * crack * (0.5 + 0.5 * n2);
		// 碎骨料亮点
		col += vec3(0.028, 0.026, 0.022) * smoothstep(0.86, 0.95, n3);
		// 路肩：靠边压暗并掺土色
		float shoulder = smoothstep(0.78, 1.0, edge);
		col = mix(col, dirt_col.rgb * (0.72 + 0.30 * n2), shoulder * 0.80);
		// 中线虚线（6.5m 一段，磨损斑驳）
		float dash = step(0.42, fract(along / 6.5));
		float band = inv_ss(0.006, 0.016, abs(u - 0.5));
		float wear_line = smoothstep(0.32, 0.62, fbm(w * 1.6 + vec2(5.0, 23.0)));
		float line = dash * band * (1.0 - wear_line * 0.92) * (1.0 - shoulder * 0.9);
		col = mix(col, line_col.rgb * (0.62 + 0.38 * n2), line * 0.70);
		alpha = inv_ss(0.86, 1.0, edge + (n2 - 0.5) * 0.16 + (n3 - 0.5) * 0.08);
	} else {
		// —— 土路 ——
		col = dirt_col.rgb * (0.76 + 0.42 * n1) * (0.84 + 0.30 * n2);
		// 两道车辙压深
		float rut = inv_ss(0.05, 0.16, abs(edge - 0.45));
		col = mix(col, col * 0.70, rut * 0.62);
		// 中间被踩得略亮
		col = mix(col, col * 1.16, inv_ss(0.0, 0.38, edge) * 0.32);
		col *= 0.88 + 0.24 * n3;
		// 干土浅斑 + 小石子
		col += vec3(0.05, 0.042, 0.028) * smoothstep(0.84, 0.94, n3);
		alpha = inv_ss(0.42, 1.0, edge + (n1 - 0.5) * 0.45 + (n2 - 0.5) * 0.22);
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.05;
	ALPHA = alpha;
}
