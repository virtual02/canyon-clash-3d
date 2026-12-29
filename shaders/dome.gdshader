shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never;

// 护盾/领域半球：菲涅尔边缘发光 + 扫描线
uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.4, 1.0);
uniform float strength = 1.0;

void fragment() {
	float f = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.4);
	float scan = 0.72 + 0.28 * sin(UV.y * 80.0 - TIME * 5.0);
	float hexg = 0.85 + 0.15 * sin(UV.x * 60.0 + TIME * 1.5);
	ALBEDO = tint.rgb * 1.5;
	ALPHA = clamp((f * 0.95 + 0.025) * scan * hexg, 0.0, 1.0) * clamp(strength * 0.55, 0.0, 1.0);
}