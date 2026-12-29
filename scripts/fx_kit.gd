class_name FxKit
extends Node3D
## 3D 特效工具箱：一次性（自动结束并回收）的地面环、光柱、闪爆、护盾罩、刀光、
## 流光条（箭矢/突刺）、流星、粒子爆发、环形/法阵地面光。全部程序化材质。

var _items: Array = []
var _layer_i := 0

var _sh_ring: Shader = preload("res://shaders/ring.gdshader")
var _sh_beam: Shader = preload("res://shaders/beam.gdshader")
var _sh_glow: Shader = preload("res://shaders/ground_glow.gdshader")
var _sh_orb: Shader = preload("res://shaders/orb.gdshader")
var _sh_slash: Shader = preload("res://shaders/slash.gdshader")
var _sh_dome: Shader = preload("res://shaders/dome.gdshader")


func _layer() -> float:
	_layer_i = (_layer_i + 1) % 8
	return 0.012 * float(_layer_i)


func _fade_ramp() -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.12, 0.7, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.7), Color(1, 1, 1, 0)])
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


func _grow_ramp() -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.15, 0.75, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


# ============================================================ 地面环 / 法阵

## 扩散冲击环（贴地）
func ring(pos: Vector3, color: Color, radius: float, dur := 0.7, strength := 2.4, thick := 0.075) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(radius * 2.0, radius * 2.0)
	var m := ShaderMaterial.new()
	m.shader = _sh_ring
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("progress", 0.02)
	m.set_shader_parameter("strength", strength)
	m.set_shader_parameter("thickness", thick)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	mi.position = Vector3(pos.x, pos.y + 0.035 + _layer(), pos.z)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_items.append({"kind": "ring", "node": mi, "mat": m, "t": 0.0, "dur": dur, "strength": strength})


## 地面法阵光（持续发光，可指定时长；size = 直径）
func glow_disc(pos: Vector3, color: Color, size: float, dur := 1.5, strength := 1.3, rays := 14.0, spin := 0.7) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := ShaderMaterial.new()
	m.shader = _sh_glow
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("strength", strength)
	m.set_shader_parameter("rays", rays)
	m.set_shader_parameter("spin_speed", spin)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	mi.position = Vector3(pos.x, pos.y + 0.03 + _layer(), pos.z)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_items.append({"kind": "disc", "node": mi, "mat": m, "t": 0.0, "dur": dur, "strength": strength})


# ============================================================ 光柱 / 护盾罩 / 闪爆

## 竖直光柱
func pillar(pos: Vector3, color: Color, radius: float, height: float, dur := 0.9, strength := 1.6) -> void:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius * 1.18
	c.height = height
	c.radial_segments = 28
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	var m := ShaderMaterial.new()
	m.shader = _sh_beam
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("strength", strength)
	var mi := MeshInstance3D.new()
	mi.mesh = c
	mi.material_override = m
	mi.position = Vector3(pos.x, pos.y + height * 0.5, pos.z)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_items.append({"kind": "pillar", "node": mi, "mat": m, "t": 0.0, "dur": dur, "strength": strength, "radius": radius})


## 半球护盾 / 领域
func dome(pos: Vector3, color: Color, radius: float, dur := 1.3, strength := 1.3) -> void:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 48
	s.rings = 24
	var m := ShaderMaterial.new()
	m.shader = _sh_dome
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("strength", strength)
	var mi := MeshInstance3D.new()
	mi.mesh = s
	mi.material_override = m
	mi.position = Vector3(pos.x, pos.y + 0.02, pos.z)
	mi.scale = Vector3.ONE * radius
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_items.append({"kind": "dome", "node": mi, "mat": m, "t": 0.0, "dur": dur, "strength": strength, "radius": radius})


