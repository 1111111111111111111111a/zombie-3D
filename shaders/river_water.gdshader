shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;
// v0.66 地图南界的河面：北岸线用噪声摆动（跟河滩泥地软过渡），水面暗蓝黑、细碎波纹反月光。
uniform vec3 water_col : source_color = vec3(0.105, 0.152, 0.205);
uniform vec3 shore_col : source_color = vec3(0.105, 0.090, 0.070);
uniform float shore_z = 52.0;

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
	for (int i = 0; i < 3; i++) {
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
	// 北岸线：大摆 + 细碎
	float wob = (fbm(vec2(w.x * 0.16, 3.0)) - 0.5) * 3.4 + (fbm(vec2(w.x * 0.75 + 4.0, 7.0)) - 0.5) * 0.9;
	float north = v_world.z - (shore_z + wob);          // >0 在水里
	float shore = smoothstep(-0.7, 1.1, north);

	// 缓慢流动的波纹
	float t = TIME * 0.25;
	float h0 = fbm(w * 0.75 + vec2(t, t * 0.55));
	float hx = fbm((w + vec2(0.08, 0.0)) * 0.75 + vec2(t, t * 0.55));
	float hz = fbm((w + vec2(0.0, 0.08)) * 0.75 + vec2(t, t * 0.55));
	vec3 n_w = normalize(vec3((h0 - hx) / 0.08 * 0.10, 1.0, (h0 - hz) / 0.08 * 0.10));

	// 浅水偏灰绿，深水暗蓝黑；近岸混泥色
	vec3 col = mix(water_col, water_col * 1.85 + vec3(0.010, 0.014, 0.014), smoothstep(2.2, 0.2, north) * 0.7);
	col *= 0.82 + 0.36 * fbm(w * 1.7 + vec2(31.0, 9.0) + vec2(t * 0.6, 0.0));
	col = mix(shore_col, col, smoothstep(0.0, 0.7, shore));
	// 掠射角天光反射（俯视时远处水面泛灰蓝，近处偏暗）
	vec3 vdir = normalize(CAMERA_POSITION_WORLD - v_world);
	float fres = pow(1.0 - clamp(dot(n_w, vdir), 0.0, 1.0), 3.0);
	col = mix(col, vec3(0.215, 0.265, 0.330), fres * 0.62);
	// 细碎反光
	float glint = smoothstep(0.72, 0.92, fbm(w * 3.6 + vec2(-t * 0.8, t * 0.5)));
	col += vec3(0.085, 0.102, 0.128) * glint * shore * 0.85;

	ALBEDO = col;
	ROUGHNESS = 0.27;
	METALLIC = 0.0;
	SPECULAR = 0.55;
	ALPHA = shore;
	NORMAL = normalize((VIEW_MATRIX * vec4(n_w, 0.0)).xyz);
}
