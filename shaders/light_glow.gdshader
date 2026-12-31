shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// v0.62 探照灯发光片：两种用法
//   ground_mode = 0：灯头镜片的朝向镜头光晕（billboard，亮核 + 两层柔光晕）
//   ground_mode = 1：光束落地的地面光斑（平铺，柔边 + 尘絮噪声缓慢流动）

uniform vec3 glow_color : source_color = vec3(0.84, 0.92, 1.0);
uniform float intensity : hint_range(0.0, 4.0) = 1.0;
uniform float core_power : hint_range(0.5, 30.0) = 9.0;
uniform float halo_mix : hint_range(0.0, 2.0) = 0.42;
uniform float halo_power : hint_range(0.5, 12.0) = 2.6;
uniform float aspect = 1.0;
uniform float ground_mode = 0.0;
uniform float flicker = 1.0;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	if (ground_mode < 0.5) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * vec2(aspect, 1.0);
	float r = length(p);
	float g;
	if (ground_mode > 0.5) {
		// 地面光斑：中间亮、边缘柔，带一点尘雾流动和斜向拖尾（光扫过地面的方向感）
		float n = vnoise2(p * 2.2 + vec2(TIME * 0.13, -TIME * 0.09)) * 0.6 + vnoise2(p * 5.1 - vec2(TIME * 0.06, TIME * 0.11)) * 0.4;
		float body = exp(-r * r * 2.2);
		float rim = smoothstep(1.0, 0.55, r);
		g = (body * 0.72 + rim * 0.30) * (0.76 + 0.42 * n);
		g *= 1.0 - smoothstep(0.86, 1.0, r);
	} else {
		float core = exp(-r * r * core_power);
		float halo = exp(-r * halo_power * 1.7) * 0.55 + exp(-r * r * halo_power * 0.35) * 0.45;
		g = core + halo * halo_mix;
		g *= 1.0 - smoothstep(0.80, 1.0, r);
	}
	ALBEDO = glow_color;
	ALPHA = clamp(g * intensity * flicker, 0.0, 1.0);
}
