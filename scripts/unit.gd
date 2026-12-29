class_name Unit
extends Node2D
## 所有战斗单位的基类：属性、buff、护盾、视野（草丛）与通用绘制。

var battle = null
var team := 0
var kind := "minion"          # hero / minion / monster / tower / crystal
var uid := 0
var title := ""
var radius := 16.0
var alive := true
var hp := 100.0
var max_hp := 100.0
var mp := 0.0
var max_mp := 0.0

var base_atk := 0.0
var base_ap := 0.0
var base_armor := 0.0
var base_mr := 0.0
var move_speed := 300.0
var attack_range := 120.0
var attack_interval := 1.0
var attack_cd := 0.0
var attack_windup := -1.0
var windup_target = null
var windup_cb := Callable()
var cast_lock := 0.0
var crit_dmg := 2.0
var target = null

# 通用 AI / 寻路 / 建筑状态
var ai_t := 0.0
var nav_path: Array = []
var nav_idx := 0
var nav_dest := Vector2.ZERO
var nav_t := -1.0
var consec := 0
var last_target = null
var forced_target = null
var forced_until := 0.0
var armor_mult := 1.0
var burn_stacks := 0
var respawn_at := -1.0
var scaled_after := false
var lane := -1
var tier := 0

# 装备加成（英雄使用）
var item_atk := 0.0
var item_ap := 0.0
var item_armor := 0.0
var item_mr := 0.0
var item_ms := 0.0
var item_aspd := 0.0
var item_crit := 0.0
var item_cdr := 0.0
var item_lifesteal := 0.0
var item_spell_vamp := 0.0
var item_pen_pct := 0.0

var buffs: Array = []
var facing := Vector2.RIGHT
var move_velocity := Vector2.ZERO

var in_grass := false
var grass_t := 0.0
var revealed_until := 0.0
var last_hit_t := -999.0
var last_basic_t := -999.0
var last_attacker = null
var hero_dmg: Dictionary = {}     # 英雄 uid -> 最近一次造成伤害的时间

var flash_t := 0.0
var anim_t := 0.0
var structure := false
var monster_type := ""
var respawn_hp := -1.0


func setup_color() -> Color:
	return Data.TEAM_COLORS[team] if team >= 0 else Data.NEUTRAL_COLOR


# ---------------------------------------------------------------- buff

func has_buff(id: String) -> bool:
	for b in buffs:
		if b["id"] == id:
			return true
	return false


func get_buff(id: String) -> Dictionary:
	for b in buffs:
		if b["id"] == id:
			return b
	return {}


func buff_sum(id: String, key: String, default_val := 0.0) -> float:
	var mx := default_val
	for b in buffs:
		if b["id"] == id and b.has(key):
			mx = maxf(mx, float(b[key]))
	return mx


func add_buff(id: String, dur: float, extra := {}) -> Dictionary:
	var t: float = battle.time if battle != null else 0.0
	var b := {"id": id, "until": t + dur}
	for k in extra:
		b[k] = extra[k]
	for i in buffs.size():
		if buffs[i]["id"] == id:
			var old: Dictionary = buffs[i]
			if id == "stun" or id == "root":
				if float(old["until"]) - t > dur:
					return old
			elif id == "slow":
				if float(old.get("pct", 0.0)) >= float(b.get("pct", 0.0)) and float(old["until"]) - t > dur:
					return old
			elif id == "shield":
				if float(old.get("amount", 0.0)) > float(b.get("amount", 0.0)) and float(old["until"]) > t:
					old["until"] = t + dur
					return old
			buffs[i] = b
			return b
	buffs.append(b)
	return b


func remove_buff(id: String) -> void:
	for i in range(buffs.size() - 1, -1, -1):
		if buffs[i]["id"] == id:
			buffs.remove_at(i)


func tick_buffs(delta: float) -> void:
	var t: float = battle.time if battle != null else 0.0
	for i in range(buffs.size() - 1, -1, -1):
		if float(buffs[i]["until"]) <= t:
			buffs.remove_at(i)
			continue
		var b: Dictionary = buffs[i]
		if b["id"] == "dot":
			b["next"] = float(b.get("next", 0.0)) - delta
			if float(b["next"]) <= 0.0:
				b["next"] = 0.5
				var src = b.get("src")
				battle.deal_damage(src, self, float(b.get("dps", 0.0)) * 0.5, b.get("dtype", "magic"), {"skill": true})
		elif b["id"] == "regen":
			heal(float(b.get("hps", 0.0)) * delta, false)


