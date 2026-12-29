class_name Battle
extends Node2D
## 对局总控（3D 版）：逻辑层完全沿用 2D 版（坐标仍是 6000×6000 平面），
## 不再自己 _draw 地形/单位，全部 3D 表现交给 world3d（World3D）。
## （M0：地图与相机、寻路烘焙；M1：小兵、塔、普攻、补刀）

const CELL := 75.0
const GRID_N := 80

var time := 0.0
var over := false
var winner := -1
var player_team := 0
var player = null
var difficulty := 1
var font: Font
var hud = null
var world3d = null          # World3D：3D 表现层根（相机 / 地形 / 单位 / 特效 / 瞄具 / 头顶层）
var fx3d = null             # Fx3D（World3D 注入，供 View3D 触发击杀碎块等）
var camera = null           # 给 HUD 小地图用的视野框代理（World3D.map_cam：zoom / position）

var heroes: Array = []
var minions: Array = []
var monsters: Array = []
var towers: Array = []
var crystals: Array = []
var projectiles: Array = []
var zones: Array = []
var timers: Array = []
var fx: Array = []
var next_uid := 1

var kills := [0, 0]
var gold_total := [0.0, 0.0]
var towers_destroyed := [0, 0]      # towers_destroyed[team] = 该队推掉的塔数
var boss_streak := [0, 0]
var feed: Array = []                # 击杀播报 {txt, color, t}

var next_wave_t := Data.WAVE_FIRST
var wave_count := 0
var _events_done := {"buffs": false, "boost": false, "decisive": false}
var _first_blood := false
var _camps_spawned := false
var _boss_spawned := {"tyrant": false, "overlord": false}

# 玩家输入状态
var aim_slot := -1
var aim_dir := Vector2.RIGHT
var aim_point := Vector2.ZERO
var shop_open := false
var scoreboard_open := false
var paused := false
var center_cam_t := 0.0

# 寻路
var astar := AStarGrid2D.new()
var lane_segs: Array = []
var jungle_segs: Array = []
var river_seg: Array = []
var base_segs: Array = []
var circles: Array = []


func _ready() -> void:
	difficulty = Game.difficulty
	_make_font()
	_build_walk_data()
	_build_astar()
	_spawn_all()
	world3d = Stage3D.new()
	world3d.name = "Stage3D"
	add_child(world3d)
	world3d.setup(self)
	camera = world3d.map_cam
	if player != null:
		world3d.snap_to(Vector3(player.position.x, 0.0, player.position.y))
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	hud = GameHud.new()
	hud.battle = self
	hud.size = Vector2(1280, 720)
	layer.add_child(hud)
	announce("全军出击！0:30 第一波兵线出发", Color(0.85, 0.92, 1.0))


func _make_font() -> void:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", "Segoe UI"])
	sf.font_weight = 600
	font = sf


# ============================================================ 地图可行走数据

func _build_walk_data() -> void:
	for lane in Data.LANES:
		for i in range(lane.size() - 1):
			lane_segs.append([lane[i], lane[i + 1]])
	river_seg = [Data.RIVER[0], Data.RIVER[1]]
	jungle_segs = Data.all_jungle_segs()
	base_segs = [[Data.FOUNTAIN[0], Data.CRYSTAL_POS[0]], [Data.FOUNTAIN[1], Data.CRYSTAL_POS[1]]]
	circles = [
		[Data.FOUNTAIN[0], Data.BASE_R], [Data.FOUNTAIN[1], Data.BASE_R],
		[Data.CRYSTAL_POS[0], 150.0], [Data.CRYSTAL_POS[1], 150.0],
	]


func dist_to_seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return p.distance_to(a)
	var k: float = clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * k)


func is_walkable(pos: Vector2, r := 0.0) -> bool:
	if pos.x < 40.0 or pos.y < 40.0 or pos.x > Data.WORLD - 40.0 or pos.y > Data.WORLD - 40.0:
		return false
	for c in circles:
		if pos.distance_to(c[0]) <= float(c[1]) - r * 0.5:
			return true
	for s in lane_segs:
		if dist_to_seg(pos, s[0], s[1]) <= Data.LANE_HALF - r:
			return true
	if dist_to_seg(pos, river_seg[0], river_seg[1]) <= Data.RIVER_HALF - r:
		return true
	for s in jungle_segs:
		if dist_to_seg(pos, s[0], s[1]) <= Data.JUNGLE_HALF - r:
			return true
	for s in base_segs:
		if dist_to_seg(pos, s[0], s[1]) <= 110.0 - r:
			return true
	return false


func line_walkable(a: Vector2, b: Vector2) -> bool:
	var d := a.distance_to(b)
	if d < 1.0:
		return true
	var steps: int = int(d / 45.0) + 1
	for i in range(1, steps + 1):
		var p := a.lerp(b, float(i) / float(steps))
		if not is_walkable(p, 14.0):
			return false
	return true


func in_grass(pos: Vector2) -> bool:
	for g in Data.GRASS:
		var c: Vector2 = g["pos"]
		var s: Vector2 = g["size"]
		if absf(pos.x - c.x) <= s.x * 0.5 and absf(pos.y - c.y) <= s.y * 0.5:
			return true
	return false


func _cell_of(pos: Vector2) -> Vector2i:
	return Vector2i(clampi(int(pos.x / CELL), 0, GRID_N - 1), clampi(int(pos.y / CELL), 0, GRID_N - 1))


func _cell_center(c: Vector2i) -> Vector2:
	return Vector2((c.x + 0.5) * CELL, (c.y + 0.5) * CELL)


func _build_astar() -> void:
	astar.region = Rect2i(0, 0, GRID_N, GRID_N)
	astar.cell_size = Vector2(CELL, CELL)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	for y in GRID_N:
		for x in GRID_N:
			var c := Vector2i(x, y)
			var center := _cell_center(c)
			if not is_walkable(center, 10.0):
				astar.set_point_solid(c, true)


## 返回从 from 到 to 的世界坐标路点数组（不含 from，含靠近 to 的终点）
func find_path(from: Vector2, to: Vector2) -> Array:
	var a := _cell_of(from)
	var b := _cell_of(to)
	if astar.is_point_solid(b):
		var fixed := _nearest_open_cell(b)
		if fixed.x < 0:
			return [to]
		b = fixed
	var raw := astar.get_id_path(a, b)
	var pts: Array = []
	for c in raw:
		pts.append(_cell_center(c))
	if pts.is_empty():
		pts.append(to)
	else:
		pts.append(to)
	return pts


func _nearest_open_cell(c: Vector2i) -> Vector2i:
	for r in range(1, 8):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var n := c + Vector2i(dx, dy)
				if n.x < 0 or n.y < 0 or n.x >= GRID_N or n.y >= GRID_N:
					continue
				if not astar.is_point_solid(n):
					return n
	return Vector2i(-1, -1)


# ============================================================ 生成单位

func _spawn_all() -> void:
	var spawn_i := 0
	for hid in Data.HERO_ORDER:
		var is_p: bool = hid == Game.hero_id
		var h: Hero = Hero.new()
		h.setup(self, hid, 0, is_p and not Game.sim_mode, 1)
		_place_hero(h, spawn_i)
		add_child(h)
		heroes.append(h)
		if is_p:
			player = h
		spawn_i += 1
	spawn_i = 0
	for hid in Data.HERO_ORDER:
		var h2: Hero = Hero.new()
		h2.setup(self, hid, 1, false, difficulty)
		_place_hero(h2, spawn_i)
		add_child(h2)
		heroes.append(h2)
		spawn_i += 1

	for td in Data.TOWERS:
		var tw := _make_tower(td)
		add_child(tw)
		towers.append(tw)
	for team in 2:
		var c := _make_crystal(team)
		add_child(c)
		crystals.append(c)


func _place_hero(h, idx: int) -> void:
	var base: Vector2 = Data.FOUNTAIN[h.team]
	var ang: float = TAU * float(idx) / 5.0 + 0.4
	h.position = base + Vector2(cos(ang), sin(ang)) * 95.0
	h.facing = (Vector2(3000, 3000) - h.position).normalized()


