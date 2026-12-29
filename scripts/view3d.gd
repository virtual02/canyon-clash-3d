class_name View3D
extends Node3D
## 3D 单位表现层（《峡谷争锋 3D 设计书》§5）：
## 把逻辑层（Hero / Unit 的 2D 坐标，1 = 旧 1px）映射为 3D 模型并驱动表现动画（不反向影响逻辑）。
##  · 英雄：HeroBuilder 全套程序化模型（缩放 52 → 身高 ≈103），队色脚环（玩家白环）、回城法阵、走/攻击/施法/受击/阵亡表现
##  · 小兵：MultiMesh 分池（每队 近战/远程/炮车/超级 + 远程顶球），100 小兵只需 10 次绘制
##  · 野怪 / Boss：胶囊+腰环、球体+背刺、八面体+双反向环+地面暗金圆斑
##  · 防御塔：六棱基座 + 柱身 + 悬浮八面体（40°/s 自转，前摇拉长对准目标）+ 队色光罩 + 被毁残骸
##  · 水晶：六棱台 + 八面体（20°/s 自转）+ 竖直半透明光柱（未解锁时变暗）

const HERO_SCALE := 60.0
const MINION_TYPES := ["melee", "ranged", "cannon", "super"]
const MINION_CAP := [48, 40, 12, 12]
const MINION_Y := [20.0, 19.0, 15.0, 27.0]

var battle = null
var t := 0.0

var _hero_nodes := {}       # hero instance_id -> 节点字典
var _minion_mm := {}        # team*10+type_idx -> {mm, n}
var _minion_orb := {}       # team -> MultiMesh
var _minion_orb_n := [0, 0]
var _monster_nodes := {}    # uid -> 节点字典
var _tower_nodes := {}      # uid -> 节点字典
var _crystal_nodes := {}    # uid -> 节点字典

var _sh_circle: Shader = preload("res://shaders/zone_circle.gdshader")
var _sh_dome: Shader = preload("res://shaders/dome.gdshader")
var _sh_beam: Shader = preload("res://shaders/beam.gdshader")


func setup(b) -> void:
	battle = b
	_make_minion_pools()


# ============================================================ 小工具

