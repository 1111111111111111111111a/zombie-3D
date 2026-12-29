shader_type spatial;
// 主角脚下接触阴影（v0.14）：软边圆斑，叠在已有方向光投影下增加贴地感；强度/大小由 Humanoid 随步伐微调
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float strength = 0.5;
void fragment() {
	vec2 d = (UV - vec2(0.5)) * 2.0;
	float r = length(d);
	float a = smoothstep(1.0, 0.2, r);
	a = a * a * (3.0 - 2.0 * a);
	ALBEDO = vec3(0.02, 0.02, 0.025);
	ALPHA = clamp(a * strength, 0.0, 1.0);
}
