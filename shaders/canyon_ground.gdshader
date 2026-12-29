shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never;

// 3D 战场地面：暗蓝底色 + 世界坐标网格（250 单位）+ 大尺度明暗起伏，避免大面积纯色
uniform vec4 base_col : source_color = vec4(0.048, 0.058, 0.095, 1.0);
uniform vec4 grid_col : source_color = vec4(0.1, 0.13, 0.21, 1.0);

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 q = wp.xz / 250.0;
	vec2 g = abs(fract(q - 0.5) - 0.5);
	vec2 fw = fwidth(q) * 1.6 + 0.004;
	vec2 line = 1.0 - smoothstep(vec2(0.0), fw * 1.8, g);
	float ln = max(line.x, line.y);
	float n = sin(wp.x * 0.011) * sin(wp.z * 0.013) * 0.5 + 0.5;
	float n2 = sin(wp.x * 0.037 + 1.3) * sin(wp.z * 0.031 + 0.7) * 0.5 + 0.5;
	ALBEDO = mix(base_col.rgb, grid_col.rgb, 0.18 + ln * 0.4) * (0.82 + 0.2 * n + 0.1 * n2);
	ROUGHNESS = 0.88;
	METALLIC = 0.08;
	EMISSION = grid_col.rgb * ln * 0.22;
}