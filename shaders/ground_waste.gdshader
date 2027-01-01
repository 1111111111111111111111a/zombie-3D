shader_type spatial;
// v0.58 荒废地面：在 ground.png 底色上叠世界空间大/中/细三级噪声明暗、枯黄/冷灰绿斑块，
// 并用噪声梯度扰动法线做微起伏（受光面吃阳光 → 不再是平涂一张图的塑料地）
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;

uniform float variation : hint_range(0.0, 1.0) = 1.0;
uniform float relief : hint_range(0.0, 3.0) = 0.9;
uniform float dry_amount : hint_range(0.0, 1.0) = 0.34;
uniform vec3 dry_tint : source_color = vec3(1.06, 0.98, 0.80);
uniform vec3 cool_tint : source_color = vec3(0.68, 0.80, 0.68);
// v0.66 局部地图分区地表：zone_tex 按世界 xz 采样（r=林地苔绿 g=采石灰粉 b=河滩泥），use_zone=0 时不参与
uniform sampler2D zone_tex : filter_linear, repeat_disable;
uniform float use_zone = 0.0;
uniform float zone_half = 64.0;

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

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 w = v_world.xz;
	vec3 base = texture(albedo_tex, UV).rgb;

	// 三级斑块：~10m 大块 / ~3m 中块 / ~0.7m 细碎
	float n_big = fbm(w * 0.085 + vec2(3.1, 7.7));
	float n_mid = fbm(w * 0.31 + vec2(21.3, 4.9));
	float n_fine = fbm(w * 1.45 + vec2(8.2, 15.6));

	// 干湿/枯绿分区：大块决定枯黄区与阴湿区，中块抖动边界
	float dry = smoothstep(0.40, 0.70, n_big * 0.68 + n_mid * 0.32);
	vec3 col = base;
	col = mix(col, col * cool_tint, (1.0 - dry) * 0.55 * variation);
	col = mix(col, col * dry_tint, dry * dry_amount * variation);

	// 大块明暗 + 细碎颗粒
	col *= mix(1.0 - 0.20 * variation, 1.0 + 0.06 * variation, n_mid);
	col *= mix(1.0 - 0.10 * variation, 1.0 + 0.08 * variation, n_fine);

	// 稀疏的暗渍点（油污/积水痕）：细噪声阈值化
	float stain = smoothstep(0.66, 0.80, fbm(w * 0.55 + vec2(40.0, 9.0)));
	col *= 1.0 - 0.22 * stain * variation;

	// v0.66 分区地表混色（林地 / 采石坑 / 河滩泥滩），用噪声打散边界
	if (use_zone > 0.5) {
		vec2 zuv = (w + vec2(zone_half)) / (zone_half * 2.0);
		vec4 zw = texture(zone_tex, zuv);
		float n_fine2 = fbm(w * 1.1 + vec2(17.0, 29.0));
		float ww = clamp(zw.r * (0.55 + 0.45 * n_mid), 0.0, 1.0);
		vec3 woodc = col * vec3(0.58, 0.82, 0.52) * (0.84 + 0.30 * n_fine2);
		col = mix(col, woodc, ww * 0.68);
		float wq = clamp(zw.g * (0.70 + 0.30 * n_mid), 0.0, 1.0);
		vec3 qcol = mix(vec3(0.33, 0.32, 0.30), col, 0.26) * (0.78 + 0.40 * n_fine2);
		col = mix(col, qcol, wq * 0.88);
		float wb = clamp(zw.b * (0.75 + 0.25 * n_mid), 0.0, 1.0);
		vec3 mudc = col * vec3(0.50, 0.43, 0.34) * (0.88 + 0.22 * n_fine2);
		col = mix(col, mudc, wb * 0.92);
	}

	ALBEDO = col;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.08;

	// 微起伏：用噪声高度场梯度扰动世界法线（转视图空间），让太阳照出细碎明暗
	float e = 0.05;
	float h0 = fbm(w * 0.9) + fbm(w * 3.1) * 0.45;
	float hx = fbm((w + vec2(e, 0.0)) * 0.9) + fbm((w + vec2(e, 0.0)) * 3.1) * 0.45;
	float hz = fbm((w + vec2(0.0, e)) * 0.9) + fbm((w + vec2(0.0, e)) * 3.1) * 0.45;
	vec3 n_w = normalize(vec3((h0 - hx) / e * 0.05 * relief, 1.0, (h0 - hz) / e * 0.05 * relief));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_w, 0.0)).xyz);
}