## 中心闪爆光球
func flash(pos: Vector3, color: Color, r0: float, r1: float, dur := 0.35, strength := 2.2) -> void:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 32
	s.rings = 16
	var m := ShaderMaterial.new()
	m.shader = _sh_orb
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("strength", strength)
	var mi := MeshInstance3D.new()
	mi.mesh = s
	mi.material_override = m
	mi.position = pos
	mi.scale = Vector3.ONE * r0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_items.append({"kind": "flash", "node": mi, "mat": m, "t": 0.0, "dur": dur, "r0": r0, "r1": r1, "strength": strength})


## 刀光弧（水平弧面，绕 Y 轴 yaw 定向）
func slash(pos: Vector3, yaw: float, color: Color, radius := 2.4, dur := 0.34, strength := 2.8, tilt := 0.0) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation = Vector3(0.0, yaw, 0.0)
	add_child(holder)
	var q := QuadMesh.new()
	q.size = Vector2(radius * 2.0, radius * 2.0)
	var m := ShaderMaterial.new()
	m.shader = _sh_slash
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("progress", 0.04)
	m.set_shader_parameter("strength", strength)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	mi.position = Vector3(0.0, 0.0, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi)
	if absf(tilt) > 0.001:
		holder.rotation.x = tilt
	_items.append({"kind": "slash", "node": holder, "mat": m, "t": 0.0, "dur": dur})


# ============================================================ 粒子

func burst(pos: Vector3, color: Color, amount := 30, speed := 4.0, life := 0.8, size := 0.22, gravity := -3.0, radius := 0.25, dir := Vector3.UP, spread := 180.0) -> void:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.95
	p.randomness = 0.45
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-90, -30, -90), Vector3(180, 140, 180))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius
	pm.direction = dir
	pm.spread = spread
	pm.initial_velocity_min = speed * 0.3
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0.0, gravity, 0.0)
	pm.scale_min = size * 0.55
	pm.scale_max = size * 1.45
	pm.damping_min = 0.4
	pm.damping_max = 1.4
	pm.color_ramp = _fade_ramp()
	p.process_material = pm
	p.draw_pass_1 = MatKit.spark_mesh(color, 1.5)
	add_child(p)
	p.position = pos
	p.emitting = true
	_items.append({"kind": "free", "node": p, "t": 0.0, "dur": life + 0.4})


## 向上飘升的持续粒子（可挂到任意节点上，不自动消失）
func rising_emitter(parent: Node3D, local_pos: Vector3, color: Color, amount := 18, extents := Vector3(0.55, 0.1, 0.55), height_speed := 0.55, size := 0.1, life := 2.4) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.randomness = 0.6
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, 7, 8))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = extents
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 22.0
	pm.initial_velocity_min = height_speed * 0.45
	pm.initial_velocity_max = height_speed
	pm.gravity = Vector3(0.0, 0.25, 0.0)
	pm.scale_min = size * 0.6
	pm.scale_max = size * 1.4
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.35
	pm.turbulence_noise_scale = 2.2
	pm.color_ramp = _fade_ramp()
	p.process_material = pm
	p.draw_pass_1 = MatKit.spark_mesh(color, 1.4)
	parent.add_child(p)
	p.position = local_pos
	p.emitting = true
	return p


# ============================================================ 流光条（箭矢 / 突刺 / 残影）

