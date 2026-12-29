extends Node
## 3D 截图工具：真实窗口模式下渲染 3D 版菜单 / 开局 / 对线 / 交战 / 商店 / 记分板 / 暂停 / 结算，保存 1280×720 PNG。
## 用法：godot --path <工程> res://tools/shot_runner.tscn -- --shot --out=res://screenshots


var out_dir := "res://screenshots"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	DisplayServer.window_set_size(Vector2i(1280, 720))
	# ---------- 1. 菜单 ----------
	var menu: Control = load("res://menu.tscn").instantiate()
	get_tree().root.add_child.call_deferred(menu)
	while not menu.is_node_ready():
		await get_tree().process_frame
	await _frames(4)
	menu.sel_hero = 2
	menu.sel_diff = 1
	await _frames(3)
	await _shot("01_menu.png")
	menu.queue_free()
	await _frames(2)

	# ---------- 2. 对局 ----------
	# 不挂 AI：玩家英雄由本脚本 order_at 驱动（sim_mode=true 会让玩家英雄也交给 AI，可能自己回城/乱走）
	Game.sim_mode = false
	Game.hero_id = "lingyu"
	Game.difficulty = 1
	var b = load("res://battle.tscn").instantiate()
	get_tree().root.add_child.call_deferred(b)
	while not b.is_node_ready():
		await get_tree().process_frame
	var p = b.player
	# 截图期间关掉鼠标前瞻，镜头稳定对准英雄（center_cam_t 由 _update_camera 每步递减）
	b.center_cam_t = 9999.0
	await _frames(3)
	_ff(b, 12.0)
	b.world3d.snap_to(Vector3(p.position.x, 0.0, p.position.y))
	await _frames(4)
	await _shot("02_battle_start.png")

	# —— 走向中路：先到己方中路外塔旁，再往前压（模拟玩家持续朝敌方中路英雄移动 + 放技能）
	_ff(b, 20.0)
	_drive_toward_fight(b, 16.0)
	b.world3d.snap_to(Vector3(p.position.x, 0.0, p.position.y))
	await _frames(4)
	await _shot("03_battle_lane.png")

	# —— 推进到交战：玩家持续追着最近的敌方英雄打，直到身边 700 内有 3 个以上敌方单位（兵线交汇 / 团战）
	_drive_toward_fight(b, 120.0, true)
	b.world3d.snap_to(Vector3(p.position.x, 0.0, p.position.y))
	# 朝向最近敌人放技能（s1 穿云箭 / s2 疾风步），让弹道与特效出现在镜头里
	var foe = b.nearest_enemy_unit(p, 900.0, true)
	if foe != null and p.alive:
		for slot in [0, 1]:
			if p.skill_learned(slot):
				p.cast(slot, foe.position)
	await _frames(6)
	b.world3d.snap_to(Vector3(p.position.x, 0.0, p.position.y))
	await _frames(3)
	await _shot("04_battle_fight.png")

	# 商店
	b.shop_open = true
	await _frames(3)
	await _shot("05_shop.png")
	b.shop_open = false
	# 记分板
	b.scoreboard_open = true
	await _frames(3)
	await _shot("06_scoreboard.png")
	b.scoreboard_open = false
	# 暂停
	b.paused = true
	await _frames(3)
	await _shot("07_pause.png")
	b.paused = false
	# 推进到结束
	var guard := 0
	while not b.over and guard < 60 * 1150:
		b._process(1.0 / 60.0)
		guard += 1
	await _frames(4)
	await _shot("08_result.png")
	# 清理测试存档
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://canyon_clash.cfg"))
	print("SHOT_DONE time=%.1f over=%s winner=%d kills=%s" % [b.time, str(b.over), b.winner, str(b.kills)])
	get_tree().quit()


func _ff(b, secs: float) -> void:
	var n: int = int(secs * 60.0)
	for i in n:
		if b.over:
			return
		b._process(1.0 / 60.0)


## 模拟玩家：追最近的敌方英雄（无则走中路），血少/阵亡就回泉水等复活；可选「遇到 3 个以上敌人在 700 内即停」。
func _drive_toward_fight(b, secs: float, stop_on_clash := false) -> void:
	var p = b.player
	var steps: int = int(secs * 60.0)
	for i in steps:
		if b.over:
			return
		if i % 45 == 0:
			if p.alive:
				var foe = b.nearest_enemy_hero(p, 99999.0, true)
				if foe != null:
					p.order_at(foe.position)
				else:
					p.order_at(Vector2(3000.0, 3000.0))
		if stop_on_clash and p.alive and i % 20 == 0:
			var n_enemy := 0
			for e in b.enemies_near(p.position, 1 - p.team, 700.0):
				n_enemy += 1
			if n_enemy >= 3:
				return
		b._process(1.0 / 60.0)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var path: String = out_dir.path_join(file_name)
	img.save_png(path)
	print("SHOT %s %dx%d" % [ProjectSettings.globalize_path(path), img.get_width(), img.get_height()])