func _mi(parent: Node, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE, shadow := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _rim(base: Color, rim: Color, energy := 1.1, pw := 2.6, metallic := 0.4, rough := 0.42) -> ShaderMaterial:
	return MatKit.rim_mat(base, rim, energy, pw, metallic, rough)


func _octa(r: float, h: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = h
	s.radial_segments = 4
	s.rings = 2
	return s


func _torus(inner: float, outer: float, rings := 32, segs := 6) -> TorusMesh:
	var tm := TorusMesh.new()
	tm.inner_radius = inner
	tm.outer_radius = outer
	tm.rings = rings
	tm.ring_segments = segs
	return tm


func _cyl_mesh(top_r: float, bot_r: float, h: float, segs := 12) -> CylinderMesh:
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	return cm


func _capsule(r: float, h: float, segs := 14) -> CapsuleMesh:
	var cm := CapsuleMesh.new()
	cm.radius = r
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 6
	return cm


func _sphere(r: float, h: float, segs := 14, rings := 8) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = h
	s.radial_segments = segs
	s.rings = rings
	return s


# ============================================================ 每帧总入口

func sync(delta: float) -> void:
	t += delta
	if battle == null:
		return
	for h in battle.heroes:
		_sync_hero(h, delta)
	_sync_minions()
	_sync_monsters(delta)
	_sync_towers(delta)
	_sync_crystals(delta)


# ============================================================ 英雄

func _make_recall_fx(holder: Node3D, tc: Color) -> Node3D:
	var rc := Node3D.new()
	rc.visible = false
	holder.add_child(rc)
	var m := MatKit.glow_mat(Data.HEAL_COLOR, 1.9)
	var t1 := _mi(rc, _torus(46.0, 53.0, 40, 6), m, Vector3(0.0, 3.0, 0.0))
	var t2 := _mi(rc, _torus(30.0, 35.0, 32, 6), m, Vector3(0.0, 14.0, 0.0))
	var beam_m := ShaderMaterial.new()
	beam_m.shader = _sh_beam
	beam_m.set_shader_parameter("tint", Data.HEAL_COLOR.lerp(tc, 0.35))
	beam_m.set_shader_parameter("strength", 0.85)
	var beam := _mi(rc, _cyl_mesh(34.0, 40.0, 240.0, 20), beam_m, Vector3(0.0, 122.0, 0.0))
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rc.set_meta("t1", t1)
	rc.set_meta("t2", t2)
	return rc


func _make_hero(h) -> Dictionary:
	var rig: Dictionary = HeroBuilder.build(h.hero_id)
	var holder := Node3D.new()
	holder.name = "Hero_%s_t%d" % [h.hero_id, h.team]
	add_child(holder)
	var model: Node3D = rig["root"]
	model.scale = Vector3.ONE * HERO_SCALE
	holder.add_child(model)
	# 队色脚环（玩家白环）
	var tc: Color = Data.TEAM_COLORS[h.team]
	var ring_mat: StandardMaterial3D = MatKit.glow_mat(Color(1, 1, 1) if h.is_player else tc, 1.5 if h.is_player else 1.15)
	var ring := _mi(holder, _torus(31.0, 38.0, 40, 6), ring_mat, Vector3(0.0, 1.6, 0.0))
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ring_e: float = 1.6 if h.is_player else 1.15
	var recall := _make_recall_fx(holder, tc)
	var wings_s0: Array = []
	if (rig["extras"] as Dictionary).has("wings"):
		for w in rig["extras"]["wings"]:
			wings_s0.append([w, (w as Node3D).scale])
	var nd := {
		"holder": holder, "model": model, "rig": rig, "ring": ring, "ring_mat": ring_mat, "ring_e": ring_e,
		"recall": recall, "wings_s0": wings_s0, "prev_pos": h.position, "walk_ph": float(rig["index"]) * 1.3,
		"dead_t": -1.0, "ph": float(rig["index"]) * 1.37, "flash_last": -1.0,
	}
	_hero_nodes[h.get_instance_id()] = nd
	return nd


func _sync_hero(h, delta: float) -> void:
	var key: int = h.get_instance_id()
	var nd: Dictionary = _hero_nodes.get(key, {})
	if nd.is_empty():
		nd = _make_hero(h)
	var holder: Node3D = nd["holder"]
	var model: Node3D = nd["model"]
	var rig: Dictionary = nd["rig"]
	var ph: float = nd["ph"]
	holder.position.x = h.position.x
	holder.position.z = h.position.y
	var target_yaw: float = atan2(h.facing.x, h.facing.y)
	holder.rotation.y = lerp_angle(holder.rotation.y, target_yaw, 1.0 - exp(-16.0 * delta))

	# —— 死亡：0.25s 缩小下沉 + 碎块（由 fx3d 的 death burst 负责）
	if not h.alive:
		if float(nd["dead_t"]) < 0.0:
			nd["dead_t"] = 0.0
			if battle.fx3d != null:
				battle.fx3d.death_burst(h.position, Data.TEAM_COLORS[h.team], h.accent)
		var dt: float = float(nd["dead_t"]) + delta
		nd["dead_t"] = dt
		var k: float = clampf(dt / 0.25, 0.0, 1.0)
		model.scale = Vector3.ONE * HERO_SCALE * (1.0 - 0.8 * k)
		holder.position.y = -22.0 * k
		(nd["recall"] as Node3D).visible = false
		(nd["ring"] as Node3D).visible = false
		if k >= 1.0:
			holder.visible = false
		return

	# —— 复活
	if float(nd["dead_t"]) >= 0.0:
		nd["dead_t"] = -1.0
		model.scale = Vector3.ONE * HERO_SCALE
		holder.position.y = 0.0
		nd["prev_pos"] = h.position
		(nd["ring"] as Node3D).visible = true

	# —— 敌方隐身 / 草丛隐蔽：整只隐藏
	var enemy_hidden: bool = h.team != battle.player_team and h.is_hidden()
	holder.visible = not enemy_hidden
	if enemy_hidden:
		return

	# —— 身体动画
	var vis: Node3D = rig["visual"]
	var moved: float = h.position.distance_to(nd["prev_pos"])
	nd["prev_pos"] = h.position
	var walking: bool = moved > 1.2
	var speed_k: float = clampf(moved / maxf(delta * 340.0, 0.001), 0.0, 1.0)
	nd["walk_ph"] = float(nd["walk_ph"]) + delta * (7.0 + 9.0 * speed_k)
	var wp: float = nd["walk_ph"]
	var bob: float = 0.028 * sin(t * 1.9 + ph)
	var tilt: float = 0.012 * sin(t * 1.3 + ph)
	var arm_sw := 0.0
	if walking:
		bob = 0.05 * absf(sin(wp))
		tilt = 0.085 + 0.02 * speed_k
		arm_sw = 0.36 * sin(wp)
	var windup: bool = h.attack_windup >= 0.0
	var casting: bool = h.cast_lock > 0.0
	if windup:
		tilt = 0.16
	var arm_r_extra := arm_sw
	var arm_l_extra := -arm_sw * 0.55
	if casting:
		arm_r_extra -= 0.95
		arm_l_extra -= 0.35
	vis.position = Vector3(0.0, bob, 0.08 if windup else 0.0)
	vis.rotation = Vector3(tilt, 0.04 * sin(t * 0.7 + ph), 0.0)
	var base_pose: Dictionary = rig["base_pose"]
	(rig["arm_l"] as Node3D).rotation = (base_pose["arm_l"] as Vector3) + Vector3(arm_l_extra, 0.0, 0.0)
	(rig["arm_r"] as Node3D).rotation = (base_pose["arm_r"] as Vector3) + Vector3(arm_r_extra, 0.0, 0.0)

	# —— 专属挂件常驻动画
	var extras: Dictionary = rig["extras"]
	match str(rig["id"]):
		"yanshuang":
			var sp: Array = rig["spinners"]
			if sp.size() >= 1:
				for i in sp.size():
					(sp[i] as Node3D).rotate_y((2.2 if i == 0 else -1.7) * delta)
			if extras.has("crystal"):
				(extras["crystal"] as Node3D).rotate_y(1.6 * delta)
			if extras.has("orb"):
				(extras["orb"] as Node3D).position.y = 0.12 + 0.035 * sin(t * 3.1 + ph)
		"xi":
			if extras.has("halo"):
				(extras["halo"] as Node3D).rotation.y += 1.3 * delta
			if extras.has("orb"):
				var wob: float = 0.14 + 0.03 * sin(t * 2.6 + ph)
				(extras["orb"] as Node3D).position.y = lerpf((extras["orb"] as Node3D).position.y, wob, 0.15)
			if extras.has("head_ring"):
				(extras["head_ring"] as Node3D).rotation.y += 0.9 * delta
			for item in nd["wings_s0"]:
				var w: Node3D = item[0]
				w.scale = (item[1] as Vector3) * (1.0 + 0.07 * sin(t * 2.0 + ph + w.position.x))
		"wuhen":
			if extras.has("scarf_l"):
				(extras["scarf_l"] as Node3D).rotation.x = 0.34 + 0.12 * sin(t * 2.4 + ph)
				(extras["scarf_l"] as Node3D).rotation.z = 0.16 + 0.06 * sin(t * 1.7 + ph)
			if extras.has("scarf_r"):
				(extras["scarf_r"] as Node3D).rotation.x = 0.42 + 0.12 * sin(t * 2.4 + ph + 1.1)
		"tiebi":
			if extras.has("shield_core"):
				var s0: Vector3 = (extras["shield_core"] as Node3D).scale
				var s1: float = 1.0 + 0.08 * sin(t * 3.4 + ph)
				(extras["shield_core"] as Node3D).scale = s0.lerp(s0.normalized() * s1 if s0.length() > 0.01 else Vector3.ONE * s1, 0.3)
		"lingyu":
			pass

	# —— 受击闪白 / 施法微亮（只写 rim shader 的 flash 参数）
	var fl: float = clampf(h.flash_t * 4.5, 0.0, 0.85)
	if casting:
		fl = maxf(fl, 0.22)
	fl = snappedf(fl, 0.02)
	if absf(fl - float(nd["flash_last"])) > 0.005:
		nd["flash_last"] = fl
		for m in rig["rim_mats"]:
			(m as ShaderMaterial).set_shader_parameter("flash", fl)

	# —— 脚环：护盾时更亮
	var sh: float = h.shield_total()
	var e_goal: float = (float(nd["ring_e"]) + (1.4 if sh > 0.0 else 0.0))
	var rm: StandardMaterial3D = nd["ring_mat"]
	rm.emission_energy_multiplier = lerpf(rm.emission_energy_multiplier, e_goal, 0.2)
	if sh > 0.0:
		rm.albedo_color = Color(1.0, 1.0, 1.0)

	# —— 回城法阵
	var rc: Node3D = nd["recall"]
	rc.visible = h.recall_active
	if h.recall_active:
		(rc.get_meta("t1") as Node3D).rotate_y(1.6 * delta)
		(rc.get_meta("t2") as Node3D).rotate_y(-2.3 * delta)


# ============================================================ 小兵（MultiMesh）

func _mm_node(mesh: Mesh, mat: Material, cap: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = cap
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-300.0, -80.0, -300.0), Vector3(6600.0, 320.0, 6600.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mm


func _make_minion_pools() -> void:
	var prism := PrismMesh.new()
	prism.size = Vector3(33.0, 42.0, 33.0)
	var ranged := _cyl_mesh(8.0, 13.0, 37.0, 10)
	var cannon := BoxMesh.new()
	cannon.size = Vector3(40.0, 27.0, 31.0)
	var superb := _cyl_mesh(15.0, 18.0, 53.0, 6)
	var orb := _sphere(6.5, 13.0, 10, 6)
	for team in 2:
		var tc: Color = Data.TEAM_COLORS[team]
		var mats := [
			_rim(MatKit.darken(tc, 0.56), tc, 0.95, 2.6, 0.3, 0.5),
			_rim(MatKit.darken(tc, 0.4), tc, 1.05, 2.4, 0.3, 0.45),
			_rim(MatKit.darken(tc, 0.28), tc, 1.15, 2.2, 0.5, 0.4),
			_rim(MatKit.darken(tc, 0.12), MatKit.lighten(tc, 0.22), 1.35, 2.0, 0.55, 0.35),
		]
		var meshes := [prism, ranged, cannon, superb]
		for ti in 4:
			_minion_mm[team * 10 + ti] = {"mm": _mm_node(meshes[ti], mats[ti], MINION_CAP[ti]), "n": 0}
		_minion_orb[team] = _mm_node(orb, MatKit.glow_mat(tc, 2.2), 40)


func _sync_minions() -> void:
	for k in _minion_mm:
		_minion_mm[k]["n"] = 0
	_minion_orb_n[0] = 0
	_minion_orb_n[1] = 0
	for m in battle.minions:
		if not is_instance_valid(m) or not m.alive:
			continue
		var ti: int = MINION_TYPES.find(m.monster_type)
		if ti < 0:
			ti = 0
		var team: int = clampi(m.team, 0, 1)
		var bkt: Dictionary = _minion_mm[team * 10 + ti]
		var i: int = bkt["n"]
		if i >= int(MINION_CAP[ti]):
			continue
		bkt["n"] = i + 1
		var moving: bool = m.move_velocity.length() > 15.0
		var bob: float = 3.5 * absf(sin(t * 11.0 + float(m.uid) * 1.7)) if moving else 0.0
		var yaw: float = atan2(m.facing.x, m.facing.y)
		var sc: float = 1.0 + (0.14 if m.flash_t > 0.0 else 0.0)
		var tr := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), Vector3(m.position.x, MINION_Y[ti] + bob, m.position.y))
		(bkt["mm"] as MultiMesh).set_instance_transform(i, tr)
		if ti == 1:
			var oi: int = _minion_orb_n[team]
			if oi < 40:
				_minion_orb_n[team] = oi + 1
				(_minion_orb[team] as MultiMesh).set_instance_transform(oi, Transform3D(Basis(), Vector3(m.position.x, 42.0 + 3.0 * sin(t * 3.0 + float(m.uid)), m.position.y)))
	for k in _minion_mm:
		(_minion_mm[k]["mm"] as MultiMesh).visible_instance_count = int(_minion_mm[k]["n"])
	for team in 2:
		(_minion_orb[team] as MultiMesh).visible_instance_count = _minion_orb_n[team]


# ============================================================ 野怪 / Boss

func _ground_disc(parent: Node3D, radius: float, col: Color, strength: float, y := 4.0) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(radius * 2.0, radius * 2.0)
	var m := ShaderMaterial.new()
	m.shader = _sh_circle
	m.set_shader_parameter("tint", col)
	m.set_shader_parameter("strength", strength)
	m.set_shader_parameter("fill_a", 0.26)
	m.set_shader_parameter("ring_a", 0.9)
	m.set_shader_parameter("progress", 1.0)
	m.set_shader_parameter("pulse", 1.0)
	return _mi(parent, q, m, Vector3(0.0, y, 0.0), Vector3(-PI * 0.5, 0.0, 0.0))


func _make_monster(mo) -> Dictionary:
	var holder := Node3D.new()
	add_child(holder)
	var model := Node3D.new()
	holder.add_child(model)
	var mtype: String = mo.monster_type
	var r: float = mo.radius
	var nd := {"holder": holder, "model": model, "center_y": int(r * 2.4) + 30}
	if mtype == "tyrant" or mtype == "overlord":
		var main_col: Color = Color(0.86, 0.38, 0.24) if mtype == "tyrant" else Color(0.62, 0.44, 0.98)
		var m_body := _rim(MatKit.darken(main_col, 0.36), main_col, 1.45, 2.2, 0.5, 0.34)
		var m_hot: StandardMaterial3D = MatKit.glow_mat(MatKit.lighten(main_col, 0.28), 1.9)
		_mi(model, _octa(r * 1.55, r * 2.9), m_body, Vector3(0.0, r * 1.55, 0.0), Vector3.ZERO, Vector3.ONE, true)
		_mi(model, _octa(r * 0.72, r * 1.3), m_hot, Vector3(0.0, r * 3.45, 0.0))
		var ta := _mi(model, _torus(58.0, 67.0, 40, 6), MatKit.glow_mat(main_col, 1.5), Vector3(0.0, 74.0, 0.0), Vector3(0.34, 0.0, 0.2))
		var tb := _mi(model, _torus(74.0, 83.0, 40, 6), m_hot, Vector3(0.0, 100.0, 0.0), Vector3(-0.42, 0.0, -0.26))
		nd["spin_a"] = ta
		nd["spin_b"] = tb
		nd["gem"] = model.get_child(1)
		nd["gem_y"] = r * 3.45
		_ground_disc(holder, 320.0, Color(0.95, 0.72, 0.3), 0.55, 4.2)
	else:
		var is_buff: bool = mtype == "blue_buff" or mtype == "red_buff"
		var col: Color = Color(0.34, 0.64, 1.0) if mtype == "blue_buff" else (Color(1.0, 0.44, 0.32) if mtype == "red_buff" else Color(0.8, 0.66, 0.3))
		var m_body := _rim(MatKit.darken(col, 0.48), col, 1.25, 2.4, 0.3, 0.44)
		if is_buff:
			_mi(model, _capsule(24.0, 62.0, 16), m_body, Vector3(0.0, 34.0, 0.0), Vector3.ZERO, Vector3.ONE, true)
			_mi(model, _torus(27.0, 33.0, 28, 6), MatKit.glow_mat(col, 1.7), Vector3(0.0, 34.0, 0.0))
			var gem := _mi(model, _octa(9.0, 24.0), MatKit.glow_mat(MatKit.lighten(col, 0.3), 1.9), Vector3(0.0, 78.0, 0.0))
			nd["gem"] = gem
			nd["gem_y"] = 78.0
		else:
			_mi(model, _sphere(20.0, 34.0, 14, 8), m_body, Vector3(0.0, 19.0, 0.0), Vector3.ZERO, Vector3.ONE, true)
			for k in 3:
				var a: float = -0.7 + k * 0.7
				var pm := PrismMesh.new()
				pm.size = Vector3(10.0, 26.0, 8.0)
				_mi(model, pm, m_body, Vector3(sin(a) * 13.0, 36.0, -cos(a) * 12.0), Vector3(-0.55, a, 0.0))
			_mi(model, _torus(22.0, 27.0, 24, 6), MatKit.glow_mat(col, 1.4), Vector3(0.0, 12.0, 0.0))
	nd["flash_mats"] = []
	return nd


func _sync_monsters(delta: float) -> void:
	for mo in battle.monsters:
		if not is_instance_valid(mo):
			continue
		var key: int = mo.uid
		var nd: Dictionary = _monster_nodes.get(key, {})
		if nd.is_empty():
			nd = _make_monster(mo)
			_monster_nodes[key] = nd
		var holder: Node3D = nd["holder"]
		holder.position = Vector3(mo.position.x, 1.0, mo.position.y)
		holder.rotation.y = lerp_angle(holder.rotation.y, atan2(mo.facing.x, mo.facing.y), 1.0 - exp(-6.0 * delta))
		var vis: bool = mo.alive and mo.visible
		holder.visible = vis
		if not vis:
			continue
		if nd.has("spin_a"):
			(nd["spin_a"] as Node3D).rotate_y(0.9 * delta)
			(nd["spin_b"] as Node3D).rotate_y(-1.35 * delta)
		if nd.has("gem"):
			var g: Node3D = nd["gem"]
			g.rotation.y += 0.9 * delta
			g.position.y = float(nd["gem_y"]) + 5.0 * sin(t * 2.4 + float(mo.uid))
		var model: Node3D = nd["model"]
		var tilt: float = 0.4 if mo.attack_windup >= 0.0 else 0.06 * sin(t * 2.0 + float(mo.uid))
		model.rotation.x = lerpf(model.rotation.x, tilt, 0.25)


# ============================================================ 防御塔

func _make_tower(tw) -> Dictionary:
	var holder := Node3D.new()
	holder.position = Vector3(tw.position.x, 0.0, tw.position.y)
	add_child(holder)
	var tc: Color = Data.TEAM_COLORS[tw.team]
	var m_stone := StandardMaterial3D.new()
	m_stone.albedo_color = Color(0.17, 0.19, 0.27)
	m_stone.roughness = 0.82
	m_stone.metallic = 0.3
	var m_body := _rim(MatKit.darken(tc, 0.52), tc, 1.05, 2.6, 0.5, 0.4)
	var m_trim := _rim(MatKit.darken(tc, 0.12), MatKit.lighten(tc, 0.25), 1.25, 2.2, 0.7, 0.3)
	var m_gem: StandardMaterial3D = MatKit.glow_mat(MatKit.lighten(tc, 0.22), 2.1)
	# 基座下垫台（与 terrain 塔基座衔接）
	_mi(holder, _cyl_mesh(50.0, 56.0, 28.0, 6), m_stone, Vector3(0.0, 19.0, 0.0), Vector3.ZERO, Vector3.ONE, true)
	var body := Node3D.new()
	holder.add_child(body)
	# 柱身：上 26 下 34 高 110
	_mi(body, _cyl_mesh(26.0, 34.0, 110.0, 8), m_body, Vector3(0.0, 88.0, 0.0), Vector3.ZERO, Vector3.ONE, true)
	_mi(body, _cyl_mesh(30.0, 32.0, 9.0, 8), m_trim, Vector3(0.0, 52.0, 0.0))
	_mi(body, _cyl_mesh(27.0, 29.0, 9.0, 8), m_trim, Vector3(0.0, 140.0, 0.0))
	# 顶部法阵环
	var tr := _mi(body, _torus(30.0, 38.0, 32, 6), m_trim, Vector3(0.0, 152.0, 0.0))
	tr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 悬浮八面体 r22（自转 40°/s）
	var gem := _mi(holder, _octa(22.0, 48.0), m_gem, Vector3(0.0, 190.0, 0.0))
	gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 队色光罩
	var dome_m := ShaderMaterial.new()
	dome_m.shader = _sh_dome
	dome_m.set_shader_parameter("tint", tc)
	dome_m.set_shader_parameter("strength", 0.5)
	var dome := _mi(holder, _sphere(1.0, 2.0, 32, 16), dome_m, Vector3(0.0, 192.0, 0.0), Vector3.ZERO, Vector3.ONE * 52.0)
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 被毁残骸
	var rubble := Node3D.new()
	rubble.visible = false
	holder.add_child(rubble)
	var b1 := BoxMesh.new()
	b1.size = Vector3(96.0, 30.0, 84.0)
	_mi(rubble, b1, m_stone, Vector3(0.0, 22.0, 0.0), Vector3(0.18, 0.5, 0.1), Vector3.ONE, true)
	var b2 := BoxMesh.new()
	b2.size = Vector3(72.0, 24.0, 60.0)
	_mi(rubble, b2, m_stone, Vector3(22.0, 16.0, -14.0), Vector3(-0.28, 1.1, 0.2), Vector3.ONE, true)
	# 残骸上一点暗红余烬
	_mi(rubble, _octa(12.0, 24.0), MatKit.glow_mat(Color(0.9, 0.3, 0.25), 0.9), Vector3(-18.0, 34.0, 10.0))
	return {"holder": holder, "body": body, "gem": gem, "dome": dome, "rubble": rubble, "gem_y": 190.0, "flash_mats": [m_body, m_trim], "flash_last": -1.0, "alive": true, "flash_mat": m_gem}


func _sync_towers(delta: float) -> void:
	for tw in battle.towers:
		var key: int = tw.uid
		var nd: Dictionary = _tower_nodes.get(key, {})
		if nd.is_empty():
			nd = _make_tower(tw)
			_tower_nodes[key] = nd
		var holder: Node3D = nd["holder"]
		if tw.alive:
			if not bool(nd["alive"]):
				nd["alive"] = true
				(nd["body"] as Node3D).visible = true
				(nd["gem"] as Node3D).visible = true
				(nd["dome"] as Node3D).visible = true
				(nd["rubble"] as Node3D).visible = false
			holder.rotation.y = lerp_angle(holder.rotation.y, atan2(tw.facing.x, tw.facing.y), 1.0 - exp(-5.0 * delta))
			var gem: Node3D = nd["gem"]
			gem.rotate_y(deg_to_rad(40.0) * delta)
			# 攻击前摇：晶体拉长并对准目标
			var wind: bool = tw.attack_windup >= 0.0
			var sy: float = 1.55 if wind else 1.0
			gem.scale.y = lerpf(gem.scale.y, sy, 0.3)
			gem.position.y = float(nd["gem_y"]) + 7.0 * sin(t * 1.9 + float(tw.uid)) - (10.0 if wind else 0.0)
			# 受击闪白
			var fl: float = snappedf(clampf(tw.hit_flash_tower * 4.0, 0.0, 0.8), 0.04)
			if absf(fl - float(nd["flash_last"])) > 0.005:
				nd["flash_last"] = fl
				for m in nd["flash_mats"]:
					(m as ShaderMaterial).set_shader_parameter("flash", fl)
		else:
			if bool(nd["alive"]):
				nd["alive"] = false
				(nd["body"] as Node3D).visible = false
				(nd["gem"] as Node3D).visible = false
				(nd["dome"] as Node3D).visible = false
				(nd["rubble"] as Node3D).visible = true


# ============================================================ 水晶

func _make_crystal(c) -> Dictionary:
	var holder := Node3D.new()
	holder.position = Vector3(c.position.x, 0.0, c.position.y)
	add_child(holder)
	var tc: Color = Data.TEAM_COLORS[c.team]
	var m_stone := StandardMaterial3D.new()
	m_stone.albedo_color = Color(0.17, 0.19, 0.27)
	m_stone.roughness = 0.82
	m_stone.metallic = 0.3
	var m_body := _rim(MatKit.darken(tc, 0.5), tc, 1.15, 2.4, 0.5, 0.38)
	var m_trim := _rim(MatKit.darken(tc, 0.1), MatKit.lighten(tc, 0.25), 1.3, 2.1, 0.7, 0.3)
	var m_gem: StandardMaterial3D = MatKit.glow_mat(MatKit.lighten(tc, 0.2), 2.4)
	# 六棱台 上 78 下 92 高 24（坐在基座上：基座顶 6）
	_mi(holder, _cyl_mesh(78.0, 92.0, 24.0, 6), m_stone, Vector3(0.0, 18.0, 0.0), Vector3.ZERO, Vector3.ONE, true)
	_mi(holder, _cyl_mesh(58.0, 70.0, 10.0, 6), m_body, Vector3(0.0, 35.0, 0.0), Vector3.ZERO, Vector3.ONE, true)
	_mi(holder, _torus(64.0, 76.0, 40, 6), m_trim, Vector3(0.0, 41.0, 0.0))
	# 八面体 r46
	var gem := _mi(holder, _octa(46.0, 100.0), m_gem, Vector3(0.0, 112.0, 0.0))
	gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 竖直半透明光柱 r30 高 400
	var beam_m := ShaderMaterial.new()
	beam_m.shader = _sh_beam
	beam_m.set_shader_parameter("tint", tc)
	beam_m.set_shader_parameter("strength", 0.8)
	var beam := _mi(holder, _cyl_mesh(30.0, 36.0, 400.0, 22), beam_m, Vector3(0.0, 230.0, 0.0))
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat_cap := (beam.mesh as CylinderMesh)
	mat_cap.cap_top = false
	mat_cap.cap_bottom = false
	return {"holder": holder, "gem": gem, "beam": beam, "beam_m": beam_m, "base_mats": [m_body, m_trim], "alive": true}


func _sync_crystals(delta: float) -> void:
	for c in battle.crystals:
		var key: int = c.uid
		var nd: Dictionary = _crystal_nodes.get(key, {})
		if nd.is_empty():
			nd = _make_crystal(c)
			_crystal_nodes[key] = nd
		var gem: Node3D = nd["gem"]
		var beam: Node3D = nd["beam"]
		if c.alive:
			if not bool(nd["alive"]):
				nd["alive"] = true
				gem.visible = true
				gem.scale = Vector3.ONE
				beam.visible = true
			gem.rotate_y(deg_to_rad(20.0) * delta)
			gem.position.y = 112.0 + 7.0 * sin(t * 1.6 + float(c.team) * 1.7)
			var exposed: bool = battle.crystal_exposed(c.team)
			(nd["beam_m"] as ShaderMaterial).set_shader_parameter("strength", 0.85 if exposed else 0.32)
			(nd["beam_m"] as ShaderMaterial).set_shader_parameter("tint", Data.TEAM_COLORS[c.team].lerp(Color(1.0, 0.35, 0.3), 0.0 if exposed else 0.25))
		else:
			if bool(nd["alive"]):
				nd["alive"] = false
				gem.visible = false
				beam.visible = false