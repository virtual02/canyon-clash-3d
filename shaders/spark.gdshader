shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

// 粒子光点（火花 / 上升微尘 / 拖尾）：中心亮核 + 柔边，随粒子颜色（COLOR）渐隐
// 顶点里做 billboard（保留每个粒子的缩放）：面向相机 + 不受模型旋转影响
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float gain = 1.5;

void vertex() {
	vec3 scl = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	mat4 bb = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	bb = bb * mat4(
		vec4(scl.x, 0.0, 0.0, 0.0),
		vec4(0.0, scl.y, 0.0, 0.0),
		vec4(0.0, 0.0, scl.z, 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * bb;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float k = max(0.0, 1.0 - d);
	float core = pow(k, 1.6) + 0.5 * pow(k, 8.0);
	ALBEDO = tint.rgb * gain;
	ALPHA = clamp(core, 0.0, 1.0) * COLOR.a * COLOR.r;
}