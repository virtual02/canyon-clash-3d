shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

// 竖直光柱：中间亮、两侧软边渐隐、上下两端渐隐、内部细条纹流动
uniform vec4 tint : source_color = vec4(0.5, 0.85, 1.0, 1.0);
uniform float strength = 1.6;
uniform float spin = 0.0;

void fragment() {
	float v = sin(clamp(UV.y, 0.0, 1.0) * 3.14159);
	float core = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 2.2);
	float stripes = 0.84 + 0.16 * sin(UV.x * 50.0 + TIME * 4.0 + spin);
	float a = pow(max(v, 0.0), 1.3) * (0.06 + 0.94 * core) * stripes;
	ALBEDO = tint.rgb * 1.4;
	ALPHA = clamp(a, 0.0, 1.0) * clamp(strength * 0.45, 0.0, 0.95);
}