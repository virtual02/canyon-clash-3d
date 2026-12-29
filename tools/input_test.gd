extends Node
## 玩家输入链路自检（无头 + --fixed-fps 60）：WASD 移动、JKL 瞄准施法、回城、商店买卖、记分板、结算。
## 用法：godot --headless --fixed-fps 60 --path <工程> res://tools/input_test.tscn

var fails := 0


func _check(name: String, ok: bool, extra := "") -> void:
	if not ok:
		fails += 1
	print("CHECK %s %s %s" % ["PASS" if ok else "FAIL", name, extra])


func _ready() -> void:
	Game.sim_mode = false
	Game.hero_id = "yanshuang"
	Game.difficulty = 1
	var b = load("res://battle.tscn").instantiate()
	get_tree().root.add_child.call_deferred(b)
	while not b.is_node_ready():
		await get_tree().process_frame
	await _frames(2)
	var p = b.player
	_check("player_control", p != null and p.is_player and p.ai == null)
	_check("5v5_spawn", b.heroes.size() == 10 and b.towers.size() == 12 and b.crystals.size() == 2)
	# 1. WASD 向右移动
	var x0: float = p.position.x
	Input.action_press("move_right")
	await _frames(60)
	Input.action_release("move_right")
	_check("move_right", p.position.x > x0 + 150.0, "dx=%.1f" % (p.position.x - x0))
	await _frames(2)
	# 2. J 技能：按住瞄准 → 松开释放
	var mp0: float = p.mp
	Input.action_press("skill_1")
	await _frames(3)
	_check("aim_slot_on_press", b.aim_slot == 0, "aim_slot=%d" % b.aim_slot)
	Input.action_release("skill_1")
	await _frames(3)
	_check("cast_on_release", p.skill_cd[0] > 0.0 and p.mp < mp0, "cd=%.2f mp=%.0f->%.0f" % [p.skill_cd[0], mp0, p.mp])
	# 3. 未解锁技能 / 蓝耗不足不放
	_check("unlearned_skill_blocked", p.cast(2, p.position + Vector2(100, 0)) == false)
	# 4. 右键点地移动（order_at）
	var dest: Vector2 = p.position + Vector2(260, 0)
	p.order_at(dest)
	await _frames(70)
	_check("order_move", p.position.distance_to(dest) < 80.0, "d=%.1f" % p.position.distance_to(dest))
	# 5. 回城：B → 4s 后传回泉水
	_check("not_in_fountain_before_recall", not p.in_fountain())
	p.toggle_recall()
	_check("recall_started", p.recall_active)
	await _frames(270)
	_check("recall_done_to_fountain", p.in_fountain() and not p.recall_active, "pos=%s" % str(p.position.round()))
	# 6. 商店：P 打开 → 左键购买 → 面板槽位左键卖出
	b.shop_open = true
	await _frames(2)
	var gold0: float = p.gold
	var idx: int = Data.ITEM_ORDER.find("sword")
	b.hud._on_click(MOUSE_BUTTON_LEFT, b.hud._shop_rect(idx).get_center())
	_check("shop_buy_click", p.items.has("sword") and p.gold < gold0, "gold %.0f->%.0f items=%s" % [gold0, p.gold, str(p.items)])
	b.shop_open = false
	await _frames(2)
	var slot_pos: Vector2 = Vector2(b.hud.HERO_PANEL.position.x + 14 + 23, b.hud.HERO_PANEL.position.y + 88 + 17)
	b.hud._on_click(MOUSE_BUTTON_LEFT, slot_pos)
	_check("panel_sell_click", p.items.is_empty(), str(p.items))
	# 7. D 召唤师（闪现）快捷施放
	var sp0: Vector2 = p.position
	b.aim_point = p.position + Vector2(300, 0)
	b._start_aim(p, 3)
	await _frames(2)
	_check("flash_aim", b.aim_slot == 3)
	Input.action_press("summoner")
	await _frames(2)
	Input.action_release("summoner")
	await _frames(3)
	_check("flash_cast", p.summoner_cd > 0.0, "cd=%.1f" % p.summoner_cd)
	# 8. 记分板开关（由 battle 轮询 Tab；直接置位验证绘制不报错）
	b.scoreboard_open = true
	await _frames(3)
	b.scoreboard_open = false
	# 9. 暂停：Esc 切换
	Input.action_press("pause")
	await _frames(2)
	Input.action_release("pause")
	await _frames(2)
	_check("pause_toggle", b.paused == true)
	Input.action_press("pause")
	await _frames(2)
	Input.action_release("pause")
	await _frames(2)
	_check("pause_resume", b.paused == false)
	# 9b. 3D：mouse_to_ground 往返误差 < 3 单位（屏幕投影 → 地面射线）
	var max_err := 0.0
	for off in [Vector2(0, 0), Vector2(320, -180), Vector2(-260, 240), Vector2(120, 380)]:
		var wp: Vector2 = p.position + off
		var scr: Vector2 = b.world3d.rig.ground_to_screen(wp)
		var back: Vector2 = b.world3d.screen_to_ground(scr)
		max_err = maxf(max_err, back.distance_to(wp))
	_check("mouse_to_ground_roundtrip", max_err < 3.0, "max_err=%.3f" % max_err)
	# 9c. 3D：Aim3D 在 4 种技能类型下生成对应形状（rect / ring，含组合）
	var aim = b.world3d.aim
	var aim_cases := [
		["tiebi", 0, "rect", "dash_stun"],
		["yanshuang", 1, "rect", "wall"],
		["yanshuang", 2, "ring", "meteor"],
		["wuhen", 2, "ring", "execute"],
	]
	var aim_ok := true
	var aim_detail := ""
	for c in aim_cases:
		p.hero_id = c[0]
		p.skill_lv = [2, 2, 2]
		b.aim_slot = int(c[1])
		b.aim_dir = Vector2(1, 0)
		b.aim_point = p.position + Vector2(500, 0)
		aim.sync(0.016)
		var shapes: Array = aim.last_shapes.duplicate()
		var hit: bool = shapes.has(c[2])
		aim_detail += "%s:%s " % [str(c[3]), str(shapes)]
		if not hit:
			aim_ok = false
	b.aim_slot = -1
	aim.sync(0.016)
	_check("aim3d_shapes_by_skill_type", aim_ok, aim_detail.strip_edges())
	p.hero_id = "tiebi"
	p.skill_lv = [0, 0, 0]
	p.recalc()
	# 10. 结算（切 sim_mode 以免测试写入玩家战绩存档）
	Game.sim_mode = true
	b.finish(0)
	await _frames(3)
	_check("finish_over", b.over and b.winner == 0)
	print("INPUT_TEST_DONE fails=%d" % fails)
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame