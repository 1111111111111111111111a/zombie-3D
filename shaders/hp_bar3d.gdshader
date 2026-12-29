shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled;

// 3D 丧尸头顶血条：始终面向镜头的方条，带深色边框和底槽
uniform float ratio : hint_range(0.0, 1.0) = 1.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	float bx = 0.035;
	float by = 0.14;
	float inbar = step(bx, UV.x) * step(UV.x, 1.0 - bx) * step(by, UV.y) * step(UV.y, 1.0 - by);
	vec3 col = vec3(0.02, 0.02, 0.02);
	if (inbar > 0.5) {
		float fx = (UV.x - bx) / (1.0 - 2.0 * bx);
		if (fx <= ratio) {
			col = vec3(0.86, 0.13, 0.09);
		} else {
			col = vec3(0.14, 0.09, 0.09);
		}
	}
	ALBEDO = col;
}