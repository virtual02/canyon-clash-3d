class_name Stage3D
extends Node3D
## 3D 表现层根 Stage3D（《峡谷争锋 3D 设计书》§3；原拟名 World3D 与引擎内置 World3D 资源冲突）：
##  ├─ Sun(DirectionalLight3D) + WorldEnvironment（深蓝天空 / Glow / SSAO / Film / 雾）
##  ├─ Terrain3D（峡谷地形）
##  ├─ CameraRig（王者式斜俯视相机）
##  ├─ View3D（英雄 / 小兵 / 野怪 / 塔 / 水晶）
##  ├─ Fx3D（FxKit 特效 / 技能区域 / 投射物 / 塔射程环）
##  ├─ Aim3D（3D 瞄准指示）
##  └─ CanvasLayer(layer 6) → Overlay3D（血条 / 飘字）
## 逻辑层只通过 setup / sync / follow / mouse_to_ground / shake / snap_to 与这里交互。

const LIGHT_LITE_KEY := KEY_F9

var battle = null
var rig: CameraRig = null
var terrain: Terrain3D = null
var view: View3D = null
var fx: Fx3D = null
var aim: Aim3D = null
var overlay_layer: CanvasLayer = null
var overlay: Overlay3D = null
var map_cam = null
var sun: DirectionalLight3D = null
var world_env: WorldEnvironment = null
var env: Environment = null
var full_quality := true
var last_sync_us := 0


func setup(b) -> void:
	battle = b
	_build_env()
	terrain = Terrain3D.new()
	terrain.name = "Terrain3D"
	add_child(terrain)
	terrain.build(b)
	rig = CameraRig.new()
	rig.name = "CameraRig"
	add_child(rig)
	rig.setup()
	map_cam = rig.map_cam
	view = View3D.new()
	view.name = "View3D"
	add_child(view)
	view.setup(b)
	fx = Fx3D.new()
	fx.name = "Fx3D"
	add_child(fx)
	fx.setup(b)
	battle.fx3d = fx
	aim = Aim3D.new()
	aim.name = "Aim3D"
	add_child(aim)
	aim.setup(b)
	overlay_layer = CanvasLayer.new()
	overlay_layer.layer = 6
	add_child(overlay_layer)
	overlay = Overlay3D.new()
	overlay.name = "Overlay3D"
	overlay.battle = b
	overlay.cam = rig.cam
	overlay.size = Vector2(1280.0, 720.0)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_layer.add_child(overlay)


func _build_env() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
	sun.light_color = Color(0.86, 0.92, 1.0)
	sun.light_energy = 1.32
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 3200.0
	sun.directional_shadow_split_1 = 0.08
	sun.directional_shadow_split_2 = 0.22
	sun.directional_shadow_split_3 = 0.5
	sun.directional_shadow_blend_splits = true
	sun.shadow_blur = 1.5
	add_child(sun)

	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.03, 0.05, 0.12)
	sm.sky_horizon_color = Color(0.09, 0.13, 0.24)
	sm.sky_curve = 0.12
	sm.ground_bottom_color = Color(0.02, 0.025, 0.045)
	sm.ground_horizon_color = Color(0.07, 0.1, 0.18)
	sm.sun_angle_max = 8.0
	sky.sky_material = sm

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_strength = 0.95
	env.set("glow_levels/1", 0.0)
	env.set("glow_levels/2", 0.4)
	env.set("glow_levels/3", 0.75)
	env.set("glow_levels/4", 0.9)
	env.set("glow_levels/5", 0.5)
	env.set("glow_levels/6", 0.0)
	env.set("glow_levels/7", 0.0)
	env.ssao_enabled = true
	env.ssao_radius = 60.0
	env.ssao_intensity = 1.6
	env.fog_enabled = true
	env.fog_light_color = Color(0.09, 0.115, 0.2)
	env.fog_density = 0.00032
	env.fog_sky_affect = 0.25

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)


# ============================================================ 逻辑层接口

func sync(delta: float) -> void:
	if battle == null:
		return
	var s0: int = Time.get_ticks_usec()
	terrain.sync(battle)
	view.sync(delta)
	fx.sync(delta)
	aim.sync(delta)
	if overlay != null:
		overlay.queue_redraw()
	last_sync_us = Time.get_ticks_usec() - s0


func follow(delta: float, center_t: float) -> void:
	var p = battle.player
	if p == null or rig == null:
		return
	rig.follow(delta, p.position, mouse_to_ground(), center_t)


func snap_to(p: Vector3) -> void:
	if rig != null:
		rig.snap_to(p)


func shake(amp: float, dur: float) -> void:
	if rig != null:
		rig.add_shake(amp, dur)


func _clamp_ground(v: Vector2) -> Vector2:
	return Vector2(clampf(v.x, 0.0, Data.WORLD), clampf(v.y, 0.0, Data.WORLD))


## 鼠标 → 地面（逻辑 2D 坐标）。射线失败时回退「英雄前方 300」；结果钳制 [0, 6000]
func mouse_to_ground() -> Vector2:
	if rig == null:
		return Vector2(3000.0, 3000.0)
	var hit = rig.ray_to_ground(get_viewport().get_mouse_position())
	if hit != null:
		return _clamp_ground(hit)
	var p = battle.player
	if p != null and is_instance_valid(p):
		var f: Vector2 = p.facing if p.facing.length() > 0.01 else Vector2.RIGHT
		return _clamp_ground(p.position + f.normalized() * 300.0)
	return Vector2(3000.0, 3000.0)


## 测试/截图用：屏幕坐标 → 地面
func screen_to_ground(screen_pos: Vector2) -> Vector2:
	var hit = rig.ray_to_ground(screen_pos)
	if hit == null:
		return Vector2(-1, -1)
	return _clamp_ground(hit)


func set_full_quality(on: bool) -> void:
	full_quality = on
	if sun != null:
		sun.shadow_enabled = on
	if env != null:
		env.ssao_enabled = on


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == LIGHT_LITE_KEY:
		set_full_quality(not full_quality)
		if battle != null and battle.hud != null and battle.hud.has_method("toast"):
			battle.hud.toast("画质：" + ("完整档" if full_quality else "轻量档（关阴影/SSAO）"))
		elif battle != null:
			battle.announce("画质：" + ("完整档" if full_quality else "轻量档（关阴影/SSAO）"), Color(0.8, 0.9, 1.0))