func absorb_shield(dmg: float) -> float:
	for b in buffs:
		if b["id"] == "shield" and float(b.get("amount", 0.0)) > 0.0 and dmg > 0.0:
			var take: float = minf(float(b["amount"]), dmg)
			b["amount"] = float(b["amount"]) - take
			dmg -= take
	return dmg


func shield_total() -> float:
	var s := 0.0
	for b in buffs:
		if b["id"] == "shield":
			s += float(b.get("amount", 0.0))
	return s


# ---------------------------------------------------------------- 有效属性

func eff_atk() -> float:
	return (base_atk + item_atk) * (1.0 + buff_sum("red_buff", "pct", 0.0)) + buff_sum("atk_up", "flat", 0.0)


func eff_ap() -> float:
	return base_ap + item_ap + buff_sum("ap_up", "flat", 0.0)


func eff_armor() -> float:
	return (base_armor + item_armor + buff_sum("armor_up", "flat", 0.0)) * armor_mult


func eff_mr() -> float:
	return base_mr + item_mr + buff_sum("mr_up", "flat", 0.0)


func start_windup(dur: float, tgt, cb: Callable) -> void:
	attack_windup = dur
	windup_target = tgt
	windup_cb = cb


func eff_cdr() -> float:
	return clampf(item_cdr + buff_sum("cdr_up", "pct", 0.0), 0.0, 0.40)


func eff_aspd() -> float:
	return clampf(item_aspd + buff_sum("aspd_up", "pct", 0.0), 0.0, 1.50)


func eff_interval() -> float:
	return attack_interval / (1.0 + eff_aspd())


func eff_crit() -> float:
	return buff_sum("crit_up", "pct", 0.0) + item_crit


func eff_lifesteal() -> float:
	return item_lifesteal


func eff_spell_vamp() -> float:
	return item_spell_vamp


func eff_pen_pct() -> float:
	return item_pen_pct


func eff_range() -> float:
	return attack_range + buff_sum("range_up", "flat", 0.0)


func eff_ms() -> float:
	var v: float = move_speed + item_ms + buff_sum("speed", "flat", 0.0)
	var sp: float = buff_sum("speed", "pct", 0.0)
	var sl: float = 0.0 if has_buff("slow_immune") else buff_sum("slow", "pct", 0.0)
	v *= (1.0 + sp) * (1.0 - sl)
	return clampf(v, 125.0, 800.0)


func is_stunned() -> bool:
	return has_buff("stun")


func is_rooted() -> bool:
	return has_buff("stun") or has_buff("root")


func is_taunted() -> bool:
	return has_buff("taunt")


func is_hidden() -> bool:
	if has_buff("stealth"):
		return true
	return in_grass and grass_t > 0.3 and float(battle.time) >= revealed_until


func reveal() -> void:
	revealed_until = float(battle.time) + 1.5


func has_item(_id: String) -> bool:
	return false


func is_hero() -> bool:
	return kind == "hero"


## 返回本单位的“可被敌方攻击”判定
func targetable() -> bool:
	return alive and not structure


# ---------------------------------------------------------------- 通用 tick

func tick_common(delta: float) -> void:
	var t: float = battle.time
	anim_t += delta
	tick_buffs(delta)
	attack_cd = maxf(attack_cd - delta, 0.0)
	cast_lock = maxf(cast_lock - delta, 0.0)
	flash_t = maxf(flash_t - delta, 0.0)
	if hit_flash_tower > 0.0:
		hit_flash_tower = maxf(hit_flash_tower - delta, 0.0)
	if attack_windup >= 0.0:
		attack_windup -= delta
		if attack_windup <= 0.0:
			attack_windup = -1.0
			if alive and windup_cb.is_valid():
				windup_cb.call()
	if float(t) >= revealed_until and not in_grass:
		reveal_cleared()
	if in_grass and is_stunned():
		reveal()


func reveal_cleared() -> void:
	pass


func update_grass(delta: float) -> void:
	if structure:
		in_grass = false
		grass_t = 0.0
		return
	if battle.in_grass(position):
		in_grass = true
		grass_t += delta
	else:
		in_grass = false
		grass_t = 0.0


func heal(amount: float, show := true) -> void:
	if not alive or amount <= 0.0:
		return
	var before := hp
	hp = minf(max_hp, hp + amount)
	if show and hp - before >= 1.0:
		battle.fx_text(position + Vector2(0, -radius - 14), "+%d" % int(hp - before), Data.HEAL_COLOR)


var hit_flash_tower := 0.0
