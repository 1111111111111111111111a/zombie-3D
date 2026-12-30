shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// v0.42 主角脸部肤色分层（头网格本地空间，正脸朝 -z）：
// 在单一底色上叠：眼周眼窝压暗、颧骨/脸颊血色、嘴唇偏红褐、额头提亮、下颌胡茬青灰、鼻头微红，
// 再加两层低频值噪声打破一整片平涂塑料感。只在头骨皮肤网格上用（头发/眼球/眉毛仍是独立材质）。

uniform vec3 base_color : source_color = vec3(0.87, 0.70, 0.54);
uniform float roughness_v = 0.84;
uniform float mottle = 1.0;   // 噪声强度（0 = 完全平涂）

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
	return vnoise(p) * 0.62 + vnoise(p * 2.13 + 7.3) * 0.26 + vnoise(p * 4.31 + 13.7) * 0.12;
}

float ell(vec3 p, vec3 c, vec3 r) {
	vec3 d = (p - c) / r;
	return exp(-dot(d, d));
}

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec3 p = lp;
	float ax = abs(p.x);
	vec3 c = base_color;

	// 1) 两层噪声：大块肤色冷暖、小颗粒（打破平涂）
	float n1 = fbm(p * 22.0 + vec3(3.1, 11.7, 5.3));
	float n2 = fbm(p * 78.0 + vec3(17.0, 2.0, 9.0));
	c *= 1.0 + (n1 - 0.5) * 0.085 * mottle + (n2 - 0.5) * 0.040 * mottle;

	// 2) 眼窝 + 眼周：眉弓下压一点灰褐（两侧各一个椭球）
	float eye_sock = ell(p, vec3(0.051, 0.1935, -0.090), vec3(0.030, 0.019, 0.030))
		+ ell(p, vec3(-0.051, 0.1935, -0.090), vec3(0.030, 0.019, 0.030));
	c = mix(c, c * vec3(0.80, 0.74, 0.72), clamp(eye_sock, 0.0, 1.0) * 0.62);

	// 2b) 下眼睑卧蚕：眼下一点点提亮（靠近下睑缘的细带）
	float under_eye = ell(p, vec3(0.051, 0.1812, -0.100), vec3(0.017, 0.0042, 0.020))
		+ ell(p, vec3(-0.051, 0.1812, -0.100), vec3(0.017, 0.0042, 0.020));
	c = mix(c, c * vec3(1.07, 1.06, 1.04), clamp(under_eye, 0.0, 1.0) * 0.55);

	// 3) 脸颊血色（颧骨下方）
	float cheek = ell(p, vec3(0.058, 0.152, -0.078), vec3(0.026, 0.020, 0.030))
		+ ell(p, vec3(-0.058, 0.152, -0.078), vec3(0.026, 0.020, 0.030));
	c = mix(c, c * vec3(1.04, 0.92, 0.88), clamp(cheek, 0.0, 1.0) * 0.45);

	// 4) 鼻头/鼻翼微红
	float nose = ell(p, vec3(0.0, 0.163, -0.112), vec3(0.020, 0.013, 0.022));
	c = mix(c, c * vec3(1.05, 0.90, 0.86), clamp(nose, 0.0, 1.0) * 0.50);

	// 5) 嘴唇唇红：上唇峰 y≈0.1235 / 下唇 y≈0.1105，宽 ±0.030
	float mouth_mask = (1.0 - smoothstep(0.028, 0.034, ax)) * (1.0 - smoothstep(-0.082, -0.070, p.z));
	float up_lip = exp(-pow((p.y - 0.1228) / 0.0050, 2.0));
	float lo_lip = exp(-pow((p.y - 0.1108) / 0.0068, 2.0));
	c = mix(c, vec3(0.58, 0.36, 0.32), clamp((up_lip * 0.85 + lo_lip) * mouth_mask, 0.0, 1.0) * 0.60);

	// 6) 额头上半提亮一点（受光面）
	float forehead = smoothstep(0.228, 0.268, p.y) * (1.0 - smoothstep(0.055, 0.100, ax));
	c = mix(c, c * vec3(1.06, 1.05, 1.03), forehead * 0.75);

	// 7) 下颌/下巴胡茬青灰
	float jaw = (1.0 - smoothstep(0.085, 0.115, p.y)) * (1.0 - smoothstep(0.060, 0.085, ax)) * (1.0 - smoothstep(-0.060, -0.035, p.z));
	float jaw_tex = 0.65 + 0.35 * n2;
	c = mix(c, c * vec3(0.86, 0.86, 0.88), clamp(jaw, 0.0, 1.0) * jaw_tex * 0.55);

	// 8) 太阳穴/鬓角轻微压暗
	float temple = ell(p, vec3(0.105, 0.215, -0.035), vec3(0.022, 0.035, 0.045))
		+ ell(p, vec3(-0.105, 0.215, -0.035), vec3(0.022, 0.035, 0.045));
	c = mix(c, c * vec3(0.84, 0.80, 0.79), clamp(temple, 0.0, 1.0) * 0.55);

	ALBEDO = clamp(c, vec3(0.0), vec3(1.0));
	ROUGHNESS = roughness_v;
	SPECULAR = 0.32;
	METALLIC = 0.0;
}