func _make_tower(td: Dictionary) -> Unit:
	var u := Unit.new()
	u.battle = self
	u.team = int(td["team"])
	u.kind = "tower"
	u.structure = true
	u.uid = next_uid
	next_uid += 1
	u.radius = Data.TOWER_STATS["radius"]
	u.max_hp = float(Data.TOWER_STATS["hp"][td["tier"]])
	u.hp = u.max_hp
	u.base_atk = float(Data.TOWER_STATS["atk"][td["tier"]])
	u.base_armor = float(Data.TOWER_STATS["armor"])
	u.base_mr = u.base_armor
	u.attack_interval = Data.TOWER_STATS["interval"]
	u.attack_range = Data.TOWER_STATS["range"]
	u.tier = int(td["tier"])
	u.lane = int(td["lane"])
	u.position = td["pos"]
	u.title = ("内塔" if td["tier"] == 0 else "外塔")
	return u


func _make_crystal(team: int) -> Unit:
	var u := Unit.new()
	u.battle = self
	u.team = team
	u.kind = "crystal"
	u.structure = true
	u.uid = next_uid
	next_uid += 1
	u.radius = Data.CRYSTAL_STATS["radius"]
	u.max_hp = Data.CRYSTAL_STATS["hp"]
	u.hp = u.max_hp
	u.base_atk = Data.CRYSTAL_STATS["atk"]
	u.base_armor = Data.CRYSTAL_STATS["armor"]
	u.base_mr = Data.CRYSTAL_STATS["mr"]
	u.attack_interval = Data.CRYSTAL_STATS["interval"]
	u.attack_range = Data.CRYSTAL_STATS["range"]
	u.position = Data.CRYSTAL_POS[team]
	u.title = "水晶"
	return u


func _make_monster(pos: Vector2, mtype: String) -> Unit:
	var st: Dictionary = Data.MONSTERS[mtype]
	var u := Unit.new()
	u.battle = self
	u.team = Data.NEUTRAL
	u.kind = "monster"
	u.uid = next_uid
	next_uid += 1
	u.monster_type = mtype
	u.title = st["name"]
	u.position = pos
	u.radius = float(st["radius"])
	u.max_hp = float(st["hp"])
	u.hp = u.max_hp
	u.base_atk = float(st["atk"])
	u.base_armor = float(st["armor"])
	u.base_mr = float(st["armor"])
	u.attack_interval = float(st["interval"])
	u.attack_range = float(st["range"])
	return u


func _spawn_camps() -> void:
	_camps_spawned = true
	for cd in Data.CAMPS:
		var m := _make_monster(cd["pos"], cd["kind"])
		add_child(m)
		monsters.append(m)


func _spawn_boss(kind: String) -> void:
	for bd in Data.BOSSES:
		if bd["kind"] != kind:
			continue
		var m := _make_monster(bd["pos"], kind)
		if time >= 600.0:
			m.max_hp = float(Data.MONSTERS[kind]["hp"]) * 1.4
			m.hp = m.max_hp
			m.base_atk = float(Data.MONSTERS[kind]["atk"]) * 1.4
		add_child(m)
		monsters.append(m)
		_boss_spawned[kind] = true
		announce("%s已降临河道！" % bd["name"], Data.GOLD_COLOR)
		Sfx.play("boss")
		cam_shake(10.0, 0.4)
		fx_ring(m.position, Data.GOLD_COLOR, 40.0, 300.0, 0.9, 4.0)
		return


# ============================================================ 主循环

func _process(delta: float) -> void:
	if over:
		if Input.is_action_just_pressed("restart"):
			Game.restart_match()
		return
	if paused:
		if Input.is_action_just_pressed("pause"):
			paused = false
		return
	time += delta
	_timeline_events()
	if heroes.size() > 0:
		if not Game.sim_mode:
			_player_input(delta)
		for h in heroes:
			h.tick(delta)
	for m in minions.duplicate():
		if is_instance_valid(m) and m.alive:
			_tick_minion(m, delta)
	for mo in monsters.duplicate():
		if is_instance_valid(mo) and mo.alive:
			_tick_monster(mo, delta)
	for tw in towers:
		if tw.alive:
			_tick_tower(tw, delta)
	for c in crystals:
		if c.alive:
			_tick_crystal(c, delta)
	_tick_projectiles(delta)
	_tick_zones()
	_tick_timers()
	_tick_fx()
	_separation(delta)
	_update_camera(delta)
	if world3d != null:
		world3d.sync(delta)
	if over:
		return
	if time >= Data.HARD_CAP_TIME:
		_hard_cap()


func _timeline_events() -> void:
	if time >= Data.WAVE_FIRST and time >= next_wave_t:
		_spawn_wave()
		var interval := 30.0
		if time >= Data.DECISIVE_TIME:
			interval = 20.0
		elif time >= 600.0:
			interval = 25.0
		next_wave_t = time + interval
	if not _events_done["buffs"] and time >= Data.BUFF_FIRST:
		_events_done["buffs"] = true
		_spawn_camps()
	if not _boss_spawned["tyrant"] and time >= 240.0:
		_spawn_boss("tyrant")
	if not _boss_spawned["overlord"] and time >= 480.0:
		_spawn_boss("overlord")
	if not _events_done["boost"] and time >= 600.0:
		_events_done["boost"] = true
		announce("兵线强化：每波追加炮车，兵线提速至 25s", Data.GOLD_COLOR)
		for mo in monsters:
			if mo.alive and (mo.monster_type == "tyrant" or mo.monster_type == "overlord"):
				mo.max_hp *= 1.4
				mo.hp *= 1.4
				mo.base_atk *= 1.4
	if not _events_done["decisive"] and time >= Data.DECISIVE_TIME:
		_events_done["decisive"] = true
		announce("决战时刻：防御塔护甲 −30%，兵线提速至 20s", Color(1.0, 0.55, 0.4))
		for tw in towers:
			tw.armor_mult = 0.7
		for c in crystals:
			c.armor_mult = 0.7


func _hard_cap() -> void:
	if over:
		return
	# 20:00 判定：先比已破塔数，塔数相同再比总经济
	var w: int = 0
	if towers_destroyed[1] > towers_destroyed[0] or (towers_destroyed[1] == towers_destroyed[0] and gold_total[1] > gold_total[0]):
		w = 1
	announce("20:00 时间到！按已破塔数（相同则比总经济）判定", Color(0.8, 0.9, 1.0))
	finish(w)


func finish(w: int) -> void:
	if over:
		return
	over = true
	winner = w
	Sfx.play("win" if w == player_team else "lose")
	if player != null:
		var kda: float = float(player.kills + player.assists) / float(maxi(1, player.deaths))
		Game.record_result(w == player_team, kda)


# ============================================================ 玩家输入

func _player_input(delta: float) -> void:
	var p = player
	if p == null or not p.alive:
		aim_slot = -1
		return
	var keys := ["skill_1", "skill_2", "skill_3"]
	var mp_world: Vector2 = world3d.mouse_to_ground() if world3d != null else p.position + Vector2(300, 0)
	aim_point = mp_world
	var to_m: Vector2 = mp_world - p.position
	if to_m.length() > 1.0:
		aim_dir = to_m.normalized()

	if Input.is_action_just_pressed("pause"):
		if shop_open:
			shop_open = false
		elif aim_slot >= 0:
			aim_slot = -1
		else:
			paused = not paused
		return
	if Input.is_action_just_pressed("shop"):
		if p.in_fountain():
			shop_open = not shop_open
		else:
			announce("只能在泉水内购买装备", Color(1.0, 0.6, 0.5))
		return
	if Input.is_action_just_pressed("recall"):
		p.toggle_recall()
	if Input.is_action_just_pressed("quick_cast"):
		p.quick_cast = not p.quick_cast
	if shop_open or paused:
		return

	if Input.is_action_just_pressed("skill_1"):
		_start_aim(p, 0)
	if Input.is_action_just_pressed("skill_2"):
		_start_aim(p, 1)
	if Input.is_action_just_pressed("skill_3"):
		_start_aim(p, 2)
	if Input.is_action_just_pressed("summoner"):
		_start_aim(p, 3)
	for i in 3:
		if aim_slot == i and Input.is_action_just_released(keys[i]):
			p.cast(i, aim_point)
			aim_slot = -1
	if aim_slot == 3 and Input.is_action_just_released("summoner"):
		p.cast(3, aim_point)
		aim_slot = -1
	# 快捷施法：按下即放
	var slot_actions := ["skill_1", "skill_2", "skill_3", "summoner"]
	for i in 4:
		if Input.is_action_just_pressed(slot_actions[i]) and p.quick_cast:
			p.cast(i, aim_point)
			aim_slot = -1

	if Input.is_action_just_pressed("attack"):
		if aim_slot >= 0:
			aim_slot = -1
		else:
			p.order_at(mp_world)
	elif Input.is_action_pressed("attack") and aim_slot < 0:
		p.order_at(mp_world)

	var dir := Vector2.ZERO
	dir.x = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	dir.y = Input.get_action_strength("move_down") - Input.get_action_strength("move_up")
	p.move_input = dir.normalized() if dir.length() > 0.05 else Vector2.ZERO
	p.aim_dir = aim_dir
	if Input.is_action_just_pressed("center_cam"):
		center_cam_t = 0.4


