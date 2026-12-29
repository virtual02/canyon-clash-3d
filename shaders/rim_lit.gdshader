shader_type spatial;

// 英雄/武器通用材质：实体底色 + 视角边缘霓虹描边 + 受击/爆发高光（flash）
uniform vec4 base_col : source_color = vec4(0.3, 0.4, 0.6, 1.0);
uniform vec4 rim_col : source_color = vec4(0.6, 0.9, 1.0, 1.0);
uniform float rim_energy = 1.6;
uniform float rim_pow = 3.0;
uniform float flash = 0.0;
uniform float metallic_v = 0.35;
uniform float rough_v = 0.42;

void fragment() {
	float f = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), rim_pow);
	ALBEDO = base_col.rgb;
	ROUGHNESS = rough_v;
	METALLIC = metallic_v;
	EMISSION = rim_col.rgb * (f * rim_energy + flash * 1.6);
}