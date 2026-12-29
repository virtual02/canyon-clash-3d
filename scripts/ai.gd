class_name HeroAI
extends RefCounted
## AI 英雄控制器：四层优先级（生存 > 收割 > 目标选择 > 运营），三档难度只改参数不改流程。

var h
var b
var diff: Dictionary = {}
var role_id := ""
var state := "lane"
var goal := Vector2.ZERO
var fight_target = null
var thinking := 0.0
var rng := RandomNumberGenerator.new()
var _stuck_t := 0.0
var _last_pos := Vector2.ZERO
var _dodge_t := 0.0


func setup(hero, battle, difficulty_index: int) -> void:
	h = hero
	b = battle
	diff = Data.DIFFICULTY[clampi(difficulty_index, 0, Data.DIFFICULTY.size() - 1)]
	role_id = hero.hero_id
	rng.seed = hash(hero.uid * 7919 + difficulty_index * 31)
	thinking = rng.randf_range(0.05, 0.3)


func on_respawn() -> void:
	state = "lane"
	thinking = 0.0
	_stuck_t = 0.0
	goal = Vector2.ZERO


# ---------------------------------------------------------------- 主入口

func act(delta: float) -> void:
	if not h.alive or h.recall_active:
		_recall_wait()
		return
	if h.cast_lock > 0.0:
		return
	thinking -= delta
	if thinking <= 0.0:
		thinking = float(diff["react"])
		think()
	if h.is_taunted():
		var tb: Dictionary = h.get_buff("taunt")
		var src = tb.get("src")
		if src != null and is_instance_valid(src) and src.alive:
			h._chase_attack(src, delta)
		return
	if h.is_rooted():
		_try_cast_while_rooted()
		return
	# 辅助：随时看队友血量
	if role_id == "xi":
		_support_kit()
	# 受击闪避：被敌方弹道锁定时横向位移
	_check_dodge(delta)
	match state:
		"rest":
			pass
		"retreat":
			_retreat_kit()
			_do_move_goal(delta)
		"recall":
			_do_recall(delta)
		"fight":
			_do_fight(delta)
		"farm":
			_do_farm(delta)
		"push":
			_do_push(delta)
		"jungle":
			_do_jungle(delta)
		"boss":
			_do_boss(delta)
		_:
			_do_lane(delta)
	# 卡住检测
	if h.position.distance_to(_last_pos) < 3.0 and state != "rest" and h.attack_windup < 0.0:
		_stuck_t += delta
		if _stuck_t > 1.4:
			_stuck_t = 0.0
			h.nav_path = []
			var ang: float = rng.randf() * TAU
			b._try_move(h, Vector2(cos(ang), sin(ang)), 80.0)
	else:
		_stuck_t = 0.0
		_last_pos = h.position


func _retreat_kit() -> void:
	# 残血撤退时用保命/位移技能：无痕隐身加速、翎羽疾风步、铁壁护盾
	var hp_pct: float = h.hp / maxf(h.max_hp, 1.0)
	if role_id == "wuhen" and _ready(1):
		h.cast(1, h.position)
	elif role_id == "lingyu" and _ready(1) and hp_pct < 0.5:
		h.cast(1, h.position)
	elif role_id == "tiebi" and _ready(1) and hp_pct < 0.4:
		h.cast(1, h.position)


func _recall_wait() -> void:
	# 回城读条中：下一步由 think 接管
	thinking -= 0.016


# ---------------------------------------------------------------- 决策（每 react 秒）

