shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

// 刀光弧：以 UV 中心为圆心，progress 0→1 沿圆弧扫过（-2.2 rad 起，扫 4.4 rad）
uniform vec4 tint : source_color = vec4(1.0, 0.5, 0.9, 1.0);
uniform float progress = 0.4;
uniform float strength = 2.6;
uniform float arc_start = -2.2;
uniform float arc_span = 4.4;
uniform float r_in = 0.55;
uniform float r_out = 0.98;

void fragment() {
	vec2 p = UV - vec2(0.5);
	float r = length(p) * 2.0;
	float a = atan(p.y, p.x);
	float k = (a - arc_start) / arc_span;
	if (k < 0.0 || k > 1.0) {
		discard;
	}
	float head = progress;
	float band = smoothstep(r_in, (r_in + r_out) * 0.5, r) * (1.0 - smoothstep((r_in + r_out) * 0.5, r_out, r));
	float lead = 1.0 - smoothstep(head - 0.02, head + 0.02, k);   // 已扫过的区域
	float tail = smoothstep(head - 0.55, head, k);                // 越靠后越淡
	float sweep = lead * mix(0.15, 1.0, tail);
	float edge_boost = smoothstep(r_in + 0.28, r_out - 0.02, r);
	ALBEDO = mix(tint.rgb, vec3(1.0, 1.0, 1.0), 0.18) * 1.9;
	ALPHA = clamp(band * sweep * (0.55 + 0.75 * edge_boost) * (1.0 - smoothstep(0.82, 1.0, progress)), 0.0, 1.0) * clamp(strength * 0.42, 0.0, 1.05);
}