func _start_aim(p, slot: int) -> void:
	if slot == 3:
		if p.summoner_cd > 0.0:
			return
		var sd: Dictionary = Data.SUMMONERS[p.summoner]
		if sd["type"] != "flash":
			p.cast(3, aim_point)
			return
		aim_slot = 3
		return
	if not p.skill_learned(slot) or p.skill_cd[slot] > 0.0:
		return
	var sd2: Dictionary = Data.skill_data(p.hero_id, slot)
	if p.mp < float(sd2["mana"]):
		return
	aim_slot = slot


func _update_camera(delta: float) -> void:
	if world3d == null or player == null:
		return
	center_cam_t = maxf(center_cam_t - delta, 0.0)
	world3d.follow(delta, center_cam_t)


## 3D 镜头震动（塔破 8/0.3s、击杀 3/0.15s、Boss 刷新 10/0.4s、玩家阵亡 6/0.25s）
func cam_shake(amp: float, dur: float) -> void:
	if world3d != null:
		world3d.shake(amp, dur)


# ============================================================ 兵线

func _spawn_wave() -> void:
	wave_count += 1
	var stacks: int = mini(10, int(time / 60.0))
	var hp_mult: float = 1.0 + 0.08 * stacks
	var atk_mult: float = 1.0 + 0.06 * stacks
	for team in 2:
		for lane in 3:
			_spawn_lane_wave(team, lane, hp_mult, atk_mult)


func _spawn_lane_wave(team: int, lane: int, hp_mult: float, atk_mult: float) -> void:
	if minions.size() > 96:
		return
	var comp: Array = ["melee", "melee", "melee", "ranged"]
	if wave_count % 3 == 0:
		comp.append("cannon")
	if time >= 600.0:
		comp.append("cannon")
	# 对方该路两塔全破 → 超级兵
	var enemy_towers_alive := 0
	for tw in towers:
		if tw.team != team and tw.lane == lane and tw.alive:
			enemy_towers_alive += 1
	if enemy_towers_alive == 0:
		comp.append("super")
	var k := 0
	for mtype in comp:
		if minions.size() > 100:
			break
		_spawn_minion(team, lane, mtype, hp_mult, atk_mult, k, comp.size())
		k += 1


func _spawn_minion(team: int, lane: int, mtype: String, hp_mult: float, atk_mult: float, idx := 0, total := 1) -> Unit:
	var st: Dictionary = Data.MINIONS[mtype]
	var m := Unit.new()
	m.battle = self
	m.team = team
	m.kind = "minion"
	m.monster_type = mtype
	m.title = st["name"]
	m.uid = next_uid
	next_uid += 1
	m.radius = float(st["radius"])
	m.max_hp = float(st["hp"]) * hp_mult
	m.hp = m.max_hp
	m.base_atk = float(st["atk"]) * atk_mult
	m.base_armor = 0.0
	m.base_mr = 0.0
	m.attack_interval = float(st["interval"])
	m.attack_range = float(st["range"])
	m.move_speed = float(st["ms"])
	m.lane = lane
	var path: Array = Data.lane_path(team, lane)
	if total > 1:
		# 同一波小兵沿兵线方向错开站位，避免叠在同一点
		var dir0: Vector2 = (path[1] - path[0]).normalized()
		var perp := Vector2(-dir0.y, dir0.x)
		m.position = path[0] + dir0 * (-float(idx) * 26.0) + perp * (float(idx % 2) * 22.0 - 11.0)
	else:
		m.position = path[0]
	m.nav_path = path
	m.nav_idx = 1
	m.facing = (path[1] - path[0]).normalized()
	add_child(m)
	minions.append(m)
	return m


func _minion_acquire(m) -> Variant:
	var best = null
	var best_d := 480.0
	for h in heroes:
		if h.team == m.team or not h.alive or h.is_hidden():
			continue
		var d: float = m.position.distance_to(h.position)
		if d < best_d:
			best_d = d - 40.0
			best = h
	for o in minions:
		if o.team == m.team or not o.alive:
			continue
		var d2: float = m.position.distance_to(o.position)
		if d2 < best_d:
			best_d = d2
			best = o
	if best != null:
		return best
	# 无兵可打 → 看建筑
	for tw in towers:
		if tw.team != m.team and tw.alive and m.position.distance_to(tw.position) <= m.attack_range + m.radius + tw.radius + 40.0:
			return tw
	for c in crystals:
		if c.team != m.team and c.alive and crystal_exposed(c.team) and m.position.distance_to(c.position) <= m.attack_range + m.radius + c.radius + 50.0:
			return c
	return null


func _tick_minion(m, delta: float) -> void:
	m.tick_common(delta)
	m.update_grass(delta)
	if m.is_stunned():
		return
	m.ai_t -= delta
	if m.ai_t <= 0.0:
		m.ai_t = 0.25
		m.target = _minion_acquire(m)
	var tgt = m.target
	if tgt != null and (not is_instance_valid(tgt) or not tgt.alive):
		m.target = null
		tgt = null
	if tgt != null:
		var reach: float = m.attack_range + m.radius + tgt.radius
		var d: float = m.position.distance_to(tgt.position)
		if d <= reach:
			if m.attack_cd <= 0.0 and m.attack_windup < 0.0:
				_minion_start_attack(m, tgt)
		else:
			if m.attack_windup < 0.0:
				_unit_step(m, tgt.position, delta)
	else:
		_minion_follow_lane(m, delta)
	m.queue_redraw()


func _minion_start_attack(m, tgt) -> void:
	m.attack_cd = m.attack_interval
	m.facing = (tgt.position - m.position).normalized()
	var ranged: bool = m.monster_type == "ranged" or m.monster_type == "cannon"
	m.start_windup(0.16 if ranged else 0.20, tgt, _minion_fire.bind(m, tgt))


func _minion_fire(m, tgt) -> void:
	if not is_instance_valid(m) or not m.alive:
		return
	if not is_instance_valid(tgt) or not tgt.alive:
		return
	if m.position.distance_to(tgt.position) > m.attack_range + m.radius + tgt.radius + 70.0:
		return
	var ranged: bool = m.monster_type == "ranged" or m.monster_type == "cannon"
	if ranged:
		var col: Color = Data.TEAM_COLORS[m.team]
		spawn_projectile({
			"pos": m.position, "team": m.team, "src": m, "target": tgt, "dmg": m.eff_atk(), "dtype": "phys",
			"speed": 900.0, "radius": 5.0 if m.monster_type == "ranged" else 7.0, "color": col.lightened(0.2), "kind": "minion",
		})
	else:
		deal_damage(m, tgt, m.eff_atk(), "phys", {"minion": true})