func think() -> void:
	if not h.alive:
		return
	var hp_pct: float = h.hp / maxf(h.max_hp, 1.0)
	var home: Vector2 = Data.FOUNTAIN[h.team]
	var in_fountain: bool = h.in_fountain()
	var melee: bool = Data.HEROES[role_id]["melee"]
	var retreat_line: float = maxf(float(diff["retreat"]), 0.44 if melee else 0.30)
	if role_id == "wuhen":
		retreat_line = maxf(retreat_line, 0.50)
	if in_fountain:
		_buy_items()
	# 1. 泉水休整
	if in_fountain and hp_pct < 0.85:
		state = "rest"
		return
	# 2. 生存
	var e_hero = b.nearest_enemy_hero(h, 950.0)
	if hp_pct < retreat_line and e_hero != null:
		state = "retreat"
		goal = home
		fight_target = null
		if h.recall_active:
			h.cancel_recall()
		return
	if hp_pct < retreat_line * 0.6 and not in_fountain and e_hero == null:
		state = "recall"
		return
	# 2.5 打野残血不硬刷：低于 45% 离开野区（野怪还在打就先走开，安全了再回城）
	if h.lane < 0 and hp_pct < 0.52 and not in_fountain:
		fight_target = null
		var mob_near := false
		for mo in b.monsters:
			if mo.alive and h.position.distance_to(mo.position) < 560.0:
				mob_near = true
				break
		if e_hero == null and not mob_near:
			state = "recall"
		else:
			state = "retreat"
			goal = home
		return
	# 3. 商店行程
	if not in_fountain and e_hero == null and _want_shop() and hp_pct > 0.5 and state != "recall":
		state = "recall"
		return
	if state == "recall":
		if e_hero == null and not in_fountain:
			return
		state = "lane"
	# 4. 战斗 / 收割 / 推塔
	var tw_push = _tower_to_push()
	if e_hero != null:
		var mine: int = b.allies_near(e_hero.position, h.team, 780.0).size()
		var theirs: int = b.enemies_near(e_hero.position, h.team, 780.0, false).size()
		var en_pct: float = e_hero.hp / maxf(e_hero.max_hp, 1.0)
		var enemy_low: bool = en_pct < 0.30
		var my_low: bool = hp_pct < 0.55
		var wave_ok: bool = _enemy_minions_near(h.position, 420.0) <= _own_minions_near(h.position, 420.0) + 1
		var support_ok: bool = not (role_id == "xi" and hp_pct < 0.45)
		var adv: bool = enemy_low or mine > theirs or (mine == theirs and wave_ok and hp_pct > 0.70 and en_pct <= hp_pct)
		# 近战贴远程：没有人数/血量优势不硬冲
		if melee and not enemy_low and hp_pct < 0.80 and mine <= theirs:
			adv = false
		if adv and support_ok and not my_low:
			state = "fight"
			fight_target = e_hero
			goal = e_hero.position
			return
		if my_low and not enemy_low:
			state = "retreat"
			goal = home
			fight_target = null
			return
		if tw_push != null and h.position.distance_to(e_hero.position) > 460.0:
			state = "push"
			fight_target = tw_push
			return
	# 5. Boss 争夺
	if bool(diff["boss"]):
		if state == "boss" and _valid(fight_target) and _is_boss(fight_target) and hp_pct > 0.5:
			return
		var boss = _boss_to_contest()
		if boss != null:
			state = "boss"
			fight_target = boss
			return
	# 6. 打野
	if h.lane < 0:
		var camp = _next_camp()
		if camp != null:
			state = "jungle"
			fight_target = camp
			return
		# 无野可刷 → 去中路找节奏
		var em0 = _nearest_enemy_minion(900.0, 1)
		if em0 != null:
			state = "farm"
			fight_target = em0
			return
		state = "lane"
		goal = _lane_anchor_for(1)
		return
	# 7. 对线：兵线到塔下优先推塔
	if tw_push != null and (e_hero == null or h.position.distance_to(e_hero.position) > 480.0):
		state = "push"
		fight_target = tw_push
		return
	# 10 分钟后：兵线在塔附近或塔残血 → 强推
	if b.time >= 600.0:
		var tw_l = _lane_enemy_tower()
		if tw_l != null and h.position.distance_to(tw_l.position) < 2400.0:
			if tw_l.hp / maxf(tw_l.max_hp, 1.0) < 0.5 or _own_minions_near(tw_l.position, 1150.0) >= 2:
				state = "push"
				fight_target = tw_l
				return
	var em = _nearest_enemy_minion(600.0)
	if em != null and _minion_safe(em):
		state = "farm"
		fight_target = em
		return
	state = "lane"
	goal = _lane_anchor_for(h.lane)


