class_name Hero
extends Unit
## 英雄：属性成长、6 格装备、1–15 级、3 技能 + 被动 + 召唤师技能、普攻/走A、回城、复活。

const FOUNTAIN_RECALL_TIME := 4.0

var hero_id := "tiebi"
var display := ""
var role := ""
var accent := Color.WHITE
var level := 1
var xp := 0.0
var gold := 0.0
var items: Array = []
var item_hp := 0.0
var skill_lv := [0, 0, 0]
var skill_cd := [0.0, 0.0, 0.0]
var summoner := "flash"
var summoner_cd := 0.0
var is_player := false
var ai = null
var diff := 1

var kills := 0
var deaths := 0
var assists := 0
var streak := 0
var cs := 0
var dmg_dealt := 0.0

# 玩家指令
var quick_cast := false
var move_input := Vector2.ZERO
var aim_dir := Vector2.RIGHT
var order_target = null
var order_point := Vector2.ZERO
var has_order_point := false

# 回城 / 复活
var recall_active := false
var recall_t := 0.0
var respawn_t := 0.0
var revive_cd := 0.0
var revive_pending := false
var revive_pos := Vector2.ZERO

# 翎羽·连射
var combo_target = null
var combo_stacks := 0


func setup(b, hid: String, t: int, as_player: bool, d: int) -> void:
	battle = b
	kind = "hero"
	team = t
	hero_id = hid
	is_player = as_player
	diff = d
	title = Data.HEROES[hid]["name"]
	display = title
	role = Data.HEROES[hid]["role"]
	accent = Data.HEROES[hid]["color"]
	summoner = Data.HEROES[hid]["summoner"]
	lane = Data.hero_lane(hid, t)
	uid = battle.next_uid
	battle.next_uid += 1
	radius = 22.0
	level = 1
	skill_lv = [0, 0, 0]
	skill_cd = [0.0, 0.0, 0.0]
	move_speed = Data.HEROES[hid]["ms"]
	attack_range = Data.HEROES[hid]["range"]
	attack_interval = Data.HEROES[hid]["interval"]
	crit_dmg = 2.0
	recalc()
	hp = max_hp
	mp = max_mp
	gold = float(Data.START_GOLD)
	_auto_skill()
	if not is_player:
		ai = HeroAI.new()
		ai.setup(self, battle, d)


func _auto_skill() -> void:
	var idx: int = level - 1
	if idx < 0 or idx >= Data.SKILL_ORDER.size():
		return
	var s: int = Data.SKILL_ORDER[idx]
	if skill_lv[s] < Data.SKILL_MAX[s]:
		skill_lv[s] += 1


func recalc() -> void:
	item_atk = 0.0
	item_ap = 0.0
	item_armor = 0.0
	item_mr = 0.0
	item_ms = 0.0
	item_aspd = 0.0
	item_crit = 0.0
	item_cdr = 0.0
	item_lifesteal = 0.0
	item_spell_vamp = 0.0
	item_pen_pct = 0.0
	item_hp = 0.0
	for id in items:
		var it: Dictionary = Data.ITEMS[id]
		item_atk += float(it.get("atk", 0.0))
		item_ap += float(it.get("ap", 0.0))
		item_armor += float(it.get("armor", 0.0))
		item_mr += float(it.get("mr", 0.0))
		item_ms += float(it.get("ms", 0.0))
		item_aspd += float(it.get("aspd", 0.0))
		item_crit += float(it.get("crit", 0.0))
		item_cdr += float(it.get("cdr", 0.0))
		item_lifesteal += float(it.get("lifesteal", 0.0))
		item_spell_vamp += float(it.get("spell_vamp", 0.0))
		item_pen_pct += float(it.get("pen_pct", 0.0))
		item_hp += float(it.get("hp", 0.0))
	var d0: Dictionary = Data.HEROES[hero_id]
	var g: float = float(level - 1)
	var old_max := max_hp
	max_hp = float(d0["hp"]) + float(d0["hp_g"]) * g + item_hp
	base_atk = float(d0["atk"]) + float(d0["atk_g"]) * g
	base_armor = float(d0["armor"]) + float(d0["armor_g"]) * g
	base_mr = float(d0["mr"]) + float(d0["mr_g"]) * g
	max_mp = float(d0["mp"]) + float(d0["mp_g"]) * g
	if old_max > 0.0 and max_hp > old_max and alive:
		hp += max_hp - old_max
	hp = minf(hp, max_hp)


