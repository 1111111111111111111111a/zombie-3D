shader_type spatial;
// 丧尸材质「腐烂斑驳」着色（v0.29）：基于顶点局部坐标的 3D 值噪声 fbm，叠出
// ①大块尸斑（腐绿/暗紫淤斑，带碎裂边界和更深的核心）②大尺度污垢明暗 ③细碎霉点
// 噪声直接在网格局部空间采样（不随世界坐标/动画游动），同一网格内纹理连续；
// 与 StandardMaterial3D 对齐的 base_color/roughness/metallic/emission/alpha，支持死亡淡出。
render_mode depth_prepass_alpha;

uniform vec4 base_color : source_color = vec4(1.0);
uniform float roughness = 0.92;
uniform float metallic = 0.0;
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
uniform float alpha = 1.0;

uniform float mottling = 0.62;        // 整体斑驳强度（0=关，1=最重）
uniform float scale = 6.5;            // 噪声频率（世界 1m 对应单位数，越大斑越细碎）
uniform vec3 seed : source_color = vec3(0.0, 0.0, 0.0); // 每个角色/部位可错开图案
uniform vec3 rot_tint : source_color = vec3(0.48, 0.70, 0.33);    // 腐绿斑乘色（压暗偏绿黄）
uniform vec3 bruise_tint : source_color = vec3(0.60, 0.46, 0.60); // 暗紫淤斑乘色
uniform float rot_core_dark = 0.38;   // 斑块核心再压暗程度

varying vec3 v_pos;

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
	return s; // ≈ 0..0.94
}

void vertex() {
	v_pos = VERTEX;
}

void fragment() {
	vec3 col = base_color.rgb;
	float m = clamp(mottling, 0.0, 1.5);
	vec3 p = v_pos * scale + seed;
	if (m > 0.001) {
		// —— 大块尸斑：低/中频 fbm 撕出不规则边界 ——
		float blot = fbm4(p * 0.75 + vec3(3.7, 1.9, 8.1));
		float mid = fbm4(p * 1.80 + vec3(17.0, 5.0, 11.0));
		float rough_edge = blot + (mid - 0.47) * 0.30;
		float mask = smoothstep(0.50, 0.60, rough_edge);
		float core = smoothstep(0.60, 0.70, rough_edge);
		// 斑块色相：腐绿 / 暗紫 由另一层慢噪声决定
		float hue = fbm4(p * 0.35 + vec3(41.0, 23.0, 7.0));
		vec3 tint = mix(rot_tint, bruise_tint, smoothstep(0.42, 0.58, hue));
		col = col * mix(vec3(1.0), tint, clamp(mask * 0.95, 0.0, 1.0));
		col *= 1.0 - core * rot_core_dark * min(m, 1.0);
		// 斑块边缘发黑渗出的一圈细边
		float rim = smoothstep(0.43, 0.50, rough_edge) * (1.0 - smoothstep(0.50, 0.57, rough_edge));
		col *= 1.0 - rim * 0.26 * min(m, 1.0);
		// —— 次级小腐斑（叠在大斑之外，增加碎裂层次）——
		float blot2 = fbm4(p * 2.15 + vec3(7.0, 31.0, 19.0));
		float mask2 = smoothstep(0.58, 0.68, blot2);
		col = col * mix(vec3(1.0), tint * 0.86, mask2 * 0.55 * min(m, 1.0));

		// —— 大尺度污垢明暗（脏一片干净一片，打破纯色面）——
		float grime = fbm4(p * 1.05 + vec3(29.0, 13.0, 37.0));
		col *= mix(1.0 - 0.24 * min(m, 1.0), 1.0 + 0.10 * min(m, 1.0), grime);

		// —— 细碎霉点/结痂小斑（成簇分布，不是均匀撒点）——
		float sp = vnoise(p * 7.5 + vec3(53.0, 19.0, 2.0));
		float cl = smoothstep(0.50, 0.70, vnoise(p * 1.6 + vec3(13.0, 47.0, 29.0)));
		float specks = smoothstep(0.74, 0.84, sp) * mix(0.35, 1.0, cl);
		col *= 1.0 - specks * 0.38 * min(m, 1.0);
		ROUGHNESS = clamp(roughness + mask * 0.05 + specks * 0.04, 0.0, 1.0);
	} else {
		ROUGHNESS = roughness;
	}
	ALBEDO = col;
	METALLIC = metallic;
	EMISSION = emission.rgb * emission_energy;
	ALPHA = alpha;
}