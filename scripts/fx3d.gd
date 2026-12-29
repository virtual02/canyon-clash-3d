class_name Fx3D
extends Node3D
## 3D 战斗特效层（《峡谷争锋 3D 设计书》§6）：
##  · 一次性 fx（battle.fx 里的 ring / boom / line）→ 复用 FxKit 的地面冲击环、闪爆光球、火花迸溅、流光条
##  · 技能区域（battle.zones 里的 wall 火墙 / meteor_warn 陨星预警 / delayed_circle 延迟爆圈）→ 贴地发光面 + 倒计时填充
##  · 敌方防御塔射程红环（1.6 倍内显示）、玩家普攻范围淡环
##  · 投射物池：普攻 → 发光彗星球（拉长沿飞行方向），技能 → 更大的彗星球（orb 加色 shader），自发光 1.6~2.2

const Y_FX := 6.0
const Y_PROJ := 40.0
const TOWER_RING_DIST := 1100.0

var battle = null
var kit: FxKit = null
var t := 0.0

var _fx_nodes := {}        # key -> null（FxKit 自回收） 或 {node, kind:"line", ...}
var _line_pool: Array = []
var _zone_nodes := {}      # key -> {node, mat, kind}
var _tower_rings := {}     # tower.uid -> {mi, mat}
var _atk_ring: MeshInstance3D = null
var _atk_mat: ShaderMaterial = null
var _proj_pool: Array = []

var _sh_circle: Shader = preload("res://shaders/zone_circle.gdshader")
var _sh_rect: Shader = preload("res://shaders/zone_rect.gdshader")
var _sh_orb: Shader = preload("res://shaders/orb.gdshader")


func setup(b) -> void:
	battle = b
	kit = FxKit.new()
	kit.name = "FxKit"
	add_child(kit)
	# 玩家普攻范围淡环
	_atk_mat = _circle_mat(Color(0.85, 0.92, 1.0), 0.34, 0.008, 0.42)
	_atk_ring = _quad(1.0, _atk_mat, 0.0)
	_atk_ring.visible = false
	# 敌方塔射程红环
	for tw in battle.towers:
		var m: ShaderMaterial = _circle_mat(Color(1.0, 0.32, 0.45), 0.9, 0.03, 0.85)
		var mi: MeshInstance3D = _quad(1.0, m, 0.0)
		mi.position = Vector3(tw.position.x, Y_FX + 0.3, tw.position.y)
		mi.scale = Vector3(tw.attack_range * 2.0, 1.0, tw.attack_range * 2.0)
		mi.visible = false
		_tower_rings[tw.uid] = {"mi": mi, "mat": m}
	# 流光条池
	for i in 24:
		var cm := CapsuleMesh.new()
		cm.radius = 0.5
		cm.height = 1.0
		cm.radial_segments = 8
		cm.rings = 2
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.albedo_color = Color(1, 1, 1, 1)
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_line_pool.append({"mi": mi, "mat": mat, "busy": false})
	# 投射物池
	for i in 48:
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 14
		sm.rings = 8
		var mat := ShaderMaterial.new()
		mat.shader = _sh_orb
		mat.set_shader_parameter("tint", Color(1, 1, 1))
		mat.set_shader_parameter("strength", 1.35)
		var mi := MeshInstance3D.new()
		mi.mesh = sm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_proj_pool.append({"mi": mi, "mat": mat})


# ============================================================ 小工具