## 一支沿直线飞行的发光长条（带拖尾粒子）。delay 可做齐射错峰。
func streak(from: Vector3, to: Vector3, color: Color, width := 0.07, dur := 0.26, delay := 0.0, trail := true) -> void:
	var d: Vector3 = to - from
	var length: float = d.length()
	if length < 0.01:
		return
	var mesh := CapsuleMesh.new()
	mesh.radius = width
	mesh.height = length
	mesh.radial_segments = 8
	mesh.rings = 2
	var mat := MatKit.glow_mat(color, 1.35)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var dir: Vector3 = d.normalized()
	mi.transform = Transform3D(Basis(Quaternion(Vector3.UP, dir)), (from + to) * 0.5)
	mi.visible = false
	var item := {"kind": "streak", "node": mi, "from": from, "to": to, "t": -delay, "dur": dur, "color": color, "width": width}
	if trail:
		var p := GPUParticles3D.new()
		p.amount = 14
		p.lifetime = 0.28
		p.local_coords = false
		p.visibility_aabb = AABB(Vector3(-14, -10, -14), Vector3(28, 24, 28))
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = width
		pm.direction = Vector3(0, 1, 0)
		pm.spread = 180.0
		pm.initial_velocity_min = 0.05
		pm.initial_velocity_max = 0.25
		pm.gravity = Vector3.ZERO
		pm.scale_min = width * 3.0
		pm.scale_max = width * 7.0
		pm.color_ramp = _fade_ramp()
		p.process_material = pm
		p.draw_pass_1 = MatKit.spark_mesh(color, 1.6)
		p.emitting = false
		mi.add_child(p)
		item["trail"] = p
	_items.append(item)


# ============================================================ 流星（陨星大招）

## 生成一颗下坠的发光流星；落地瞬间自动触发爆点（闪光 + 多重冲击环 + 火柱 + 火星迸溅）
func meteor(target: Vector3, color: Color, delay := 0.0, fall := 0.62, radius := 0.95, from_off := Vector3(3.2, 15.0, -2.4), blast := 1.0) -> void:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 32
	s.rings = 16
	var m := ShaderMaterial.new()
	m.shader = _sh_orb
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("strength", 1.3)
	var mi := MeshInstance3D.new()
	mi.mesh = s
	mi.material_override = m
	mi.scale = Vector3.ONE * radius
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = target + from_off
	mi.visible = delay <= 0.0
	add_child(mi)
	var p := GPUParticles3D.new()
	p.amount = 70
	p.lifetime = 0.55
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-14, -14, -14), Vector3(28, 28, 28))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.35
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.9
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.35
	pm.scale_max = 0.95
	pm.color_ramp = _fade_ramp()
	p.process_material = pm
	p.draw_pass_1 = MatKit.spark_mesh(color, 1.6)
	p.emitting = false
	mi.add_child(p)
	_items.append({
		"kind": "meteor", "node": mi, "trail": p, "from": target + from_off, "to": target + Vector3(0, radius * 0.9, 0),
		"t": -delay, "fall": fall, "target": target, "color": color, "radius": radius, "blast": blast, "boom": false,
	})


func _meteor_impact(it: Dictionary) -> void:
	var tgt: Vector3 = it["target"]
	var col: Color = it["color"]
	var b: float = it["blast"]
	var hot: Color = MatKit.lighten(col, 0.2)
	flash(tgt + Vector3(0, 0.8, 0), hot, 0.35 * b, 1.35 * b, 0.4, 1.2)
	ring(tgt, col, 2.6 * b, 0.75, 2.8, 0.09)
	ring(tgt, hot, 3.8 * b, 0.95, 2.0, 0.055)
	pillar(tgt, col, 0.7 * b, 5.6, 0.95, 0.8)
	burst(tgt + Vector3(0, 0.4, 0), hot, 90, 7.5, 1.15, 0.3, -7.0, 0.55, Vector3.UP, 70.0)
	burst(tgt + Vector3(0, 0.2, 0), col, 40, 3.4, 1.6, 0.55, -1.2, 1.0, Vector3.UP, 180.0)
	glow_disc(tgt, col, 6.0 * b, 2.2, 1.2, 20.0, 1.6)


# ============================================================ 每帧更新