func _minion_follow_lane(m, delta: float) -> void:
	if m.attack_windup >= 0.0:
		return
	var path: Array = m.nav_path
	if path.is_empty():
		return
	while m.nav_idx < path.size() - 1 and m.position.distance_to(path[m.nav_idx]) < 110.0:
		m.nav_idx += 1
	var dest: Vector2 = path[m.nav_idx]
	if m.position.distance_to(dest) < 26.0 and m.nav_idx == path.size() - 1:
		return
	_unit_step(m, dest, delta)


func _unit_step(u, dest: Vector2, delta: float) -> void:
	var to: Vector2 = dest - u.position
	var d: float = to.length()
	if d < 1.0:
		return
	var dir: Vector2 = to / d
	var dist: float = minf(u.eff_ms() * delta, d)
	_try_move(u, dir, dist)
	u.facing = dir


func _try_move(u, dir: Vector2, dist: float) -> void:
	var cur: Vector2 = u.position
	var tgt: Vector2 = cur + dir * dist
	if is_walkable(tgt, u.radius):
		u.position = tgt
		u.move_velocity = dir * (dist / 0.016)
		return
	var tx := Vector2(tgt.x, cur.y)
	if is_walkable(tx, u.radius):
		u.position = tx
		u.move_velocity = Vector2(dir.x, 0.0) * (dist / 0.016)
		return
	var ty := Vector2(cur.x, tgt.y)
	if is_walkable(ty, u.radius):
		u.position = ty
		u.move_velocity = Vector2(0.0, dir.y) * (dist / 0.016)
		return
	# 沿边界切向滑动
	var probe := cur + Vector2(-dir.y, dir.x) * dist
	if is_walkable(probe, u.radius):
		u.position = probe
		u.move_velocity = Vector2(-dir.y, dir.x) * (dist / 0.016)
		return
	u.move_velocity = Vector2.ZERO


func _separation(_delta: float) -> void:
	# 单位间轻微分离推力，避免叠成一团
	var all: Array = []
	for h in heroes:
		if h.alive:
			all.append(h)
	for m in minions:
		if m.alive:
			all.append(m)
	for mo in monsters:
		if mo.alive:
			all.append(mo)
	var n: int = all.size()
	for i in n:
		var a = all[i]
		for j in range(i + 1, n):
			var b = all[j]
			var d: float = a.position.distance_to(b.position)
			var min_d: float = a.radius + b.radius + 2.0
			if d < min_d and d > 0.01:
				var push: Vector2 = (a.position - b.position) / d * (min_d - d) * 0.35
				if not a.structure:
					_try_move(a, push.normalized(), push.length())
				if not b.structure:
					_try_move(b, -push.normalized(), push.length())


# ============================================================ 野怪

func _tick_monster(mo, delta: float) -> void:
	mo.tick_common(delta)
	mo.ai_t -= delta
	if mo.ai_t <= 0.0:
		mo.ai_t = 0.3
		mo.target = _monster_acquire(mo)
	var tgt = mo.target
	if tgt != null and (not is_instance_valid(tgt) or not tgt.alive or tgt.is_hidden()):
		mo.target = null
		tgt = null
	if tgt == null:
		# 脱战回血（营地野怪）
		if mo.monster_type != "tyrant" and mo.monster_type != "overlord":
			mo.hp = minf(mo.max_hp, mo.hp + mo.max_hp * 0.06 * delta)
		mo.queue_redraw()
		return
	var reach: float = mo.attack_range + mo.radius + tgt.radius
	if mo.position.distance_to(tgt.position) <= reach:
		if mo.attack_cd <= 0.0 and mo.attack_windup < 0.0:
			mo.attack_cd = mo.attack_interval
			mo.facing = (tgt.position - mo.position).normalized()
			mo.start_windup(0.28, tgt, _monster_fire.bind(mo, tgt))
	mo.queue_redraw()


func _monster_acquire(mo) -> Variant:
	var aggro: float = 300.0 if (mo.monster_type == "tyrant" or mo.monster_type == "overlord") else 250.0
	var best = null
	var best_d: float = aggro + mo.radius
	for h in heroes:
		if not h.alive or h.is_hidden():
			continue
		var d: float = mo.position.distance_to(h.position)
		if d < best_d:
			best_d = d
			best = h
	if best != null:
		return best
	for m in minions:
		if not m.alive:
			continue
		var d2: float = mo.position.distance_to(m.position)
		if d2 < best_d:
			best_d = d2
			best = m
	return best


func _monster_fire(mo, tgt) -> void:
	if not is_instance_valid(mo) or not mo.alive:
		return
	if not is_instance_valid(tgt) or not tgt.alive:
		return
	if mo.position.distance_to(tgt.position) > mo.attack_range + mo.radius + tgt.radius + 60.0:
		return
	if mo.monster_type == "tyrant" or mo.monster_type == "overlord":
		spawn_projectile({
			"pos": mo.position, "team": -1, "src": mo, "target": tgt, "dmg": mo.eff_atk(), "dtype": "phys",
			"speed": 1100.0, "radius": 10.0, "color": Color(1.0, 0.45, 0.3), "kind": "monster",
		})
	else:
		deal_damage(mo, tgt, mo.eff_atk(), "phys", {"monster": true})


# ============================================================ 防御塔 / 水晶

func _tower_acquire(tw) -> Variant:
	var best = null
	var best_d: float = tw.attack_range + 20.0
	for m in minions:
		if m.team == tw.team or not m.alive:
			continue
		var d: float = tw.position.distance_to(m.position)
		if d < best_d:
			best_d = d
			best = m
	if best != null:
		return best
	best_d = tw.attack_range + 20.0
	for h in heroes:
		if h.team == tw.team or not h.alive or h.is_hidden():
			continue
		var d2: float = tw.position.distance_to(h.position)
		if d2 < best_d:
			best_d = d2
			best = h
	return best


func _tick_tower(tw, delta: float) -> void:
	tw.anim_t += delta
	tw.attack_cd = maxf(tw.attack_cd - delta, 0.0)
	tw.flash_t = maxf(tw.flash_t - delta, 0.0)
	tw.ai_t -= delta
	if tw.ai_t <= 0.0:
		tw.ai_t = 0.2
		var forced = tw.forced_target
		if forced != null:
			if not is_instance_valid(forced) or not forced.alive or time > tw.forced_until or forced.position.distance_to(tw.position) > tw.attack_range + 60.0:
				tw.forced_target = null
				forced = null
		if forced != null:
			tw.target = forced
		else:
			tw.target = _tower_acquire(tw)
	var tgt = tw.target
	if tgt != null and (not is_instance_valid(tgt) or not tgt.alive or tgt.position.distance_to(tw.position) > tw.attack_range + tgt.radius + 10.0):
		tw.target = null
		tw.consec = 0
		tw.last_target = null
		tgt = null
	if tgt != null and tw.attack_cd <= 0.0:
		tw.attack_cd = tw.attack_interval
		var dmg: float = tw.base_atk
		if tgt.kind == "hero":
			if tw.last_target != tgt:
				tw.consec = 0
			dmg *= 1.0 + 0.25 * float(mini(tw.consec, 4))
			tw.consec += 1
		tw.last_target = tgt
		tw.facing = (tgt.position - tw.position).normalized()
		var col: Color = Data.TEAM_COLORS[tw.team]
		spawn_projectile({
			"pos": tw.position, "team": tw.team, "src": tw, "target": tgt, "dmg": dmg, "dtype": "phys",
			"speed": 1900.0, "radius": 9.0, "color": col.lightened(0.3), "kind": "tower", "opts": {"tower": true},
		})
	if tgt != null:
		tw.queue_redraw()


