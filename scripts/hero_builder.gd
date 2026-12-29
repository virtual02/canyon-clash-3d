class_name HeroBuilder
extends RefCounted
## 程序化 3D 英雄 + 武器构建器（全部用 Godot 内置图元 + 自写 shader，无外部模型/贴图）。
## 局部坐标：脚底 y=0，面朝 +Z（朝向镜头），身高约 1.98 m。

const HERO_IDS := ["tiebi", "yanshuang", "lingyu", "wuhen", "xi"]
const HERO_NAMES := ["铁壁", "炎霜", "翎羽", "无痕", "曦"]
const HERO_ROLES := ["坦克", "法师", "射手", "刺客", "辅助"]
const HERO_COLORS := [Color(0.62, 0.74, 1.0), Color(1.0, 0.58, 0.28), Color(0.48, 0.95, 0.68), Color(0.78, 0.58, 1.0), Color(1.0, 0.86, 0.52)]
const WEAPON_NAMES := ["霜铁壁垒 + 碎冰重锤", "焚星法杖", "逐风长弓", "双生影刃", "晨星权杖"]
const ULT_NAMES := ["不动如山", "陨星", "鹰眼", "斩杀", "群体庇护"]


# ============================================================ 图元 / 材质小工具

static func _capsule(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = 14
	m.rings = 4
	return m


static func _sphere(r: float, seg := 18) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = seg
	m.rings = int(seg * 0.5) + 1
	return m


static func _box(x: float, y: float, z: float) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = Vector3(x, y, z)
	return m


static func _cyl(rt: float, rb: float, h: float, seg := 18) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = rt
	m.bottom_radius = rb
	m.height = h
	m.radial_segments = seg
	m.rings = 1
	return m


static func _torus(inner: float, outer: float, rings := 28, ring_seg := 8) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	m.rings = rings
	m.ring_segments = ring_seg
	return m


static func _prism(sx: float, h: float, sz: float) -> PrismMesh:
	var m := PrismMesh.new()
	m.size = Vector3(sx, h, sz)
	m.left_to_right = 0.5
	return m


static func _mi(parent: Node, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


static func _seg(parent: Node, a: Vector3, b: Vector3, r: float, mat: Material) -> MeshInstance3D:
	# 在 a、b 两点之间放一根圆柱（弓臂 / 弓弦等斜向细杆）
	var d: Vector3 = b - a
	var mi := MeshInstance3D.new()
	mi.mesh = _cyl(r, r, maxf(d.length(), 0.01), 10)
	mi.material_override = mat
	mi.transform = Transform3D(Basis(Quaternion(Vector3.UP, d.normalized())), (a + b) * 0.5)
	parent.add_child(mi)
	return mi


static func _rim(rig: Dictionary, base: Color, rim: Color, energy := 1.6, pw := 2.8, metallic := 0.35, rough := 0.42) -> ShaderMaterial:
	var m := MatKit.rim_mat(base, rim, energy, pw, metallic, rough)
	rig["rim_mats"].append(m)
	return m


static func _add_legs(vis: Node3D, m_cloth: Material, m_boot: Material, m_trim: Material) -> void:
	for side in [-1.0, 1.0]:
		_mi(vis, _capsule(0.105, 0.84), m_cloth, Vector3(0.135 * side, 0.52, 0.0))
		_mi(vis, _box(0.18, 0.11, 0.32), m_boot, Vector3(0.135 * side, 0.06, 0.05))
		_mi(vis, _torus(0.10, 0.132, 18, 6), m_trim, Vector3(0.135 * side, 0.70, 0.0))


static func _add_torso(vis: Node3D, m_body: Material, m_metal: Material, m_trim: Material, chest_w := 0.38) -> void:
	_mi(vis, _capsule(0.235, 0.74), m_body, Vector3(0.0, 1.30, 0.0))
	_mi(vis, _box(0.44, 0.18, 0.27), m_metal, Vector3(0.0, 0.97, 0.0))
	_mi(vis, _box(0.45, 0.05, 0.29), m_trim, Vector3(0.0, 1.03, 0.0))
	_mi(vis, _box(chest_w, 0.25, 0.07), m_metal, Vector3(0.0, 1.46, 0.2))
	_mi(vis, _box(chest_w * 0.62, 0.035, 0.03), m_trim, Vector3(0.0, 1.50, 0.245))


static func _add_head(vis: Node3D, m_skin: Material, m_glow: Material, m_metal: Material) -> Node3D:
	_mi(vis, _cyl(0.07, 0.085, 0.12), m_skin, Vector3(0.0, 1.68, 0.0))
	var hd := Node3D.new()
	hd.position = Vector3(0.0, 1.82, 0.0)
	vis.add_child(hd)
	_mi(hd, _sphere(0.158), m_skin)
	_mi(hd, _box(0.215, 0.05, 0.05), m_glow, Vector3(0.0, 0.02, 0.136))
	_mi(hd, _box(0.05, 0.12, 0.12), m_metal, Vector3(0.155, 0.0, 0.0))
	_mi(hd, _box(0.05, 0.12, 0.12), m_metal, Vector3(-0.155, 0.0, 0.0))
	return hd


static func _add_arm(vis: Node3D, side: float, m_body: Material, m_metal: Material, m_trim: Material, m_glove: Material) -> Dictionary:
	var pivot := Node3D.new()
	pivot.position = Vector3(0.35 * side, 1.56, 0.0)
	vis.add_child(pivot)
	_mi(pivot, _sphere(0.125), m_body)
	_mi(pivot, _box(0.25, 0.11, 0.29), m_metal, Vector3(0.05 * side, 0.095, 0.0))
	_mi(pivot, _box(0.26, 0.035, 0.30), m_trim, Vector3(0.05 * side, 0.155, 0.0))
	_mi(pivot, _capsule(0.08, 0.42), m_body, Vector3(0.0, -0.23, 0.0))
	_mi(pivot, _sphere(0.088), m_metal, Vector3(0.0, -0.45, 0.0))
	_mi(pivot, _capsule(0.07, 0.4), m_body, Vector3(0.0, -0.65, 0.0))
	_mi(pivot, _torus(0.072, 0.097, 16, 6), m_trim, Vector3(0.0, -0.56, 0.0))
	var hand := Node3D.new()
	hand.position = Vector3(0.0, -0.86, 0.0)
	pivot.add_child(hand)
	_mi(hand, _sphere(0.082), m_glove)
	return {"pivot": pivot, "hand": hand}


## 给手挂一个"世界竖直"的武器容器 w：先把手臂转到 pose，再让 w 反向抵消手臂旋转，
## 这样武器在 w 内部永远按"把手朝 +Y、正面朝 +Z"来摆。
static func _grip(arm: Dictionary, pose: Vector3) -> Node3D:
	var pivot: Node3D = arm["pivot"]
	pivot.rotation = pose
	var w := Node3D.new()
	w.rotation = -pose
	(arm["hand"] as Node3D).add_child(w)
	return w


static func _add_robe(vis: Node3D, m_cloth: Material, m_trim: Material, top_r: float, bot_r: float, h: float, y: float) -> void:
	_mi(vis, _cyl(top_r, bot_r, h, 22), m_cloth, Vector3(0.0, y, 0.0))
	_mi(vis, _torus(bot_r - 0.02, bot_r + 0.028, 32, 8), m_trim, Vector3(0.0, y - h * 0.5 + 0.03, 0.0))


static func _cape(vis: Node3D, m_cloth: Material, w: float, h: float, z := -0.2, y := 1.15, tilt := 0.16) -> MeshInstance3D:
	return _mi(vis, _box(w, h, 0.035), m_cloth, Vector3(0.0, y, z), Vector3(tilt, 0.0, 0.0))


static func _wing_quad(vis: Node3D, mat: Material, pos: Vector3, rot: Vector3, scl: Vector3) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vis.add_child(mi)
	return mi


static func _wing_mat(col: Color, gain := 0.7) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/wing.gdshader")
	m.set_shader_parameter("tint", col)
	m.set_shader_parameter("gain", gain)
	return m


# ============================================================ 入口：按英雄 id 构建

static func build(id: String) -> Dictionary:
	match id:
		"tiebi":
			return _build_tiebi()
		"yanshuang":
			return _build_yanshuang()
		"lingyu":
			return _build_lingyu()
		"wuhen":
			return _build_wuhen()
		_:
			return _build_xi()


static func _new_rig(id: String) -> Dictionary:
	var idx: int = HERO_IDS.find(id)
	var col: Color = HERO_COLORS[idx]
	var root := Node3D.new()
	root.name = "Hero_" + id
	var visual := Node3D.new()
	visual.name = "Visual"
	root.add_child(visual)
	return {
		"id": id, "index": idx, "color": col, "root": root, "visual": visual,
		"ult_t": -1.0, "rim_mats": [], "base_pose": {},
		"extras": {}, "name": HERO_NAMES[idx], "role": HERO_ROLES[idx],
	}


# ============================================================ 铁壁（坦克）：霜铁壁垒 + 碎冰重锤

static func _build_tiebi() -> Dictionary:
	var rig := _new_rig("tiebi")
	var col: Color = rig["color"]
	var vis: Node3D = rig["visual"]
	var m_body := _rim(rig, MatKit.darken(col, 0.42), col, 1.25, 2.4, 0.5, 0.38)
	var m_cloth := _rim(rig, MatKit.darken(col, 0.76), col, 0.8, 3.2, 0.0, 0.8)
	var m_trim := _rim(rig, MatKit.darken(col, 0.05), MatKit.lighten(col, 0.22), 1.15, 2.0, 0.5, 0.28)
	var m_metal := _rim(rig, Color(0.38, 0.43, 0.54), col, 1.1, 2.8, 0.85, 0.28)
	var m_skin := _rim(rig, Color(0.56, 0.6, 0.7), col, 0.45, 4.0, 0.0, 0.6)
	var m_hot := MatKit.glow_mat(MatKit.lighten(col, 0.35), 2.0)
	var m_ice := MatKit.glow_mat(Color(0.72, 0.92, 1.0), 1.5)

	_add_legs(vis, m_cloth, m_metal, m_trim)
	_add_torso(vis, m_body, m_metal, m_trim, 0.44)
	# 裙甲 4 片
	for k in 4:
		var ang: float = -0.9 + k * 0.6
		_mi(vis, _box(0.2, 0.34, 0.05), m_metal, Vector3(sin(ang) * 0.25, 0.84, cos(ang) * 0.2), Vector3(0.18, ang, 0.0), Vector3(1, 1, 1))
	# 披风
	_cape(vis, m_cloth, 0.62, 0.86, -0.22, 1.16, 0.14)
	_mi(vis, _box(0.5, 0.035, 0.045), m_trim, Vector3(0.0, 0.76, -0.3))
	# 头 + 骑士盔（额甲 + 冰晶盔饰）
	var hd := _add_head(vis, m_skin, m_hot, m_metal)
	_mi(hd, _box(0.34, 0.1, 0.24), m_metal, Vector3(0.0, 0.145, 0.0))
	_mi(hd, _box(0.05, 0.2, 0.42), m_trim, Vector3(0.0, 0.27, -0.02))
	_mi(hd, _prism(0.08, 0.24, 0.16), m_ice, Vector3(0.0, 0.32, 0.22))

	# 手臂
	var arm_l := _add_arm(vis, -1.0, m_body, m_metal, m_trim, m_metal)   # 屏幕左：盾
	var arm_r := _add_arm(vis, 1.0, m_body, m_metal, m_trim, m_metal)    # 屏幕右：锤
	var pose_l := Vector3(-0.42, 0.30, -0.16)
	var pose_r := Vector3(-0.22, 0.0, 0.14)
	rig["base_pose"] = {"arm_l": pose_l, "arm_r": pose_r}
	rig["arm_l"] = arm_l["pivot"]
	rig["arm_r"] = arm_r["pivot"]

	# —— 盾：六棱塔盾（面朝 +Z）+ 冰晶核心 + 边框
	var wl := _grip(arm_l, pose_l)
	_mi(wl, _cyl(0.5, 0.5, 0.09, 6), m_metal, Vector3(-0.02, 0.1, 0.16), Vector3(PI * 0.5, 0.0, 0.0))
	_mi(wl, _cyl(0.38, 0.38, 0.035, 6), m_body, Vector3(-0.02, 0.1, 0.225), Vector3(PI * 0.5, 0.0, 0.0))
	_mi(wl, _torus(0.43, 0.47, 6, 6), m_trim, Vector3(-0.02, 0.1, 0.212), Vector3(PI * 0.5, 0.0, 0.0))
	_mi(wl, _box(0.07, 0.62, 0.03), m_trim, Vector3(-0.02, 0.1, 0.25))
	_mi(wl, _box(0.46, 0.07, 0.03), m_trim, Vector3(-0.02, 0.1, 0.25))
	var core := _mi(wl, _sphere(0.11, 12), m_ice, Vector3(-0.02, 0.1, 0.26))
	for k in 3:
		_mi(wl, _prism(0.06, 0.2, 0.06), m_ice, Vector3(-0.2 + k * 0.18, 0.46 - absf(k - 1) * 0.04, 0.14), Vector3(0.0, 0.0, 0.0))

	# —— 锤：长柄 + 锤头 + 冰晶刺 + 发光核心
	var wr := _grip(arm_r, pose_r)
	var hb := Node3D.new()
	hb.position = Vector3(0.1, 0.02, 0.0)
	hb.rotation = Vector3(0.0, 0.0, -0.1)
	wr.add_child(hb)
	_mi(hb, _cyl(0.04, 0.045, 0.94), m_metal, Vector3(0.0, 0.3, 0.0))
	_mi(hb, _cyl(0.06, 0.06, 0.05, 12), m_trim, Vector3(0.0, -0.02, 0.0))
	_mi(hb, _cyl(0.055, 0.055, 0.06, 12), m_trim, Vector3(0.0, 0.68, 0.0))
	_mi(hb, _box(0.5, 0.3, 0.3), m_metal, Vector3(0.0, 0.82, 0.0))
	_mi(hb, _box(0.54, 0.055, 0.34), m_trim, Vector3(0.0, 0.96, 0.0))
	_mi(hb, _box(0.54, 0.055, 0.34), m_trim, Vector3(0.0, 0.68, 0.0))
	_mi(hb, _box(0.12, 0.2, 0.34), m_hot, Vector3(0.0, 0.82, 0.0))
	for k in 4:
		var sx: float = -1.0 if k < 2 else 1.0
		_mi(hb, _prism(0.1, 0.2, 0.12), m_ice, Vector3(0.34 * sx, 0.82, 0.0), Vector3(0.0, 0.0, sx * PI * 0.5))
	_mi(hb, _prism(0.1, 0.2, 0.12), m_ice, Vector3(0.0, 0.82, 0.24), Vector3(PI * 0.5, 0.0, 0.0))

	rig["extras"] = {"shield_core": core, "hammer": hb, "shield": wl}
	return rig


# ============================================================ 炎霜（法师）：焚星法杖 + 悬浮火焰球

static func _build_yanshuang() -> Dictionary:
	var rig := _new_rig("yanshuang")
	var col: Color = rig["color"]
	var vis: Node3D = rig["visual"]
	var m_body := _rim(rig, MatKit.darken(col, 0.5), col, 1.25, 2.4, 0.2, 0.5)
	var m_cloth := _rim(rig, MatKit.darken(col, 0.8), col, 0.9, 3.0, 0.0, 0.8)
	var m_trim := _rim(rig, MatKit.darken(col, 0.05), MatKit.lighten(col, 0.22), 1.2, 2.0, 0.4, 0.3)
	var m_gold := _rim(rig, Color(0.5, 0.36, 0.16), MatKit.lighten(col, 0.2), 1.3, 2.6, 0.85, 0.28)
	var m_skin := _rim(rig, Color(0.58, 0.58, 0.68), col, 0.45, 4.0, 0.0, 0.6)
	var m_hot := MatKit.glow_mat(Color(1.0, 0.72, 0.3), 2.1)

	# 长袍（下摆一直盖到地面）
	_add_robe(vis, m_cloth, m_trim, 0.24, 0.5, 1.06, 0.55)
	_mi(vis, _torus(0.3, 0.34, 32, 8), m_trim, Vector3(0.0, 0.42, 0.0))
	_add_torso(vis, m_body, m_gold, m_trim, 0.3)
	_cape(vis, m_cloth, 0.56, 1.0, -0.21, 1.1, 0.2)
	# 肩部飘带
	for side in [-1.0, 1.0]:
		_mi(vis, _capsule(0.06, 0.8), m_trim, Vector3(0.3 * side, 1.44, -0.12), Vector3(0.5, 0.0, 0.22 * side))
	# 头 + 法师冠（悬浮小环 + 双角 + 背后长发）
	var hd := _add_head(vis, m_skin, m_hot, m_gold)
	_mi(hd, _sphere(0.15, 14), m_cloth, Vector3(0.0, 0.03, -0.12), Vector3.ZERO, Vector3(1.15, 1.2, 0.8))
	_mi(hd, _box(0.44, 1.0, 0.1), m_cloth, Vector3(0.0, -0.62, -0.24), Vector3(0.2, 0.0, 0.0))
	_mi(hd, _capsule(0.06, 0.56), m_cloth, Vector3(0.0, -0.42, -0.34), Vector3(0.26, 0.0, 0.0))
	for side in [-1.0, 1.0]:
		_mi(hd, _prism(0.1, 0.34, 0.1), m_gold, Vector3(0.17 * side, 0.24, 0.0), Vector3(0.0, 0.0, -0.5 * side))
	var halo := _mi(hd, _torus(0.17, 0.2, 24, 6), m_trim, Vector3(0.0, 0.3, 0.0), Vector3(PI * 0.5, 0.0, 0.0))

	# 手臂
	var arm_l := _add_arm(vis, -1.0, m_body, m_gold, m_trim, m_skin)   # 屏幕左：托火球
	var arm_r := _add_arm(vis, 1.0, m_body, m_gold, m_trim, m_skin)     # 屏幕右：法杖
	var pose_l := Vector3(-1.18, 0.0, -0.22)
	var pose_r := Vector3(-0.46, 0.0, 0.2)
	rig["base_pose"] = {"arm_l": pose_l, "arm_r": pose_r}
	rig["arm_l"] = arm_l["pivot"]
	rig["arm_r"] = arm_r["pivot"]

	# —— 法杖：长杆 + 月牙环 + 悬浮炎晶 + 双向旋转光环
	var wr := _grip(arm_r, pose_r)
	_mi(wr, _cyl(0.032, 0.04, 2.0, 12), m_gold, Vector3(0.0, 0.5, 0.0))
	_mi(wr, _cyl(0.05, 0.05, 0.08, 12), m_trim, Vector3(0.0, -0.36, 0.0))
	_mi(wr, _cyl(0.05, 0.05, 0.08, 12), m_trim, Vector3(0.0, 0.02, 0.0))
	_mi(wr, _cyl(0.045, 0.06, 0.1, 12), m_trim, Vector3(0.0, 1.42, 0.0))
	# 月牙（用两段弧环叠出 C 形）
	_mi(wr, _torus(0.15, 0.195, 28, 8), m_gold, Vector3(0.0, 1.66, 0.0), Vector3(PI * 0.5, 0.0, -0.6), Vector3(1.0, 1.0, 1.0))
	_mi(wr, _torus(0.2, 0.235, 28, 6), m_trim, Vector3(0.0, 1.66, 0.0), Vector3(PI * 0.5 - 0.25, 0.35, 0.0))
	# 炎晶（上下对尖的八面体）
	var crystal := Node3D.new()
	crystal.position = Vector3(0.0, 1.66, 0.0)
	wr.add_child(crystal)
	_mi(crystal, _cyl(0.0, 0.085, 0.17, 6), m_hot, Vector3(0.0, 0.085, 0.0))
	_mi(crystal, _cyl(0.085, 0.0, 0.17, 6), m_hot, Vector3(0.0, -0.085, 0.0))
	# 两条旋转光环
	var ring1 := _mi(wr, _torus(0.27, 0.3, 32, 6), m_trim, Vector3(0.0, 1.66, 0.0), Vector3(1.05, 0.0, 0.35))
	var ring2 := _mi(wr, _torus(0.35, 0.375, 32, 6), m_trim, Vector3(0.0, 1.66, 0.0), Vector3(-0.6, 0.0, 1.2))
	var wlight := OmniLight3D.new()
	wlight.light_color = Color(1.0, 0.62, 0.3)
	wlight.light_energy = 0.6
	wlight.omni_range = 3.0
	wlight.position = Vector3(0.0, 1.66, 0.05)
	wr.add_child(wlight)

	# —— 左手：悬浮火焰球 + 小环
	var wl := _grip(arm_l, pose_l)
	var orb := Node3D.new()
	orb.position = Vector3(0.0, 0.12, 0.06)
	wl.add_child(orb)
	_mi(orb, _sphere(0.145, 16), MatKit.glow_mat(Color(1.0, 0.66, 0.26), 2.2), Vector3.ZERO)
	_mi(orb, _torus(0.2, 0.228, 28, 6), m_trim, Vector3.ZERO, Vector3(0.9, 0.0, 0.4))
	_mi(orb, _torus(0.25, 0.268, 28, 6), m_trim, Vector3.ZERO, Vector3(-0.5, 0.0, 1.1))
	var olight := OmniLight3D.new()
	olight.light_color = Color(1.0, 0.58, 0.26)
	olight.light_energy = 0.8
	olight.omni_range = 3.6
	orb.add_child(olight)
	rig["extras"] = {"crystal": crystal, "ring1": ring1, "ring2": ring2, "orb": orb, "halo": halo, "staff": wr}
	rig["spinners"] = [ring1, ring2]
	return rig


# ============================================================ 翎羽（射手）：逐风长弓 + 箭袋

static func _build_lingyu() -> Dictionary:
	var rig := _new_rig("lingyu")
	var col: Color = rig["color"]
	var vis: Node3D = rig["visual"]
	var m_body := _rim(rig, MatKit.darken(col, 0.48), col, 1.25, 2.4, 0.3, 0.45)
	var m_cloth := _rim(rig, MatKit.darken(col, 0.8), col, 0.9, 3.0, 0.0, 0.8)
	var m_trim := _rim(rig, MatKit.darken(col, 0.05), MatKit.lighten(col, 0.22), 1.15, 2.0, 0.4, 0.3)
	var m_leather := _rim(rig, Color(0.3, 0.26, 0.22), col, 0.8, 3.0, 0.1, 0.7)
	var m_skin := _rim(rig, Color(0.56, 0.6, 0.68), col, 0.45, 4.0, 0.0, 0.6)
	var m_hot := MatKit.glow_mat(MatKit.lighten(col, 0.32), 2.0)

	_add_legs(vis, m_cloth, m_leather, m_trim)
	_add_torso(vis, m_body, m_leather, m_trim, 0.32)
	# 单侧肩甲 + 短披肩（不对称）
	_mi(vis, _box(0.3, 0.12, 0.32), m_leather, Vector3(-0.37, 1.66, 0.0), Vector3(0.0, 0.0, -0.2))
	_mi(vis, _box(0.32, 0.04, 0.34), m_trim, Vector3(-0.38, 1.73, 0.0), Vector3(0.0, 0.0, -0.2))
	_cape(vis, m_cloth, 0.44, 0.72, -0.2, 1.24, 0.2)
	_mi(vis, _box(0.36, 0.04, 0.05), m_trim, Vector3(0.0, 0.9, -0.29))
	# 头：马尾 + 羽饰
	var hd := _add_head(vis, m_skin, m_hot, m_leather)
	_mi(hd, _sphere(0.15, 14), m_cloth, Vector3(0.0, 0.035, -0.1), Vector3.ZERO, Vector3(1.12, 1.18, 0.95))
	_mi(hd, _capsule(0.055, 0.7), m_cloth, Vector3(0.0, -0.3, -0.3), Vector3(0.55, 0.0, 0.0))
	_mi(hd, _torus(0.1, 0.125, 18, 6), m_trim, Vector3(0.0, -0.1, -0.24), Vector3(0.55, 0.0, 0.0))
	for k in 3:
		_mi(hd, _prism(0.05, 0.36 - k * 0.06, 0.03), m_hot, Vector3(0.14 - k * 0.03, 0.26, -0.14 - k * 0.04), Vector3(-0.5, 0.4, -0.35 - k * 0.12))
	# 箭袋（背部）
	var quiver := Node3D.new()
	quiver.position = Vector3(0.16, 1.3, -0.27)
	quiver.rotation = Vector3(0.25, 0.0, -0.35)
	vis.add_child(quiver)
	_mi(quiver, _cyl(0.085, 0.075, 0.62, 14), m_leather)
	_mi(quiver, _torus(0.085, 0.105, 18, 6), m_trim, Vector3(0.0, 0.28, 0.0))
	for k in 3:
		_mi(quiver, _cyl(0.012, 0.012, 0.36, 6), m_leather, Vector3(-0.035 + k * 0.035, 0.44, 0.0))
		_mi(quiver, _prism(0.06, 0.12, 0.02), m_hot, Vector3(-0.035 + k * 0.035, 0.66, 0.0))

	# 手臂：屏幕左持弓（前伸），屏幕右拉弦（后收）
	var arm_l := _add_arm(vis, -1.0, m_body, m_leather, m_trim, m_skin)
	var arm_r := _add_arm(vis, 1.0, m_body, m_leather, m_trim, m_skin)
	var pose_l := Vector3(-1.15, 0.42, -0.05)
	var pose_r := Vector3(-0.95, 0.25, -0.62)
	rig["base_pose"] = {"arm_l": pose_l, "arm_r": pose_r}
	rig["arm_l"] = arm_l["pivot"]
	rig["arm_r"] = arm_r["pivot"]

	# —— 长弓：竖握在身前（握把沿 Y），反曲弓臂向 +Z 弯，弦拉成 V 形收向箭尾，箭指 +Z
	var wl := _grip(arm_l, pose_l)
	var bow := Node3D.new()
	bow.position = Vector3(0.0, 0.05, 0.06)
	wl.add_child(bow)
	_mi(bow, _cyl(0.042, 0.048, 0.34, 12), m_leather)                                   # 握把
	_mi(bow, _torus(0.05, 0.07, 14, 6), m_trim, Vector3(0.0, 0.17, 0.0))
	_mi(bow, _torus(0.05, 0.07, 14, 6), m_trim, Vector3(0.0, -0.17, 0.0))
	var nock := Vector3(0.0, 0.0, -0.12)
	for sgn in [-1.0, 1.0]:
		var pts := [
			Vector3(0.0, 0.17 * sgn, 0.0), Vector3(0.0, 0.42 * sgn, 0.04),
			Vector3(0.0, 0.66 * sgn, 0.14), Vector3(0.0, 0.84 * sgn, 0.28),
			Vector3(0.0, 0.92 * sgn, 0.42),
		]
		var rr := [0.036, 0.031, 0.026, 0.02]
		for k in 4:
			_seg(bow, pts[k], pts[k + 1], rr[k], m_leather)
		_mi(bow, _prism(0.05, 0.16, 0.05), m_trim, Vector3(0.0, 0.9 * sgn, 0.46), Vector3(PI * 0.5, 0.0, 0.0))
		_mi(bow, _torus(0.04, 0.058, 12, 6), m_hot, Vector3(0.0, 0.68 * sgn, 0.15), Vector3(PI * 0.5 - 0.55 * sgn, 0.0, 0.0))
		_seg(bow, Vector3(0.0, 0.92 * sgn, 0.42), nock, 0.008, m_hot)                  # 弓弦（V 形拉向箭尾）
	var arrow := Node3D.new()
	arrow.position = nock
	bow.add_child(arrow)
	_mi(arrow, _cyl(0.014, 0.014, 1.1, 8), m_hot, Vector3(0.0, 0.0, 0.55), Vector3(PI * 0.5, 0.0, 0.0))
	_mi(arrow, _cyl(0.0, 0.045, 0.2, 8), m_hot, Vector3(0.0, 0.0, 1.18), Vector3(PI * 0.5, 0.0, 0.0))
	for k in 3:
		_mi(arrow, _prism(0.07, 0.12, 0.02), m_trim, Vector3(0.0, 0.0, 0.06 + k * 0.07), Vector3(0.0, k * 1.05, 0.0))
	var blight := OmniLight3D.new()
	blight.light_color = col
	blight.light_energy = 0.55
	blight.omni_range = 3.0
	blight.position = Vector3(0.0, 0.0, 0.8)
	bow.add_child(blight)

	rig["extras"] = {"bow": bow, "arrow": arrow, "quiver": quiver}
	return rig


# ============================================================ 无痕（刺客）：双生影刃 + 兜帽围巾

static func _build_wuhen() -> Dictionary:
	var rig := _new_rig("wuhen")
	var col: Color = rig["color"]
	var vis: Node3D = rig["visual"]
	var m_body := _rim(rig, MatKit.darken(col, 0.55), col, 1.3, 2.3, 0.3, 0.45)
	var m_cloth := _rim(rig, MatKit.darken(col, 0.82), col, 0.9, 3.0, 0.0, 0.85)
	var m_trim := _rim(rig, MatKit.darken(col, 0.05), MatKit.lighten(col, 0.22), 1.2, 2.0, 0.4, 0.3)
	var m_skin := _rim(rig, Color(0.54, 0.56, 0.68), col, 0.45, 4.0, 0.0, 0.6)
	var m_hot := MatKit.glow_mat(MatKit.lighten(col, 0.32), 2.1)
	var m_dark := _rim(rig, Color(0.12, 0.11, 0.17), col, 1.1, 2.6, 0.5, 0.4)

	_add_legs(vis, m_cloth, m_dark, m_trim)
	# 交叉腰带 + 斜挎带
	_add_torso(vis, m_body, m_dark, m_trim, 0.3)
	_mi(vis, _box(0.06, 0.8, 0.31), m_leather_trim(rig, col), Vector3(0.06, 1.32, 0.02), Vector3(0.0, 0.0, 0.62))
	# 披风/飘巾（尾部两根，做飘动）
	var scarf_l := _mi(vis, _box(0.13, 1.0, 0.035), m_cloth, Vector3(-0.14, 0.78, -0.3), Vector3(0.34, 0.0, 0.16))
	var scarf_r := _mi(vis, _box(0.13, 0.86, 0.035), m_cloth, Vector3(0.15, 0.86, -0.32), Vector3(0.42, 0.0, -0.2))
	_mi(vis, _box(0.3, 0.04, 0.05), m_trim, Vector3(-0.14, 0.3, -0.47), Vector3(0.34, 0.0, 0.16))
	# 兜帽 + 面罩
	var hd := _add_head(vis, m_skin, m_hot, m_dark)
	_mi(hd, _sphere(0.19, 16), m_cloth, Vector3(0.0, 0.045, -0.045), Vector3.ZERO, Vector3(1.05, 1.1, 1.05))
	_mi(hd, _prism(0.26, 0.34, 0.26), m_cloth, Vector3(0.0, 0.2, -0.04), Vector3(-0.35, 0.0, 0.0))
	_mi(hd, _box(0.2, 0.1, 0.06), m_dark, Vector3(0.0, -0.075, 0.13))
	_mi(hd, _box(0.26, 0.031, 0.02), m_hot, Vector3(0.0, 0.022, 0.158))

	# 手臂：反手持双刃，双臂向两侧微张、刃尖朝下后方
	var arm_l := _add_arm(vis, -1.0, m_body, m_dark, m_trim, m_dark)
	var arm_r := _add_arm(vis, 1.0, m_body, m_dark, m_trim, m_dark)
	var pose_l := Vector3(-0.34, -0.25, -0.34)
	var pose_r := Vector3(-0.34, 0.25, 0.34)
	rig["base_pose"] = {"arm_l": pose_l, "arm_r": pose_r}
	rig["arm_l"] = arm_l["pivot"]
	rig["arm_r"] = arm_r["pivot"]

	var wl := _grip(arm_l, pose_l)
	var wr := _grip(arm_r, pose_r)
	for w in [wl, wr]:
		var g := Node3D.new()
		g.rotation = Vector3(PI, 0.0, 0.0)   # 翻转：刃尖朝下（反手握）
		w.add_child(g)
		# 握柄 + 护手 + 弯刀身 + 发光刃口 + 刃尖
		_mi(g, _cyl(0.028, 0.032, 0.26, 10), m_dark, Vector3(0.0, 0.0, 0.0))
		_mi(g, _box(0.16, 0.04, 0.06), m_trim, Vector3(0.0, 0.14, 0.0))
		_mi(g, _box(0.045, 0.62, 0.13), m_body, Vector3(0.012, 0.46, 0.015), Vector3(0.0, 0.0, -0.06))
		_mi(g, _box(0.03, 0.64, 0.03), m_hot, Vector3(0.012, 0.47, 0.082), Vector3(0.0, 0.0, -0.06))
		_mi(g, _prism(0.05, 0.26, 0.14), m_hot, Vector3(-0.035, 0.9, 0.0), Vector3(0.0, 0.0, 0.14))
		_mi(g, _box(0.035, 0.2, 0.13), m_trim, Vector3(0.07, 0.3, 0.0), Vector3(0.0, 0.0, -0.2))

	rig["extras"] = {"scarf_l": scarf_l, "scarf_r": scarf_r, "blade_l": wl, "blade_r": wr}
	return rig


static func m_leather_trim(rig: Dictionary, col: Color) -> ShaderMaterial:
	return _rim(rig, MatKit.darken(col, 0.2), MatKit.lighten(col, 0.15), 1.1, 2.2, 0.5, 0.35)


# ============================================================ 曦（辅助）：晨星权杖 + 光翼 + 圣环

static func _build_xi() -> Dictionary:
	var rig := _new_rig("xi")
	var col: Color = rig["color"]
	var vis: Node3D = rig["visual"]
	var m_body := _rim(rig, MatKit.darken(col, 0.42), col, 1.2, 2.4, 0.3, 0.45)
	var m_cloth := _rim(rig, Color(0.52, 0.45, 0.34), col, 0.65, 2.8, 0.0, 0.75)
	var m_trim := _rim(rig, MatKit.darken(col, 0.08), Color(0.95, 0.8, 0.45), 1.2, 1.9, 0.5, 0.28)
	var m_gold := _rim(rig, Color(0.56, 0.44, 0.2), col, 1.2, 2.8, 0.9, 0.25)
	var m_skin := _rim(rig, Color(0.6, 0.6, 0.68), col, 0.45, 4.0, 0.0, 0.6)
	var m_hot := MatKit.glow_mat(Color(1.0, 0.78, 0.36), 1.75)

	# 白色金边长裙 + 腰封
	_add_robe(vis, m_cloth, m_trim, 0.23, 0.46, 1.04, 0.54)
	_mi(vis, _torus(0.26, 0.3, 32, 8), m_trim, Vector3(0.0, 0.98, 0.0))
	_add_torso(vis, m_body, m_gold, m_trim, 0.3)
	# 前垂布（长条浅色）
	_mi(vis, _box(0.2, 0.86, 0.03), m_cloth, Vector3(0.0, 0.62, 0.26), Vector3(0.06, 0.0, 0.0))
	_mi(vis, _box(0.16, 0.06, 0.04), m_trim, Vector3(0.0, 0.22, 0.3))
	# 头 + 发髻 + 额环
	var hd := _add_head(vis, m_skin, m_hot, m_gold)
	_mi(hd, _sphere(0.155, 14), m_cloth, Vector3(0.0, 0.04, -0.09), Vector3.ZERO, Vector3(1.12, 1.15, 0.95))
	_mi(hd, _sphere(0.085, 12), m_gold, Vector3(0.0, 0.21, -0.06))
	_mi(hd, _torus(0.165, 0.19, 24, 6), m_trim, Vector3(0.0, 0.07, 0.0), Vector3(PI * 0.5 - 0.22, 0.0, 0.0))
	# 头顶圣环（悬浮）
	var halo := _mi(hd, _torus(0.26, 0.29, 32, 6), m_trim, Vector3(0.0, 0.38, -0.02), Vector3(PI * 0.5 - 0.25, 0.0, 0.0))
	# 光翼：左右各 3 片加色羽片（扇开、微微后掠）
	var wm := _wing_mat(Color(1.0, 0.78, 0.36), 0.85)
	var wings: Array = []
	for side in [-1.0, 1.0]:
		var specs := [[0.44, 0.0, 1.2, 0.0], [0.54, 0.0, 1.52, 0.0], [0.46, 0.0, 1.18, 0.0]]
		for k in 3:
			var sp: Array = specs[k]
			var p := Vector3(side * (0.28 + k * 0.16), 1.52 + (1 - k) * 0.1, -0.26)
			var rot := Vector3(0.06, side * 0.22, side * (1.2 - k * 0.36))
			var scl := Vector3(sp[0], sp[2], 1.0)
			wings.append(_wing_quad(vis, wm, p, rot, scl))

	# 手臂：屏幕右举杖，屏幕左托光球
	var arm_l := _add_arm(vis, -1.0, m_body, m_gold, m_trim, m_skin)
	var arm_r := _add_arm(vis, 1.0, m_body, m_gold, m_trim, m_skin)
	var pose_l := Vector3(-1.05, 0.0, -0.26)
	var pose_r := Vector3(-0.52, 0.0, 0.16)
	rig["base_pose"] = {"arm_l": pose_l, "arm_r": pose_r}
	rig["arm_l"] = arm_l["pivot"]
	rig["arm_r"] = arm_r["pivot"]

	# —— 晨星权杖：杖身 + 顶部大圆环 + 内悬晨星 + 4 颗小星绕行
	var wr := _grip(arm_r, pose_r)
	_mi(wr, _cyl(0.028, 0.036, 1.9, 12), m_gold, Vector3(0.0, 0.46, 0.0))
	_mi(wr, _torus(0.05, 0.075, 16, 6), m_trim, Vector3(0.0, 0.0, 0.0))
	_mi(wr, _torus(0.05, 0.075, 16, 6), m_trim, Vector3(0.0, 0.9, 0.0))
	var head_ring := _mi(wr, _torus(0.19, 0.225, 36, 8), m_trim, Vector3(0.0, 1.56, 0.0), Vector3(PI * 0.5, 0.0, 0.0))
	_mi(wr, _sphere(0.1, 16), m_hot, Vector3(0.0, 1.56, 0.0))
	for k in 4:
		var a: float = k * PI * 0.5
		_mi(wr, _sphere(0.035, 10), m_hot, Vector3(cos(a) * 0.32, 1.56, sin(a) * 0.32))
	var sl := OmniLight3D.new()
	sl.light_color = Color(1.0, 0.86, 0.52)
	sl.light_energy = 0.85
	sl.omni_range = 4.0
	sl.position = Vector3(0.0, 1.56, 0.0)
	wr.add_child(sl)

	# —— 左手：悬浮光球 + 环
	var wl := _grip(arm_l, pose_l)
	var orb := Node3D.new()
	orb.position = Vector3(0.0, 0.14, 0.06)
	wl.add_child(orb)
	_mi(orb, _sphere(0.125, 16), MatKit.glow_mat(Color(1.0, 0.88, 0.55), 2.1), Vector3.ZERO)
	_mi(orb, _torus(0.19, 0.215, 28, 6), m_trim, Vector3.ZERO, Vector3(1.0, 0.0, 0.2))
	var ol := OmniLight3D.new()
	ol.light_color = col
	ol.light_energy = 0.65
	ol.omni_range = 3.2
	orb.add_child(ol)

	rig["extras"] = {"halo": halo, "wings": wings, "orb": orb, "head_ring": head_ring, "staff": wr}
	return rig
