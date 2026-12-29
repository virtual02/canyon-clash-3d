class_name GameHud
extends Control
## 对局 HUD：小地图、比分/时间/Boss 倒计时、英雄面板、技能盘、商店、记分板、播报与结算。
## 全部用 _draw() 绘制，中文走 SystemFont。

const MAP_RECT := Rect2(12, 12, 200, 200)
const MINIMAP_SCALE := 200.0 / 6000.0
const SKILL_POS := [Vector2(1116, 668), Vector2(1056, 668), Vector2(996, 668)]
const SKILL_R := 29.0
const SUMMON_POS := Vector2(942, 676)
const SUMMON_R := 23.0
const BASIC_POS := Vector2(1212, 650)
const BASIC_R := 42.0
const HERO_PANEL := Rect2(14, 572, 336, 134)
const SHOP_RECT := Rect2(310, 96, 660, 528)
const SCORE_RECT := Rect2(212, 108, 856, 470)
const RESULT_RECT := Rect2(300, 70, 680, 580)

var battle = null
var font: Font
var _sb_cache := {}

var banner_text := ""
var banner_color := Color(0.9, 0.95, 1.0)
var banner_t := 0.0
var mouse_pos := Vector2.ZERO
var hover_skill := -1
var hover_shop := -1
var hint_t := 0.0
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", "Segoe UI"])
	sf.font_weight = 600
	font = sf
	_t = 0.0


func banner(text: String, color := Color(0.9, 0.95, 1.0)) -> void:
	banner_text = text
	banner_color = color
	banner_t = 2.6


func _process(delta: float) -> void:
	if battle == null:
		return
	_t += delta
	banner_t = maxf(banner_t - delta, 0.0)
	hint_t = maxf(hint_t - delta, 0.0)
	mouse_pos = get_local_mouse_position()
	hover_skill = _skill_at(mouse_pos)
	if battle.shop_open:
		hover_shop = _shop_item_at(mouse_pos)
	else:
		hover_shop = -1
	if battle.over and Input.is_action_just_pressed("pause"):
		Game.back_to_menu()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and battle != null:
		_on_click(event.button_index, event.position)


func _on_click(button: int, pos: Vector2) -> void:
	if battle.over:
		if button != MOUSE_BUTTON_LEFT:
			return
		var b1 := Rect2(RESULT_RECT.position.x + 70, RESULT_RECT.end.y - 66, 220, 44)
		var b2 := Rect2(RESULT_RECT.end.x - 290, RESULT_RECT.end.y - 66, 220, 44)
		if b1.has_point(pos):
			Game.restart_match()
		elif b2.has_point(pos):
			Game.back_to_menu()
		return
	if battle.shop_open and battle.player != null:
		var idx := _shop_item_at(pos)
		if idx >= 0:
			var id: String = Data.ITEM_ORDER[idx]
			if button == MOUSE_BUTTON_LEFT:
				if battle.player.can_shop():
					if not battle.player.buy_item(id):
						banner("金币不足或装备栏已满", Color(1.0, 0.6, 0.5))
				else:
					banner("只能在泉水内购买装备", Color(1.0, 0.6, 0.5))
			elif button == MOUSE_BUTTON_RIGHT:
				var owned: int = battle.player.items.find(id)
				if owned >= 0:
					battle.player.sell_item(owned)
					banner("已出售 %s" % Data.ITEMS[id]["name"], Color(0.8, 0.9, 1.0))
		return
	if button == MOUSE_BUTTON_LEFT and battle.player != null and battle.player.alive:
		# 点击英雄面板里的装备栏 = 快速卖出（仅泉水内）
		if HERO_PANEL.has_point(pos):
			var slot := _item_slot_at(pos)
			if slot >= 0 and slot < battle.player.items.size() and battle.player.can_shop():
				var iid: String = battle.player.items[slot]
				battle.player.sell_item(slot)
				banner("已出售 %s" % Data.ITEMS[iid]["name"], Color(0.8, 0.9, 1.0))


# ============================================================ 绘制入口

func _draw() -> void:
	if battle == null:
		return
	_draw_minimap()
	_draw_topbar()
	_draw_right_info()
	_draw_hero_panel()
	_draw_skill_panel()
	_draw_feed()
	_draw_banner()
	_draw_help_tip()
	if battle.scoreboard_open or Input.is_action_pressed("scoreboard"):
		_draw_scoreboard()
	if battle.shop_open:
		_draw_shop()
	if not battle.over and battle.player != null and not battle.player.alive:
		_draw_death_overlay()
	if battle.paused and not battle.over:
		_draw_pause_overlay()
	if battle.over:
		_draw_result()


# ============================================================ 小地图

func _mini(pos: Vector2) -> Vector2:
	return MAP_RECT.position + pos * MINIMAP_SCALE