func _tick_crystal(c, delta: float) -> void:
	c.anim_t += delta
	c.attack_cd = maxf(c.attack_cd - delta, 0.0)
	if not crystal_exposed(c.team):
		c.target = null
		c.queue_redraw()
		return
	c.ai_t -= delta
	if c.ai_t <= 0.0:
		c.ai_t = 0.2
		var best = null
		var best_d: float = c.attack_range
		for m in minions:
			if m.team == c.team or not m.alive:
				continue
			var d: float = c.position.distance_to(m.position)
			if d < best_d:
				best_d = d
				best = m
		if best == null:
			for h in heroes:
				if h.team == c.team or not h.alive or h.is_hidden():
					continue
				var d2: float = c.position.distance_to(h.position)
				if d2 < best_d:
					best_d = d2
					best = h
		c.target = best
	var tgt = c.target
	if tgt != null and (not is_instance_valid(tgt) or not tgt.alive or tgt.position.distance_to(c.position) > c.attack_range + tgt.radius + 10.0):
		c.target = null
		tgt = null
	if tgt != null and c.attack_cd <= 0.0:
		c.attack_cd = c.attack_interval
		spawn_projectile({
			"pos": c.position, "team": c.team, "src": c, "target": tgt, "dmg": c.base_atk, "dtype": "phys",
			"speed": 1900.0, "radius": 11.0, "color": Data.TEAM_COLORS[c.team].lightened(0.3), "kind": "tower", "opts": {"tower": true},
		})
	c.queue_redraw()


## 某队水晶是否已解锁（对方任意一路两塔全破）
func crystal_exposed(team: int) -> bool:
	for lane in 3:
		var cnt := 0
		for tw in towers:
			if tw.team == team and tw.lane == lane and tw.alive:
				cnt += 1
		if cnt == 0:
			return true
	return false


func tower_has_minions(tw) -> bool:
	for m in minions:
		if m.alive and m.team != tw.team and tw.position.distance_to(m.position) <= tw.attack_range:
			return true
	return false


# ============================================================ 投射物

func spawn_projectile(d: Dictionary) -> Dictionary:
	var p := d.duplicate()
	p["pos"] = d["pos"]
	p["dir"] = d.get("dir", Vector2.RIGHT)
	p["speed"] = float(d.get("speed", 1200.0))
	p["radius"] = float(d.get("radius", 6.0))
	p["team"] = int(d.get("team", 0))
	p["src"] = d.get("src")
	p["target"] = d.get("target")
	p["dmg"] = float(d.get("dmg", 10.0))
	p["dtype"] = d.get("dtype", "phys")
	p["kind"] = d.get("kind", "basic")
	p["color"] = d.get("color", Color(1, 1, 1))
	p["pierce"] = bool(d.get("pierce", false))
	p["hit"] = {}
	p["traveled"] = 0.0
	p["max_dist"] = float(d.get("max_dist", 1200.0))
	p["opts"] = d.get("opts", {})
	p["slow"] = float(d.get("slow", 0.0))
	p["slow_dur"] = float(d.get("slow_dur", 0.0))
	p["falloff"] = float(d.get("falloff", 0.0))
	p["stack_burn"] = bool(d.get("stack_burn", false))
	p["is_basic"] = bool(d.get("is_basic", false))
	p["is_skill"] = bool(d.get("is_skill", false))
	p["hits"] = 0
	if p["target"] != null:
		p["dir"] = (p["target"].position - p["pos"]).normalized()
	projectiles.append(p)
	return p


func _tick_projectiles(delta: float) -> void:
	for i in range(projectiles.size() - 1, -1, -1):
		var p: Dictionary = projectiles[i]
		var gone := false
		if p["target"] != null:
			var tgt = p["target"]
			if not is_instance_valid(tgt) or not tgt.alive:
				projectiles.remove_at(i)
				continue
			var to: Vector2 = tgt.position - p["pos"]
			var d: float = to.length()
			var step: float = p["speed"] * delta
			if d <= step + float(tgt.radius) + 4.0:
				p["pos"] = tgt.position
				_proj_hit(p, tgt)
				gone = true
			else:
				p["dir"] = to / d
				p["pos"] += p["dir"] * step
		else:
			var step2: float = p["speed"] * delta
			p["pos"] += p["dir"] * step2
			p["traveled"] += step2
			if p["traveled"] >= p["max_dist"]:
				gone = true
			else:
				var u = _proj_first_hit(p)
				if u != null:
					_proj_hit(p, u)
					if not p["pierce"]:
						gone = true
		if gone:
			projectiles.remove_at(i)


func _proj_first_hit(p: Dictionary):
	var pos: Vector2 = p["pos"]
	var r: float = p["radius"]
	for h in heroes:
		if h.team == p["team"] or not h.alive or h.is_hidden():
			continue
		if p["hit"].has(h.uid):
			continue
		if pos.distance_to(h.position) <= r + h.radius:
			return h
	for m in minions:
		if m.team == p["team"] or not m.alive:
			continue
		if p["hit"].has(m.uid):
			continue
		if pos.distance_to(m.position) <= r + m.radius:
			return m
	for mo in monsters:
		if not mo.alive:
			continue
		if p["hit"].has(mo.uid):
			continue
		if pos.distance_to(mo.position) <= r + mo.radius:
			return mo
	for tw in towers:
		if tw.team == p["team"] or not tw.alive:
			continue
		if p["hit"].has(tw.uid):
			continue
		if pos.distance_to(tw.position) <= r + tw.radius:
			return tw
	for c in crystals:
		if c.team == p["team"] or not c.alive or not crystal_exposed(c.team):
			continue
		if p["hit"].has(c.uid):
			continue
		if pos.distance_to(c.position) <= r + c.radius:
			return c
	return null


func _proj_hit(p: Dictionary, u) -> void:
	p["hit"][u.uid] = true
	var src = p["src"]
	var dmg: float = p["dmg"]
	if p["falloff"] > 0.0:
		dmg *= maxf(0.2, 1.0 - p["falloff"] * float(p["hits"]))
		p["hits"] += 1
	if p["kind"] == "tower":
		deal_damage(src, u, dmg, "phys", {"tower": true})
		fx_ring(u.position, p["color"], 8.0, 30.0, 0.2, 2.0)
	elif p["kind"] == "monster":
		deal_damage(src, u, dmg, "phys", {"monster": true})
	elif p["kind"] == "minion":
		deal_damage(src, u, dmg, "phys", {"minion": true})
	elif p["is_basic"]:
		_hero_basic_land(src, u, dmg, p["opts"])
	elif p["is_skill"]:
		_skill_land(p, u)


func _skill_land(p: Dictionary, u) -> void:
	var src = p["src"]
	if src == null or not is_instance_valid(src):
		return
	if p["slow"] > 0.0:
		u.add_buff("slow", p["slow_dur"], {"pct": p["slow"]})
	deal_damage(src, u, p["dmg"], p["dtype"], {"skill": true})
	if p["stack_burn"] and src.kind == "hero" and src.hero_id == "yanshuang":
		add_burn_stack(src, u)
	fx_ring(u.position, p["color"], 6.0, 36.0, 0.25, 2.5)


# ============================================================ 技能区域 / 定时器 / 特效

func add_zone(z: Dictionary) -> void:
	zones.append(z)


func schedule(at: float, fn: Callable) -> void:
	timers.append({"at": at, "fn": fn})


func _tick_timers() -> void:
	for i in range(timers.size() - 1, -1, -1):
		if float(timers[i]["at"]) <= time:
			var fn: Callable = timers[i]["fn"]
			timers.remove_at(i)
			if fn.is_valid():
				fn.call()


func _tick_zones() -> void:
	for i in range(zones.size() - 1, -1, -1):
		var z: Dictionary = zones[i]
		if time >= float(z["until"]):
			if z["kind"] == "meteor_warn":
				_meteor_explode(z)
			elif z["kind"] == "delayed_circle":
				_delayed_explode(z)
			zones.remove_at(i)
			continue
		if z["kind"] == "wall" and time >= float(z["next_tick"]):
			z["next_tick"] = time + 0.5
			_wall_tick(z)


func _wall_tick(z: Dictionary) -> void:
	var c: Vector2 = z["center"]
	var d: Vector2 = z["dir"]
	var perp := Vector2(-d.y, d.x)
	var hl: float = float(z["length"]) * 0.5
	var ht: float = float(z["thick"]) * 0.5
	var src = z["src"]
	for u in _enemy_units_in_area(c, maxf(hl, ht) + 60.0, int(z["team"])):
		var rel: Vector2 = u.position - c
		if absf(rel.dot(d)) <= ht + u.radius and absf(rel.dot(perp)) <= hl + u.radius:
			if float(z["slow"]) > 0.0:
				u.add_buff("slow", 0.7, {"pct": float(z["slow"])})
			deal_damage(src, u, float(z["dmg"]) * 0.5, "magic", {"skill": true})