# ---------------------------------------------------------------- 有效属性覆写

func has_item(id: String) -> bool:
	return items.has(id)


func eff_armor() -> float:
	var v: float = base_armor + item_armor + buff_sum("armor_up", "flat", 0.0)
	for h in battle.heroes:
		if h != self and h.team == team and h.alive and h.has_item("honor") and h.position.distance_to(position) <= 600.0:
			v += 80.0
			break
	return v


func eff_aspd() -> float:
	return clampf(item_aspd + buff_sum("aspd_up", "pct", 0.0) + buff_sum("combo", "pct", 0.0), 0.0, 1.50)


func eff_range() -> float:
	return attack_range + buff_sum("range_up", "flat", 0.0)


func damage_taken_mult(_src, _dtype: String, _opts: Dictionary) -> float:
	var m: float = 1.0 - buff_sum("dr", "pct", 0.0)
	if hero_id == "tiebi":
		var missing: float = 1.0 - clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
		m *= 1.0 - minf(0.30, floorf(missing * 10.0) * 0.03)
	if has_item("blood") and hp / maxf(max_hp, 1.0) < 0.30:
		m *= 0.8
	return clampf(m, 0.1, 2.0)


func damage_dealt_mult(tgt, _dtype: String, opts: Dictionary) -> float:
	var m := 1.0
	if has_item("edge") and tgt.hp / maxf(tgt.max_hp, 1.0) < 0.5:
		m *= 1.25
	if hero_id == "wuhen" and opts.get("basic", false):
		var rel: Vector2 = (position - tgt.position).normalized()
		if rel.dot(tgt.facing) < -0.5:
			m *= 1.25
	return m


# ---------------------------------------------------------------- 经济 / 商店

func in_fountain() -> bool:
	return position.distance_to(Data.FOUNTAIN[team]) <= Data.FOUNTAIN_R


func can_shop() -> bool:
	return in_fountain() or not alive


func add_gold(amount: float, show: bool) -> void:
	gold += amount
	battle.gold_total[team] += amount
	if show and amount >= 1.0:
		battle.fx_text(position + Vector2(randf_range(-10, 10), -radius - 16), "+%d 金" % int(round(amount)), Data.GOLD_COLOR, 13)


func xp_need() -> float:
	return Data.XP_NEED_BASE + Data.XP_NEED_STEP * float(level - 1)


func gain_xp(amount: float) -> void:
	if level >= Data.MAX_LEVEL or not alive:
		return
	xp += amount
	while level < Data.MAX_LEVEL and xp >= xp_need():
		xp -= xp_need()
		level += 1
		_auto_skill()
		recalc()
		if is_player:
			battle.fx_ring(position, Data.GOLD_COLOR, 16.0, 95.0, 0.5, 3.0)
			battle.fx_text(position + Vector2(0, -52), "升级 Lv.%d" % level, Data.GOLD_COLOR, 16)
			Sfx.play("levelup", 0.2)
		else:
			battle.fx_ring(position, accent, 12.0, 56.0, 0.35, 2.0)
			battle.fx_text(position + Vector2(0, -46), "Lv.%d" % level, accent, 12)
	if level >= Data.MAX_LEVEL:
		xp = 0.0


func next_item() -> String:
	var build: Array = Data.HEROES[hero_id]["build"]
	for id in build:
		if not items.has(id):
			return id
	return ""