func _draw_minimap() -> void:
	draw_rect(MAP_RECT.grow(4), Color(0.03, 0.05, 0.09, 0.92))
	draw_rect(MAP_RECT, Color(0.07, 0.09, 0.14, 0.96))
	for lane in Data.LANES:
		for i in range(lane.size() - 1):
			draw_line(_mini(lane[i]), _mini(lane[i + 1]), Color(0.22, 0.27, 0.37), 7.0)
	draw_line(_mini(Data.RIVER[0]), _mini(Data.RIVER[1]), Color(0.1, 0.3, 0.38), 5.0)
	for g in Data.GRASS:
		var gp: Vector2 = g["pos"]
		var gs: Vector2 = g["size"]
		draw_rect(Rect2(_mini(gp - gs * 0.5), gs * MINIMAP_SCALE), Color(0.12, 0.36, 0.29))
	for team in 2:
		draw_circle(_mini(Data.FOUNTAIN[team]), 6.0, Color(Data.TEAM_COLORS[team].r, Data.TEAM_COLORS[team].g, Data.TEAM_COLORS[team].b, 0.35))
	for tw in battle.towers:
		var col: Color = Data.TEAM_COLORS[tw.team] if tw.alive else Color(0.25, 0.27, 0.33)
		var p := _mini(tw.position)
		draw_rect(Rect2(p.x - 3, p.y - 3, 6, 6), col)
	for c in battle.crystals:
		var p2 := _mini(c.position)
		var col2: Color = Data.TEAM_COLORS[c.team] if c.alive else Color(0.25, 0.27, 0.33)
		draw_colored_polygon(PackedVector2Array([p2 + Vector2(0, -5), p2 + Vector2(5, 0), p2 + Vector2(0, 5), p2 + Vector2(-5, 0)]), col2)
	for mo in battle.monsters:
		if not mo.alive:
			continue
		var p3 := _mini(mo.position)
		if mo.monster_type == "tyrant" or mo.monster_type == "overlord":
			draw_circle(p3, 5.0, Data.GOLD_COLOR)
			draw_arc(p3, 7.0, 0.0, TAU, 12, Color(1.0, 0.4, 0.35, 0.9), 1.5)
		else:
			draw_circle(p3, 2.2, Color(0.78, 0.64, 0.29, 0.9))
	for m in battle.minions:
		if m.alive:
			draw_rect(Rect2(_mini(m.position) - Vector2(1.2, 1.2), Vector2(2.4, 2.4)), Data.TEAM_COLORS[m.team])
	for h in battle.heroes:
		if not h.alive:
			continue
		if h.team != battle.player_team and h.is_hidden():
			continue
		var p4 := _mini(h.position)
		draw_circle(p4, 3.6, Data.TEAM_COLORS[h.team])
		if h == battle.player:
			draw_arc(p4, 6.0, 0.0, TAU, 16, Color(1, 1, 1, 0.95), 1.6)
	draw_rect(MAP_RECT, Color(0.35, 0.42, 0.55, 0.8), false, 1.5)
	# 视野框
	if battle.camera != null:
		var vs: Vector2 = Vector2(1280.0, 720.0) / battle.camera.zoom.x
		var vp: Vector2 = battle.camera.position - vs * 0.5
		draw_rect(Rect2(_mini(vp), vs * MINIMAP_SCALE), Color(1, 1, 1, 0.35), false, 1.0)


# ============================================================ 顶栏

func _draw_topbar() -> void:
	var rect := Rect2(430, 10, 420, 46)
	_panel(rect, Color(0.035, 0.055, 0.1, 0.92), Color(0.3, 0.42, 0.6, 0.5), 10)
	var t: float = battle.time
	var mm: int = int(t) / 60
	var ss: int = int(t) % 60
	_txt(640, 41, "%02d:%02d" % [mm, ss], 24, Color(0.93, 0.96, 1.0), "c")
	_txt(458, 39, "蓝 %d" % battle.kills[0], 18, Data.TEAM_COLORS[0])
	_txt(822, 39, "%d 红" % battle.kills[1], 18, Data.TEAM_COLORS[1], "r")
	# 塔数
	_txt(458, 72, "破塔 %d" % battle.towers_destroyed[0], 12, Color(0.55, 0.8, 1.0, 0.9))
	_txt(822, 72, "破塔 %d" % battle.towers_destroyed[1], 12, Color(1.0, 0.6, 0.7, 0.9), "r")
	# Boss 倒计时
	var boss_txt := _boss_timer("tyrant", "暴君", 240.0) + "    " + _boss_timer("overlord", "主宰", 480.0)
	_txt(640, 74, boss_txt, 13, Data.GOLD_COLOR, "c")
	# 决战提示
	if t < 600.0:
		_txt(640, 92, "10:00 兵线强化", 11, Color(0.5, 0.58, 0.7), "c")
	elif t < 1080.0:
		_txt(640, 92, "18:00 决战时刻", 11, Color(0.5, 0.58, 0.7), "c")
	else:
		_txt(640, 92, "决战时刻进行中", 11, Color(1.0, 0.62, 0.45), "c")