func _enemy_units_in_area(pos: Vector2, radius: float, team: int) -> Array:
	var out: Array = []
	for h in heroes:
		if h.team != team and h.alive and not h.is_hidden() and h.position.distance_to(pos) <= radius + h.radius:
			out.append(h)
	for m in minions:
		if m.team != team and m.alive and m.position.distance_to(pos) <= radius + m.radius:
			out.append(m)
	for mo in monsters:
		if team >= 0 and mo.alive and mo.position.distance_to(pos) <= radius + mo.radius:
			out.append(mo)
	return out


func _meteor_explode(z: Dictionary) -> void:
	var pos: Vector2 = z["pos"]
	var r: float = z["radius"]
	var src = z["src"]
	fx_boom(pos, r, Color(1.0, 0.5, 0.25), 0.6)
	Sfx.play("cast", 0.08)
	for u in _enemy_units_in_area(pos, r, int(z["team"])):
		var dmg: float = float(z["dmg"])
		if u.position.distance_to(pos) <= r * 0.3 + u.radius:
			dmg *= 1.3
		deal_damage(src, u, dmg, "magic", {"skill": true})
		if src != null and is_instance_valid(src) and src.kind == "hero" and src.hero_id == "yanshuang":
			add_burn_stack(src, u)


func _delayed_explode(z: Dictionary) -> void:
	var pos: Vector2 = z["pos"]
	var r: float = z["radius"]
	var src = z["src"]
	fx_boom(pos, r, Color(1.0, 0.8, 0.4), 0.45)
	for u in _enemy_units_in_area(pos, r, int(z["team"])):
		deal_damage(src, u, float(z["dmg"]), z.get("dtype", "magic"), {"skill": true})


func fx_text(pos: Vector2, txt: String, color: Color, size := 15) -> void:
	fx.append({"kind": "text", "pos": pos, "txt": txt, "color": color, "t0": time, "dur": 0.85, "size": size})
	if fx.size() > 160:
		fx.pop_front()


func fx_ring(pos: Vector2, color: Color, r0: float, r1: float, dur: float, w := 3.0) -> void:
	fx.append({"kind": "ring", "pos": pos, "color": color, "r0": r0, "r1": r1, "t0": time, "dur": dur, "w": w})


func fx_boom(pos: Vector2, r: float, color: Color, dur := 0.5) -> void:
	fx.append({"kind": "boom", "pos": pos, "r": r, "color": color, "t0": time, "dur": dur})
	fx.append({"kind": "ring", "pos": pos, "color": color, "r0": r * 0.3, "r1": r * 1.15, "t0": time, "dur": dur * 1.2, "w": 4.0})


func fx_line(a: Vector2, b: Vector2, color: Color, dur := 0.25, w := 4.0) -> void:
	fx.append({"kind": "line", "a": a, "b": b, "color": color, "t0": time, "dur": dur, "w": w})


func _tick_fx() -> void:
	for i in range(fx.size() - 1, -1, -1):
		if time - float(fx[i]["t0"]) > float(fx[i]["dur"]):
			fx.remove_at(i)


func announce(text: String, color := Color(0.9, 0.95, 1.0)) -> void:
	feed.append({"txt": text, "color": color, "t": time, "kind": "banner"})
	if feed.size() > 30:
		feed.pop_front()
	if hud != null and hud.has_method("banner"):
		hud.banner(text, color)


func feed_note(text: String, color := Color(0.9, 0.95, 1.0)) -> void:
	feed.append({"txt": text, "color": color, "t": time, "kind": "note"})
	if feed.size() > 30:
		feed.pop_front()


# ============================================================ 伤害与击杀结算

func deal_damage(src, tgt, amount: float, dtype: String, opts := {}) -> float:
	if tgt == null or not is_instance_valid(tgt) or not tgt.alive:
		return 0.0
	if amount <= 0.0:
		return 0.0
	if tgt.kind == "crystal" and not crystal_exposed(tgt.team):
		return 0.0
	var final: float = amount
	if dtype != "true":
		var def_val: float = 0.0
		if dtype == "phys":
			def_val = tgt.eff_armor()
			if tgt.kind == "tower" and not tower_has_minions(tgt):
				def_val *= 2.0      # 无兵线保护：护甲 +100%
		else:
			def_val = tgt.eff_mr()
			if src != null and is_instance_valid(src) and src.kind == "hero":
				def_val *= (1.0 - src.eff_pen_pct())
		final = final * 602.0 / (602.0 + maxf(def_val, 0.0))
	# 目标减伤（被动 / buff / 装备）
	if tgt.kind == "hero":
		final *= tgt.damage_taken_mult(src, dtype, opts)
	else:
		final *= 1.0 - tgt.buff_sum("dr", "pct", 0.0)
	# 来源增伤（英雄对英雄 / 对野怪的被动）
	if src != null and is_instance_valid(src) and src.kind == "hero":
		final *= src.damage_dealt_mult(tgt, dtype, opts)
	# 护盾吸收
	final = tgt.absorb_shield(final)
	final = maxf(final, 0.0)
	tgt.hp -= final
	tgt.flash_t = 0.14
	tgt.last_attacker = src
	tgt.last_hit_t = time
	if opts.get("basic", false):
		tgt.last_basic_t = time
	if tgt.kind == "tower" or tgt.kind == "crystal":
		tgt.hit_flash_tower = 0.15
	# 英雄伤害记录（助攻 / 塔仇恨）
	if src != null and is_instance_valid(src) and src.kind == "hero":
		if tgt.kind == "hero":
			tgt.hero_dmg[src.uid] = time
			src.dmg_dealt += final
			for tw in towers:
				if tw.team != src.team and tw.alive and tw.position.distance_to(src.position) <= tw.attack_range + 40.0:
					tw.forced_target = src
					tw.forced_until = time + 2.0
		elif tgt.kind == "monster":
			src.dmg_dealt += final
		# 吸血
		if opts.get("basic", false) and src.eff_lifesteal() > 0.0:
			src.heal(final * src.eff_lifesteal(), false)
		if opts.get("skill", false) and src.eff_spell_vamp() > 0.0:
			src.heal(final * src.eff_spell_vamp(), false)
	# 反伤刺甲 / 铁壁盾反
	if tgt.kind == "hero" and src != null and is_instance_valid(src) and src.alive and not opts.get("no_reflect", false):
		if opts.get("basic", false) and dtype == "phys" and tgt.has_item("thorn"):
			var refl: float = final * 0.15
			if refl > 1.0:
				deal_damage(tgt, src, refl, "true", {"no_reflect": true})
		if tgt.has_buff("tiebi_wall") and opts.get("basic", false):
			deal_damage(tgt, src, final * 0.2, "magic", {"no_reflect": true})
	# 受击打断回城
	if tgt.kind == "hero" and tgt.recall_active:
		tgt.cancel_recall()
	# 飘字
	if final >= 1.0:
		var show: bool = tgt.kind == "hero" or (src != null and is_instance_valid(src) and src.kind == "hero") or final >= 120.0
		if show:
			var col := Color(1.0, 0.92, 0.75)
			if dtype == "magic":
				col = Color(0.8, 0.65, 1.0)
			elif dtype == "true":
				col = Color(1.0, 1.0, 1.0)
			if opts.get("crit", false):
				col = Color(1.0, 0.82, 0.3)
			var sz := 15
			if tgt == player:
				col = Color(1.0, 0.45, 0.45)
			if opts.get("crit", false):
				sz = 19
			fx_text(tgt.position + Vector2(randf_range(-12, 12), -tgt.radius - 8.0), str(int(round(final))), col, sz)
	if tgt.hp <= 0.0:
		tgt.hp = 0.0
		_kill(tgt, src)
	return final