func buy_item(id: String) -> bool:
	if not can_shop() or items.size() >= 6:
		return false
	if not Data.ITEMS.has(id):
		return false
	var it: Dictionary = Data.ITEMS[id]
	if gold < float(it["price"]):
		return false
	gold -= float(it["price"])
	items.append(id)
	recalc()
	Sfx.play("buy", 0.05)
	return true


func sell_item(idx: int) -> void:
	if idx < 0 or idx >= items.size():
		return
	var it: Dictionary = Data.ITEMS[items[idx]]
	gold += floor(float(it["price"]) * 0.6)
	items.remove_at(idx)
	recalc()
	hp = minf(hp, max_hp)


# ---------------------------------------------------------------- 主 tick

func tick(delta: float) -> void:
	if not alive:
		respawn_t -= delta
		if respawn_t <= 0.0:
			battle.respawn_hero(self)
		return
	tick_buffs(delta)
	anim_t += delta
	flash_t = maxf(flash_t - delta, 0.0)
	attack_cd = maxf(attack_cd - delta, 0.0)
	cast_lock = maxf(cast_lock - delta, 0.0)
	summoner_cd = maxf(summoner_cd - delta, 0.0)
	revive_cd = maxf(revive_cd - delta, 0.0)
	for i in 3:
		skill_cd[i] = maxf(skill_cd[i] - delta, 0.0)
	if attack_windup >= 0.0:
		attack_windup -= delta
		if attack_windup <= 0.0:
			attack_windup = -1.0
			if alive and windup_cb.is_valid():
				windup_cb.call()
	# 自然金币
	add_gold(Data.GOLD_PER_SEC * delta, false)
	# 泉水 / 脱战回复
	if in_fountain():
		hp = minf(max_hp, hp + max_hp * 0.08 * delta)
		mp = minf(max_mp, mp + max_mp * 0.08 * delta)
		if recall_active:
			cancel_recall()
	else:
		hp = minf(max_hp, hp + (0.01 * max_hp + 1.5) * delta)
		var mreg: float = 0.015 * max_mp + 1.5 + buff_sum("mp_regen", "pct", 0.0) * max_mp * 0.6
		mp = minf(max_mp, mp + mreg * delta)
	update_grass(delta)
	if recall_active:
		if is_stunned():
			cancel_recall()
		else:
			recall_t -= delta
			if recall_t <= 0.0:
				recall_done()
			queue_redraw()
			return
	if is_stunned():
		queue_redraw()
		return
	if is_player:
		_player_control(delta)
	elif ai != null:
		ai.act(delta)
	queue_redraw()


# ---------------------------------------------------------------- 玩家操控

func order_at(pos: Vector2) -> void:
	if not alive:
		return
	if recall_active:
		cancel_recall()
	var u = battle.unit_at(pos, team)
	if u != null:
		order_target = u
		has_order_point = false
		return
	order_target = null
	order_point = pos
	has_order_point = true
	nav_path = []
	nav_dest = pos


func toggle_recall() -> void:
	if recall_active:
		cancel_recall()
	else:
		start_recall()


func start_recall() -> void:
	if not alive or in_fountain() or recall_active:
		return
	recall_active = true
	recall_t = FOUNTAIN_RECALL_TIME
	order_target = null
	has_order_point = false
	nav_path = []
	attack_windup = -1.0
	battle.fx_ring(position, Data.TEAM_COLORS[team], 10.0, 60.0, 0.5, 2.0)
	Sfx.play("recall", 0.4)


func cancel_recall() -> void:
	recall_active = false
	recall_t = 0.0


func recall_done() -> void:
	recall_active = false
	recall_t = 0.0
	order_target = null
	has_order_point = false
	nav_path = []
	position = Data.FOUNTAIN[team] + Vector2(randf_range(-40, 40), randf_range(-40, 40))
	battle.fx_ring(position, Data.TEAM_COLORS[team], 16.0, 130.0, 0.5, 3.0)
	battle.fx_ring(position, Color(1, 1, 1), 8.0, 70.0, 0.35, 2.0)