func _boss_timer(kind: String, nm: String, first: float) -> String:
	for mo in battle.monsters:
		if mo.monster_type == kind:
			if mo.alive:
				return "%s 已刷新" % nm
			var left: float = mo.respawn_at - battle.time
			if left < 0.0:
				left = 0.0
			return "%s %02d:%02d" % [nm, int(left) / 60, int(left) % 60]
	if battle.time < first:
		var left2: float = first - battle.time
		return "%s %02d:%02d" % [nm, int(left2) / 60, int(left2) % 60]
	return "%s --" % nm


# ============================================================ 右上：金币 / 补刀 / KDA

func _draw_right_info() -> void:
	var p = battle.player
	if p == null:
		return
	var rect := Rect2(1044, 10, 224, 76)
	_panel(rect, Color(0.035, 0.055, 0.1, 0.9), Color(0.3, 0.42, 0.6, 0.45), 10)
	_txt(1058, 34, "金币", 13, Color(0.55, 0.65, 0.8))
	_txt(1110, 36, str(int(p.gold)), 20, Data.GOLD_COLOR)
	_txt(1256, 34, "补刀 %d" % p.cs, 13, Color(0.8, 0.88, 1.0), "r")
	_txt(1058, 58, "KDA %d/%d/%d" % [p.kills, p.deaths, p.assists], 13, Color(0.8, 0.88, 1.0))
	_txt(1256, 58, "伤害 %d" % int(p.dmg_dealt), 12, Color(0.62, 0.72, 0.86), "r")
	_txt(1058, 77, "%s · %s" % [p.display, p.role], 12, Color(0.55, 0.65, 0.8))
	_txt(1256, 77, "Lv.%d" % p.level, 12, Color(0.8, 0.88, 1.0), "r")


# ============================================================ 左下英雄面板

func _draw_hero_panel() -> void:
	var p = battle.player
	if p == null:
		return
	_panel(HERO_PANEL, Color(0.035, 0.055, 0.1, 0.92), Color(0.3, 0.42, 0.6, 0.5), 12)
	var x: float = HERO_PANEL.position.x
	var y: float = HERO_PANEL.position.y
	# 头像圆
	var c := Vector2(x + 44, y + 44)
	draw_circle(c, 28.0, Data.TEAM_COLORS[p.team].darkened(0.3))
	draw_circle(c, 20.0, p.accent)
	_txt(c.x, c.y + 6, str(p.level), 17, Color(0.05, 0.07, 0.12), "c")
	_txt(x + 82, y + 26, "%s  %s" % [p.display, p.role], 15, Color(0.93, 0.96, 1.0))
	# 生命
	var hx: float = x + 82
	var hy: float = y + 36
	var hw: float = 236.0
	draw_rect(Rect2(hx, hy, hw, 14), Color(0.06, 0.09, 0.15))
	var hr: float = clampf(p.hp / p.max_hp, 0.0, 1.0)
	draw_rect(Rect2(hx, hy, hw * hr, 14), Color(0.3, 0.82, 0.46))
	_txt(hx + hw * 0.5, hy + 12, "%d / %d" % [int(p.hp), int(p.max_hp)], 11, Color(0.95, 0.98, 1.0), "c")
	# 法力
	var my: float = hy + 18
	draw_rect(Rect2(hx, my, hw, 10), Color(0.06, 0.09, 0.15))
	var mr: float = clampf(p.mp / maxf(p.max_mp, 1.0), 0.0, 1.0)
	draw_rect(Rect2(hx, my, hw * mr, 10), Color(0.3, 0.55, 0.95))
	_txt(hx + hw * 0.5, my + 9, "%d / %d" % [int(p.mp), int(p.max_mp)], 10, Color(0.85, 0.92, 1.0), "c")
	# 经验
	var ey: float = my + 14
	draw_rect(Rect2(hx, ey, hw, 4), Color(0.08, 0.11, 0.18))
	if p.level < Data.MAX_LEVEL:
		draw_rect(Rect2(hx, ey, hw * clampf(p.xp / p.xp_need(), 0.0, 1.0), 4), Data.GOLD_COLOR)
	# 装备 6 格
	var ix: float = x + 14
	var iy: float = y + 88
	for i in 6:
		var r := Rect2(ix + i * 52, iy, 46, 34)
		draw_rect(r, Color(0.07, 0.1, 0.16))
		draw_rect(r, Color(0.28, 0.36, 0.5, 0.8), false, 1.0)
		if i < p.items.size():
			var iid: String = p.items[i]
			var nm: String = Data.ITEMS[iid]["name"]
			_txt(r.position.x + 23, r.position.y + 22, nm.substr(0, 2), 14, Color(0.9, 0.95, 1.0), "c")
			if hover_shop < 0 and r.has_point(mouse_pos) and p.can_shop():
				_txt(r.position.x + 23, r.position.y - 4, "点击出售", 10, Color(1.0, 0.7, 0.5), "c")
	if p.recall_active:
		var rw: float = 120.0 * (1.0 - p.recall_t / Hero.FOUNTAIN_RECALL_TIME)
		draw_rect(Rect2(hx, ey + 8, rw, 4), Data.HEAL_COLOR)
		_txt(hx + 124, ey + 13, "回城中", 10, Data.HEAL_COLOR)
	elif p.quick_cast:
		_txt(hx + hw, ey + 13, "快捷施法: 开 (T 切换)", 10, Color(0.55, 0.65, 0.8), "r")


