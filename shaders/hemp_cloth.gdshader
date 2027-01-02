shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// v0.73 粗麻布（麻袋 / 手织粗麻）：平纹经纬粗纱（压一挑一）+ 节纱粗细不匀 + 脏污汗渍 + 朝下接触阴影
// 用模型局部坐标的柱面展开 (atan2(z,x)·r, y) 做经纬坐标，绕着躯干/大腿一圈织纹连续。
uniform vec3 base_color : source_color = vec3(0.70, 0.57, 0.35);
uniform vec3 dark_color : source_color = vec3(0.50, 0.39, 0.22);
uniform vec3 light_color : source_color = vec3(0.88, 0.76, 0.50);
uniform float weave_scale = 430.0;
uniform float dirt : hint_range(0.0, 1.0) = 1.0;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.26;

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
	float ang = atan(lp.z, lp.x);
	float u = ang * 0.21;
	float v = lp.y;
	// 经纬粗纱（加一点不规则抖动，避免机械格子感）
	float wob_u = (vnoise(vec3(u * 22.0, v * 6.0, 1.7)) - 0.5) * 2.4;
	float wob_v = (vnoise(vec3(u * 6.0, v * 22.0, 4.3)) - 0.5) * 2.4;
	float su = sin(u * weave_scale + wob_u + sin(v * 41.0) * 1.3);
	float sv = sin(v * weave_scale + wob_v + sin(u * 35.0) * 1.3);
	float over = 0.5 + 0.5 * su * sv;                 // 平纹压一挑一
	// 纱线粗细不匀：部分格子糊成一片 / 部分压得更深，破掉规则华夫格
	float lump = fbm(vec3(u * 46.0, v * 150.0, 3.7));
	over = clamp(over + (lump - 0.5) * 0.55, 0.0, 1.0);
	over = mix(over, 0.58, 0.32);                      // 压一点织纹对比，远景不发灰
	// 粗纱粗细：纬向/经向节纱（一条亮一条暗）
	float slub_v = vnoise(vec3(u * 26.0, v * 520.0, 2.3));
	float slub_u = vnoise(vec3(u * 520.0, v * 26.0, 6.1));
	float slub = max(slub_v, slub_u);
	vec3 c = mix(dark_color, base_color, smoothstep(0.18, 0.62, over));
	c = mix(c, light_color, smoothstep(0.60, 0.88, slub) * 0.42);
	// 大块脏污 / 汗渍 / 泥灰
	float pat = fbm(lp * 6.5 + vec3(2.0, 5.0, 1.0));
	c *= 0.82 + 0.32 * pat;
	float stain = smoothstep(0.58, 0.86, fbm(lp * 10.0 + vec3(9.0, 1.0, 4.0)));
	c = mix(c, c * 0.62 + vec3(0.045, 0.036, 0.026), stain * 0.5 * dirt);
	// 朝下接触阴影（下摆 / 裤脚 / 腋下自然变暗）
	float under = smoothstep(0.15, -0.65, ln.y);
	c *= 1.0 - ao_strength * under;
	ALBEDO = clamp(c, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.96;
	SPECULAR = 0.16;
}
