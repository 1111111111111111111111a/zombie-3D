shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// v0.61 废弃车车漆：日晒褪色 + 锈斑（底部/朝上面/雨水积聚更重）+ 落灰 + 竖向污渍流痕 + 可选烧黑起泡 + 导数凹凸
// 用世界坐标做噪声，整车各块面板的锈斑/流痕连续；不依赖贴图（GL Compatibility 可用）。
uniform vec3 paint : source_color = vec3(0.40, 0.14, 0.11);
uniform float rust_amt : hint_range(0.0, 1.0) = 0.55;
uniform float fade_amt : hint_range(0.0, 1.0) = 0.5;
uniform float soot_amt : hint_range(0.0, 1.0) = 0.0;
uniform float dirt_amt : hint_range(0.0, 1.0) = 0.75;
uniform float roughness_v : hint_range(0.0, 1.0) = 0.62;
uniform float metallic_v : hint_range(0.0, 1.0) = 0.22;
uniform float bump_strength : hint_range(0.0, 0.12) = 0.020;
uniform vec3 dust_color : source_color = vec3(0.40, 0.33, 0.24);
uniform vec3 rust_dark : source_color = vec3(0.145, 0.072, 0.038);
uniform vec3 rust_light : source_color = vec3(0.345, 0.180, 0.078);

varying vec3 wp;
varying vec3 wn;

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
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 c = paint;
	float up = clamp(wn.y, 0.0, 1.0);
	float low = smoothstep(1.05, 0.22, wp.y);   // 1 = 贴着地/轮眉，0 = 车顶
	vec3 p = vec3(wp.x, wp.y * 1.5, wp.z);

	// 1) 日晒褪色：大块斑驳，褪成粉灰
	float f1 = fbm(p * 0.85 + vec3(3.1, 1.7, 7.3));
	float gray_fade = smoothstep(0.32, 0.78, f1);
	vec3 faded = mix(vec3(dot(c, vec3(0.299, 0.587, 0.114))) * 1.16 + 0.05, vec3(0.48, 0.45, 0.40), 0.36);
	c = mix(c, faded, clamp(fade_amt * (0.22 + 0.46 * gray_fade), 0.0, 1.0));

	// 2) 落灰：朝上的面（车顶/机盖/斗里）积一层土
	float dustn = fbm(vec3(wp.x * 2.3, wp.y * 2.3, wp.z * 2.3) + vec3(9.0));
	c = mix(c, dust_color * (0.72 + 0.55 * dustn), up * dirt_amt * (0.13 + 0.22 * dustn));

	// 3) 竖向污渍/雨水流痕：沿竖直方向拉长
	float streak = fbm(vec3(wp.x * 5.5, wp.y * 0.55, wp.z * 5.5) + vec3(21.0, 2.0, 13.0));
	c = mix(c, c * 0.42 + vec3(0.045, 0.032, 0.02), dirt_amt * smoothstep(0.52, 0.80, streak) * (1.0 - 0.55 * up) * 0.55);

	// 4) 锈斑：越低越重、朝上的面（积水）也重；小噪声把边缘打碎
	float rn = fbm(vec3(wp.x * 1.15, wp.y * 1.0, wp.z * 1.15) + vec3(17.0, 2.0, 23.0));
	float rn2 = fbm(vec3(wp.x * 6.5, wp.y * 5.5, wp.z * 6.5) + vec3(4.0, 11.0, 6.0));
	float bias = rust_amt * (0.26 + 0.78 * low + 0.12 * up);
	float rust_mask = smoothstep(0.63 - 0.26 * bias, 0.80 - 0.18 * bias, rn * 0.70 + rn2 * 0.30);
	rust_mask = clamp(rust_mask, 0.0, 1.0);
	vec3 rcol = mix(rust_dark, rust_light, smoothstep(0.35, 0.72, rn2));
	c = mix(c, rcol, rust_mask);

	// 5) 烧黑：炭黑底 + 局部灰白灰烬
	if (soot_amt > 0.001) {
		float ash = smoothstep(0.56, 0.80, fbm(vec3(wp.x * 3.1, wp.y * 2.0, wp.z * 3.1) + vec3(2.0, 8.0, 1.0)));
		vec3 char_c = vec3(0.050, 0.045, 0.041) * (0.72 + 0.7 * rn2);
		char_c = mix(char_c, vec3(0.35, 0.33, 0.31) * (0.78 + 0.45 * rn2), ash * 0.62);
		c = mix(c, char_c, clamp(soot_amt, 0.0, 1.0));
	}

	// 6) 底面压暗（接触阴影）
	float under = smoothstep(-0.15, -0.70, wn.y);
	c *= 1.0 - 0.55 * under;

	ALBEDO = clamp(c, vec3(0.0), vec3(1.0));
	float rough = roughness_v + 0.34 * rust_mask + 0.24 * up * dirt_amt + 0.40 * soot_amt * 0.8;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	METALLIC = metallic_v * (1.0 - 0.72 * rust_mask) * (1.0 - 0.85 * soot_amt);
	SPECULAR = 0.45;

	// 凹凸：锈蚀坑洼 + 烧焦起泡（高度场 dFdx/dFdy 扰动法线）
	float h = rust_mask * (0.62 + 0.38 * rn2) + 0.40 * soot_amt * rn2 + 0.16 * rn;
	float bs = bump_strength;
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
