shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never;

// 发光球（能量球 / 闪光爆点）：中心亮、边缘软
uniform vec4 tint : source_color = vec4(1.0, 0.7, 0.4, 1.0);
uniform float strength = 1.0;

void fragment() {
	float f = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float core = pow(f, 1.8);
	ALBEDO = mix(tint.rgb, vec3(1.0, 1.0, 1.0), 0.22) * 1.75;
	ALPHA = clamp(core * 1.25, 0.0, 1.0) * clamp(strength * 0.42, 0.0, 0.95);
}