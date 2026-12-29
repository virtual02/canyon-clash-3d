class_name CameraRig
extends Node3D
## 王者式斜俯视透视相机（《峡谷争锋 3D 设计书》§2）：
## Perspective FOV 42°、pitch −52°、yaw 0（固定，不旋转）；
## 机位到焦点 950（垂直高 749 / 水平后撤 585）；焦点 = 目标点 + (0,0,−60)（朝屏幕上方前移 60）。
## 目标点 = 英雄位置 + 前瞻（朝鼠标 ≤120，指数平滑 k=2.5），跟随 1−exp(−9·dt)，钳制 [420,5580]；
## 滚轮缩放 950×[0.90,1.15]；震动幅度 ≤10、0.25~0.5s 指数衰减；阵亡镜头继续跟阵亡点。

class MapCam:
	## HUD 小地图视野框用的代理（HUD 读 zoom.x / position）
	var zoom := Vector2(1.15, 1.15)
	var position := Vector2(3000.0, 3000.0)

const FOV := 42.0
const PITCH_DEG := -52.0
const BASE_DIST := 950.0
const NEAR := 5.0
const FAR := 6000.0
const ZOOM_MIN := 0.90
const ZOOM_MAX := 1.15
const LOOK_AHEAD := 120.0
const LOOK_K := 2.5
const FOLLOW_K := 9.0
const BOUND_MIN := 420.0
const BOUND_MAX := 5580.0
const FOCUS_FORWARD := -60.0   # 焦点相对目标点在 z 上的前移（屏幕上方）
const SHAKE_MAX := 10.0

var cam: Camera3D = null
var map_cam := MapCam.new()
var dist := BASE_DIST
var dist_goal := BASE_DIST
var target := Vector3(3000.0, 0.0, 3000.0)
var look := Vector2.ZERO
var shake_amp := 0.0
var shake_dur := 0.25
var shake_t := 0.0
var shake_step := 0.0
var zoom_enabled := true


func setup() -> void:
	cam = Camera3D.new()
	cam.name = "Camera3D"
	cam.fov = FOV
	cam.near = NEAR
	cam.far = FAR
	cam.current = true
	add_child(cam)
	_apply()


func _clamp_target(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, BOUND_MIN, BOUND_MAX), 0.0, clampf(p.z, BOUND_MIN, BOUND_MAX))


## 立即到位（开局 / 截图用）
func snap_to(p: Vector3) -> void:
	target = _clamp_target(p)
	look = Vector2.ZERO
	dist = dist_goal
	shake_amp = 0.0
	shake_t = 0.0
	_apply()


## 每帧跟随。player_pos / mouse_world 为逻辑层 2D 坐标；center_t > 0 表示「回正」中（忽略鼠标前瞻）
func follow(delta: float, player_pos: Vector2, mouse_world: Vector2, center_t: float) -> void:
	var aim := Vector2.ZERO
	if center_t <= 0.0:
		var off: Vector2 = mouse_world - player_pos
		if off.length() > 10.0:
			aim = off.normalized() * minf(off.length() * 0.25, LOOK_AHEAD)
	look = look.lerp(aim, 1.0 - exp(-LOOK_K * delta))
	var goal := _clamp_target(Vector3(player_pos.x + look.x, 0.0, player_pos.y + look.y))
	target = target.lerp(goal, 1.0 - exp(-FOLLOW_K * delta))
	dist = lerpf(dist, dist_goal, 1.0 - exp(-9.0 * delta))
	if shake_amp > 0.0:
		shake_t += delta
		if shake_t >= shake_dur:
			shake_amp = 0.0
	_apply()


## 回正：复位缩放 + 清掉前瞻
func reset_view() -> void:
	dist_goal = BASE_DIST
	look = Vector2.ZERO


func add_shake(amp: float, dur: float) -> void:
	var cur: float = shake_amp * _shake_decay()
	if amp >= cur or shake_t >= shake_dur:
		shake_amp = minf(amp, SHAKE_MAX)
		shake_dur = maxf(dur, 0.05)
		shake_t = 0.0


func _shake_decay() -> float:
	if shake_amp <= 0.0 or shake_dur <= 0.0 or shake_t >= shake_dur:
		return 0.0
	return exp(-4.0 * shake_t / shake_dur)


func _nrand(x: float) -> float:
	return fposmod(sin(x * 12.9898) * 43758.5453, 1.0) * 2.0 - 1.0


func _apply() -> void:
	if cam == null:
		return
	var pitch: float = deg_to_rad(-PITCH_DEG)
	var focus: Vector3 = target + Vector3(0.0, 0.0, FOCUS_FORWARD)
	var pos: Vector3 = focus + Vector3(0.0, sin(pitch) * dist, cos(pitch) * dist)
	if shake_amp > 0.0 and shake_t < shake_dur:
		var a: float = shake_amp * _shake_decay()
		shake_step += 1.0
		pos += Vector3(_nrand(shake_step * 1.71), 0.0, _nrand(shake_step * 2.33 + 5.1)) * a
	cam.position = pos
	cam.rotation_degrees = Vector3(PITCH_DEG, 0.0, 0.0)
	# HUD 小地图视野框：缩放越大（机位越低）视野越小
	map_cam.position = Vector2(target.x, target.z)
	var z: float = 1.15 * BASE_DIST / maxf(dist, 1.0)
	map_cam.zoom = Vector2(z, z)


## 屏幕点 → 地面 y=0 平面交点（失败返回 null）
func ray_to_ground(screen_pos: Vector2) -> Variant:
	if cam == null:
		return null
	var o: Vector3 = cam.project_ray_origin(screen_pos)
	var n: Vector3 = cam.project_ray_normal(screen_pos)
	if absf(n.y) < 0.0001:
		return null
	var t_hit: float = -o.y / n.y
	if t_hit < 0.0 or t_hit > 30000.0:
		return null
	var hit: Vector3 = o + n * t_hit
	return Vector2(hit.x, hit.z)


func ground_to_screen(p: Vector2, y := 0.0) -> Vector2:
	return cam.unproject_position(Vector3(p.x, y, p.y))


func _unhandled_input(event: InputEvent) -> void:
	if not zoom_enabled:
		return
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			dist_goal = clampf(dist_goal * 0.94, BASE_DIST * ZOOM_MIN, BASE_DIST * ZOOM_MAX)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			dist_goal = clampf(dist_goal / 0.94, BASE_DIST * ZOOM_MIN, BASE_DIST * ZOOM_MAX)
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("center_cam"):
		reset_view()