func _player_control(delta: float) -> void:
	if is_taunted():
		var tb: Dictionary = get_buff("taunt")
		var src = tb.get("src")
		if src != null and is_instance_valid(src) and src.alive:
			_chase_attack(src, delta)
		return
	if move_input.length() > 0.05:
		has_order_point = false
		order_target = null
		if not is_rooted() and cast_lock <= 0.0:
			_walk(move_input, delta)
		return
	if cast_lock > 0.0:
		return
	if order_target != null:
		if not is_instance_valid(order_target) or not order_target.alive:
			order_target = null
		else:
			if not is_rooted():
				_chase_attack(order_target, delta)
			return
	if has_order_point:
		if position.distance_to(order_point) <= 30.0:
			has_order_point = false
		elif not is_rooted():
			_nav_to(order_point, delta)
		return
	_auto_attack_nearest()


func _auto_attack_nearest() -> void:
	var tgt = battle.nearest_enemy_unit(self, eff_range() + radius + 10.0, true)
	if tgt == null:
		return
	if tgt.kind == "crystal" and not battle.crystal_exposed(tgt.team):
		return
	_chase_attack(tgt, 0.0)


# ---------------------------------------------------------------- 移动 / 普攻

func _walk(dir: Vector2, delta: float) -> void:
	if dir.length() < 0.01:
		return
	dir = dir.normalized()
	if recall_active:
		cancel_recall()
	if attack_windup >= 0.0:
		attack_windup = -1.0
		attack_cd = minf(attack_cd, 0.12)
	var spd: float = eff_ms()
	battle._try_move(self, dir, spd * delta)
	facing = dir
	move_velocity = dir * spd


func _chase_attack(tgt, delta: float) -> void:
	var reach: float = eff_range() + radius + tgt.radius
	var d: float = position.distance_to(tgt.position)
	if d <= reach:
		if attack_cd <= 0.0 and attack_windup < 0.0 and not is_rooted() and cast_lock <= 0.0:
			_start_basic(tgt)
		elif attack_windup < 0.0:
			facing = (tgt.position - position).normalized()
	else:
		if not is_rooted():
			_nav_to(tgt.position, delta)


func _nav_to(dest: Vector2, delta: float) -> void:
	if battle.line_walkable(position, dest):
		var to: Vector2 = dest - position
		if to.length() > 6.0:
			_walk(to, delta)
		return
	if nav_path.is_empty() or nav_dest.distance_to(dest) > 80.0 or (battle.time - nav_t) > 0.8:
		nav_path = battle.find_path(position, dest)
		nav_idx = 0
		nav_dest = dest
		nav_t = battle.time
	while nav_idx < nav_path.size() - 1 and position.distance_to(nav_path[nav_idx]) < 64.0:
		nav_idx += 1
	if nav_idx >= nav_path.size():
		return
	var wp: Vector2 = nav_path[nav_idx]
	var to2: Vector2 = wp - position
	if to2.length() > 4.0:
		_walk(to2, delta)


func _start_basic(tgt) -> void:
	if hero_id == "lingyu":
		if combo_target != tgt:
			combo_target = tgt
			combo_stacks = 0
		combo_stacks = mini(6, combo_stacks + 1)
		add_buff("combo", 5.0, {"pct": 0.05 * float(combo_stacks)})
	attack_cd = eff_interval()
	facing = (tgt.position - position).normalized()
	reveal()
	var melee: bool = Data.HEROES[hero_id]["melee"]
	attack_windup = 0.20 if melee else 0.16
	windup_target = tgt
	windup_cb = _basic_fire.bind(tgt)