func _item_slot_at(pos: Vector2) -> int:
	var x: float = HERO_PANEL.position.x + 14
	var y: float = HERO_PANEL.position.y + 88
	for i in 6:
		if Rect2(x + i * 52, y, 46, 34).has_point(pos):
			return i
	return -1


# ============================================================ 右下技能盘

func _skill_at(pos: Vector2) -> int:
	var p = battle.player
	if p == null or battle.over:
		return -1
	for i in 3:
		if pos.distance_to(SKILL_POS[i]) <= SKILL_R + 4.0:
			return i
	if pos.distance_to(SUMMON_POS) <= SUMMON_R + 4.0:
		return 3
	return -1


func _draw_skill_panel() -> void:
	var p = battle.player
	if p == null:
		return
	# 普攻
	draw_circle(BASIC_POS, BASIC_R, Color(0.1, 0.14, 0.22, 0.95))
	draw_arc(BASIC_POS, BASIC_R, 0.0, TAU, 36, Color(0.45, 0.6, 0.85, 0.9), 3.0)
	_txt(BASIC_POS.x, BASIC_POS.y + 2, "普攻", 17, Color(0.9, 0.95, 1.0), "c")
	_txt(BASIC_POS.x, BASIC_POS.y + 20, "右键", 11, Color(0.55, 0.65, 0.8), "c")
	# 3 个技能
	for i in 3:
		var sd: Dictionary = Data.skill_data(p.hero_id, i)
		var pos: Vector2 = SKILL_POS[i]
		var learned: bool = p.skill_learned(i)
		var cd: float = p.skill_cd[i]
		var cost: float = float(sd["mana"])
		var no_mana: bool = p.mp < cost
		var bg := Color(0.1, 0.14, 0.22, 0.95)
		var border := Color(0.45, 0.75, 0.95, 0.95)
		if not learned:
			bg = Color(0.08, 0.1, 0.14, 0.9)
			border = Color(0.3, 0.34, 0.42, 0.8)
		elif cd > 0.0 or no_mana:
			bg = Color(0.07, 0.09, 0.14, 0.95)
			border = Color(0.35, 0.4, 0.5, 0.9)
		if hover_skill == i:
			border = Color(1, 1, 1, 1.0)
		draw_circle(pos, SKILL_R, bg)
		if learned and cd > 0.0:
			var ratio: float = clampf(cd / maxf(Data.skill_cd(p.hero_id, i, p.skill_lv[i]) * (1.0 - p.eff_cdr()), 0.01), 0.0, 1.0)
			draw_arc(pos, SKILL_R - 3.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 28, Color(0.5, 0.65, 0.9, 0.75), 4.0)
		draw_arc(pos, SKILL_R, 0.0, TAU, 32, border, 2.5)
		if learned:
			var nm: String = sd["name"]
			_txt(pos.x, pos.y + 1, nm.substr(0, 2), 14, Color(0.92, 0.96, 1.0) if cd <= 0.0 and not no_mana else Color(0.55, 0.6, 0.7), "c")
			if cd > 0.0:
				_txt(pos.x, pos.y + 15, "%.1f" % cd, 13, Color(1.0, 0.85, 0.5), "c")
			elif no_mana:
				_txt(pos.x, pos.y + 15, "蓝不足", 10, Color(0.55, 0.65, 0.95), "c")
		else:
			_txt(pos.x, pos.y + 5, "未解锁", 11, Color(0.45, 0.5, 0.6), "c")
		_txt(pos.x, pos.y + SKILL_R + 13, Data.SKILL_KEYS[i], 12, Color(0.75, 0.85, 1.0), "c")
		if learned:
			_txt(pos.x, pos.y - SKILL_R - 5, "%d/%d" % [p.skill_lv[i], Data.SKILL_MAX[i]], 10, Color(0.55, 0.65, 0.8), "c")
	# 召唤师技能
	var sm: Dictionary = Data.SUMMONERS[p.summoner]
	var sready: bool = p.summoner_cd <= 0.0
	draw_circle(SUMMON_POS, SUMMON_R, Color(0.1, 0.14, 0.22, 0.95) if sready else Color(0.07, 0.09, 0.14, 0.95))
	draw_arc(SUMMON_POS, SUMMON_R, 0.0, TAU, 28, Color(0.45, 0.75, 0.95, 0.9) if sready else Color(0.35, 0.4, 0.5, 0.9), 2.0)
	_txt(SUMMON_POS.x, SUMMON_POS.y + 4, sm["name"].substr(0, 2), 12, Color(0.9, 0.95, 1.0) if sready else Color(0.55, 0.6, 0.7), "c")
	if not sready:
		_txt(SUMMON_POS.x, SUMMON_POS.y + 16, "%.0f" % p.summoner_cd, 10, Color(1.0, 0.85, 0.5), "c")
	_txt(SUMMON_POS.x, SUMMON_POS.y + SUMMON_R + 12, "D", 12, Color(0.75, 0.85, 1.0), "c")
	# 回城按键
	_txt(926, 624, "B 回城", 11, Color(0.55, 0.7, 0.85))
	_txt(926, 606, "P 商店", 11, Color(0.55, 0.7, 0.85))
	# 悬停详情
	if hover_skill >= 0:
		_draw_skill_tip(p, hover_skill)


