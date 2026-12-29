shader_type spatial;

// 展台地面：暗色金属 + 跟随世界坐标的抗锯齿网格线 + 远处渐隐
uniform vec4 base_col : source_color = vec4(0.035, 0.045, 0.075, 1.0);
uniform vec4 grid_col : source_color = vec4(0.16, 0.26, 0.42, 1.0);
uniform float cell = 1.0;
uniform float fade_radius = 17.0;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 g = abs(fract(wp.xz / cell - 0.5) - 0.5) / fwidth(wp.xz / cell);
	float line = 1.0 - clamp(min(g.x, g.y), 0.0, 1.0);
	float d = length(wp.xz);
	float fade = clamp(1.0 - d / fade_radius, 0.0, 1.0);
	fade = fade * fade;
	ALBEDO = mix(base_col.rgb, grid_col.rgb, line * fade * 0.85);
	ROUGHNESS = 0.34;
	METALLIC = 0.55;
	EMISSION = grid_col.rgb * line * fade * 0.45;
}