func _basic_fire(tgt) -> void:
	if not is_instance_valid(tgt) or not tgt.alive:
		return
	var reach: float = eff_range() + radius + tgt.radius + 90.0
	if position.distance_to(tgt.position) > reach:
		return
	var dmg: float = eff_atk()
	var opts := {"basic": true}
	if randf() < eff_crit():
		dmg *= crit_dmg
		opts["crit"] = true
	var nb: float = buff_sum("next_atk", "pct", 0.0)
	if nb > 0.0:
		dmg *= 1.0 + nb
		remove_buff("next_atk")
		opts["ambush"] = true
	if has_buff("stealth"):
		remove_buff("stealth")
	var melee: bool = Data.HEROES[hero_id]["melee"]
	if melee:
		battle._hero_basic_land(self, tgt, dmg, opts)
		battle.fx_ring((position + tgt.position) * 0.5, accent, 6.0, 30.0, 0.16, 2.0)
		if opts.get("ambush", false):
			battle.fx_text(tgt.position + Vector2(0, -tgt.radius - 20), "破隐", Color(1.0, 0.8, 0.4), 13)
	else:
		battle.spawn_projectile({
			"pos": position, "team": team, "src": self, "target": tgt, "dmg": dmg, "dtype": "phys",
			"speed": 1400.0, "radius": 6.0, "color": accent.lerp(Color.WHITE, 0.35), "kind": "basic", "is_basic": true, "opts": opts,
		})
	Sfx.play("basic", 0.07)


# ---------------------------------------------------------------- 技能

func skill_learned(slot: int) -> bool:
	return skill_lv[slot] > 0


func skill_cost(slot: int) -> float:
	return float(Data.skill_data(hero_id, slot)["mana"])


func cast(slot: int, aim_pos: Vector2) -> bool:
	if not alive or is_stunned() or is_taunted() or cast_lock > 0.0:
		return false
	if recall_active:
		cancel_recall()
	var dir: Vector2 = aim_pos - position
	if dir.length() < 2.0:
		dir = facing
	dir = dir.normalized()
	if slot == 3:
		return _cast_summoner(aim_pos, dir)
	if not skill_learned(slot) or skill_cd[slot] > 0.0:
		return false
	var sd: Dictionary = Data.skill_data(hero_id, slot)
	if mp < float(sd["mana"]):
		return false
	mp -= float(sd["mana"])
	skill_cd[slot] = Data.skill_cd(hero_id, slot, skill_lv[slot]) * (1.0 - eff_cdr())
	cast_lock = 0.20
	facing = dir
	reveal()
	Sfx.play("cast", 0.06)
	var lv: int = skill_lv[slot]
	var dmg: float = float(sd.get("base", 0.0)) + float(sd.get("per", 0.0)) * float(lv) + float(sd.get("ap", 0.0)) * eff_ap()
	_dispatch(slot, sd, dir, aim_pos, lv, dmg)
	return true


func _cast_summoner(aim_pos: Vector2, dir: Vector2) -> bool:
	if summoner_cd > 0.0:
		return false
	var sd: Dictionary = Data.SUMMONERS[summoner]
	var ty: String = sd["type"]
	var cd: float = float(sd["cd"])
	match ty:
		"flash":
			var before: Vector2 = position
			var dist: float = float(sd["dist"])
			battle._try_move(self, dir, dist)
			battle.fx_line(before, position, accent.lerp(Color.WHITE, 0.4), 0.3, 8.0)
			battle.fx_ring(position, Color(1, 1, 1), 8.0, 46.0, 0.25, 2.0)
		"heal":
			heal(max_hp * float(sd["pct"]))
			add_buff("speed", float(sd["dur"]), {"pct": float(sd["speed"])})
			battle.fx_ring(position, Data.HEAL_COLOR, 14.0, 80.0, 0.4, 3.0)
		"sprint":
			add_buff("speed", float(sd["dur"]), {"pct": float(sd["speed"])})
			add_buff("slow_immune", float(sd["dur"]))
			battle.fx_ring(position, accent, 14.0, 70.0, 0.35, 2.5)
		"smite":
			var best = null
			var best_d := 560.0
			for mo in battle.monsters:
				if not mo.alive:
					continue
				var d: float = position.distance_to(mo.position)
				if d < best_d:
					best_d = d
					best = mo
			if best == null:
				return false
			var dmg: float = float(sd["base"]) + float(sd["per"]) * float(level)
			battle.fx_line(position, best.position, Color(1.0, 0.95, 0.6), 0.25, 6.0)
			battle.fx_boom(best.position, 50.0, Color(1.0, 0.9, 0.5), 0.35)
			battle.deal_damage(self, best, dmg, "true", {"no_reflect": true})
			battle.fx_text(best.position + Vector2(0, -best.radius - 24), "惩击 %d" % int(dmg), Color(1.0, 0.95, 0.6), 15)
	summoner_cd = cd
	cast_lock = 0.16
	reveal()
	return true


