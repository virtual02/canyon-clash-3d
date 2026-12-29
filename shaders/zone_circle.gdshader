shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

// 贴地圆形指示（贴图 UV 方形 → 圆）：外圈环 + 内填充 + progress 内圈（预警倒计时 / 蓄力）
// 用于：陨星预警 / 延迟爆圈 / 敌方塔射程 / 普攻范围 / 瞄准环 / 暴君主宰地面圆斑
uniform vec4 tint : source_color = vec4(1.0, 0.5, 0.3, 1.0);
uniform float strength = 1.2;
uniform float fill_a = 0.14;
uniform float progress = 1.0;
uniform float ring_a = 0.95;
uniform float pulse = 1.0;

void fragment() {
	vec2 p = UV - vec2(0.5);
	float r = length(p) * 2.0;
	if (r > 1.0) {
		discard;
	}
	float aa = max(fwidth(r) * 1.6, 0.002);
	float outer = smoothstep(0.952 - aa, 0.964, r) * (1.0 - smoothstep(0.984, 0.995, r));
	float disc = 1.0 - smoothstep(0.90, 0.94, r);
	float inner = 0.0;
	if (progress < 0.995) {
		float pw = clamp(progress, 0.02, 0.99);
		inner = smoothstep(pw - 0.04 - aa, pw - 0.02, r) * (1.0 - smoothstep(pw - 0.005, pw + 0.01 + aa, r));
		inner += (1.0 - smoothstep(pw - 0.02, pw, r)) * 0.38;
	}
	float ang = atan(p.y, p.x);
	float ticks = 0.78 + 0.22 * sin(ang * 24.0 + TIME * 2.2);
	float a = outer * ring_a * ticks + disc * fill_a * pulse + inner * 0.92;
	ALBEDO = tint.rgb * 1.5;
	ALPHA = clamp(a, 0.0, 1.0) * clamp(strength * 0.5, 0.0, 1.0);
}