func _process(delta: float) -> void:
	if _items.is_empty():
		return
	var i := 0
	while i < _items.size():
		var it: Dictionary = _items[i]
		it["t"] = float(it["t"]) + delta
		var t: float = it["t"]
		var dur: float = float(it.get("dur", 1.0))
		var done := false
		match it["kind"]:
			"ring":
				var k: float = clampf(t / dur, 0.0, 1.0)
				var e: float = 1.0 - pow(1.0 - k, 2.4)
				it["mat"].set_shader_parameter("progress", maxf(0.02, e))
				if k >= 1.0:
					done = true
			"disc":
				var k2: float = clampf(t / dur, 0.0, 1.0)
				var fade: float = minf(1.0, k2 / 0.12) * (1.0 - smoothstep(0.65, 1.0, k2))
				it["mat"].set_shader_parameter("strength", float(it["strength"]) * fade)
				if k2 >= 1.0:
					done = true
			"pillar":
				var k3: float = clampf(t / dur, 0.0, 1.0)
				var grow: float = 1.0 - pow(1.0 - minf(1.0, k3 / 0.18), 2.0)
				var w: float = lerpf(0.45, 1.0, grow) * (1.0 + k3 * 0.25)
				it["node"].scale = Vector3(w, lerpf(0.55, 1.0, grow), w)
				it["mat"].set_shader_parameter("strength", float(it["strength"]) * (1.0 - k3) * minf(1.0, k3 / 0.08))
				if k3 >= 1.0:
					done = true
			"dome":
				var k4: float = clampf(t / dur, 0.0, 1.0)
				var sc: float = float(it["radius"]) * lerpf(0.35, 1.0, 1.0 - pow(1.0 - minf(1.0, k4 / 0.14), 2.0))
				it["node"].scale = Vector3(sc, sc, sc)
				var a: float = minf(1.0, k4 / 0.06) * (1.0 - smoothstep(0.72, 1.0, k4))
				it["mat"].set_shader_parameter("strength", float(it["strength"]) * a)
				if k4 >= 1.0:
					done = true
			"flash":
				var k5: float = clampf(t / dur, 0.0, 1.0)
				var rr: float = lerpf(float(it["r0"]), float(it["r1"]), 1.0 - pow(1.0 - k5, 2.6))
				it["node"].scale = Vector3.ONE * rr
				it["mat"].set_shader_parameter("strength", float(it["strength"]) * (1.0 - k5) * (1.0 - k5))
				if k5 >= 1.0:
					done = true
			"slash":
				var k6: float = clampf(t / dur, 0.0, 1.0)
				it["mat"].set_shader_parameter("progress", minf(1.0, 0.06 + k6 * 1.05))
				if k6 >= 1.0:
					done = true
			"free":
				if t >= dur:
					done = true
			"streak":
				if t < 0.0:
					pass
				else:
					var k7: float = clampf(t / dur, 0.0, 1.0)
					var holder: MeshInstance3D = it["node"]
					if not holder.visible:
						holder.visible = true
						if it.has("trail"):
							it["trail"].emitting = true
					var mid: Vector3 = (it["from"] as Vector3).lerp(it["to"], k7)
					var dirv: Vector3 = ((it["to"] as Vector3) - (it["from"] as Vector3)).normalized()
					holder.position = mid
					var shrink: float = 1.0 if k7 < 0.8 else lerpf(1.0, 0.3, (k7 - 0.8) / 0.2)
					holder.scale = Vector3(1.0, shrink, 1.0)
					if it.has("trail") and k7 >= 0.8:
						it["trail"].emitting = false
					if k7 >= 1.0:
						done = true
			"meteor":
				var node: MeshInstance3D = it["node"]
				if t < 0.0:
					pass
				else:
					if not node.visible:
						node.visible = true
						it["trail"].emitting = true
					var kf: float = clampf(t / float(it["fall"]), 0.0, 1.0)
					var p: Vector3 = (it["from"] as Vector3).lerp(it["to"], kf * kf)
					node.position = p
					if kf >= 1.0 and not it["boom"]:
						it["boom"] = true
						it["trail"].emitting = false
						for ch_idx in node.get_child_count():
							var ch = node.get_child(ch_idx)
							if ch is GPUParticles3D:
								ch.emitting = false
						node.visible = false
						_meteor_impact(it)
						done = true
		if done:
			it["node"].queue_free()
			_items.remove_at(i)
		else:
			i += 1