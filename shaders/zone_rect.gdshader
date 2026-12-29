shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

// 技能地面矩形（火墙 / 瞄准直线指示）：填充 + 发光描边（UV.x 沿长度、UV.y 跨宽度）
uniform vec4 tint : source_color = vec4(1.0, 0.45, 0.2, 1.0);
uniform float strength = 1.2;
uniform float fill = 0.2;
uniform float border = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	float bx = min(UV.x, 1.0 - UV.x);
	float by = min(UV.y, 1.0 - UV.y);
	float e = min(bx * 18.0, by);
	float edge = 1.0 - smoothstep(0.0, 0.055, e);
	float q = noise(vec2(UV.x * 42.0, UV.y * 6.0 - TIME * 2.3)) * 0.62 + noise(vec2(UV.x * 96.0 + TIME * 0.9, UV.y * 13.0 - TIME * 1.1)) * 0.38;
	float flames = smoothstep(0.3, 0.86, q + 0.2 * sin(UV.x * 88.0 + TIME * 5.0));
	float body = fill * (0.55 + 0.9 * flames);
	float a = edge * border * 0.95 + body;
	ALBEDO = mix(tint.rgb, vec3(1.0, 0.86, 0.6), flames * fill * 2.2) * 1.5;
	ALPHA = clamp(a, 0.0, 1.0) * clamp(strength * 0.5, 0.0, 1.0);
}