func _dispatch(slot: int, sd: Dictionary, dir: Vector2, aim_pos: Vector2, lv: int, dmg: float) -> void:
	match hero_id:
		"tiebi":
			_cast_tiebi(slot, sd, dir, lv, dmg)
		"yanshuang":
			_cast_yanshuang(slot, sd, dir, aim_pos, lv, dmg)
		"lingyu":
			_cast_lingyu(slot, sd, dir, lv, dmg)
		"wuhen":
			_cast_wuhen(slot, sd, dir, aim_pos, lv, dmg)
		"xi":
			_cast_xi(slot, sd, lv, dmg)


# ---- 铁壁

func _cast_tiebi(slot: int, sd: Dictionary, dir: Vector2, _lv: int, dmg: float) -> void:
	match slot:
		0:
			var before: Vector2 = position
			battle._try_move(self, dir, float(sd["range"]))
			battle.fx_line(before, position, accent, 0.28, 14.0)
			battle.fx_ring(position, accent, 20.0, float(sd["radius"]), 0.3, 3.0)
			for u in battle._enemy_units_in_area(position, float(sd["radius"]), team):
				battle.deal_damage(self, u, dmg, "phys", {"skill": true})
				if is_instance_valid(u) and u.alive:
					u.add_buff("stun", float(sd["stun"]))
		1:
			heal(0.0, false)
			add_buff("shield", float(sd["dur"]), {"amount": dmg})
			add_buff("tiebi_wall", float(sd["dur"]))
			battle.fx_ring(position, Color(0.8, 0.9, 1.0), 18.0, 72.0, 0.35, 3.0)
		2:
			add_buff("dr", float(sd["dur"]), {"pct": float(sd["dr"])})
			battle.fx_ring(position, Data.GOLD_COLOR, 30.0, float(sd["radius"]), 0.45, 5.0)
			for u in battle._enemy_units_in_area(position, float(sd["radius"]), team):
				if u.kind == "monster":
					continue
				u.add_buff("taunt", float(sd["taunt"]), {"src": self})
			var me = self
			var radius_end: float = float(sd["radius"])
			battle.fx_ring(position, Data.GOLD_COLOR, 20.0, radius_end, float(sd["dur"]), 2.0)
			battle.schedule(battle.time + float(sd["dur"]), func() -> void:
				if is_instance_valid(me) and me.alive:
					battle.fx_boom(me.position, radius_end, Data.GOLD_COLOR, 0.4)
					for u in battle._enemy_units_in_area(me.position, radius_end, me.team):
						battle.deal_damage(me, u, dmg, "magic", {"skill": true})
			)


# ---- 炎霜