func _draw_skill_tip(p, slot: int) -> void:
	var w := 330.0
	var h := 112.0
	var anchor: Vector2 = SKILL_POS[slot] if slot < 3 else SUMMON_POS
	var rect := Rect2(clampf(anchor.x - w * 0.5, 360.0, 1280.0 - w - 12.0), anchor.y - anchor.y + 470.0, w, h)
	_panel(rect, Color(0.03, 0.05, 0.1, 0.96), Color(0.4, 0.6, 0.9, 0.7), 10)
	var x: float = rect.position.x + 12
	var y: float = rect.position.y + 24
	if slot == 3:
		var sm: Dictionary = Data.SUMMONERS[p.summoner]
		_txt(x, y, "%s（召唤师技能 · D）" % sm["name"], 15, Color(0.95, 0.97, 1.0))
		_txt(x, y + 24, "冷却 %d s" % int(sm["cd"]), 12, Color(0.6, 0.7, 0.85))
		_text_wrap(sm["desc"], x, y + 48, w - 24, 13, Color(0.78, 0.86, 0.96))
		return
	var sd: Dictionary = Data.skill_data(p.hero_id, slot)
	var lv: int = p.skill_lv[slot]
	_txt(x, y, "%s（%s 技能 · %s）" % [sd["name"], Data.SKILL_KEYS[slot], ["1 技能", "2 技能", "大招"][slot]], 15, Color(0.95, 0.97, 1.0))
	if lv <= 0:
		_txt(x, y + 24, "尚未解锁", 12, Color(1.0, 0.65, 0.5))
	else:
		_txt(x, y + 24, "等级 %d/%d   冷却 %.1f s   法力 %d" % [lv, Data.SKILL_MAX[slot], Data.skill_cd(p.hero_id, slot, lv) * (1.0 - p.eff_cdr()), int(sd["mana"])], 12, Color(0.6, 0.7, 0.85))
	_text_wrap(sd["desc"], x, y + 48, w - 24, 13, Color(0.78, 0.86, 0.96))
	# 被动一行
	var pas: Dictionary = Data.SKILLS[p.hero_id]["passive"]
	_txt(clampf(anchor.x - w * 0.5, 360.0, 1280.0 - w - 12.0) + 12, rect.end.y + 16, "被动 · %s：%s" % [pas["name"], pas["desc"]], 11, Color(0.55, 0.68, 0.85))


func _text_wrap(text: String, x: float, y: float, width: float, size: int, col: Color) -> void:
	# 简易中文折行：按字符宽度累加
	var line := ""
	var cy := y
	for i in text.length():
		var ch: String = text.substr(i, 1)
		if ch == "\n":
			_txt(x, cy, line, size, col)
			line = ""
			cy += size + 5
			continue
		var test := line + ch
		if font.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
			_txt(x, cy, line, size, col)
			line = ch
			cy += size + 5
		else:
			line = test
	if line != "":
		_txt(x, cy, line, size, col)


# ============================================================ 播报 / 横幅 / 提示