# ---------------------------------------------------------------- 状态执行

func _do_move_goal(delta: float) -> void:
	if h.position.distance_to(goal) > 70.0:
		h._nav_to(goal, delta)


func _do_recall(delta: float) -> void:
	if h.in_fountain():
		_buy_items()
		state = "rest"
		return
	var e = b.nearest_enemy_hero(h, 1300.0)
	if e != null:
		if h.recall_active:
			h.cancel_recall()
		h._nav_to(Data.FOUNTAIN[h.team], delta)
		state = "retreat"
		goal = Data.FOUNTAIN[h.team]
		return
	if not h.recall_active:
		h.start_recall()


func _do_lane(delta: float) -> void:
	if h.position.distance_to(goal) > 44.0:
		h._nav_to(goal, delta)


func _do_fight(delta: float) -> void:
	var tgt = fight_target
	if not _valid(tgt) or tgt.team == h.team or tgt.is_hidden():
		think()
		return
	if _enemy_tower_danger(tgt.position):
		state = "lane"
		fight_target = null
		goal = _lane_anchor_for(h.lane if h.lane >= 0 else 1)
		return
	# 换血劣势 → 撤
	if tgt.kind == "hero":
		var my_hp: float = h.hp / maxf(h.max_hp, 1.0)
		var en_hp: float = tgt.hp / maxf(tgt.max_hp, 1.0)
		if my_hp < 0.40 and en_hp > 0.25:
			state = "retreat"
			fight_target = null
			goal = Data.FOUNTAIN[h.team]
			return
	_engage(tgt, delta, true)


func _do_farm(delta: float) -> void:
	var tgt = fight_target
	if not _valid(tgt):
		think()
		return
	if not _minion_safe(tgt):
		state = "lane"
		return
	var cnt: int = _enemy_minions_near(tgt.position, 420.0)
	if cnt >= 3 and h.mp / maxf(h.max_mp, 1.0) > 0.55:
		_wave_clear(tgt.position)
	_engage(tgt, delta, false)


func _do_push(delta: float) -> void:
	var tgt = fight_target
	if not _valid(tgt):
		think()
		return
	if tgt.kind == "tower":
		var own_near := 0
		var enemy_min_near := 0
		for m in b.minions:
			if not m.alive:
				continue
			if m.team == h.team and m.position.distance_to(tgt.position) <= tgt.attack_range + 220.0:
				own_near += 1
			elif m.team != h.team and m.position.distance_to(tgt.position) <= tgt.attack_range:
				enemy_min_near += 1
		# 塔正在打小兵（有己方兵在塔射程内）→ 可以安全输出；否则等兵线
		if own_near < 1 or enemy_min_near > 0:
			if not (b.time >= 600.0 and tgt.hp / maxf(tgt.max_hp, 1.0) < 0.4 and h.hp / h.max_hp > 0.75 and h.position.distance_to(tgt.position) > tgt.attack_range + h.eff_range() + 120.0):
				state = "lane"
				goal = _lane_anchor_for(h.lane if h.lane >= 0 else 1)
				return
	_engage(tgt, delta, h.hero_id == "yanshuang" or h.hero_id == "lingyu")


func _do_jungle(delta: float) -> void:
	var tgt = fight_target
	if not _valid(tgt):
		think()
		return
	# 刷到一半残血：立刻收手重新决策（回城/回家）
	if h.hp / maxf(h.max_hp, 1.0) < 0.42:
		think()
		return
	_try_smite(tgt)
	_engage(tgt, delta, true)


func _do_boss(delta: float) -> void:
	var tgt = fight_target
	if not _valid(tgt):
		think()
		return
	# 打 Boss 掉到 45% 以下：收手重新决策，不硬扛
	if h.hp / maxf(h.max_hp, 1.0) < 0.45:
		think()
		return
	_try_smite(tgt)
	_engage(tgt, delta, true)


# ---------------------------------------------------------------- 通用战斗动作