## 英雄普攻命中（近战直接调用 / 远程弹道命中回调）
func _hero_basic_land(src, tgt, dmg: float, opts: Dictionary) -> void:
	if src == null or not is_instance_valid(src) or not src.alive:
		return
	if tgt == null or not is_instance_valid(tgt) or not tgt.alive:
		return
	deal_damage(src, tgt, dmg, "phys", opts)
	# 红 BUFF：普攻附带 20% 减速 1.5s
	if src.has_buff("red_slow") and tgt.kind == "hero":
		tgt.add_buff("slow", 1.5, {"pct": 0.20})
	# 疾风步：附带目标 3% 最大生命真实伤害（上限 150）
	var gale: float = src.buff_sum("gale", "pct", 0.0)
	if gale > 0.0 and tgt.alive:
		var td: float = minf(float(src.buff_sum("gale", "cap", 150.0)), tgt.max_hp * gale)
		deal_damage(src, tgt, td, "true", {"no_reflect": true})


func add_burn_stack(src, tgt) -> void:
	if not is_instance_valid(tgt) or not tgt.alive:
		return
	tgt.burn_stacks = int(tgt.burn_stacks) + 1
	if tgt.burn_stacks >= 3:
		tgt.burn_stacks = 0
		var dmg: float = 60.0 + 15.0 * float(src.level)
		fx_boom(tgt.position, 70.0, Color(1.0, 0.45, 0.2), 0.35)
		deal_damage(src, tgt, dmg, "magic", {"skill": true})


func _kill(victim, killer) -> void:
	if not victim.alive:
		return
	victim.alive = false
	victim.hp = 0.0
	victim.buffs.clear()
	match victim.kind:
		"hero":
			_on_hero_killed(victim, killer)
		"minion":
			_on_minion_killed(victim, killer)
		"monster":
			_on_monster_killed(victim, killer)
		"tower":
			_on_tower_destroyed(victim, killer)
		"crystal":
			_crystal_destroyed(victim)


func _on_minion_killed(victim, killer) -> void:
	var st: Dictionary = Data.MINIONS[victim.monster_type]
	var kteam: int = 1 - victim.team
	var khero = null
	if killer != null and is_instance_valid(killer) and killer.kind == "hero":
		khero = killer
	var last_t: float = victim.last_hit_t
	if khero != null:
		khero.add_gold(float(st["gold"]), true)
		khero.cs += 1
	# 经验与漏刀补偿：击杀方 500 半径内英雄
	for h in heroes:
		if h.team != kteam or not h.alive:
			continue
		if h == khero or h.position.distance_to(victim.position) <= 620.0:
			h.gain_xp(float(st["xp"]) / (1.0 + (0.6 if h == khero else 0.0)))
			if h != khero:
				h.add_gold(12.0, false)
	minions.erase(victim)
	fx_ring(victim.position, Data.TEAM_COLORS[victim.team], 4.0, 22.0, 0.25, 2.0)
	# 炎霜灼烧：技能击杀时无需额外处理
	if last_t > 0.0 and khero == null:
		pass
	victim.queue_free()


func _find_hero_credit(victim, killer):
	if killer != null and is_instance_valid(killer) and killer.kind == "hero":
		return killer
	# 塔 / 小兵 / 野怪击杀：记给 10s 内最后造成伤害的敌方英雄
	var best = null
	var best_t := -999.0
	for uid in victim.hero_dmg.keys():
		var t: float = float(victim.hero_dmg[uid])
		if time - t > 10.0:
			continue
		var h = _hero_by_uid(int(uid))
		if h != null and h.alive or (h != null):
			if t > best_t:
				best_t = t
				best = h
	return best


func _hero_by_uid(uid: int):
	for h in heroes:
		if h.uid == uid:
			return h
	return null


func _on_hero_killed(victim, killer) -> void:
	var kteam: int = 1 - victim.team
	var khero = _find_hero_credit(victim, killer)
	var bounty: int = 180 + 25 * victim.streak
	var assist_gold: int = int(floor(float(bounty) * 0.5))
	var assists: Array = []
	for uid in victim.hero_dmg.keys():
		var t: float = float(victim.hero_dmg[uid])
		if time - t <= 10.0:
			var h = _hero_by_uid(int(uid))
			if h != null and h != khero and h.team == kteam:
				assists.append(h)
	victim.deaths += 1
	victim.streak = 0
	victim.cancel_recall()
	kills[kteam] += 1
	# 复活甲：3s 后原地复活 50% 生命
	var revived_by_item := false
	if victim.has_item("revive") and victim.revive_cd <= 0.0:
		revived_by_item = true
		victim.revive_cd = 180.0
		victim.revive_pending = true
		victim.revive_pos = victim.position
		victim.respawn_t = 3.0
	else:
		victim.respawn_t = 6.0 + 1.6 * float(victim.level - 1)
	if khero != null:
		khero.add_gold(float(bounty), true)
		khero.kills += 1
		khero.streak += 1
		khero.gain_xp(120.0)
		if khero.hero_id == "wuhen":
			khero.heal(khero.max_hp * 0.15, false)
		if assists.size() > 0:
			var share: int = int(assist_gold / assists.size())
			for a in assists:
				a.add_gold(float(share), true)
				a.assists += 1
				a.gain_xp(60.0)
		var col: Color = Data.TEAM_COLORS[khero.team]
		var streak_txt := ""
		if khero == player:
			streak_txt = ""
		if khero.streak >= 3:
			streak_txt = "  · 连杀 %d！" % khero.streak
		var txt: String = "%s 击杀 %s%s" % [khero.title, victim.title, streak_txt]
		announce(txt, col)
		feed_note("%s  ⚔  %s" % [khero.title, victim.title], col)
		if not _first_blood:
			_first_blood = true
			announce("第一滴血！", Data.GOLD_COLOR)
		Sfx.play("kill", 0.25)
		cam_shake(3.0, 0.15)
		if victim == player:
			cam_shake(6.0, 0.25)
		if khero == player or victim == player:
			pass
	else:
		announce("%s 阵亡" % victim.title, Color(0.8, 0.85, 0.95))
	fx_boom(victim.position, 70.0, Data.TEAM_COLORS[victim.team], 0.5)
	if revived_by_item:
		feed_note("%s 触发复活甲" % victim.title, Data.GOLD_COLOR)


func _on_monster_killed(victim, killer) -> void:
	var mtype: String = victim.monster_type
	var st: Dictionary = Data.MONSTERS[mtype]
	var khero = null
	if killer != null and is_instance_valid(killer) and killer.kind == "hero":
		khero = killer
	else:
		khero = _find_hero_credit(victim, killer)
	victim.queue_redraw()
	fx_boom(victim.position, victim.radius * 1.8, Data.GOLD_COLOR, 0.45)
	if khero == null:
		monster_respawn_later(victim)
		return
	var team: int = khero.team
	var gold: int = int(st["gold"])
	if mtype == "tyrant" or mtype == "overlord":
		# 连续击杀 3 次后掉落 −30%
		boss_streak[team] += 1
		boss_streak[1 - team] = 0
		if boss_streak[team] >= 3:
			gold = int(float(gold) * 0.7)
		for h in heroes:
			if h.team == team:
				h.add_gold(float(gold), true)
		khero.gain_xp(float(st["xp"]))
		var nm: String = st["name"]
		announce("%s 被 %s 击杀！" % [nm, khero.title], Data.GOLD_COLOR if team == player_team else Data.TEAM_COLORS[team])
		if mtype == "tyrant":
			for h in heroes:
				if h.team == team:
					h.add_buff("atk_up", 90.0, {"flat": 25.0})
					h.add_buff("ap_up", 90.0, {"flat": 40.0})
			feed_note("暴君之力：全队 +25 攻击 +40 法强（90s）", Data.GOLD_COLOR)
		else:
			_schedule_overlord_waves(team)
			feed_note("主宰先锋：三路主宰兵推进（3 波）", Data.GOLD_COLOR)
		monster_respawn_later(victim)
		return
	# 普通野怪
	khero.add_gold(float(gold), true)
	khero.gain_xp(float(st["xp"]))
	if mtype == "blue_buff":
		khero.add_buff("cdr_up", 90.0, {"pct": 0.20})
		khero.add_buff("mp_regen", 90.0, {"pct": 0.02})
		feed_note("%s 获得 蓝 BUFF（冷却缩减 +20%%）" % khero.title, Color(0.55, 0.8, 1.0))
	elif mtype == "red_buff":
		khero.add_buff("red_buff", 90.0, {"pct": 0.15})
		khero.add_buff("red_slow", 90.0)
		feed_note("%s 获得 红 BUFF（攻击 +15%% · 普攻减速）" % khero.title, Color(1.0, 0.6, 0.45))
	monster_respawn_later(victim)