func _cast_yanshuang(slot: int, sd: Dictionary, dir: Vector2, aim_pos: Vector2, _lv: int, dmg: float) -> void:
	match slot:
		0:
			battle.spawn_projectile({
				"pos": position, "dir": dir, "team": team, "src": self, "dmg": dmg, "dtype": "magic",
				"speed": float(sd["speed"]), "radius": float(sd["radius"]), "color": Color(1.0, 0.55, 0.2),
				"kind": "skill", "is_skill": true, "max_dist": float(sd["range"]),
				"slow": float(sd["slow"]), "slow_dur": float(sd["slow_dur"]), "stack_burn": true,
			})
		1:
			var c: Vector2 = position + dir * clampf(position.distance_to(aim_pos), 120.0, float(sd["range"]))
			if not battle.is_walkable(c, 10.0):
				c = position + dir * 120.0
			battle.add_zone({
				"kind": "wall", "team": team, "src": self, "center": c, "dir": dir,
				"length": float(sd["length"]), "thick": float(sd["thick"]),
				"until": battle.time + float(sd["dur"]), "next_tick": battle.time, "dmg": dmg, "slow": float(sd["slow"]),
			})
		2:
			var c2: Vector2 = position + dir * minf(position.distance_to(aim_pos), float(sd["range"]))
			battle.add_zone({
				"kind": "meteor_warn", "team": team, "src": self, "pos": c2,
				"radius": float(sd["radius"]), "until": battle.time + float(sd["delay"]), "total": float(sd["delay"]), "dmg": dmg,
			})


# ---- 翎羽

func _cast_lingyu(slot: int, sd: Dictionary, dir: Vector2, _lv: int, dmg: float) -> void:
	match slot:
		0:
			battle.spawn_projectile({
				"pos": position, "dir": dir, "team": team, "src": self, "dmg": dmg, "dtype": "phys",
				"speed": float(sd["speed"]), "radius": float(sd["radius"]), "color": accent.lerp(Color.WHITE, 0.3),
				"kind": "skill", "is_skill": true, "pierce": true, "max_dist": float(sd["range"]), "falloff": float(sd["falloff"]),
			})
		1:
			add_buff("speed", float(sd["dur"]), {"pct": float(sd["speed"])})
			add_buff("gale", float(sd["dur"]), {"pct": float(sd["true_pct"]), "cap": float(sd["cap"])})
			battle.fx_ring(position, accent, 14.0, 64.0, 0.3, 2.5)
		2:
			add_buff("range_up", float(sd["dur"]), {"flat": float(sd["range_add"])})
			add_buff("aspd_up", float(sd["dur"]), {"pct": float(sd["aspd"])})
			add_buff("crit_up", float(sd["dur"]), {"pct": float(sd["crit"])})
			battle.fx_ring(position, accent, 16.0, 90.0, 0.4, 3.0)


# ---- 无痕

func _cast_wuhen(slot: int, sd: Dictionary, dir: Vector2, aim_pos: Vector2, _lv: int, dmg: float) -> void:
	match slot:
		0:
			var tgt = _pick_enemy_near(aim_pos, float(sd["range"]), true)
			var before: Vector2 = position
			if tgt != null:
				var to: Vector2 = tgt.position - position
				var gap: float = maxf(to.length() - tgt.radius - radius - 16.0, 0.0)
				var step: float = minf(gap, float(sd["dash"]))
				if step > 0.0:
					battle._try_move(self, to.normalized(), step)
				battle.fx_line(before, position, accent, 0.25, 10.0)
				battle.fx_ring(tgt.position, accent, 10.0, 44.0, 0.22, 2.5)
				battle.deal_damage(self, tgt, dmg, "phys", {"skill": true})
				add_buff("next_atk", 1.5, {"pct": float(sd["bonus"])})
			else:
				battle._try_move(self, dir, float(sd["dash"]))
				battle.fx_line(before, position, accent, 0.25, 10.0)
		1:
			add_buff("stealth", float(sd["dur"]))
			add_buff("speed", float(sd["dur"]), {"pct": float(sd["speed"])})
			add_buff("next_atk", float(sd["dur"]) + 0.5, {"pct": float(sd["bonus"])})
			reveal()
			battle.fx_ring(position, accent, 16.0, 70.0, 0.35, 2.5)
		2:
			var t2 = _pick_enemy_near(aim_pos, float(sd["range"]), false)
			if t2 == null:
				return
			battle.fx_line(position, t2.position, Color(1.0, 0.4, 0.6), 0.22, 7.0)
			battle.fx_boom(t2.position, 60.0, Color(1.0, 0.35, 0.55), 0.35)
			if t2.kind == "hero" and t2.hp / maxf(t2.max_hp, 1.0) < 0.30:
				battle.deal_damage(self, t2, dmg * 1.5, "true", {"skill": true})
				battle.fx_text(t2.position + Vector2(0, -t2.radius - 30), "斩杀！", Color(1.0, 0.45, 0.5), 17)
			else:
				battle.deal_damage(self, t2, dmg, "phys", {"skill": true})