func _engage(tgt, delta: float, use_skills: bool) -> void:
	if not _valid(tgt):
		return
	var d: float = h.position.distance_to(tgt.position)
	var reach: float = h.eff_range() + h.radius + tgt.radius
	if d <= reach:
		h._chase_attack(tgt, delta)
	else:
		h._nav_to(tgt.position, delta)
	if use_skills:
		_try_skills_on(tgt, d)


func _try_skills_on(tgt, d: float) -> void:
	var sp: float = float(diff["skill_p"])
	var err: float = float(diff["aim_err"]) * rng.randf_range(-1.0, 1.0)
	var aim: Vector2 = tgt.position + tgt.move_velocity * (clampf(d / 1300.0, 0.0, 0.9) * 0.85 + err)
	match role_id:
		"tiebi":
			if _ready(0) and d < 270.0:
				h.cast(0, tgt.position)
			if _ready(1) and h.hp / h.max_hp < 0.75:
				h.cast(1, h.position)
			if _ready(2) and d < 250.0 and (b.enemies_near(h.position, 1 - h.team, 300.0).size() >= 2 or tgt.hp / tgt.max_hp < 0.55):
				h.cast(2, h.position)
		"yanshuang":
			if _ready(0) and d < 880.0 and rng.randf() < sp:
				h.cast(0, aim)
			if _ready(1) and d < 560.0:
				h.cast(1, aim)
			if _ready(2) and d < 640.0 and rng.randf() < sp:
				h.cast(2, aim)
		"lingyu":
			if _ready(0) and d < 960.0 and rng.randf() < sp:
				h.cast(0, aim)
			if _ready(1) and d < 430.0 and tgt.kind == "hero":
				h.cast(1, h.position)
			if _ready(2) and tgt.kind == "hero":
				h.cast(2, h.position)
		"wuhen":
			if _ready(1) and d < 620.0 and d > 240.0:
				h.cast(1, aim)
			if _ready(0) and d < 330.0:
				h.cast(0, aim)
			if _ready(2) and d < 250.0 and (tgt.hp / maxf(tgt.max_hp, 1.0) < 0.5 or d < 170.0):
				h.cast(2, aim)


func _wave_clear(center: Vector2) -> void:
	if role_id == "yanshuang":
		if _ready(0):
			h.cast(0, center)
		if _ready(1):
			h.cast(1, center)


func _support_kit() -> void:
	if h.cast_lock > 0.0 or h.is_stunned() or h.is_taunted():
		return
	var low = _lowest_ally_hp(0.78)
	if low == null:
		return
	if _ready(0) and low.hp / low.max_hp < 0.66:
		h.cast(0, low.position)
	if _ready(1) and low.hp / low.max_hp < 0.74:
		h.cast(1, low.position)


func _try_smite(tgt) -> void:
	if h.summoner != "smite" or h.summoner_cd > 0.0:
		return
	if not _valid(tgt) or tgt.kind != "monster":
		return
	var sm: Dictionary = Data.SUMMONERS["smite"]
	var dmg: float = float(sm["base"]) + float(sm["per"]) * float(h.level)
	if tgt.hp <= dmg * 1.05 and h.position.distance_to(tgt.position) <= 540.0:
		h.cast(3, tgt.position)


func _try_cast_while_rooted() -> void:
	# 被定身仍可施法/普攻
	if _valid(fight_target) and fight_target.team != h.team:
		var d: float = h.position.distance_to(fight_target.position)
		if d <= h.eff_range() + h.radius + fight_target.radius + 20.0:
			h._chase_attack(fight_target, 0.0)
		_try_skills_on(fight_target, d)


func _check_dodge(delta: float) -> void:
	if float(diff["dodge"]) <= 0.0:
		return
	for p in b.projectiles:
		if p["team"] == h.team or p["team"] < 0:
			continue
		if p["target"] == h and h.position.distance_to(p["pos"]) < 380.0:
			if rng.randf() < float(diff["dodge"]) * delta * 3.0:
				var d: Vector2 = p["dir"]
				var perp := Vector2(-d.y, d.x)
				if rng.randf() < 0.5:
					perp = -perp
				b._try_move(h, perp, 190.0 * delta * 4.0)
			return


