class_name Overlay3D
extends Control
## 3D 世界之上的屏幕投影层（CanvasLayer layer 6，位于 HUD 之下）：
## 用 camera.unproject_position 把头顶血条 / 蓝条 / 等级 / 名字 / 护盾 / 控制状态 / 回城进度 /
## 小兵与野怪 Boss 血条 / 防御塔与水晶血条 / 伤害飘字画在正确位置；只画相机前方且屏幕内（边界 40px 渐隐）的。

const VW := 1280.0
const VH := 720.0
const EDGE := 40.0
const HEAD_HERO := 128.0
const HEAD_MINION := 54.0
const HEAD_MONSTER := 96.0
const HEAD_BOSS := 206.0
const HEAD_TOWER := 232.0
const HEAD_CRYSTAL := 186.0

var battle = null
var cam: Camera3D = null
var _font: Font = null


func _proj(wp: Vector3) -> Variant:
	if cam == null or cam.is_position_behind(wp):
		return null
	var sp: Vector2 = cam.unproject_position(wp)
	if sp.x < -80.0 or sp.x > VW + 80.0 or sp.y < -80.0 or sp.y > VH + 80.0:
		return null
	var edge: float = minf(minf(sp.x, VW - sp.x), minf(sp.y, VH - sp.y))
	var a: float = clampf(edge / EDGE, 0.0, 1.0)
	if a <= 0.01:
		return null
	return [sp, a]


func _draw() -> void:
	if battle == null or cam == null:
		return
	_font = battle.font
	if _font == null:
		return
	var pt = battle.player
	# —— 英雄
	for h in battle.heroes:
		if not h.alive:
			continue
		if h.team != battle.player_team and h.is_hidden():
			continue
		var r = _proj(Vector3(h.position.x, HEAD_HERO, h.position.y))
		if r == null:
			continue
		_draw_hero(r[0], r[1], h, pt)
	# —— 小兵（掉血才显示）
	for m in battle.minions:
		if not is_instance_valid(m) or not m.alive or m.hp >= m.max_hp:
			continue
		var r2 = _proj(Vector3(m.position.x, HEAD_MINION, m.position.y))
		if r2 == null:
			continue
		var col: Color = Data.TEAM_COLORS[clampi(m.team, 0, 1)]
		if m.team == battle.player_team:
			col = Data.HEAL_COLOR
		_bar(r2[0], 24.0, 4.0, m.hp / maxf(m.max_hp, 1.0), col, r2[1])
	# —— 野怪 / Boss
	for mo in battle.monsters:
		if not is_instance_valid(mo) or not mo.alive:
			continue
		var is_boss: bool = mo.monster_type == "tyrant" or mo.monster_type == "overlord"
		if not is_boss and mo.hp >= mo.max_hp:
			continue
		var r3 = _proj(Vector3(mo.position.x, HEAD_BOSS if is_boss else HEAD_MONSTER, mo.position.y))
		if r3 == null:
			continue
		var w: float = 124.0 if is_boss else 38.0
		var hgt: float = 8.0 if is_boss else 5.0
		_bar(r3[0], w, hgt, mo.hp / maxf(mo.max_hp, 1.0), Data.GOLD_COLOR, r3[1])
		if is_boss:
			_txt(Vector2(r3[0].x, r3[0].y - 12.0), "%s  %d/%d" % [str(mo.title), int(mo.hp), int(mo.max_hp)], 13, Color(1.0, 0.9, 0.62, r3[1]))
	# —— 防御塔
	for tw in battle.towers:
		if not tw.alive:
			continue
		var r4 = _proj(Vector3(tw.position.x, HEAD_TOWER, tw.position.y))
		if r4 == null:
			continue
		var tcol: Color = Data.TEAM_COLORS[tw.team]
		if tw.team == battle.player_team:
			tcol = Data.HEAL_COLOR
		_bar(r4[0], 74.0, 7.0, tw.hp / maxf(tw.max_hp, 1.0), tcol, r4[1])
		_txt(Vector2(r4[0].x, r4[0].y - 10.0), ("蓝方 " if tw.team == 0 else "红方 ") + str(tw.title), 12, Color(0.86, 0.92, 1.0, r4[1]))
	# —— 水晶
	for c in battle.crystals:
		if not c.alive:
			continue
		var r5 = _proj(Vector3(c.position.x, HEAD_CRYSTAL, c.position.y))
		if r5 == null:
			continue
		var ccol: Color = Data.TEAM_COLORS[c.team]
		if c.team == battle.player_team:
			ccol = Data.HEAL_COLOR
		_bar(r5[0], 130.0, 9.0, c.hp / maxf(c.max_hp, 1.0), ccol, r5[1])
		var exposed: bool = battle.crystal_exposed(c.team)
		_txt(Vector2(r5[0].x, r5[0].y - 12.0), ("蓝方水晶" if c.team == 0 else "红方水晶") + ("" if exposed else " · 未解锁"), 13, Color(0.9, 0.95, 1.0, r5[1]))
	# —— 伤害飘字（battle.fx 里的 text 项）
	for f in battle.fx:
		if f["kind"] != "text":
			continue
		var age: float = float(battle.time) - float(f["t0"])
		var dur: float = float(f["dur"])
		if age < 0.0 or age > dur:
			continue
		var k: float = clampf(age / dur, 0.0, 1.0)
		var base: Vector2 = f["pos"]
		var wp := Vector3(base.x, 118.0 + 46.0 * k, base.y)
		if cam.is_position_behind(wp):
			continue
		var sp: Vector2 = cam.unproject_position(wp)
		if sp.x < -60.0 or sp.x > VW + 60.0 or sp.y < -40.0 or sp.y > VH + 40.0:
			continue
		var a: float = 1.0 if k < 0.65 else (1.0 - (k - 0.65) / 0.35)
		var col: Color = f["color"]
		var sz: int = int(round(float(f.get("size", 15)) * 1.25))
		_txt(sp, str(f["txt"]), sz, Color(col.r, col.g, col.b, a))


