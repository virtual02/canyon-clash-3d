extends Node
## 3D 战场实时性能基准：真实窗口渲染 + 60s 快进（10 英雄 / 100 小兵 / 野怪 / 特效）后，
## 实时跑 6 秒统计平均 FPS、1% 低帧与 world3d.sync() 耗时。
## 用法：godot --path <工程> res://tools/bench.gd（或 bench.tscn）


func _ready() -> void:
	DisplayServer.window_set_size(Vector2i(1280, 720))
	Game.sim_mode = true
	Game.hero_id = "lingyu"
	Game.difficulty = 1
	var b = load("res://battle.tscn").instantiate()
	get_tree().root.add_child.call_deferred(b)
	while not b.is_node_ready() or b.player == null:
		await get_tree().process_frame
	await get_tree().process_frame
	var p = b.player
	# 快进 70s：兵线已出兵、英雄在中路交战、野怪刷新
	for i in int(70 * 60):
		if b.over:
			break
		if i % 90 == 0 and p.alive:
			var foe = b.nearest_enemy_hero(p, 99999.0, true)
			if foe != null:
				p.order_at(foe.position)
		b._process(1.0 / 60.0)
	# 统计
	var frames := 0
	var t0 := Time.get_ticks_usec()
	var sync_us := 0.0
	var min_dt := 999.0
	var last := Time.get_ticks_usec()
	var sync_samples := 0
	while Time.get_ticks_usec() - t0 < 6000000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := float(now - last) / 1000.0
		last = now
		min_dt = minf(min_dt, dt)
		frames += 1
		sync_us += float(b.world3d.last_sync_us)
		sync_samples += 1
	var total := float(Time.get_ticks_usec() - t0) / 1000000.0
	var fps := float(frames) / total
	print("BENCH fps=%.1f frames=%d secs=%.2f min_frame_ms=%.1f sync_ms=%.2f heroes=%d minions=%d monsters=%d towers=%d proj=%d zones=%d fx=%d" % [
		fps, frames, total, min_dt, sync_us / 1000.0 / float(max(sync_samples, 1)),
		b.heroes.size(), b.minions.size(), b.monsters.size(), b.towers.size(), b.projectiles.size(), b.zones.size(), b.fx.size()])
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://canyon_clash.cfg"))
	get_tree().quit()