func _draw_banner() -> void:
	if banner_t > 0.0 and banner_text != "":
		var a: float = clampf(banner_t / 0.4, 0.0, 1.0)
		var w := 560.0
		var rect := Rect2(640 - w * 0.5, 106, w, 44)
		draw_rect(rect, Color(0.03, 0.05, 0.1, 0.72 * a))
		draw_rect(Rect2(rect.position.x, rect.position.y, 3, 44), Color(banner_color.r, banner_color.g, banner_color.b, a))
		_txt(640, 135, banner_text, 20, Color(banner_color.r, banner_color.g, banner_color.b, a), "c")


func _draw_feed() -> void:
	var notes: Array = []
	for e in battle.feed:
		if e["kind"] == "note" and battle.time - float(e["t"]) < 7.0:
			notes.append(e)
	while notes.size() > 6:
		notes.pop_front()
	for i in notes.size():
		var e2: Dictionary = notes[i]
		var age: float = battle.time - float(e2["t"])
		var a: float = 1.0 if age < 5.5 else clampf(1.0 - (age - 5.5) / 1.5, 0.0, 1.0)
		var col: Color = e2["color"]
		_txt(1268, 108 + i * 22, e2["txt"], 13, Color(col.r, col.g, col.b, a), "r")


func _draw_help_tip() -> void:
	var lines := ["WASD 移动 · 右键 移动/攻击", "J/K/L 技能（按住瞄准，松开释放）", "D 召唤师 · B 回城 · P 商店 · Tab 记分板", "滚轮 缩放镜头 · Space 回正"]
	for i in lines.size():
		_txt(14, 236 + i * 16, lines[i], 11, Color(0.5, 0.6, 0.75, 0.85))
	_txt(14, 302, "等级加点自动分配 · T 快捷施法", 11, Color(0.5, 0.6, 0.75, 0.7))


# ============================================================ 记分板

func _draw_scoreboard() -> void:
	_panel(SCORE_RECT, Color(0.03, 0.05, 0.1, 0.95), Color(0.4, 0.55, 0.8, 0.7), 14)
	var x: float = SCORE_RECT.position.x + 20
	var y: float = SCORE_RECT.position.y + 34
	_txt(x, y, "记分板", 18, Color(0.95, 0.97, 1.0))
	_txt(SCORE_RECT.end.x - 20, y, "%02d:%02d" % [int(battle.time) / 60, int(battle.time) % 60], 16, Color(0.8, 0.88, 1.0), "r")
	y += 26
	for team in 2:
		_txt(x, y + 16, "蓝方" if team == 0 else "红方", 14, Data.TEAM_COLORS[team])
		y += 24
		for h in battle.heroes:
			if h.team != team:
				continue
			var row := Rect2(x - 6, y - 2, SCORE_RECT.size.x - 28, 32)
			if h == battle.player:
				draw_rect(row, Color(0.3, 0.55, 0.9, 0.2))
			elif not h.alive:
				draw_rect(row, Color(0.4, 0.15, 0.2, 0.12))
			draw_circle(Vector2(x + 8, y + 14), 8.0, h.accent)
			_txt(x + 24, y + 19, h.display, 14, Color(0.92, 0.95, 1.0))
			_txt(x + 78, y + 19, "%s Lv.%d" % [h.role, h.level], 12, Color(0.6, 0.7, 0.85))
			_txt(x + 190, y + 19, "%d/%d/%d" % [h.kills, h.deaths, h.assists], 14, Color(0.9, 0.95, 1.0))
			_txt(x + 290, y + 19, "补刀 %d" % h.cs, 13, Color(0.8, 0.88, 1.0))
			_txt(x + 390, y + 19, "%d 金" % int(h.gold), 13, Data.GOLD_COLOR)
			for i in 6:
				var r := Rect2(x + 470 + i * 46, y + 3, 42, 22)
				draw_rect(r, Color(0.07, 0.1, 0.16))
				if i < h.items.size():
					_txt(r.position.x + 21, r.position.y + 16, Data.ITEMS[h.items[i]]["name"].substr(0, 2), 11, Color(0.85, 0.92, 1.0), "c")
			y += 34
		y += 4


# ============================================================ 商店

func _shop_rect(idx: int) -> Rect2:
	var col: int = idx / 8
	var row: int = idx % 8
	return Rect2(SHOP_RECT.position.x + 14 + col * 322, SHOP_RECT.position.y + 66 + row * 56, 310, 50)


func _shop_item_at(pos: Vector2) -> int:
	if not SHOP_RECT.has_point(pos):
		return -1
	for i in Data.ITEM_ORDER.size():
		if _shop_rect(i).has_point(pos):
			return i
	return -1


