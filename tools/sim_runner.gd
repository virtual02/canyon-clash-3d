extends Node
## 无头对局模拟（全 AI 代打）：验证完整一局能跑到结束、各系统不报错。
## 用法：godot --headless --path <工程> res://tools/sim_runner.tscn -- --hero=tiebi --diff=1 --max=1200


func _ready() -> void:
	var hero := "tiebi"
	var diff := 1
	var max_t := 1200.0
	var quiet := false
	var trace := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hero="):
			hero = a.substr(7)
		elif a.begins_with("--diff="):
			diff = int(a.substr(7))
		elif a.begins_with("--max="):
			max_t = float(a.substr(6))
		elif a == "--quiet":
			quiet = true
		elif a == "--trace":
			trace = true
	Game.sim_mode = true
	Game.hero_id = hero
	Game.difficulty = diff
	var ps: PackedScene = load("res://battle.tscn")
	var b = ps.instantiate()
	get_tree().root.add_child.call_deferred(b)
	while not b.is_node_ready():
		await get_tree().process_frame
	var dt := 1.0 / 60.0
	var steps := 0
	var next_report := 60.0
	var t0 := Time.get_ticks_msec()
	var limit: int = int(max_t * 60.0) + 10
	var was_alive := {}
	while not b.over and b.time < max_t and steps < limit:
		b._process(dt)
		steps += 1
		if trace:
			for h in b.heroes:
				var id: int = h.get_instance_id()
				if h.alive:
					was_alive[id] = [h.hp, str(h.ai.state) if h.ai != null else "P", h.position, b.nearest_enemy_hero(h, 700.0) != null]
				elif was_alive.has(id):
					var info: Array = was_alive[id]
					print("DEATH T=%4d %s t%d state=%s pos=%s hp_last=%.0f enemy_near=%s" % [int(b.time), h.hero_id, h.team, info[1], str(info[2].round()), info[0], str(info[3])])
					was_alive.erase(id)
		if not quiet and b.time >= next_report and not b.over:
			next_report += 60.0
			_report(b)
	print("SIM_END hero=%s diff=%d steps=%d time=%.1f over=%s winner=%d kills=%s towers=%s gold=%s ms=%d" % [hero, diff, steps, b.time, str(b.over), b.winner, str(b.kills), str(b.towers_destroyed), str([int(b.gold_total[0]), int(b.gold_total[1])]), Time.get_ticks_msec() - t0])
	for h in b.heroes:
		var st := "player"
		if h.ai != null:
			st = str(h.ai.state)
		print("  HERO %s team=%d %slv=%d kda=%d/%d/%d cs=%d gold=%d dmg=%d items=%s alive=%s state=%s pos=%s" % [h.hero_id, h.team, "P " if h == b.player else "  ", h.level, h.kills, h.deaths, h.assists, h.cs, int(h.gold), int(h.dmg_dealt), str(h.items), str(h.alive), st, str(h.position.round())])
	b.queue_free()
	get_tree().quit()


func _report(b) -> void:
	var tw_hp := [0.0, 0.0]
	for tw in b.towers:
		if tw.alive:
			tw_hp[tw.team] += tw.hp
	var line := "T=%4d kills=%s towers=%s tw_hp=%s gold=%s minions=%d monsters=%d proj=%d" % [int(b.time), str(b.kills), str(b.towers_destroyed), str([int(tw_hp[0]), int(tw_hp[1])]), str([int(b.gold_total[0]), int(b.gold_total[1])]), b.minions.size(), b.monsters.size(), b.projectiles.size()]
	print(line)
	for h in b.heroes:
		var st := "P" if h.ai == null else str(h.ai.state)
		print("   %s t%d %s Lv%d %d/%d/%d cs%d g%d hp%d/%d %s" % [h.hero_id, h.team, st, h.level, h.kills, h.deaths, h.assists, h.cs, int(h.gold), int(h.hp), int(h.max_hp), "alive" if h.alive else "dead"])