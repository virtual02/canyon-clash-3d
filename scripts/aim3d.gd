class_name Aim3D
extends Node3D
## 3D 瞄准指示器（《峡谷争锋 3D 设计书》§6 / 里程碑 M3）：
## 读取 battle.aim_slot / aim_dir / aim_point，生成贴地光环（zone_circle）与地面矩形（zone_rect）。
## 形状池：环 8 个、矩形 4 个（每个 = holder(Node3D，yaw 定向) + QuadMesh 贴地）。
## last_shapes 记录本帧技能瞄准生成的形状类型标签（供 input_test 校验 4 种技能类型 → 对应形状）。

const Y_AIM := 7.0
const COL_AIM := Color(0.4, 0.9, 1.0)
const COL_HEAL := Color(0.5, 1.0, 0.75)
const COL_WALL := Color(1.0, 0.55, 0.25)

var battle = null
var _rings: Array = []      # [{mi, mat}]
var _rects: Array = []      # [{holder, mi, mat}]
var _ri := 0
var _qi := 0
var last_shapes: Array = []

var _sh_circle: Shader = preload("res://shaders/zone_circle.gdshader")
var _sh_rect: Shader = preload("res://shaders/zone_rect.gdshader")


func setup(b) -> void:
	battle = b
	for i in 8:
		var m := ShaderMaterial.new()
		m.shader = _sh_circle
		m.set_shader_parameter("tint", COL_AIM)
		m.set_shader_parameter("strength", 1.0)
		m.set_shader_parameter("fill_a", 0.1)
		m.set_shader_parameter("ring_a", 0.9)
		m.set_shader_parameter("progress", 1.0)
		m.set_shader_parameter("pulse", 1.0)
		var q := QuadMesh.new()
		q.size = Vector2(1.0, 1.0)
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = m
		mi.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_rings.append({"mi": mi, "mat": m})
	for i in 4:
		var m2 := ShaderMaterial.new()
		m2.shader = _sh_rect
		m2.set_shader_parameter("tint", COL_AIM)
		m2.set_shader_parameter("strength", 1.05)
		m2.set_shader_parameter("fill", 0.12)
		m2.set_shader_parameter("border", 1.0)
		var holder := Node3D.new()
		holder.visible = false
		add_child(holder)
		var q2 := QuadMesh.new()
		q2.size = Vector2(1.0, 1.0)
		var mi2 := MeshInstance3D.new()
		mi2.mesh = q2
		mi2.material_override = m2
		mi2.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		mi2.position = Vector3(0.0, Y_AIM, 0.0)
		mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi2)
		_rects.append({"holder": holder, "mi": mi2, "mat": m2})


func _hide_all() -> void:
	_ri = 0
	_qi = 0
	last_shapes.clear()


func _ring(p: Vector2, radius: float, col: Color, strength: float, fill_a := 0.1) -> void:
	if _ri >= _rings.size():
		return
	var nd: Dictionary = _rings[_ri]
	_ri += 1
	var mi: MeshInstance3D = nd["mi"]
	var mat: ShaderMaterial = nd["mat"]
	mat.set_shader_parameter("tint", col)
	mat.set_shader_parameter("strength", strength)
	mat.set_shader_parameter("fill_a", fill_a)
	mat.set_shader_parameter("ring_a", 0.95)
	mi.position = Vector3(p.x, Y_AIM, p.y)
	mi.scale = Vector3(radius * 2.0, radius * 2.0, 1.0)
	mi.visible = true


## 地面矩形：center 为逻辑中心，dir 为长度方向，len 沿 dir，wid 垂直于 dir
func _rect(center: Vector2, dir: Vector2, len: float, wid: float, col: Color, strength: float) -> void:
	if _qi >= _rects.size():
		return
	var nd: Dictionary = _rects[_qi]
	_qi += 1
	var holder: Node3D = nd["holder"]
	var mi: MeshInstance3D = nd["mi"]
	var mat: ShaderMaterial = nd["mat"]
	mat.set_shader_parameter("tint", col)
	mat.set_shader_parameter("strength", strength)
	mat.set_shader_parameter("fill", 0.12)
	mat.set_shader_parameter("border", 1.0)
	holder.position = Vector3(center.x, 0.0, center.y)
	holder.rotation.y = atan2(-dir.y, dir.x)
	mi.scale = Vector3(maxf(len, 1.0), maxf(wid, 1.0), 1.0)
	holder.visible = true


## 每帧刷新（world3d.sync 调用）
func sync(delta: float) -> void:
	for r in _rings:
		(r["mi"] as MeshInstance3D).visible = false
	for r2 in _rects:
		(r2["holder"] as Node3D).visible = false
	_hide_all()
	var p = battle.player
	if p == null or not is_instance_valid(p) or not p.alive:
		return
	var slot: int = battle.aim_slot
	if slot < 0:
		return
	var dir: Vector2 = battle.aim_dir
	if dir.length() < 0.01:
		dir = p.facing
	dir = dir.normalized()
	var pulse: float = 0.85 + 0.15 * sin(float(battle.time) * 9.0)
	var col := COL_AIM

	if slot == 3:
		var sd: Dictionary = Data.SUMMONERS[p.summoner]
		if sd["type"] == "flash":
			var endp: Vector2 = p.position + dir * float(sd["dist"])
			_rect(p.position.lerp(endp, 0.5), dir, float(sd["dist"]), 46.0, col, 1.0 * pulse)
			_ring(endp, 26.0, col, 1.15 * pulse, 0.16)
			last_shapes.append_array(["rect", "ring"])
		else:
			_ring(p.position, 60.0, col, 1.1 * pulse, 0.12)
			last_shapes.append("ring")
		return

	if slot >= 3 or not p.skill_learned(slot):
		return
	var sd2: Dictionary = Data.skill_data(p.hero_id, slot)
	var sk: String = sd2["type"]
	var rng: float = float(sd2.get("range", 0.0))
	var dist_aim: float = p.position.distance_to(battle.aim_point)
	match sk:
		"dash_stun":
			var endp2: Vector2 = p.position + dir * minf(rng, dist_aim + 60.0)
			var mid: Vector2 = p.position.lerp(endp2, 0.5)
			_rect(mid, dir, p.position.distance_to(endp2), 70.0, col, 1.05 * pulse)
			_ring(endp2, float(sd2["radius"]), col, 1.2 * pulse, 0.14)
			last_shapes.append_array(["rect", "ring"])
		"linear", "pierce":
			var endp3: Vector2 = p.position + dir * rng
			var hw: float = float(sd2["radius"])
			_rect(p.position.lerp(endp3, 0.5), dir, rng, hw * 2.0, col, 1.05 * pulse)
			last_shapes.append("rect")
		"wall":
			var c: Vector2 = p.position + dir * minf(dist_aim, rng)
			# 火墙长边垂直于瞄准方向：长度方向 = dir，len = thick，wid = length
			_rect(c, dir, float(sd2["thick"]), float(sd2["length"]), COL_WALL, 1.25 * pulse)
			last_shapes.append("rect")
		"meteor":
			var c2: Vector2 = p.position + dir * minf(dist_aim, rng)
			var rr: float = float(sd2["radius"])
			_ring(c2, rr, col, 1.3 * pulse, 0.12)
			_ring(c2, rr * 0.3, col, 0.9, 0.2)
			last_shapes.append_array(["ring", "ring"])
		"execute":
			_ring(p.position, float(sd2["range"]), col, 1.25 * pulse, 0.1)
			last_shapes.append("ring")
		"haste", "buff_self", "stealth", "shield_reflect", "aoe_taunt", "aoe_bless":
			_ring(p.position, float(sd2.get("radius", 130.0)), col, 1.2 * pulse, 0.1)
			last_shapes.append("ring")
		"heal", "shield_ally":
			_ring(p.position, float(sd2["range"]), COL_HEAL, 1.1 * pulse, 0.08)
			last_shapes.append("ring")
		_:
			_ring(p.position, rng if rng > 0.0 else 130.0, col, 1.1 * pulse, 0.1)
			last_shapes.append("ring")