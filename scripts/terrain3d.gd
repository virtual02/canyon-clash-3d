class_name Terrain3D
extends Node3D
## 3D 峡谷地形（《峡谷争锋 3D 设计书》§4）：
## 地面底板 6000×6000 + 地图外深色底板；三路带状路面（外沿 + 内芯 + 中线微光条）；
## 河道对角水带（半透明蓝 + 流动条纹）；野区走廊；不可行走区六棱柱岩台 + 边界岩壁（MultiMesh）；
## 泉水六棱柱平台 + 队色光环；水晶/塔基座；草丛（半透明深绿六棱柱，玩家进入时 alpha 0.5→0.25）；营地石环 + Boss 暗金圆斑。
## 逻辑坐标 (x, y) → 3D (x, 0, y)；路面顶面 y≈2~3，所有贴地特效画在 y≈6 之上。

const Y_ROAD := 2.0          # 三路外沿顶面
const Y_ROAD_IN := 2.6       # 三路内芯顶面
const Y_JUNGLE := 1.5        # 野区走廊顶面
const Y_RIVER := 1.4         # 河道顶面
const Y_GRASS_TOP := 60.0

var _mat_cache := {}
var _grass_mats: Array = []
var _grass_rects: Array = []
var _rng := RandomNumberGenerator.new()

var _sh_ground: Shader = preload("res://shaders/canyon_ground.gdshader")
var _sh_water: Shader = preload("res://shaders/water.gdshader")
var _sh_circle: Shader = preload("res://shaders/zone_circle.gdshader")
var _sh_dome: Shader = preload("res://shaders/dome.gdshader")


func build(battle) -> void:
	_rng.seed = 20261224
	_build_outer()
	_build_ground()
	_build_lanes()
	_build_jungle()
	_build_river()
	_build_rocks(battle)
	_build_wall()
	_build_bases()
	_build_grass()
	_build_camp_rings()
	_build_tower_pads()


# ============================================================ 材质 / 图元小工具

func _std(col: Color, rough := 0.9, metallic := 0.0, emission := 0.0) -> StandardMaterial3D:
	var key: String = "s|%s|%.2f|%.2f|%.2f" % [str(col), rough, metallic, emission]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metallic
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emission
	_mat_cache[key] = m
	return m