func monster_respawn_later(mo) -> void:
	var mtype: String = mo.monster_type
	var delay := 90.0
	if mtype == "tyrant":
		delay = 150.0
	elif mtype == "overlord":
		delay = 180.0
	elif mtype == "small":
		delay = 70.0
	mo.respawn_at = time + delay
	mo.visible = false
	schedule(time + delay, _respawn_monster.bind(mo))


func _respawn_monster(mo) -> void:
	if mo == null or not is_instance_valid(mo):
		return
	mo.alive = true
	mo.hp = mo.max_hp
	mo.buffs.clear()
	mo.target = null
	mo.visible = true
	mo.attack_cd = 0.0
	mo.attack_windup = -1.0
	if (mo.monster_type == "tyrant" or mo.monster_type == "overlord") and time >= 600.0 and not mo.scaled_after:
		mo.scaled_after = true
		mo.max_hp *= 1.4
		mo.hp = mo.max_hp
		mo.base_atk *= 1.4
		announce("%s 再次降临（强化 +40%%）" % mo.title, Data.GOLD_COLOR)
		Sfx.play("boss")
	mo.queue_redraw()


func _schedule_overlord_waves(team: int) -> void:
	for w in 3:
		schedule(time + float(w) * 10.0, _spawn_overlord_wave.bind(team))


func _spawn_overlord_wave(team: int) -> void:
	for lane in 3:
		if minions.size() > 76:
			return
		var m := _spawn_minion(team, lane, "super", 1.0, 1.0)
		if m != null:
			m.move_speed = 240.0
			m.title = "主宰兵"


func _on_tower_destroyed(tw, killer) -> void:
	var team: int = 1 - tw.team
	towers_destroyed[team] += 1
	var g: int = 300 if tw.tier == 0 else 250
	var per: int = 250 if tw.tier == 1 else 300
	per = g
	for h in heroes:
		if h.team == team:
			h.add_gold(float(per), true)
			h.gain_xp(float(Data.TOWER_STATS["xp"]))
	announce("%s 防御塔被摧毁！" % ("蓝方" if tw.team == 0 else "红方"), Data.TEAM_COLORS[team])
	Sfx.play("tower")
	cam_shake(8.0, 0.3)
	fx_boom(tw.position, 150.0, Data.TEAM_COLORS[tw.team], 0.8)
	tw.queue_redraw()
	# 记给参与推塔的英雄（伤害/最后一击）
	var khero = null
	if killer != null and is_instance_valid(killer) and killer.kind == "hero":
		khero = killer
	if khero != null:
		feed_note("%s 推掉 %s%s" % [khero.title, "蓝方" if tw.team == 0 else "红方", tw.title], Data.TEAM_COLORS[team])
	if crystal_exposed(tw.team):
		announce("%s 水晶已暴露！" % ("蓝方" if tw.team == 0 else "红方"), Color(1.0, 0.5, 0.4))


func _crystal_destroyed(c: Unit) -> void:
	fx_boom(c.position, 320.0, Data.TEAM_COLORS[c.team], 1.2)
	cam_shake(14.0, 0.5)
	Sfx.play("tower")
	announce("%s 水晶被摧毁！" % ("蓝方" if c.team == 0 else "红方"), Color(1.0, 0.85, 0.4))
	finish(1 - c.team)


func respawn_hero(h) -> void:
	h.alive = true
	h.buffs.clear()
	h.burn_stacks = 0
	h.attack_windup = -1.0
	h.cast_lock = 0.0
	h.attack_cd = 0.0
	h.target = null
	h.nav_path = []
	h.has_order_point = false
	h.order_target = null
	h.move_input = Vector2.ZERO
	if h.revive_pending:
		h.revive_pending = false
		h.position = h.revive_pos
		h.hp = h.max_hp * 0.5
		h.mp = h.max_mp * 0.5
		fx_ring(h.position, Data.GOLD_COLOR, 20.0, 120.0, 0.6, 4.0)
	else:
		var idx := 0
		for i in heroes.size():
			if heroes[i] == h:
				idx = i % 5
		var base: Vector2 = Data.FOUNTAIN[h.team]
		var ang: float = TAU * float(idx) / 5.0 + 0.4
		h.position = base + Vector2(cos(ang), sin(ang)) * 95.0
		h.hp = h.max_hp
		h.mp = h.max_mp
	if h.ai != null:
		h.ai.on_respawn()
	h.queue_redraw()


# ============================================================ 地形（3D 版已移至 terrain3d.gd / world3d.gd，逻辑层不再 _draw）


# ============================================================ 辅助查询

func nearest_enemy_hero(src, max_dist: float, include_hidden := false):
	var best = null
	var best_d := max_dist
	for h in heroes:
		if h.team == src.team or not h.alive:
			continue
		if not include_hidden and h.is_hidden():
			continue
		var d: float = src.position.distance_to(h.position)
		if d < best_d:
			best_d = d
			best = h
	return best


func enemies_near(pos: Vector2, team: int, radius: float, include_hidden := false) -> Array:
	var out: Array = []
	for h in heroes:
		if h.team != team and h.alive and (include_hidden or not h.is_hidden()) and h.position.distance_to(pos) <= radius:
			out.append(h)
	return out


func allies_near(pos: Vector2, team: int, radius: float) -> Array:
	var out: Array = []
	for h in heroes:
		if h.team == team and h.alive and h.position.distance_to(pos) <= radius:
			out.append(h)
	return out


func nearest_enemy_unit(src, max_dist: float, include_struct := false, include_hidden := false, include_monster := false):
	var best = null
	var best_d := max_dist
	for h in heroes:
		if h.team == src.team or not h.alive:
			continue
		if not include_hidden and h.is_hidden():
			continue
		var d: float = src.position.distance_to(h.position)
		if d < best_d:
			best_d = d
			best = h
	for m in minions:
		if m.team == src.team or not m.alive:
			continue
		var d2: float = src.position.distance_to(m.position)
		if d2 < best_d:
			best_d = d2
			best = m
	if include_monster:
		for mo in monsters:
			if not mo.alive:
				continue
			var d3: float = src.position.distance_to(mo.position)
			if d3 < best_d:
				best_d = d3
				best = mo
	if include_struct:
		for tw in towers:
			if tw.team == src.team or not tw.alive:
				continue
			var d4: float = src.position.distance_to(tw.position)
			if d4 < best_d:
				best_d = d4
				best = tw
		for c in crystals:
			if c.team == src.team or not c.alive or not crystal_exposed(c.team):
				continue
			var d5: float = src.position.distance_to(c.position)
			if d5 < best_d:
				best_d = d5
				best = c
	return best


func unit_at(pos: Vector2, team: int) -> Variant:
	# 玩家右键点选：对方单位优先
	var best = null
	var best_d := 46.0
	for h in heroes:
		if h.team != team and h.alive and not h.is_hidden() and h.position.distance_to(pos) <= h.radius + 26.0:
			return h
	for m in minions:
		if m.team != team and m.alive and m.position.distance_to(pos) <= m.radius + 24.0:
			best = m
			best_d = 0.0
	for mo in monsters:
		if mo.alive and mo.position.distance_to(pos) <= mo.radius + 24.0:
			return mo
	for tw in towers:
		if tw.team != team and tw.alive and tw.position.distance_to(pos) <= tw.radius + 22.0:
			return tw
	for c in crystals:
		if c.team != team and c.alive and crystal_exposed(c.team) and c.position.distance_to(pos) <= c.radius + 22.0:
			return c
	return best