func _circle_mat(col: Color, strength: float, fill_a: float, ring_a: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _sh_circle
	m.set_shader_parameter("tint", col)
	m.set_shader_parameter("strength", strength)
	m.set_shader_parameter("fill_a", fill_a)
	m.set_shader_parameter("ring_a", ring_a)
	m.set_shader_parameter("progress", 1.0)
	m.set_shader_parameter("pulse", 1.0)
	return m


func _quad(diam: float, mat: Material, y: float) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(diam, diam)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = mat
	mi.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	mi.position.y = y
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


# ============================================================ 每帧

func sync(delta: float) -> void:
	if battle == null:
		return
	t += delta
	_sync_fx()
	_sync_zones()
	_sync_tower_rings()
	_sync_atk_ring()
	_sync_projectiles()


# ============================================================ 一次性 fx → FxKit

func _fx_key(f: Dictionary) -> String:
	var p = f.get("pos", f.get("a", Vector2.ZERO))
	var r0: float = float(f.get("r0", f.get("r", 0.0)))
	return "%s|%.3f|%s|%.1f|%s" % [str(f["kind"]), float(f["t0"]), str(p), r0, str(f["color"])]


func _sync_fx() -> void:
	var present := {}
	for f in battle.fx:
		var kind: String = f["kind"]
		if kind == "text":
			continue
		var key: String = _fx_key(f)
		present[key] = true
		if _fx_nodes.has(key):
			continue
		match kind:
			"ring":
				_fx_nodes[key] = null
				_spawn_ring(f)
			"boom":
				_fx_nodes[key] = null
				_spawn_boom(f)
			"line", "dash":
				var nd: Dictionary = _spawn_line(f)
				if not nd.is_empty():
					_fx_nodes[key] = nd
				else:
					_fx_nodes[key] = null
			_:
				_fx_nodes[key] = null
	# 回收已消失的（给 line 池退回）
	for key in _fx_nodes.keys():
		if not present.has(key):
			var nd_v = _fx_nodes[key]
			_fx_nodes.erase(key)
			if nd_v is Dictionary:
				nd_v["mi"].visible = false
				nd_v["pool"].busy = false
	# 更新仍存活的行条（渐隐 + 变细）
	for key in _fx_nodes.keys():
		var ndv = _fx_nodes[key]
		if not (ndv is Dictionary):
			continue
		var age: float = t - float(ndv["t0"])
		var dur: float = maxf(float(ndv["dur"]), 0.01)
		var k: float = clampf(age / dur, 0.0, 1.0)
		var mi: MeshInstance3D = ndv["mi"]
		var mat: StandardMaterial3D = ndv["mat"]
		var col: Color = ndv["col"]
		mat.albedo_color = Color(col.r, col.g, col.b, col.a * (1.0 - k))
		var w: float = float(ndv["w"]) * (1.0 - 0.5 * k)
		mi.scale = Vector3(w, float(ndv["len"]), w)


func _spawn_ring(f: Dictionary) -> void:
	var p: Vector2 = f["pos"]
	var col: Color = f["color"]
	var r1: float = maxf(float(f["r1"]), 10.0)
	var dur: float = maxf(float(f["dur"]), 0.05)
	var w: float = float(f.get("w", 3.0))
	kit.ring(Vector3(p.x, Y_FX + 0.6, p.y), col, r1, dur * 1.15, clampf(1.35 + w * 0.22, 1.4, 2.6), 0.075)


func _spawn_boom(f: Dictionary) -> void:
	var p: Vector2 = f["pos"]
	var col: Color = f["color"]
	var r: float = float(f["r"])
	var dur: float = maxf(float(f["dur"]), 0.1)
	var hot: Color = MatKit.lighten(col, 0.25)
	kit.flash(Vector3(p.x, Y_FX + r * 0.28, p.y), col, r * 0.22, r * 0.8, dur, 1.55)
	kit.ring(Vector3(p.x, Y_FX + 1.0, p.y), col, r * 1.25, dur * 1.3, 2.3, 0.065)
	kit.burst(Vector3(p.x, Y_FX + 10.0, p.y), hot, 14, r * 0.95, 0.55, clampf(r * 0.055, 2.5, 9.0), -150.0, r * 0.22, Vector3.UP, 85.0)


func _spawn_line(f: Dictionary) -> Dictionary:
	var a: Vector2 = f["a"]
	var b: Vector2 = f["b"]
	var col: Color = f["color"]
	var w: float = float(f.get("w", 4.0))
	var dur: float = maxf(float(f["dur"]), 0.05)
	var pa := Vector3(a.x, Y_PROJ, a.y)
	var pb := Vector3(b.x, Y_PROJ, b.y)
	var d: Vector3 = pb - pa
	var length: float = d.length()
	if length < 1.0:
		return {}
	var pick: Dictionary = {}
	for it in _line_pool:
		if not it["busy"]:
			pick = it
			break
	if pick.is_empty():
		return {}
	pick["busy"] = true
	var mi: MeshInstance3D = pick["mi"]
	var mat: StandardMaterial3D = pick["mat"]
	var dir: Vector3 = d / length
	mi.transform = Transform3D(Basis(Quaternion(Vector3.UP, dir)), (pa + pb) * 0.5)
	mi.scale = Vector3(w, length, w)
	mat.albedo_color = Color(col.r, col.g, col.b, col.a)
	mi.visible = true
	return {"mi": mi, "mat": mat, "pool": pick, "t0": float(f["t0"]), "dur": dur, "w": w, "col": col, "len": length}


# ============================================================ 技能区域

func _zone_key(z: Dictionary) -> String:
	var p = z.get("center", z.get("pos", Vector2.ZERO))
	var sid := 0
	if z.has("src") and z["src"] != null and is_instance_valid(z["src"]):
		sid = z["src"].get_instance_id()
	return "%s|%.3f|%s|%d" % [str(z["kind"]), float(z.get("until", 0.0)), str(p), sid]


func _sync_zones() -> void:
	var present := {}
	for z in battle.zones:
		var key: String = _zone_key(z)
		present[key] = true
		var nd: Dictionary = _zone_nodes.get(key, {})
		if nd.is_empty():
			nd = _make_zone(z)
			if nd.is_empty():
				continue
			_zone_nodes[key] = nd
		var kind: String = z["kind"]
		if kind == "meteor_warn" or kind == "delayed_circle":
			var left: float = maxf(float(z["until"]) - t, 0.0)
			var total: float = maxf(float(z.get("total", 1.0)), 0.01)
			var k: float = clampf(1.0 - left / total, 0.0, 1.0)
			var mat: ShaderMaterial = nd["mat"]
			mat.set_shader_parameter("progress", clampf(k, 0.03, 1.0))
			mat.set_shader_parameter("pulse", 0.72 + 0.28 * sin(t * (10.0 + k * 14.0)))
	for key in _zone_nodes.keys():
		if not present.has(key):
			(_zone_nodes[key]["node"] as Node3D).queue_free()
			_zone_nodes.erase(key)


func _make_zone(z: Dictionary) -> Dictionary:
	var kind: String = z["kind"]
	if kind == "wall":
		var c: Vector2 = z["center"]
		var d: Vector2 = z["dir"]
		var holder := Node3D.new()
		holder.position = Vector3(c.x, Y_FX + 1.5, c.y)
		holder.rotation.y = atan2(-d.y, d.x)
		add_child(holder)
		var q := QuadMesh.new()
		q.size = Vector2(float(z["length"]), float(z["thick"]))
		var m := ShaderMaterial.new()
		m.shader = _sh_rect
		m.set_shader_parameter("tint", Color(1.0, 0.45, 0.2))
		m.set_shader_parameter("strength", 1.45)
		m.set_shader_parameter("fill", 0.4)
		m.set_shader_parameter("border", 1.0)
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = m
		mi.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)
		return {"node": holder, "mat": m, "kind": "wall"}
	if kind == "meteor_warn" or kind == "delayed_circle":
		var p: Vector2 = z["pos"]
		var r: float = float(z["radius"])
		var is_meteor: bool = kind == "meteor_warn"
		var col := Color(1.0, 0.42, 0.24) if is_meteor else Color(1.0, 0.82, 0.45)
		var m2: ShaderMaterial = _circle_mat(col, 1.5 if is_meteor else 1.3, 0.22 if is_meteor else 0.12, 1.0)
		m2.set_shader_parameter("progress", 0.03)
		var mi2: MeshInstance3D = _quad(r * 2.0, m2, Y_FX + 1.2)
		mi2.position.x = p.x
		mi2.position.z = p.y
		return {"node": mi2, "mat": m2, "kind": kind}
	return {}