func _mi(parent: Node, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE, shadow := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## 沿逻辑线段铺一条薄板（顶面高度 top_y，厚度 h）
func _slab(a: Vector2, b: Vector2, width: float, h: float, top_y: float, mat: Material) -> MeshInstance3D:
	var d: Vector2 = b - a
	var length: float = d.length() + width
	var box := BoxMesh.new()
	box.size = Vector3(length, h, width)
	var mid: Vector2 = (a + b) * 0.5
	var yaw: float = atan2(-d.y, d.x)
	return _mi(self, box, mat, Vector3(mid.x, top_y - h * 0.5, mid.y), Vector3(0.0, yaw, 0.0))


func _disc(p: Vector2, radius: float, h: float, top_y: float, mat: Material, segs := 36) -> MeshInstance3D:
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = h
	cyl.radial_segments = segs
	cyl.rings = 1
	return _mi(self, cyl, mat, Vector3(p.x, top_y - h * 0.5, p.y))


func _ground_ring(p: Vector2, radius: float, col: Color, strength: float, fill_a: float, y := 4.0, ring_a := 0.9) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(radius * 2.0, radius * 2.0)
	var m := ShaderMaterial.new()
	m.shader = _sh_circle
	m.set_shader_parameter("tint", col)
	m.set_shader_parameter("strength", strength)
	m.set_shader_parameter("fill_a", fill_a)
	m.set_shader_parameter("ring_a", ring_a)
	m.set_shader_parameter("progress", 1.0)
	m.set_shader_parameter("pulse", 1.0)
	var mi := _mi(self, q, m, Vector3(p.x, y, p.y), Vector3(-PI * 0.5, 0.0, 0.0))
	return mi


# ============================================================ 底板 / 地面

func _build_outer() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(14000.0, 14000.0)
	_mi(self, plane, _std(Color(0.028, 0.034, 0.058), 0.95, 0.0), Vector3(3000.0, -40.0, 3000.0))


func _build_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(Data.WORLD, Data.WORLD)
	var m := ShaderMaterial.new()
	m.shader = _sh_ground
	_mi(self, plane, m, Vector3(Data.WORLD * 0.5, 0.0, Data.WORLD * 0.5))


# ============================================================ 三路

func _build_lanes() -> void:
	var outer_mat := _std(Color(0.245, 0.305, 0.43), 0.86, 0.1)
	var inner_mat := _std(Color(0.185, 0.23, 0.335), 0.82, 0.14)
	var strip_mat := _std(Color(0.42, 0.58, 0.86), 0.5, 0.2, 0.72)
	var edge_mat := _std(Color(0.26, 0.38, 0.64), 0.5, 0.2, 0.55)
	for lane in Data.LANES:
		for i in range(lane.size() - 1):
			var a: Vector2 = lane[i]
			var b: Vector2 = lane[i + 1]
			_slab(a, b, Data.LANE_HALF * 2.0 + 18.0, 4.0, Y_ROAD, outer_mat)
			_slab(a, b, Data.LANE_HALF * 2.0, 4.0, Y_ROAD_IN, inner_mat)
			_slab(a, b, 16.0, 0.5, Y_ROAD_IN + 0.15, strip_mat)
			var d: Vector2 = (b - a).normalized()
			var perp := Vector2(-d.y, d.x)
			var hw: float = Data.LANE_HALF + 6.0
			_slab(a + perp * hw, b + perp * hw, 7.0, 0.6, Y_ROAD_IN + 0.2, edge_mat)
			_slab(a - perp * hw, b - perp * hw, 7.0, 0.6, Y_ROAD_IN + 0.2, edge_mat)
		for p in lane:
			_disc(p, Data.LANE_HALF + 9.0, 4.0, Y_ROAD, outer_mat, 40)
			_disc(p, Data.LANE_HALF, 4.0, Y_ROAD_IN, inner_mat, 40)
	# 基地连接段
	var base_mat := _std(Color(0.15, 0.175, 0.26), 0.86, 0.15)
	for team in 2:
		_slab(Data.FOUNTAIN[team], Data.CRYSTAL_POS[team], 220.0, 4.0, 1.9, base_mat)
		_disc(Data.CRYSTAL_POS[team], 110.0, 4.0, 1.9, base_mat, 32)


# ============================================================ 野区

func _build_jungle() -> void:
	var jm := _std(Color(0.075, 0.12, 0.145), 0.9, 0.06)
	for s in Data.all_jungle_segs():
		_slab(s[0], s[1], Data.JUNGLE_HALF * 2.0, 4.0, Y_JUNGLE, jm)
		_disc(s[0], Data.JUNGLE_HALF, 4.0, Y_JUNGLE, jm, 24)
		_disc(s[1], Data.JUNGLE_HALF, 4.0, Y_JUNGLE, jm, 24)


# ============================================================ 河道

func _water_mat(tint: Color, stripe: Color, alpha: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _sh_water
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("stripe_col", stripe)
	m.set_shader_parameter("alpha", alpha)
	return m


func _build_river() -> void:
	var a: Vector2 = Data.RIVER[0]
	var b: Vector2 = Data.RIVER[1]
	var outer := _water_mat(Color(0.07, 0.24, 0.33), Color(0.3, 0.58, 0.66), 0.55)
	var inner := _water_mat(Color(0.045, 0.165, 0.245), Color(0.28, 0.56, 0.64), 0.62)
	_slab(a, b, Data.RIVER_HALF * 2.0 + 24.0, 3.0, Y_RIVER, outer)
	_slab(a, b, Data.RIVER_HALF * 2.0, 3.0, Y_RIVER + 0.25, inner)


# ============================================================ 岩台 / 边界岩壁（MultiMesh）

func _rock_multimesh(list: Array, mat: Material) -> void:
	if list.is_empty():
		return
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.74
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.radial_segments = 6
	cyl.rings = 1
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cyl
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mmi.custom_aabb = AABB(Vector3(-400, -100, -400), Vector3(6800, 500, 6800))
	add_child(mmi)


func _all_blocked(battle, c: Vector2, r: float) -> bool:
	var offs := [Vector2.ZERO, Vector2(r, 0), Vector2(-r, 0), Vector2(0, r), Vector2(0, -r),
		Vector2(r, r) * 0.7071, Vector2(-r, r) * 0.7071, Vector2(r, -r) * 0.7071, Vector2(-r, -r) * 0.7071]
	for o in offs:
		var p: Vector2 = c + o
		if p.x < 70.0 or p.y < 70.0 or p.x > Data.WORLD - 70.0 or p.y > Data.WORLD - 70.0:
			return false
		if battle.is_walkable(p, 0.0):
			return false
	return true


func _near_special(c: Vector2) -> bool:
	for g in Data.GRASS:
		if c.distance_to(g["pos"]) < 230.0:
			return true
	for cd in Data.CAMPS:
		if c.distance_to(cd["pos"]) < 230.0:
			return true
	for bd in Data.BOSSES:
		if c.distance_to(bd["pos"]) < 400.0:
			return true
	for team in 2:
		if c.distance_to(Data.FOUNTAIN[team]) < 520.0 or c.distance_to(Data.CRYSTAL_POS[team]) < 260.0:
			return true
	for td in Data.TOWERS:
		if c.distance_to(td["pos"]) < 170.0:
			return true
	return false


func _build_rocks(battle) -> void:
	var list: Array = []
	var step := 280.0
	var y := 170.0
	while y < Data.WORLD - 100.0:
		var x := 170.0
		while x < Data.WORLD - 100.0:
			var c := Vector2(x, y)
			if not _near_special(c) and _all_blocked(battle, c, 150.0):
				var jit := Vector2(_rng.randf_range(-26.0, 26.0), _rng.randf_range(-26.0, 26.0))
				var r: float = _rng.randf_range(84.0, 112.0)
				var h: float = _rng.randf_range(42.0, 86.0)
				var origin := Vector3(c.x + jit.x, h * 0.5 - 14.0, c.y + jit.y)
				var yaw: float = _rng.randf_range(0.0, TAU)
				var basis := Basis(Vector3.UP, yaw).scaled(Vector3(r, h, r))
				list.append(Transform3D(basis, origin))
			x += step
		y += step
	_rock_multimesh(list, _std(Color(0.105, 0.125, 0.19), 0.92, 0.06))


func _build_wall() -> void:
	var list: Array = []
	var lo := -46.0
	var hi := 6046.0
	var step := 236.0
	var pos := lo
	while pos <= hi:
		for side in 4:
			var p := Vector2(pos, lo) if side == 0 else (Vector2(pos, hi) if side == 1 else (Vector2(lo, pos) if side == 2 else Vector2(hi, pos)))
			var r: float = _rng.randf_range(118.0, 150.0)
			var h: float = _rng.randf_range(175.0, 230.0)
			var origin := Vector3(p.x + _rng.randf_range(-20.0, 20.0), h * 0.5 - 24.0, p.y + _rng.randf_range(-20.0, 20.0))
			var basis := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3(r, h, r))
			list.append(Transform3D(basis, origin))
		pos += step
	_rock_multimesh(list, _std(Color(0.12, 0.145, 0.22), 0.9, 0.08))


# ============================================================ 基地 / 泉水

func _build_bases() -> void:
	for team in 2:
		var tc: Color = Data.TEAM_COLORS[team]
		var fc: Vector2 = Data.FOUNTAIN[team]
		var base_mat := _std(Color(tc.r * 0.22, tc.g * 0.22, tc.b * 0.26), 0.72, 0.25)
		var inner_mat := _std(Color(tc.r * 0.3, tc.g * 0.3, tc.b * 0.36), 0.6, 0.2, 0.25)
		# 泉水六棱柱平台 半径 430 高 10 + 内泉眼（半径 FOUNTAIN_R）
		_disc(fc, Data.BASE_R, 10.0, 10.0, base_mat, 6)
		_disc(fc, Data.FOUNTAIN_R, 5.0, 13.0, inner_mat, 40)
		# 队色发光环
		var tor := TorusMesh.new()
		tor.inner_radius = Data.BASE_R - 24.0
		tor.outer_radius = Data.BASE_R - 8.0
		tor.rings = 64
		tor.ring_segments = 6
		_mi(self, tor, MatKit.glow_mat(MatKit.darken(tc, 0.15), 0.95), Vector3(fc.x, 11.0, fc.y))
		var tor2 := TorusMesh.new()
		tor2.inner_radius = Data.FOUNTAIN_R - 8.0
		tor2.outer_radius = Data.FOUNTAIN_R + 2.0
		tor2.rings = 48
		tor2.ring_segments = 6
		_mi(self, tor2, MatKit.glow_mat(MatKit.lighten(tc, 0.15), 1.0), Vector3(fc.x, 14.0, fc.y))
		# 水晶基座
		var cp: Vector2 = Data.CRYSTAL_POS[team]
		_disc(cp, 150.0, 6.0, 6.0, base_mat, 6)
		_ground_ring(cp, 156.0, tc, 0.9, 0.03, 7.0)
		# 基地范围淡圈
		_ground_ring(fc, Data.BASE_R, tc, 0.45, 0.02, 4.0)


# ============================================================ 草丛

func _build_grass() -> void:
	for g in Data.GRASS:
		var c: Vector2 = g["pos"]
		var s: Vector2 = g["size"]
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.1, 0.4, 0.3, 0.55)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.82
		m.metallic = 0.0
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.emission_enabled = true
		m.emission = Color(0.18, 0.62, 0.45)
		m.emission_energy_multiplier = 0.3
		_grass_mats.append(m)
		_grass_rects.append(Rect2(c - s * 0.5, s))
		var n: int = _rng.randi_range(3, 6)
		for i in n:
			var mr: float = _rng.randf_range(38.0, 56.0)
			var px: float = c.x + _rng.randf_range(-0.5, 0.5) * maxf(s.x - mr * 2.0, 10.0)
			var py: float = c.y + _rng.randf_range(-0.5, 0.5) * maxf(s.y - mr * 2.0, 10.0)
			var cyl := CylinderMesh.new()
			cyl.top_radius = mr * 0.86
			cyl.bottom_radius = mr
			cyl.height = Y_GRASS_TOP
			cyl.radial_segments = 6
			cyl.rings = 1
			_mi(self, cyl, m, Vector3(px, Y_GRASS_TOP * 0.5 + 1.0, py), Vector3(0.0, _rng.randf_range(0.0, TAU), 0.0))