func _draw_shop() -> void:
	var p = battle.player
	if p == null:
		return
	_panel(SHOP_RECT, Color(0.03, 0.05, 0.1, 0.97), Color(0.45, 0.65, 0.95, 0.8), 16)
	var x: float = SHOP_RECT.position.x + 18
	var y: float = SHOP_RECT.position.y + 34
	_txt(x, y, "装备商店", 20, Color(0.95, 0.97, 1.0))
	_txt(x + 110, y, "左键购买 · 右键出售（返还 60%）· P / Esc 关闭", 12, Color(0.55, 0.65, 0.8))
	_txt(SHOP_RECT.end.x - 18, y + 2, "金币 %d" % int(p.gold), 18, Data.GOLD_COLOR, "r")
	if not p.can_shop():
		_txt(640, SHOP_RECT.position.y + 54, "当前不在泉水，无法购买", 13, Color(1.0, 0.55, 0.45), "c")
	for i in Data.ITEM_ORDER.size():
		var id: String = Data.ITEM_ORDER[i]
		var it: Dictionary = Data.ITEMS[id]
		var r := _shop_rect(i)
		var affordable: bool = p.gold >= float(it["price"]) and p.items.size() < 6
		var owned: bool = p.items.has(id)
		var bg := Color(0.07, 0.1, 0.17, 0.95)
		if i == hover_shop:
			bg = Color(0.14, 0.2, 0.33, 0.98)
		elif owned:
			bg = Color(0.08, 0.16, 0.15, 0.95)
		draw_rect(r, bg)
		draw_rect(r, Color(0.3, 0.45, 0.65, 0.6) if affordable else Color(0.22, 0.26, 0.34, 0.6), false, 1.0)
		_txt(r.position.x + 10, r.position.y + 19, it["name"], 14, Color(0.94, 0.97, 1.0))
		if owned:
			_txt(r.position.x + 76, r.position.y + 19, "已拥有", 11, Color(0.5, 0.9, 0.75))
		_txt(r.end.x - 10, r.position.y + 19, "%d" % int(it["price"]), 14, Data.GOLD_COLOR if affordable else Color(1.0, 0.5, 0.45), "r")
		_txt(r.position.x + 10, r.position.y + 39, it["desc"], 11, Color(0.62, 0.72, 0.86))


# ============================================================ 阵亡 / 暂停 / 结算

func _draw_death_overlay() -> void:
	var p = battle.player
	for i in 4:
		var a: float = 0.12 - i * 0.025
		draw_rect(Rect2(i * 90, i * 50, 1280 - i * 180, 720 - i * 100), Color(0.35, 0.03, 0.06, maxf(a, 0.0)))
	_panel(Rect2(490, 300, 300, 110), Color(0.04, 0.05, 0.09, 0.94), Color(0.9, 0.35, 0.4, 0.7), 14)
	_txt(640, 342, "已阵亡", 24, Color(1.0, 0.55, 0.55), "c")
	_txt(640, 378, "复活倒计时 %.1f s" % maxf(p.respawn_t, 0.0), 17, Color(0.9, 0.94, 1.0), "c")
	if p.items.size() < 6 or p.gold > 0:
		_txt(640, 402, "阵亡期间按 P 可在泉水买装备", 12, Color(0.6, 0.7, 0.85), "c")


func _draw_pause_overlay() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.02, 0.03, 0.06, 0.72))
	_panel(Rect2(410, 230, 460, 260), Color(0.04, 0.06, 0.11, 0.96), Color(0.4, 0.6, 0.9, 0.7), 16)
	_txt(640, 286, "已暂停", 30, Color(0.95, 0.97, 1.0), "c")
	var lines := ["Esc  继续游戏", "WASD 移动 · 右键 点地移动 / 点敌人攻击", "J K L 技能（可按住瞄准）· D 召唤师技能", "B 回城 · P 商店 · Tab 记分板 · T 快捷施法"]
	for i in lines.size():
		_txt(640, 330 + i * 30, lines[i], 14, Color(0.75, 0.84, 0.96), "c")


func _hero_score(h) -> float:
	return float(h.kills) * 3.0 + float(h.assists) * 1.5 + float(h.cs) * 0.05 + h.dmg_dealt / 1500.0 + h.gold / 1500.0


