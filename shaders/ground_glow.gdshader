shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

// 地面光环（法阵）：径向渐隐 + 旋转放射纹 + 外圈细环
uniform vec4 tint : source_color = vec4(0.5, 0.8, 1.0, 1.0);
uniform float strength = 1.2;
uniform float spin_speed = 0.7;
uniform float rays = 14.0;

void fragment() {
	vec2 p = UV - vec2(0.5);
	float r = length(p) * 2.0;
	if (r > 1.0) {
		discard;
	}
	float ang = atan(p.y, p.x);
	float ray_v = 0.55 + 0.45 * sin(ang * rays + TIME * spin_speed);
	float glow = pow(max(0.0, 1.0 - r), 2.6) * ray_v;
	float ring = smoothstep(0.84, 0.88, r) * (1.0 - smoothstep(0.93, 0.97, r));
	float inner_ring = smoothstep(0.5, 0.53, r) * (1.0 - smoothstep(0.56, 0.6, r)) * 0.6;
	ALBEDO = tint.rgb * 1.5;
	ALPHA = clamp((glow * 0.8 + ring * 0.75 + inner_ring * 0.8) * strength * 0.5, 0.0, 1.0);
}