# ============================================================ 塔射程 / 普攻范围

func _sync_tower_rings() -> void:
	var p = battle.player
	var ok: bool = p != null and is_instance_valid(p) and p.alive
	for tw in battle.towers:
		var nd: Dictionary = _tower_rings.get(tw.uid, {})
		if nd.is_empty():
			continue
		var mi: MeshInstance3D = nd["mi"]
		var show: bool = ok and tw.alive and tw.team != battle.player_team and tw.position.distance_to(p.position) < TOWER_RING_DIST
		mi.visible = show
		if show:
			# 玩家已进入射程 → 环更亮（警示）
			var inside: bool = tw.position.distance_to(p.position) <= tw.attack_range + p.radius
			(nd["mat"] as ShaderMaterial).set_shader_parameter("strength", 1.25 if inside else 0.72)
			(nd["mat"] as ShaderMaterial).set_shader_parameter("pulse", 0.7 + 0.3 * sin(t * 6.0))


func _sync_atk_ring() -> void:
	var p = battle.player
	var ok: bool = p != null and is_instance_valid(p) and p.alive
	_atk_ring.visible = ok
	if ok:
		var r: float = p.eff_range() + p.radius
		_atk_ring.position = Vector3(p.position.x, Y_FX + 0.4, p.position.y)
		_atk_ring.scale = Vector3(r * 2.0, 1.0, r * 2.0)


# ============================================================ 投射物

func _sync_projectiles() -> void:
	var used := 0
	for p in battle.projectiles:
		if used >= _proj_pool.size():
			break
		var nd: Dictionary = _proj_pool[used]
		used += 1
		var col: Color = p["color"]
		var is_skill: bool = bool(p.get("is_skill", false))
		var r: float = float(p["radius"])
		var vis_r: float = clampf(r * 0.8, 8.0, 26.0)
		if is_skill:
			vis_r *= 1.25
		var dir: Vector2 = p["dir"]
		var yaw: float = atan2(dir.x, dir.y)
		var mi: MeshInstance3D = nd["mi"]
		mi.visible = true
		mi.position = Vector3(p["pos"].x, Y_PROJ + 3.0 * sin(t * 9.0 + used), p["pos"].y)
		mi.rotation = Vector3(0.0, yaw, 0.0)
		mi.scale = Vector3(vis_r, vis_r, vis_r * (2.2 if is_skill else 1.6))
		var mat: ShaderMaterial = nd["mat"]
		mat.set_shader_parameter("tint", col.lerp(Color.WHITE, 0.06))
		mat.set_shader_parameter("strength", 1.55 if is_skill else 1.2)
	for i in range(used, _proj_pool.size()):
		(_proj_pool[i]["mi"] as MeshInstance3D).visible = false


# ============================================================ 外部调用：击杀碎块

func death_burst(pos: Vector2, team_col: Color, accent: Color) -> void:
	kit.burst(Vector3(pos.x, 46.0, pos.y), accent, 14, 300.0, 0.55, 13.0, -520.0, 24.0, Vector3.UP, 180.0)
	kit.ring(Vector3(pos.x, Y_FX + 1.0, pos.y), team_col, 78.0, 0.4, 1.9, 0.08)