# ============================================================ 野怪营地石环 / Boss 圆斑 / 塔基座

func _build_camp_rings() -> void:
	var stone := _std(Color(0.16, 0.17, 0.24), 0.86, 0.22)
	for cd in Data.CAMPS:
		var p: Vector2 = cd["pos"]
		var tor := TorusMesh.new()
		tor.inner_radius = 104.0
		tor.outer_radius = 122.0
		tor.rings = 36
		tor.ring_segments = 6
		_mi(self, tor, stone, Vector3(p.x, 8.0, p.y))
		var col := Color(0.35, 0.62, 1.0) if cd["kind"] == "blue_buff" else (Color(1.0, 0.42, 0.36) if cd["kind"] == "red_buff" else Data.NEUTRAL_COLOR)
		_ground_ring(p, 112.0, col, 0.5, 0.04, 3.5, 0.7)
	for bd in Data.BOSSES:
		var bp: Vector2 = bd["pos"]
		_disc(bp, 320.0, 3.0, 3.0, _std(Color(0.16, 0.13, 0.07), 0.8, 0.3), 40)
		var tor2 := TorusMesh.new()
		tor2.inner_radius = 300.0
		tor2.outer_radius = 330.0
		tor2.rings = 56
		tor2.ring_segments = 6
		_mi(self, tor2, MatKit.glow_mat(Color(0.85, 0.66, 0.3), 0.9), Vector3(bp.x, 4.5, bp.y))
		_ground_ring(bp, 320.0, Color(0.9, 0.7, 0.32), 0.55, 0.03, 4.0)


func _build_tower_pads() -> void:
	for td in Data.TOWERS:
		var p: Vector2 = td["pos"]
		var tc: Color = Data.TEAM_COLORS[int(td["team"])]
		var m := _std(Color(tc.r * 0.2, tc.g * 0.2, tc.b * 0.26), 0.75, 0.25)
		_disc(p, 86.0, 6.0, 5.0, m, 6)


# ============================================================ 每帧：草丛半透明

func sync(battle) -> void:
	var p = battle.player
	var pp := Vector2(-9999.0, -9999.0)
	if p != null and is_instance_valid(p):
		pp = p.position
	for i in _grass_mats.size():
		var inside: bool = _grass_rects[i].has_point(pp)
		var m: StandardMaterial3D = _grass_mats[i]
		var a_target: float = 0.25 if inside else 0.55
		var c: Color = m.albedo_color
		if absf(c.a - a_target) > 0.002:
			c.a = lerpf(c.a, a_target, 0.25)
			m.albedo_color = c
			m.emission_energy_multiplier = lerpf(m.emission_energy_multiplier, 0.14 if inside else 0.3, 0.25)