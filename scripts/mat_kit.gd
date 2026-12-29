class_name MatKit
extends RefCounted
## 材质 / 图元小工具（全部程序化，无外部贴图）。

static var _radial_tex: GradientTexture2D
static var _sh_rim: Shader = preload("res://shaders/rim_lit.gdshader")


static func radial_tex() -> GradientTexture2D:
	if _radial_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.28, 0.62, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.72), Color(1, 1, 1, 0.22), Color(1, 1, 1, 0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.width = 128
		t.height = 128
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		_radial_tex = t
	return _radial_tex


## 带霓虹描边的实体材质（英雄/武器主材质）
static func rim_mat(base: Color, rim: Color, rim_energy := 1.6, rim_pow := 3.0, metallic := 0.35, rough := 0.42) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _sh_rim
	m.set_shader_parameter("base_col", base)
	m.set_shader_parameter("rim_col", rim)
	m.set_shader_parameter("rim_energy", rim_energy)
	m.set_shader_parameter("rim_pow", rim_pow)
	m.set_shader_parameter("flash", 0.0)
	m.set_shader_parameter("metallic_v", metallic)
	m.set_shader_parameter("rough_v", rough)
	return m


## 自发光材质（宝石 / 描边条 / 刃口）
static func glow_mat(col: Color, energy := 2.4) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = 0.0
	m.roughness = 0.3
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m


## 纯金属（无描边）
static func metal_mat(col: Color, metallic := 0.85, rough := 0.28) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = rough
	return m


## 粒子 / 拖尾用的加色光点：自写 spark shader（径向柔边光点 + 加色 + billboard），随粒子 COLOR 渐隐
static func spark_mesh(col: Color, gain := 1.5) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/spark.gdshader")
	m.set_shader_parameter("tint", col)
	m.set_shader_parameter("gain", gain)
	q.material = m
	return q


static func lighten(c: Color, amount: float) -> Color:
	return c.lerp(Color(1, 1, 1), clampf(amount, 0.0, 1.0))


static func darken(c: Color, amount: float) -> Color:
	var k: float = 1.0 - clampf(amount, 0.0, 1.0)
	return Color(c.r * k, c.g * k, c.b * k, 1.0)