# ---------------------------------------------------------------- 判断辅助

func _valid(u) -> bool:
	return u != null and is_instance_valid(u) and u.alive


func _is_boss(u) -> bool:
	return u.monster_type == "tyrant" or u.monster_type == "overlord"


func _ready(slot: int) -> bool:
	if not h.skill_learned(slot) or h.skill_cd[slot] > 0.0:
		return false
	return h.mp >= h.skill_cost(slot)


func _lowest_ally_hp(threshold: float):
	var best = null
	var best_r := threshold
	for a in b.allies_near(h.position, h.team, 600.0):
		var r: float = a.hp / maxf(a.max_hp, 1.0)
		if r < best_r:
			best_r = r
			best = a
	return best


func _want_shop() -> bool:
	var id: String = h.next_item()
	if id == "" or h.items.size() >= 6:
		return false
	return h.gold >= float(Data.ITEMS[id]["price"])


func _buy_items() -> void:
	var guard := 0
	while guard < 4:
		guard += 1
		if h.items.size() >= 6:
			return
		var id: String = h.next_item()
		if id == "":
			return
		if h.gold < float(Data.ITEMS[id]["price"]):
			return
		if not h.buy_item(id):
			return


func _enemy_tower_danger(pos: Vector2) -> bool:
	for tw in b.towers:
		if tw.team == h.team or not tw.alive:
			continue
		if pos.distance_to(tw.position) <= tw.attack_range + 40.0 and not b.tower_has_minions(tw):
			return true
	return false


func _minion_safe(m) -> bool:
	for tw in b.towers:
		if tw.team == h.team or not tw.alive:
			continue
		if m.position.distance_to(tw.position) <= tw.attack_range + 70.0 and not b.tower_has_minions(tw):
			return false
	return true


func _nearest_enemy_minion(max_d: float, lane_only := -1):
	var best = null
	var best_d := max_d
	for m in b.minions:
		if m.team == h.team or not m.alive:
			continue
		if lane_only >= 0 and m.lane != lane_only:
			continue
		var d: float = h.position.distance_to(m.position)
		if d < best_d:
			best_d = d
			best = m
	return best


func _enemy_minions_near(pos: Vector2, radius: float) -> int:
	var cnt := 0
	for m in b.minions:
		if m.team != h.team and m.alive and m.position.distance_to(pos) <= radius:
			cnt += 1
	return cnt


func _next_camp():
	var best = null
	var best_d := 99999.0
	for mo in b.monsters:
		if not mo.alive or _is_boss(mo):
			continue
		var own_side: bool = mo.position.distance_to(Data.FOUNTAIN[h.team]) <= mo.position.distance_to(Data.FOUNTAIN[1 - h.team])
		var d: float = h.position.distance_to(mo.position)
		if not own_side:
			# 反野：营地附近有敌方英雄就不去
			if b.enemies_near(mo.position, h.team, 750.0).size() > 0:
				continue
			d += 2600.0
		if d < best_d:
			best_d = d
			best = mo
	return best


func _boss_to_contest():
	var best = null
	var hp_pct: float = h.hp / maxf(h.max_hp, 1.0)
	for mo in b.monsters:
		if not mo.alive or not _is_boss(mo):
			continue
		var d: float = h.position.distance_to(mo.position)
		var bh: float = mo.hp / mo.max_hp
		if bh < 0.35 and d > 1200.0:
			continue
		var en: int = b.enemies_near(mo.position, h.team, 800.0).size()
		var al: int = b.allies_near(mo.position, h.team, 800.0).size()
		var joins: bool = al >= 2 or (al >= 1 and bh < 0.85)
		if role_id == "wuhen":
			# 刺客皮薄：不单刷 Boss，至少 1 名队友（不含自己）在打且 Boss 已被磨血才加入
			var others: int = al - 1
			if d < 3000.0 and hp_pct > 0.62 and en <= others:
				if others >= 2 or (others >= 1 and bh < 0.75) or (bh < 0.30 and d < 1200.0):
					best = mo
		elif d < 1400.0 and hp_pct > 0.68 and h.mp / maxf(h.max_mp, 1.0) > 0.35 and en <= al:
			if joins or (en == 0 and al >= 1):
				best = mo
	return best


