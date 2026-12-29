shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never;

// 河道水带：半透明深蓝 + 流动的波光条纹（UV.x 沿河道长度、UV.y 跨河道宽度）
uniform vec4 tint : source_color = vec4(0.09, 0.26, 0.34, 1.0);
uniform vec4 stripe_col : source_color = vec4(0.42, 0.78, 0.86, 1.0);
uniform float alpha = 0.55;

void fragment() {
	float wav = sin(UV.y * 22.0 + TIME * 0.9);
	float s1 = sin(UV.x * 180.0 - TIME * 1.7 + wav * 1.6);
	float s2 = sin(UV.x * 70.0 + TIME * 0.8 + UV.y * 12.0);
	float k = smoothstep(0.74, 1.0, s1) * 0.55 + smoothstep(0.86, 1.0, s2) * 0.3;
	float edge = smoothstep(0.0, 0.14, UV.y) * smoothstep(1.0, 0.86, UV.y);
	float bank = 1.0 - edge;
	ALBEDO = mix(tint.rgb, stripe_col.rgb, clamp(k + bank * 0.35, 0.0, 1.0));
	EMISSION = stripe_col.rgb * k * 0.32 + tint.rgb * 0.12;
	ALPHA = alpha * (0.86 + 0.14 * edge);
	ROUGHNESS = 0.25;
}