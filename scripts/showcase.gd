extends Node3D
## 《峡谷争锋 3D》英雄与武器试作展台：
## 5 名英雄（程序化 3D 建模 + 专属武器）站在霓虹展台上，A/D 或 1-5 切换，空格/R 释放各英雄的华丽终极技能。
## 运行：godot --path <工程>  （主场景就是本场景）

const SPACING := 2.65
const LINEUP_CAM_POS := Vector3(0.0, 2.75, 12.4)
const LINEUP_CAM_LOOK := Vector3(0.0, 1.18, 0.0)
const LINEUP_FOV := 33.0

var fx: FxKit
var cam: Camera3D
var heroes: Array = []
var active := 0
var mode := "lineup"
var t := 0.0
var busy := false
var snap := false

var cam_pos := LINEUP_CAM_POS
var cam_look := LINEUP_CAM_LOOK
var cam_fov := LINEUP_FOV
var cam_goal_pos := LINEUP_CAM_POS
var cam_goal_look := LINEUP_CAM_LOOK
var cam_goal_fov := LINEUP_FOV

var _warn_discs: Array = []
var ui_layer: CanvasLayer
var ui: Control


func _ready() -> void:
	_build_environment()
	_build_floor()
	fx = FxKit.new()
	fx.name = "FxKit"
	add_child(fx)
	for i in HeroBuilder.HERO_IDS.size():
		_spawn_hero(i)
	cam = Camera3D.new()
	cam.fov = LINEUP_FOV
	cam.near = 0.05
	cam.far = 120.0
	add_child(cam)
	cam.current = true
	cam_pos = cam_goal_pos
	cam_look = cam_goal_look
	cam_fov = cam_goal_fov
	_apply_camera()
	_build_ui()


# ============================================================ 环境 / 灯光 / 地面

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.012, 0.016, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.24, 0.3, 0.48)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_strength = 0.95
	env.glow_bloom = 0.02
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold = 1.05
	var _lv := [0.0, 0.0, 0.75, 0.9, 0.5, 0.0, 0.0]
	for lv in 7:
		env.set_glow_level(lv, _lv[lv])
	env.ssao_enabled = true
	env.ssao_radius = 1.1
	env.ssao_intensity = 2.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.07, 0.14)
	env.fog_density = 0.014
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46.0, -34.0, 0.0)
	sun.light_color = Color(0.8, 0.88, 1.0)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 42.0
	sun.shadow_blur = 1.2
	add_child(sun)

	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-16.0, 150.0, 0.0)
	rim.light_color = Color(0.52, 0.42, 1.0)
	rim.light_energy = 0.6
	rim.shadow_enabled = false
	add_child(rim)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-18.0, 40.0, 0.0)
	fill.light_color = Color(0.2, 0.55, 0.75)
	fill.light_energy = 0.25
	fill.shadow_enabled = false
	add_child(fill)