func _path_progress(path: Array, pos: Vector2) -> float:
	var acc := 0.0
	var best_s := 0.0
	var best_d := INF
	for i in range(path.size() - 1):
		var a: Vector2 = path[i]
		var c: Vector2 = path[i + 1]
		var ab: Vector2 = c - a
		var l: float = ab.length()
		if l < 0.01:
			continue
		var k: float = clampf((pos - a).dot(ab) / (l * l), 0.0, 1.0)
		var d: float = pos.distance_to(a + ab * k)
		if d < best_d:
			best_d = d
			best_s = acc + l * k
		acc += l
	return best_s


func _lane_anchor_for(lane: int) -> Vector2:
	if lane < 0:
		lane = 1
	var path: Array = Data.lane_path(h.team, lane)
	var best_t = null
	var best_pr := INF
	for tw in b.towers:
		if tw.team == h.team or tw.lane != lane or not tw.alive:
			continue
		var pr: float = _path_progress(path, tw.position)
		if pr < best_pr:
			best_pr = pr
			best_t = tw
	var front = null
	var front_pr := -1.0
	for m in b.minions:
		if m.alive and m.team == h.team and m.lane == lane:
			var pr2: float = _path_progress(path, m.position)
			if pr2 > front_pr:
				front_pr = pr2
				front = m
	var home: Vector2 = Data.FOUNTAIN[h.team]
	if best_t != null:
		var away: Vector2 = (home - best_t.position).normalized()
		if front != null:
			var p2: Vector2 = front.position + away * (h.eff_range() * 0.75 + 70.0)
			if p2.distance_to(best_t.position) > best_t.attack_range + 80.0:
				return p2
		return best_t.position + away * (best_t.attack_range + 100.0)
	# 该路已推平 → 去水晶
	var c: Unit = b.crystals[1 - h.team]
	if front != null:
		return front.position + (home - front.position).normalized() * 200.0
	return c.position + (home - c.position).normalized() * 520.0


func _tower_to_push():
	if h.lane < 0:
		return null
	var lane: int = h.lane
	var path: Array = Data.lane_path(h.team, lane)
	var best = null
	var best_pr := INF
	for tw in b.towers:
		if tw.team == h.team or tw.lane != lane or not tw.alive:
			continue
		var pr: float = _path_progress(path, tw.position)
		if pr < best_pr:
			best_pr = pr
			best = tw
	if best == null:
		var c: Unit = b.crystals[1 - h.team]
		if c.alive and b.crystal_exposed(c.team):
			for m in b.minions:
				if m.alive and m.team == h.team and m.lane == lane and m.position.distance_to(c.position) <= 900.0:
					return c
		return null
	var own_near := 0
	var enemy_min_near := 0
	for m in b.minions:
		if not m.alive or m.lane != lane:
			continue
		if m.team == h.team:
			if m.position.distance_to(best.position) <= best.attack_range + 220.0:
				own_near += 1
		elif m.position.distance_to(best.position) <= best.attack_range:
			enemy_min_near += 1
	if own_near >= 1 and enemy_min_near == 0:
		return best
	return null


## 本路最近的敌方防御塔（或已暴露的水晶）
func _lane_enemy_tower():
	var lane: int = h.lane
	if lane < 0:
		return null
	var path: Array = Data.lane_path(h.team, lane)
	var best = null
	var best_pr := INF
	for tw in b.towers:
		if tw.team == h.team or tw.lane != lane or not tw.alive:
			continue
		var pr: float = _path_progress(path, tw.position)
		if pr < best_pr:
			best_pr = pr
			best = tw
	if best == null:
		var c: Unit = b.crystals[1 - h.team]
		if c.alive and b.crystal_exposed(c.team):
			return c
	return best


func _own_minions_near(pos: Vector2, radius: float) -> int:
	var cnt := 0
	for m in b.minions:
		if m.alive and m.team == h.team and m.position.distance_to(pos) <= radius:
			cnt += 1
	return cnt