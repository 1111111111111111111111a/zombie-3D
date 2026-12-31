shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// v0.62 探照灯体积光锥：加色半透明锥壳，靠 |N·V| 做中厚边薄（模拟视线穿过光柱的路径长度），
// 沿光锥从灯头往地面渐弱，再叠一层世界空间缓慢流动的尘埃絮流噪声

uniform vec3 beam_color : source_color = vec3(0.80, 0.90, 1.0);
uniform float intensity : hint_range(0.0, 3.0) = 0.62;
uniform float edge_power : hint_range(0.5, 5.0) = 1.85;
uniform float wisp_amount : hint_range(0.0, 1.0) = 0.50;
uniform float wisp_scale = 1.35;
uniform float wisp_speed = 0.30;
uniform float flicker = 1.0;

varying float v_t;
varying vec3 v_world;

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

void vertex() {
	v_t = UV.y;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// 视线穿过锥壳的“厚度”：正对镜头处最亮，轮廓边压暗（不要硬锥边）
	float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float core = pow(ndv, edge_power);
	// 沿光锥：灯口快速淡入 → 中段最亮 → 贴地端渐隐
	float along = smoothstep(0.0, 0.05, v_t) * (1.0 - smoothstep(0.78, 1.0, v_t));
	along *= mix(1.0, 0.50, v_t);
	// 尘埃絮流：沿光束往下慢慢流动
	vec3 np = v_world * wisp_scale + vec3(v_t * 1.2 - TIME * wisp_speed * 1.6, -TIME * wisp_speed, TIME * wisp_speed * 0.55);
	float n = vnoise(np) * 0.62 + vnoise(np * 2.1 + vec3(5.3, 1.7, 2.9)) * 0.38;
	float wisp = 1.0 - wisp_amount + wisp_amount * 2.0 * n;
	float a = core * along * wisp * intensity * flicker;
	ALBEDO = beam_color;
	ALPHA = clamp(a, 0.0, 1.0);
}