func _draw_hero(sp: Vector2, a: float, h, pt) -> void:
	var w := 58.0
	var col: Color = Data.TEAM_COLORS[h.team] if h.team >= 0 else Data.GOLD_COLOR
	if h.team == battle.player_team:
		col = Data.HEAL_COLOR
		if pt != null and h == pt:
			col = Color(0.42, 0.95, 0.55)
	var ratio: float = clampf(h.hp / maxf(h.max_hp, 1.0), 0.0, 1.0)
	var sh: float = clampf(h.shield_total() / maxf(h.max_hp, 1.0), 0.0, 1.0)
	# 名字
	_txt(Vector2(sp.x, sp.y - 24.0), str(h.display), 13, Color(0.92, 0.96, 1.0, a))
	# 血条 + 护盾
	_bar(Vector2(sp.x, sp.y - 14.0), w, 7.0, ratio, col, a, sh)
	# 蓝条
	if h.max_mp > 0.0:
		var mr: float = clampf(h.mp / maxf(h.max_mp, 1.0), 0.0, 1.0)
		var x: float = sp.x - w * 0.5
		draw_rect(Rect2(x - 1.0, sp.y - 4.0, w + 2.0, 5.0), Color(0.05, 0.08, 0.14, 0.8 * a))
		draw_rect(Rect2(x, sp.y - 3.0, w * mr, 3.0), Color(0.35, 0.62, 1.0, a))
	# 等级（血条左端）
	_txt(Vector2(sp.x - w * 0.5 - 5.0, sp.y - 6.0), "Lv%d" % h.level, 11, Color(0.82, 0.9, 1.0, 0.95 * a), "r")
	# 护盾
	if h.shield_total() > 0.0:
		_txt(Vector2(sp.x + w * 0.5 + 5.0, sp.y - 6.0), "盾 %d" % int(h.shield_total()), 11, Color(1.0, 0.95, 0.72, 0.95 * a), "l")
	# 控制状态
	if h.is_stunned():
		_txt(Vector2(sp.x, sp.y - 38.0), "眩晕", 12, Color(1.0, 0.86, 0.35, a))
	elif h.has_buff("taunt"):
		_txt(Vector2(sp.x, sp.y - 38.0), "嘲讽", 12, Color(1.0, 0.6, 0.35, a))
	elif h.has_buff("stealth") or (h.in_grass and h.grass_t > 0.3):
		_txt(Vector2(sp.x, sp.y - 38.0), "潜行", 11, Color(0.78, 0.65, 1.0, 0.85 * a))
	# 回城进度
	if h.recall_active:
		var k: float = 1.0 - clampf(h.recall_t / 4.0, 0.0, 1.0)
		var c := Vector2(sp.x, sp.y + 14.0)
		draw_arc(c, 11.0, -PI * 0.5, -PI * 0.5 + TAU * k, 24, Color(0.49, 0.97, 0.77, a), 3.0)
		_txt(Vector2(sp.x, sp.y + 40.0), "回城 %.1f" % h.recall_t, 12, Color(0.49, 0.97, 0.77, a))


func _bar(sp: Vector2, w: float, h: float, ratio: float, col: Color, a: float, shield := 0.0) -> void:
	var x: float = sp.x - w * 0.5
	var y: float = sp.y
	draw_rect(Rect2(x - 1.5, y - 1.5, w + 3.0, h + 3.0), Color(0.03, 0.05, 0.09, 0.85 * a))
	draw_rect(Rect2(x, y, w * clampf(ratio, 0.0, 1.0), h), Color(col.r, col.g, col.b, a))
	if shield > 0.0:
		draw_rect(Rect2(x, y, w * clampf(shield, 0.0, 1.0), h), Color(1, 1, 1, 0.7 * a))


func _txt(pos: Vector2, txt: String, sz: int, col: Color, align := "c") -> void:
	if _font == null or txt == "":
		return
	var w: float = _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var p := pos
	if align == "c":
		p.x -= w * 0.5
	elif align == "r":
		p.x -= w
	draw_string_outline(_font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 4, Color(0.02, 0.03, 0.06, 0.9 * col.a))
	draw_string(_font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)