func _draw_result() -> void:
	var won: bool = battle.winner == battle.player_team
	var p = battle.player
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.02, 0.03, 0.06, 0.75))
	_panel(RESULT_RECT, Color(0.035, 0.055, 0.1, 0.97), Color(0.95, 0.8, 0.4, 0.8) if won else Color(0.9, 0.4, 0.45, 0.8), 18)
	var cx: float = RESULT_RECT.position.x + RESULT_RECT.size.x * 0.5
	_txt(cx, RESULT_RECT.position.y + 56, "胜  利" if won else "失  败", 40, Data.GOLD_COLOR if won else Color(1.0, 0.5, 0.55), "c")
	_txt(cx, RESULT_RECT.position.y + 86, "对局时长 %02d:%02d   ·   击杀 %d : %d   ·   破塔 %d : %d" % [int(battle.time) / 60, int(battle.time) % 60, battle.kills[0], battle.kills[1], battle.towers_destroyed[0], battle.towers_destroyed[1]], 14, Color(0.8, 0.88, 1.0), "c")
	# MVP
	var mvp = null
	for h in battle.heroes:
		if mvp == null or _hero_score(h) > _hero_score(mvp):
			mvp = h
	_panel(Rect2(RESULT_RECT.position.x + 40, RESULT_RECT.position.y + 100, RESULT_RECT.size.x - 80, 56), Color(0.07, 0.1, 0.17, 0.9), Color(0.95, 0.8, 0.4, 0.5), 10)
	_txt(RESULT_RECT.position.x + 58, RESULT_RECT.position.y + 122, "全场 MVP", 12, Color(0.7, 0.78, 0.9))
	_txt(RESULT_RECT.position.x + 58, RESULT_RECT.position.y + 145, "%s（%s）· %d/%d/%d · 补刀 %d · 伤害 %d" % [mvp.display, "蓝方" if mvp.team == 0 else "红方", mvp.kills, mvp.deaths, mvp.assists, mvp.cs, int(mvp.dmg_dealt)], 15, Data.GOLD_COLOR)
	_txt(RESULT_RECT.end.x - 58, RESULT_RECT.position.y + 145, "评分 %.1f" % _hero_score(mvp), 14, Color(0.9, 0.95, 1.0), "r")
	# 两队列表
	var y: float = RESULT_RECT.position.y + 174
	for team in 2:
		_txt(RESULT_RECT.position.x + 46, y + 13, "蓝方" if team == 0 else "红方", 13, Data.TEAM_COLORS[team])
		y += 20
		for h in battle.heroes:
			if h.team != team:
				continue
			if h == p:
				draw_rect(Rect2(RESULT_RECT.position.x + 36, y - 1, RESULT_RECT.size.x - 72, 26), Color(0.3, 0.55, 0.9, 0.18))
			draw_circle(Vector2(RESULT_RECT.position.x + 54, y + 11), 6.5, h.accent)
			_txt(RESULT_RECT.position.x + 68, y + 16, h.display, 13, Color(0.92, 0.95, 1.0))
			_txt(RESULT_RECT.position.x + 128, y + 16, "Lv.%d" % h.level, 12, Color(0.6, 0.7, 0.85))
			_txt(RESULT_RECT.position.x + 196, y + 16, "%d/%d/%d" % [h.kills, h.deaths, h.assists], 13, Color(0.9, 0.95, 1.0))
			_txt(RESULT_RECT.position.x + 296, y + 16, "补刀 %d" % h.cs, 12, Color(0.8, 0.88, 1.0))
			_txt(RESULT_RECT.position.x + 376, y + 16, "伤害 %d" % int(h.dmg_dealt), 12, Color(0.8, 0.88, 1.0))
			_txt(RESULT_RECT.position.x + 478, y + 16, "%d 金" % int(h.gold), 12, Data.GOLD_COLOR)
			y += 26
		y += 4
	# 按钮
	var b1 := Rect2(RESULT_RECT.position.x + 70, RESULT_RECT.end.y - 66, 220, 44)
	var b2 := Rect2(RESULT_RECT.end.x - 290, RESULT_RECT.end.y - 66, 220, 44)
	_button(b1, "再来一局 (R)", Data.TEAM_COLORS[0])
	_button(b2, "返回菜单 (Esc)", Color(0.75, 0.8, 0.9))


func _button(r: Rect2, text: String, col: Color) -> void:
	var hov: bool = r.has_point(mouse_pos)
	_panel(r, Color(col.r * 0.25, col.g * 0.3, col.b * 0.35, 0.95) if hov else Color(0.08, 0.12, 0.2, 0.95), Color(col.r, col.g, col.b, 0.9), 10)
	_txt(r.position.x + r.size.x * 0.5, r.position.y + 30, text, 15, Color(0.95, 0.97, 1.0), "c")


# ============================================================ 绘制工具

func _panel(r: Rect2, bg: Color, border: Color, radius := 10) -> void:
	var key: String = "%s|%s|%d" % [bg.to_html(), border.to_html(), radius]
	var sb: StyleBoxFlat = _sb_cache.get(key, null)
	if sb == null:
		sb = StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = border
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(radius)
		_sb_cache[key] = sb
	draw_style_box(sb, r)


func _txt(x: float, y: float, s: String, size: int, col: Color, align := "l") -> void:
	var w: float = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var px: float = x
	if align == "c":
		px = x - w * 0.5
	elif align == "r":
		px = x - w
	draw_string(font, Vector2(px, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)