## 选离 aim_pos 最近的敌方单位（必须在自身 max_range 内）
func _pick_enemy_near(aim_pos: Vector2, max_range: float, allow_minion: bool):
	var best = null
	var best_score := INF
	for h in battle.heroes:
		if h.team == team or not h.alive or h.is_hidden():
			continue
		if position.distance_to(h.position) <= max_range:
			var sc: float = h.position.distance_to(aim_pos)
			if sc < best_score:
				best_score = sc
				best = h
	if best != null:
		return best
	if not allow_minion:
		return null
	for m in battle.minions:
		if m.team == team or not m.alive:
			continue
		if position.distance_to(m.position) > max_range:
			continue
		var sc2: float = m.position.distance_to(aim_pos)
		if sc2 < best_score:
			best_score = sc2
			best = m
	for mo in battle.monsters:
		if not mo.alive or position.distance_to(mo.position) > max_range:
			continue
		var sc3: float = mo.position.distance_to(aim_pos)
		if sc3 < best_score:
			best_score = sc3
			best = mo
	return best


# ---- 曦

func _cast_xi(slot: int, sd: Dictionary, _lv: int, dmg: float) -> void:
	match slot:
		0:
			var ally = _lowest_ally(float(sd["range"]))
			if ally == null:
				return
			var mult: float = 1.2
			if ally.hp / maxf(ally.max_hp, 1.0) < 0.40:
				mult += 0.15
			ally.heal(dmg * mult)
			battle.fx_ring(ally.position, Data.HEAL_COLOR, 12.0, 66.0, 0.4, 3.0)
			battle.fx_line(position, ally.position, Data.HEAL_COLOR, 0.3, 3.0)
		1:
			var ally2 = _lowest_ally(float(sd["range"]))
			if ally2 == null:
				return
			var mult2: float = 1.2
			if ally2.hp / maxf(ally2.max_hp, 1.0) < 0.40:
				mult2 += 0.15
			ally2.add_buff("shield", float(sd["dur"]), {"amount": dmg * mult2})
			ally2.remove_buff("slow")
			battle.fx_ring(ally2.position, Color(0.85, 0.92, 1.0), 16.0, 70.0, 0.4, 3.0)
		2:
			for a in battle.allies_near(position, team, float(sd["radius"])):
				a.add_buff("dr", float(sd["dur"]), {"pct": float(sd["dr"])})
				a.add_buff("regen", float(sd["dur"]), {"hps": dmg})
			battle.fx_ring(position, Data.GOLD_COLOR, 30.0, float(sd["radius"]), 0.7, 4.0)
			battle.fx_ring(position, Data.HEAL_COLOR, 16.0, float(sd["radius"]) * 0.6, 0.5, 2.0)


func _lowest_ally(max_range: float):
	var best = null
	var best_r := 2.0
	for a in battle.allies_near(position, team, max_range):
		var r: float = a.hp / maxf(a.max_hp, 1.0)
		if r < best_r:
			best_r = r
			best = a
	return best
