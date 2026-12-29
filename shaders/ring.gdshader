shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

// 地面扩散冲击环：progress 0→1 时环向外扩张并淡出，环内带淡淡尾迹
uniform vec4 tint : source_color = vec4(1.0, 0.6, 0.3, 1.0);
uniform float progress = 0.05;
uniform float thickness = 0.07;
uniform float strength = 2.4;

void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	if (r > 1.0) {
		discard;
	}
	float inner = max(progress - thickness, 0.0);
	float edge = max(progress + thickness, 0.001);
	float ring = smoothstep(inner, progress, r) * (1.0 - smoothstep(progress, edge, r));
	float trail = step(r, progress) * pow(clamp(1.0 - (progress - r) * 2.6, 0.0, 1.0), 2.2) * 0.38;
	float fade = clamp(1.0 - progress, 0.0, 1.0);
	ALBEDO = tint.rgb * 1.55;
	ALPHA = clamp((ring * 1.2 + trail) * fade, 0.0, 1.0) * clamp(strength * 0.42, 0.0, 1.15);
}