shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

// 光翼羽片：椭长形柔光 + 外缘亮线（加色），UV 中心为亮芯
uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.4, 1.0);
uniform float gain = 0.7;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	if (d > 1.0) {
		discard;
	}
	float body = pow(max(0.0, 1.0 - d), 1.8) * 0.55;
	float rim = smoothstep(0.52, 0.8, d) * (1.0 - smoothstep(0.86, 1.0, d)) * 0.75;
	float rays = 0.8 + 0.2 * sin(atan(p.y, p.x) * 9.0 + p.y * 4.0);
	ALBEDO = tint.rgb * 1.3;
	ALPHA = clamp((body + rim * rays) * gain, 0.0, 1.0);
}