shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// v0.43 主角材质分层：在纯底色上按材质类型叠程序化纹理（全部在网格本地空间 lp 里算，不依赖 UV/贴图）。
//   style 0 = 布料：细织纹 + 纱向 + 大块磨损明暗 + 褶皱条 + 污渍泥点
//   style 1 = 皮革：皮粒 + 大块旧化 + 磨白擦痕
//   style 2 = 金属：拉丝 + 氧化暗斑 + 锈斑（受 dirt 控制）
//   style 3 = 皮肤（手/脖子/耳）：低频肤色起伏 + 细颗粒

uniform vec3 base_color : source_color = vec3(0.8, 0.8, 0.8);
uniform float roughness_v : hint_range(0.0, 1.0) = 0.9;
uniform float metallic_v : hint_range(0.0, 1.0) = 0.0;
uniform int style = 0;
uniform float dirt : hint_range(0.0, 1.0) = 1.0;
uniform vec3 dirt_color : source_color = vec3(0.20, 0.16, 0.12);
uniform vec3 grime_color : source_color = vec3(0.34, 0.26, 0.18);

varying vec3 lp;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i);
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	return mix(mix(nx00, nx10, f.y), mix(nx01, nx11, f.y), f.z);
}

float fbm(vec3 p) {
	return vnoise(p) * 0.60 + vnoise(p * 2.11 + 5.3) * 0.27 + vnoise(p * 4.23 + 11.7) * 0.13;
}

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec3 c = base_color;
	float rough = roughness_v;
	float spec = 0.32;

	if (style == 0) {
		// —— 布料 ——
		float weave = vnoise(vec3(lp.x * 430.0, lp.y * 430.0, lp.z * 430.0));
		float yarn = vnoise(vec3(lp.x * 130.0, lp.y * 340.0, lp.z * 130.0));
		float patch_n = fbm(lp * 13.0 + vec3(5.0, 2.0, 9.0));
		float fold = vnoise(vec3(lp.x * 8.0, lp.y * 30.0, lp.z * 8.0));
		c *= 0.90 + 0.10 * weave + 0.06 * yarn;
		c *= 0.88 + 0.22 * patch_n;
		c *= 0.92 + 0.14 * fold;
		// 洗旧发白：大块浅色磨损
		float faded = smoothstep(0.56, 0.82, fbm(lp * 7.0 + vec3(13.0, 3.0, 7.0)));
		c = mix(c, c * 1.22 + vec3(0.02, 0.02, 0.015), faded * 0.45);
		// 泥污/汗渍：低频斑块混入脏色
		float grime = smoothstep(0.58, 0.86, fbm(lp * 10.0 + vec3(21.0, 4.0, 17.0)));
		c = mix(c, grime_color * (0.80 + 0.35 * weave), grime * 0.38 * dirt);
		rough = clamp(roughness_v - 0.03 + 0.07 * weave, 0.0, 1.0);
		spec = 0.24;
	} else if (style == 1) {
		// —— 皮革 ——
		float grain = vnoise(lp * 210.0);
		float wear_n = fbm(lp * 19.0 + vec3(3.0, 8.0, 1.0));
		c *= 0.88 + 0.18 * grain;
		c *= 0.86 + 0.26 * wear_n;
		// 磨白擦痕：高频细线
		float scuff = smoothstep(0.60, 0.80, vnoise(lp * 48.0 + vec3(11.0, 3.0, 6.0)));
		c = mix(c, c * 1.30 + vec3(0.03, 0.025, 0.02), scuff * 0.55);
		rough = clamp(roughness_v - 0.06 + 0.14 * scuff + 0.06 * grain, 0.0, 1.0);
		spec = 0.42;
	} else if (style == 2) {
		// —— 金属 ——
		float brush = vnoise(vec3(lp.x * 560.0, lp.y * 36.0, lp.z * 560.0));
		float ox = fbm(lp * 30.0 + vec3(9.0, 1.0, 4.0));
		c *= 0.86 + 0.26 * brush;
		c *= 0.84 + 0.30 * ox;
		float rust = smoothstep(0.62, 0.84, fbm(lp * 34.0 + vec3(17.0, 2.0, 23.0)));
		c = mix(c, vec3(0.34, 0.20, 0.12) * (0.8 + 0.4 * ox), rust * 0.55 * dirt);
		rough = clamp(roughness_v + 0.30 * rust - 0.06 * brush + 0.10 * (1.0 - ox), 0.0, 1.0);
		spec = 0.60;
	} else if (style == 3) {
		// —— 皮肤（手 / 脖子 / 耳）——
		float n1 = fbm(lp * 45.0 + vec3(2.0, 7.0, 3.0));
		float n2 = fbm(lp * 105.0 + vec3(8.0, 1.0, 5.0));
		c *= 0.93 + 0.10 * n1;
		c *= 0.95 + 0.09 * n2;
		// 指节/腕部稍微偏红
		c *= vec3(1.0, 0.985, 0.975);
		rough = roughness_v;
		spec = 0.34;
	}

	ALBEDO = clamp(c, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(rough, 0.0, 1.0);
	METALLIC = metallic_v;
	SPECULAR = spec;
}