func _build_floor() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(90.0, 90.0)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/floor.gdshader")
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = mat
	mi.position = Vector3(0.0, 0.0, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# ============================================================ 英雄 + 展台

func _spawn_hero(i: int) -> void:
	var id: String = HeroBuilder.HERO_IDS[i]
	var rig: Dictionary = HeroBuilder.build(id)
	var col: Color = rig["color"]
	var base_pos := Vector3((i - 2) * SPACING, 0.0, 0.0)
	rig["pos"] = base_pos
	var root: Node3D = rig["root"]
	root.position = base_pos
	add_child(root)
	# 展台
	var stand := Node3D.new()
	stand.position = base_pos
	add_child(stand)
	var m_dark := MatKit.metal_mat(Color(0.09, 0.11, 0.16), 0.8, 0.3)
	var m_ring := MatKit.glow_mat(col, 1.6)
	var base := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.95
	cyl.bottom_radius = 1.02
	cyl.height = 0.09
	cyl.radial_segments = 48
	base.mesh = cyl
	base.material_override = m_dark
	base.position = Vector3(0.0, 0.045, 0.0)
	stand.add_child(base)
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.865
	tor.outer_radius = 0.95
	tor.rings = 64
	tor.ring_segments = 8
	ring.mesh = tor
	ring.material_override = m_ring
	ring.position = Vector3(0.0, 0.092, 0.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stand.add_child(ring)
	# 地面法阵光
	var gm := ShaderMaterial.new()
	gm.shader = preload("res://shaders/ground_glow.gdshader")
	gm.set_shader_parameter("tint", col)
	gm.set_shader_parameter("strength", 0.7)
	gm.set_shader_parameter("rays", 16.0)
	var gq := QuadMesh.new()
	gq.size = Vector2(3.8, 3.8)
	var glow := MeshInstance3D.new()
	glow.mesh = gq
	glow.material_override = gm
	glow.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	glow.position = Vector3(0.0, 0.02, 0.0)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stand.add_child(glow)
	# 顶部弱光柱
	var bm := ShaderMaterial.new()
	bm.shader = preload("res://shaders/beam.gdshader")
	bm.set_shader_parameter("tint", col)
	bm.set_shader_parameter("strength", 0.22)
	var bc := CylinderMesh.new()
	bc.top_radius = 0.4
	bc.bottom_radius = 0.9
	bc.height = 4.6
	bc.radial_segments = 32
	bc.rings = 1
	bc.cap_top = false
	bc.cap_bottom = false
	var beam := MeshInstance3D.new()
	beam.mesh = bc
	beam.material_override = bm
	beam.position = Vector3(0.0, 2.3, 0.0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stand.add_child(beam)
	# 英雄色补光
	var ol := OmniLight3D.new()
	ol.light_color = col
	ol.light_energy = 0.6
	ol.omni_range = 3.8
	ol.position = Vector3(0.0, 1.4, 1.15)
	stand.add_child(ol)
	# 环绕上升的微光粒子
	fx.rising_emitter(root, Vector3(0.0, 0.25, 0.0), col, 16, Vector3(0.6, 0.1, 0.6), 0.5, 0.085, 2.6)
	rig["stand"] = stand
	rig["flash"] = 0.0
	rig["wings_s0"] = []
	if rig["extras"].has("wings"):
		for w in rig["extras"]["wings"]:
			(rig["wings_s0"] as Array).append([w, (w as Node3D).scale])
	heroes.append(rig)


func _build_ui() -> void:
	ui_layer = CanvasLayer.new()
	ui_layer.layer = 5
	add_child(ui_layer)
	ui = Control.new()
	ui.set_script(preload("res://scripts/showcase_ui.gd"))
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.set("showcase", self)
	ui.set("mouse_filter", Control.MOUSE_FILTER_IGNORE)
	ui_layer.add_child(ui)


# ============================================================ 输入

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode
		if k >= KEY_1 and k <= KEY_5:
			focus_hero(k - KEY_1)
		elif k == KEY_A or k == KEY_LEFT:
			focus_hero((active + heroes.size() - 1) % heroes.size())
		elif k == KEY_D or k == KEY_RIGHT:
			focus_hero((active + 1) % heroes.size())
		elif k == KEY_TAB:
			set_lineup()
		elif k == KEY_SPACE or k == KEY_R:
			if not busy:
				focus_hero(active, true)
				play_ult(active)
		elif k == KEY_ESCAPE:
			get_tree().quit()


# ============================================================ 摄像机

func set_lineup() -> void:
	mode = "lineup"
	active = 0
	for j in heroes.size():
		(heroes[j]["root"] as Node3D).visible = true
		(heroes[j]["stand"] as Node3D).visible = true
	cam_goal_pos = LINEUP_CAM_POS
	cam_goal_look = LINEUP_CAM_LOOK
	cam_goal_fov = LINEUP_FOV
	_push_goal()


func focus_hero(i: int, wide := false) -> void:
	active = i
	mode = "focus"
	# 特写时只留当前英雄（隐藏其他英雄与展台，画面干净）；大招广角恢复全员
	for j in heroes.size():
		var show: bool = wide or j == i
		(heroes[j]["root"] as Node3D).visible = show
		(heroes[j]["stand"] as Node3D).visible = show
	var base: Vector3 = heroes[i]["pos"]
	if wide:
		cam_goal_pos = base + Vector3(0.42 * 7.0, 3.0, 7.0)
		cam_goal_look = base + Vector3(0.0, 1.45, 0.9)
		cam_goal_fov = 46.0
	else:
		cam_goal_pos = base + Vector3(0.4 * 5.5, 1.62, 5.5)
		cam_goal_look = base + Vector3(0.0, 1.25, 0.05)
		cam_goal_fov = 31.0
	_push_goal()


func _push_goal() -> void:
	if snap:
		cam_pos = cam_goal_pos
		cam_look = cam_goal_look
		cam_fov = cam_goal_fov
		_apply_camera()


func _apply_camera() -> void:
	cam.position = cam_pos
	cam.fov = cam_fov
	if cam_look.distance_to(cam_pos) > 0.01:
		cam.look_at(cam_look, Vector3.UP)


# ============================================================ 每帧

func _process(delta: float) -> void:
	t += delta
	for i in heroes.size():
		_animate_hero(heroes[i], delta)
	# 镜头平滑
	if not snap:
		var k: float = 1.0 - exp(-5.0 * delta)
		cam_pos = cam_pos.lerp(cam_goal_pos, k)
		cam_look = cam_look.lerp(cam_goal_look, k)
		cam_fov = lerpf(cam_fov, cam_goal_fov, k)
	_apply_camera()


func _animate_hero(rig: Dictionary, delta: float) -> void:
	var vis: Node3D = rig["visual"]
	var i: int = rig["index"]
	var ph: float = i * 1.37
	var id: String = rig["id"]
	var extras: Dictionary = rig["extras"]
	var ut: float = rig["ult_t"]
	# 受击/爆发高光回落
	var fl: float = rig["flash"]
	if fl > 0.0:
		fl = maxf(0.0, fl - delta * 1.6)
		rig["flash"] = fl
		for m in rig["rim_mats"]:
			(m as ShaderMaterial).set_shader_parameter("flash", fl)
	# 专属常驻动画
	match id:
		"yanshuang":
			for s in rig["spinners"]:
				(s as Node3D).rotate_y((2.2 if s == rig["spinners"][0] else -1.7) * delta)
			(extras["crystal"] as Node3D).rotate_y(1.6 * delta)
			(extras["orb"] as Node3D).position.y = 0.12 + 0.035 * sin(t * 3.1 + ph)
		"xi":
			(extras["halo"] as Node3D).rotation.y += 1.3 * delta
			(extras["orb"] as Node3D).position.y = 0.14 + 0.03 * sin(t * 2.6 + ph)
			(extras["head_ring"] as Node3D).rotation.y += 0.9 * delta
			for item in rig["wings_s0"]:
				var w: Node3D = item[0]
				var s0: Vector3 = item[1]
				w.scale = s0 * (1.0 + 0.07 * sin(t * 2.0 + ph + w.position.x))
		"wuhen":
			(extras["scarf_l"] as Node3D).rotation.x = 0.34 + 0.12 * sin(t * 2.4 + ph)
			(extras["scarf_r"] as Node3D).rotation.x = 0.42 + 0.12 * sin(t * 2.4 + ph + 1.1)
			(extras["scarf_l"] as Node3D).rotation.z = 0.16 + 0.06 * sin(t * 1.7 + ph)
		"tiebi":
			(extras["shield_core"] as Node3D).scale = Vector3.ONE * (1.0 + 0.08 * sin(t * 3.4 + ph))
		"lingyu":
			var a: Node3D = extras["arrow"]
			if ut < 0.0:
				a.position.z = -0.12 + 0.015 * sin(t * 2.8 + ph)

	# 姿态：待机 vs 大招时间轴
	if ut < 0.0:
		vis.position = Vector3(0.0, 0.028 * sin(t * 1.9 + ph), 0.0)
		vis.rotation = Vector3(0.012 * sin(t * 1.3 + ph), 0.06 * sin(t * 0.7 + ph), 0.0)
		rig["arm_l"].rotation = rig["base_pose"]["arm_l"]
		rig["arm_r"].rotation = rig["base_pose"]["arm_r"]
		return

	var base_l: Vector3 = rig["base_pose"]["arm_l"]
	var base_r: Vector3 = rig["base_pose"]["arm_r"]
	match id:
		"tiebi":
			var rx: float
			if ut < 0.28:
				rx = lerpf(base_r.x, -2.9, _ease(_k(ut, 0.0, 0.28)))
			elif ut < 0.40:
				rx = lerpf(-2.9, -0.42, _ease(_k(ut, 0.28, 0.40)))
			elif ut < 1.15:
				rx = -0.42
			else:
				rx = lerpf(-0.42, base_r.x, _ease(_k(ut, 1.15, 1.85)))
			rig["arm_r"].rotation = Vector3(rx, base_r.y, base_r.z)
			rig["arm_l"].rotation = base_l
			vis.position = Vector3(0.0, 0.0, 0.0)
			vis.rotation = Vector3(0.14 * _k(ut, 0.28, 0.42) * (1.0 - _k(ut, 0.6, 1.2)), 0.0, 0.0)
		"yanshuang":
			var rx2: float
			if ut < 0.35:
				rx2 = lerpf(base_r.x, -1.42, _ease(_k(ut, 0.0, 0.35)))
			elif ut < 1.0:
				rx2 = -1.42
			else:
				rx2 = lerpf(-1.42, base_r.x, _ease(_k(ut, 1.0, 1.8)))
			rig["arm_r"].rotation = Vector3(rx2, base_r.y, base_r.z)
			var rx3: float = lerpf(base_l.x, -1.5, _ease(_k(ut, 0.0, 0.35)) * (1.0 - _ease(_k(ut, 0.9, 1.8))))
			rig["arm_l"].rotation = Vector3(rx3, base_l.y, base_l.z)
			vis.position = Vector3(0.0, 0.07 * sin(_k(ut, 0.0, 0.45) * PI), 0.0)
			vis.rotation = Vector3(-0.05 * sin(_k(ut, 0.0, 0.4) * PI), 0.0, 0.0)
		"lingyu":
			var pull := Vector3(-1.58, 0.95, -0.5)
			var snapv := base_r + Vector3(0.18, -0.32, 0.12)
			if ut < 0.22:
				rig["arm_r"].rotation = base_r.lerp(pull, _ease(_k(ut, 0.0, 0.22)))
			elif ut < 0.28:
				rig["arm_r"].rotation = pull.lerp(snapv, _k(ut, 0.22, 0.28))
			else:
				rig["arm_r"].rotation = snapv.lerp(base_r, _ease(_k(ut, 0.85, 1.5)))
			rig["arm_l"].rotation = base_l
			var jy: float = 0.26 * sin(_k(ut, 0.06, 0.6) * PI) if ut < 0.6 else 0.0
			vis.position = Vector3(0.0, jy, 0.0)
			vis.rotation = Vector3(-0.08 * sin(_k(ut, 0.04, 0.3) * PI), 0.0, 0.0)
		"wuhen":
			var dz: float = 0.0
			if ut >= 0.04 and ut < 0.15:
				dz = 2.2 * _ease(_k(ut, 0.04, 0.15))
			elif ut >= 0.15 and ut < 1.35:
				dz = 2.2
			elif ut >= 1.35:
				dz = 2.2 * (1.0 - _ease(_k(ut, 1.35, 1.8)))
			var kk: float = _ease(_k(ut, 0.02, 0.14)) * (1.0 - _ease(_k(ut, 0.5, 0.95)))
			rig["arm_l"].rotation = Vector3(base_l.x - 1.35 * kk, base_l.y, base_l.z + 0.35 * kk)
			rig["arm_r"].rotation = Vector3(base_r.x - 1.35 * kk, base_r.y, base_r.z - 0.35 * kk)
			vis.position = Vector3(0.0, -0.04 * kk, dz)
			vis.rotation = Vector3(-0.32 * kk, 0.0, 0.0)
		"xi":
			var rx4: float
			if ut < 0.35:
				rx4 = lerpf(base_r.x, -1.5, _ease(_k(ut, 0.0, 0.35)))
			elif ut < 1.35:
				rx4 = -1.5
			else:
				rx4 = lerpf(-1.5, base_r.x, _ease(_k(ut, 1.35, 2.0)))
			rig["arm_r"].rotation = Vector3(rx4, base_r.y, base_r.z)
			rig["arm_l"].rotation = base_l
			var kx: float = 1.0 + 0.3 * sin(_k(ut, 0.08, 1.5) * PI) if ut < 1.5 else 1.0
			for item in rig["wings_s0"]:
				var w2: Node3D = item[0]
				var s02: Vector3 = item[1]
				w2.scale = s02 * kx
			vis.position = Vector3(0.0, 0.06 * sin(_k(ut, 0.0, 0.45) * PI), 0.0)
			vis.rotation = Vector3(0.0, 0.0, 0.0)

	if ut > 2.6:
		rig["ult_t"] = -1.0
		vis.position = Vector3.ZERO
		vis.rotation = Vector3.ZERO
	else:
		rig["ult_t"] = ut + delta


func _flash_rim(rig: Dictionary, v: float) -> void:
	rig["flash"] = v
	for m in rig["rim_mats"]:
		(m as ShaderMaterial).set_shader_parameter("flash", v)


func _k(x: float, a: float, b: float) -> float:
	return clampf((x - a) / maxf(b - a, 0.0001), 0.0, 1.0)


func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


# ============================================================ 终极技能演出（每个英雄一套）

func play_ult(i: int) -> void:
	if busy or i < 0 or i >= heroes.size():
		return
	busy = true
	var rig: Dictionary = heroes[i]
	var base: Vector3 = rig["pos"]
	rig["ult_t"] = 0.0
	_flash_rim(rig, 0.55)
	match rig["id"]:
		"tiebi":
			await _ult_tiebi(base, rig)
		"yanshuang":
			await _ult_yanshuang(base, rig)
		"lingyu":
			await _ult_lingyu(base, rig)
		"wuhen":
			await _ult_wuhen(base, rig)
		"xi":
			await _ult_xi(base, rig)
	await _wait(0.5)
	busy = false


## 铁壁「不动如山」：跃锤砸地 → 冰晶冲击环 + 岩壁护罩 + 冰屑迸溅
func _ult_tiebi(base: Vector3, rig: Dictionary) -> void:
	var col: Color = rig["color"]
	var hot: Color = MatKit.lighten(col, 0.28)
	fx.glow_disc(base, col, 6.0, 1.8, 1.5, 18.0, 1.1)
	fx.ring(base, col, 2.2, 0.45, 2.2, 0.09)
	fx.pillar(base, col, 0.65, 3.4, 0.5, 1.3)
	await _wait(0.40)
	var hit: Vector3 = base + Vector3(0.0, 0.0, 0.55)
	fx.flash(hit + Vector3(0.0, 0.45, 0.0), hot, 0.3, 1.2, 0.4, 1.45)
	fx.ring(base, col, 4.6, 0.85, 3.0, 0.07)
	await _wait(0.07)
	fx.ring(base, hot, 6.2, 1.0, 2.3, 0.045)
	fx.dome(base, MatKit.lighten(col, 0.12), 2.65, 1.35, 1.45)
	fx.pillar(hit, col, 0.85, 5.6, 0.95, 1.35)
	fx.burst(hit + Vector3(0.0, 0.4, 0.0), hot, 70, 6.2, 1.05, 0.24, -5.5, 0.5, Vector3.UP, 65.0)
	fx.burst(hit + Vector3(0.0, 0.2, 0.0), col, 44, 3.4, 0.9, 0.2, -1.2, 0.9, Vector3.UP, 95.0)
	fx.glow_disc(hit, hot, 5.2, 1.4, 1.4, 22.0, 2.0)


## 炎霜「陨星」：举起法杖 → 两颗流火陨星先后坠落 → 爆燃
func _ult_yanshuang(base: Vector3, rig: Dictionary) -> void:
	var col: Color = rig["color"]
	fx.glow_disc(base, col, 5.6, 2.0, 1.35, 18.0, 1.6)
	fx.ring(base, col, 2.8, 0.6, 2.4, 0.08)
	var t1: Vector3 = base + Vector3(-1.15, 0.0, 1.9)
	var t2: Vector3 = base + Vector3(1.25, 0.0, 2.35)
	fx.glow_disc(t2, col, 6.6, 1.6, 1.05, 22.0, 2.4)
	fx.glow_disc(t1, MatKit.lighten(col, 0.2), 5.0, 1.5, 0.9, 18.0, 2.0)
	await _wait(0.10)
	fx.meteor(t1, col, 0.0, 0.58, 0.72, Vector3(-2.8, 12.0, -2.2), 0.82)
	fx.meteor(t2, col, 0.12, 0.62, 1.0, Vector3(2.8, 15.0, -2.6), 1.0)


## 翎羽「鹰眼」：腾空拉满弓 → 流光箭雨扇形齐射
func _ult_lingyu(base: Vector3, rig: Dictionary) -> void:
	var col: Color = rig["color"]
	var hot: Color = MatKit.lighten(col, 0.2)
	fx.glow_disc(base, col, 5.8, 1.8, 1.5, 20.0, 1.8)
	fx.ring(base, col, 2.6, 0.6, 2.6, 0.08)
	await _wait(0.08)
	fx.pillar(base, col, 0.45, 5.2, 0.85, 1.0)
	fx.flash(base + Vector3(0.0, 1.72, 1.15), hot, 0.12, 0.6, 0.3, 1.4)
	await _wait(0.14)
	var start: Vector3 = base + Vector3(-0.3, 1.6, 1.0)
	for k in 11:
		var yaw: float = deg_to_rad(-30.0 + k * 6.0) * 0.8
		var pitch: float = deg_to_rad(4.0 + (k % 3) * 5.0)
		var dir := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
		var dist: float = 3.4 + (k % 4) * 0.45
		fx.streak(start, start + dir * dist, col, 0.035, 0.24, 0.024 * k, true)
	fx.burst(start, col, 40, 3.2, 0.65, 0.2, 0.0, 0.2, Vector3(0.0, 0.25, 1.0), 55.0)
	fx.ring(base, hot, 4.2, 0.9, 1.9, 0.04)


## 无痕「斩杀」：影步突进 → 三道交叉刀光 → 暗影爆裂
func _ult_wuhen(base: Vector3, rig: Dictionary) -> void:
	var col: Color = rig["color"]
	var hot: Color = MatKit.lighten(col, 0.2)
	var col2 := Color(0.92, 0.45, 1.0)
	fx.glow_disc(base, col, 4.8, 1.5, 1.25, 12.0, 2.0)
	fx.ring(base, col, 2.2, 0.45, 2.4, 0.09)
	var endp: Vector3 = base + Vector3(0.0, 0.0, 2.2)
	await _wait(0.05)
	for k in 5:
		var ox: float = -0.18 + k * 0.09
		fx.streak(base + Vector3(ox, 0.75 + k * 0.16, 0.15), endp + Vector3(ox, 0.75 + k * 0.16, 0.2), col, 0.045, 0.15, 0.022 * k, true)
	await _wait(0.09)
	var c1: Vector3 = endp + Vector3(0.0, 1.05, 0.3)
	fx.slash(c1, 0.45, col2, 2.75, 0.34, 2.9)
	await _wait(0.09)
	fx.slash(c1 + Vector3(0.0, 0.12, 0.0), -1.05, hot, 2.75, 0.34, 2.9)
	await _wait(0.09)
	fx.slash(c1 + Vector3(0.0, -0.22, 0.0), 2.35, col2, 2.45, 0.32, 2.6)
	fx.flash(c1 + Vector3(0.0, 0.0, 0.45), col2, 0.25, 0.95, 0.3, 1.4)
	fx.ring(endp, col, 3.6, 0.65, 2.2, 0.05)
	fx.burst(c1, col, 50, 5.2, 0.75, 0.2, -2.5, 0.45, Vector3.UP, 180.0)
	fx.glow_disc(endp, col, 4.2, 1.2, 1.1, 10.0, 2.4)


## 曦「群体庇护」：圣环展开 → 金绿光柱 + 领域半球 + 上升光尘
func _ult_xi(base: Vector3, rig: Dictionary) -> void:
	var col: Color = rig["color"]
	var hot: Color = MatKit.lighten(col, 0.28)
	fx.glow_disc(base, col, 6.4, 2.2, 1.6, 20.0, 1.0)
	fx.ring(base, col, 3.2, 0.9, 2.6, 0.08)
	await _wait(0.12)
	fx.dome(base, MatKit.lighten(col, 0.18), 2.95, 1.75, 1.35)
	fx.pillar(base, col, 0.95, 6.0, 1.55, 1.45)
	fx.burst(base + Vector3(0.0, 0.2, 0.0), hot, 64, 2.2, 1.7, 0.16, 0.7, 1.7, Vector3.UP, 42.0)
	for off in [Vector3(-1.95, 0.0, -0.2), Vector3(1.95, 0.0, -0.2)]:
		fx.pillar(base + off, col, 0.45, 4.8, 1.5, 1.05)
		fx.ring(base + off, col, 1.75, 0.85, 1.8, 0.07)
	fx.ring(base, hot, 5.0, 1.25, 1.9, 0.04)
	fx.burst(base + Vector3(0.0, 1.0, 0.0), col, 36, 1.2, 1.4, 0.12, 0.9, 2.0, Vector3.UP, 20.0)