shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// v0.43 主角材质分层 / v0.45 加凹凸法线 + 朝下接触阴影：
//   style 0 = 布料：细织纹 + 纱向 + 大块磨损明暗 + 褶皱条 + 污渍泥点
//   style 1 = 皮革：皮粒 + 大块旧化 + 磨白擦痕
//   style 2 = 金属：拉丝 + 氧化暗斑 + 锈斑（受 dirt 控制）
//   style 3 = 皮肤（手/脖子/耳）：低频肤色起伏 + 细颗粒
//   bump_strength：由高度场 dFdx/dFdy 扰动法线（屏幕空间导数凹凸，无需贴图）
//   ao_strength：模型空间里朝下的面（腋下/下颌/腰带下沿/背包底）压暗，充当接触阴影

uniform vec3 base_color : source_color = vec3(0.8, 0.8, 0.8);
uniform float roughness_v : hint_range(0.0, 1.0) = 0.9;
uniform float metallic_v : hint_range(0.0, 1.0) = 0.0;
uniform int style = 0;
uniform float dirt : hint_range(0.0, 1.0) = 1.0;
uniform float bump_strength : hint_range(0.0, 0.2) = 0.03;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.22;
uniform vec3 dirt_color : source_color = vec3(0.20, 0.16, 0.12);
uniform vec3 grime_color : source_color = vec3(0.34, 0.26, 0.18);
// v0.63 被探照灯照到时的打亮（主角材质用它；平时 energy=0 无影响）
uniform vec3 lit_emission : source_color = vec3(0.62, 0.74, 1.0);
uniform float lit_emission_energy = 0.0;

varying vec3 lp;
varying vec3 ln;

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
	ln = normalize(NORMAL);
}

void fragment() {
	vec3 c = base_color;
	float rough = roughness_v;
	float spec = 0.32;
	float h = 0.0;      // 高度场（给凹凸用）

	if (style == 0) {
		// —— 布料 ——
		float weave = vnoise(vec3(lp.x * 430.0, lp.y * 430.0, lp.z * 430.0));
		float yarn = vnoise(vec3(lp.x * 130.0, lp.y * 340.0, lp.z * 130.0));
		float patch_n = fbm(lp * 13.0 + vec3(5.0, 2.0, 9.0));
		float fold = vnoise(vec3(lp.x * 8.0, lp.y * 30.0, lp.z * 8.0));
		c *= 0.90 + 0.10 * weave + 0.06 * yarn;
		c *= 0.88 + 0.22 * patch_n;
		c *= 0.92 + 0.14 * fold;
		float faded = smoothstep(0.56, 0.82, fbm(lp * 7.0 + vec3(13.0, 3.0, 7.0)));
		c = mix(c, c * 1.22 + vec3(0.02, 0.02, 0.015), faded * 0.45);
		float grime = smoothstep(0.58, 0.86, fbm(lp * 10.0 + vec3(21.0, 4.0, 17.0)));
		c = mix(c, grime_color * (0.80 + 0.35 * weave), grime * 0.38 * dirt);
		rough = clamp(roughness_v - 0.03 + 0.07 * weave, 0.0, 1.0);
		spec = 0.24;
		h = 0.55 * vnoise(lp * 118.0 + vec3(3.1)) + 0.45 * vnoise(vec3(lp.x * 22.0, lp.y * 138.0, lp.z * 22.0));
	} else if (style == 1) {
		// —— 皮革 ——
		float grain = vnoise(lp * 210.0);
		float wear_n = fbm(lp * 19.0 + vec3(3.0, 8.0, 1.0));
		c *= 0.88 + 0.18 * grain;
		c *= 0.86 + 0.26 * wear_n;
		float scuff = smoothstep(0.60, 0.80, vnoise(lp * 48.0 + vec3(11.0, 3.0, 6.0)));
		c = mix(c, c * 1.30 + vec3(0.03, 0.025, 0.02), scuff * 0.55);
		rough = clamp(roughness_v - 0.06 + 0.14 * scuff + 0.06 * grain, 0.0, 1.0);
		spec = 0.42;
		h = 0.52 * vnoise(lp * 58.0 + vec3(1.7)) + 0.28 * wear_n + 0.32 * scuff;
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
		h = 0.45 * vnoise(vec3(lp.x * 96.0, lp.y * 14.0, lp.z * 96.0)) + 0.30 * ox + 0.40 * rust;
	} else if (style == 3) {
		// —— 皮肤（手 / 脖子 / 耳）——
		float n1 = fbm(lp * 45.0 + vec3(2.0, 7.0, 3.0));
		float n2 = fbm(lp * 105.0 + vec3(8.0, 1.0, 5.0));
		c *= 0.93 + 0.10 * n1;
		c *= 0.95 + 0.09 * n2;
		c *= vec3(1.0, 0.985, 0.975);
		rough = roughness_v;
		spec = 0.34;
		h = 0.55 * n1 + 0.45 * vnoise(lp * 34.0 + vec3(4.2));
	}

	// 接触阴影：模型空间朝下（法线 -Y）的面压暗——腋下、腰带下沿、背包底、袖口下沿等自然变暗
	float under = smoothstep(0.15, -0.65, ln.y);
	c *= 1.0 - ao_strength * under;

	ALBEDO = clamp(c, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(rough, 0.0, 1.0);
	METALLIC = metallic_v;
	SPECULAR = spec;
	EMISSION = lit_emission * lit_emission_energy;

	// 屏幕空间导数凹凸：用高度场的 dFdx/dFdy 扰动法线（Godot 官方 bump 写法）
	// 距离衰减：离相机越远越弱，避免高频道具在远处闪烁
	float bfade = clamp(1.0 - length(VERTEX) * 0.26, 0.12, 1.0);
	float bs = bump_strength * bfade;
	if (bs > 0.0001) {
		vec3 vN = normalize(NORMAL);
		vec3 dpx = dFdx(VERTEX);
		vec3 dpy = dFdy(VERTEX);
		float dx = dFdx(h);
		float dy = dFdy(h);
		vec3 r1 = cross(dpy, vN);
		vec3 r2 = cross(vN, dpx);
		float det = dot(dpx, r1);
		vec3 grad = sign(det) * (dx * r1 + dy * r2);
		NORMAL = normalize(abs(det) * vN - bs * grad);
	}
}
