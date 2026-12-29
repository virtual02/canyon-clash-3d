extends Control
## 主菜单：5 张英雄卡、难度三档、开始对战、操作说明与存档战绩。

const CARD_W := 228.0
const CARD_H := 330.0
const CARD_Y := 136.0
const CARD_GAP := 14.0
const CARD_X0 := 42.0
const DIFF_Y := 500.0
const DIFF_W := 150.0
const DIFF_H := 42.0
const START_RECT := Rect2(540, 590, 200, 56)

var font: Font
var sel_hero := 0
var sel_diff := 1
var hover_card := -1
var hover_diff := -1
var mouse_pos := Vector2.ZERO
var _sb_cache := {}
var _t := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", "Segoe UI"])
	sf.font_weight = 600
	font = sf
	# 记住上次选择
	if Data.HERO_ORDER.has(Game.hero_id):
		sel_hero = Data.HERO_ORDER.find(Game.hero_id)
	sel_diff = clampi(Game.difficulty, 0, Data.DIFFICULTY.size() - 1)


func _process(delta: float) -> void:
	_t += delta
	mouse_pos = get_local_mouse_position()
	hover_card = _card_at(mouse_pos)
	hover_diff = _diff_at(mouse_pos)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_click(event.position)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				_start()
			KEY_LEFT, KEY_A:
				sel_hero = (sel_hero + Data.HERO_ORDER.size() - 1) % Data.HERO_ORDER.size()
				Sfx.play("hit", 0.05)
			KEY_RIGHT, KEY_D:
				sel_hero = (sel_hero + 1) % Data.HERO_ORDER.size()
				Sfx.play("hit", 0.05)
			KEY_1:
				sel_diff = 0
			KEY_2:
				sel_diff = 1
			KEY_3:
				sel_diff = 2


func _click(pos: Vector2) -> void:
	var c := _card_at(pos)
	if c >= 0:
		sel_hero = c
		Sfx.play("hit", 0.05)
		return
	var d := _diff_at(pos)
	if d >= 0:
		sel_diff = d
		Sfx.play("hit", 0.05)
		return
	if START_RECT.has_point(pos):
		_start()


func _start() -> void:
	Sfx.play("buy", 0.1)
	Game.start_match(Data.HERO_ORDER[sel_hero], sel_diff)


func _card_rect(i: int) -> Rect2:
	return Rect2(CARD_X0 + float(i) * (CARD_W + CARD_GAP), CARD_Y, CARD_W, CARD_H)


func _card_at(pos: Vector2) -> int:
	for i in Data.HERO_ORDER.size():
		if _card_rect(i).has_point(pos):
			return i
	return -1


func _diff_rect(i: int) -> Rect2:
	var total: float = float(Data.DIFFICULTY.size()) * DIFF_W + float(Data.DIFFICULTY.size() - 1) * 18.0
	var x0: float = 640.0 - total * 0.5
	return Rect2(x0 + float(i) * (DIFF_W + 18.0), DIFF_Y, DIFF_W, DIFF_H)


func _diff_at(pos: Vector2) -> int:
	for i in Data.DIFFICULTY.size():
		if _diff_rect(i).has_point(pos):
			return i
	return -1


# ============================================================ 绘制

func _draw() -> void:
	# 背景：深色 + 霓虹斜线网格
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.039, 0.047, 0.078))
	for i in 14:
		var x := float(i) * 100.0 + fmod(_t * 14.0, 100.0)
		draw_line(Vector2(x, 0), Vector2(x - 260.0, 720), Color(0.2, 0.5, 0.8, 0.05), 1.5)
	for i in 6:
		var y := 120.0 + float(i) * 110.0
		draw_line(Vector2(0, y), Vector2(1280, y - 60.0), Color(0.9, 0.4, 0.5, 0.035), 1.5)
	# 顶部装饰
	draw_line(Vector2(42, 112), Vector2(1238, 112), Color(0.3, 0.55, 0.9, 0.4), 2.0)
	_txt(60, 72, "峡谷争锋", 46, Color(0.93, 0.96, 1.0))
	_txt(60 + 230, 70, "CANYON  CLASH", 20, Color(0.35, 0.72, 1.0, 0.9))
	_txt(60, 98, "5v5 单英雄操控 · 三路兵线 · 野区双 Boss · 霓虹几何", 14, Color(0.55, 0.66, 0.82))
	# 战绩
	_txt(1238, 52, "胜场 %d  /  对局 %d" % [Game.wins, Game.matches], 15, Color(0.8, 0.88, 1.0), "r")
	if Game.best_kda > 0.0:
		_txt(1238, 74, "最佳 KDA %.2f" % Game.best_kda, 13, Data.GOLD_COLOR, "r")
	else:
		_txt(1238, 74, "最佳 KDA --", 13, Color(0.5, 0.58, 0.72), "r")

	# 英雄卡
	for i in Data.HERO_ORDER.size():
		_draw_card(i)
	# 难度
	_txt(640, DIFF_Y - 12, "难度（敌方 AI）", 13, Color(0.55, 0.66, 0.82), "c")
	for i in Data.DIFFICULTY.size():
		var r := _diff_rect(i)
		var d: Dictionary = Data.DIFFICULTY[i]
		var on: bool = i == sel_diff
		var hov: bool = i == hover_diff
		var col := Color(0.45, 0.75, 1.0) if i == 0 else (Data.GOLD_COLOR if i == 1 else Color(1.0, 0.45, 0.5))
		_panel(r, Color(col.r * 0.28, col.g * 0.28, col.b * 0.3, 0.95) if on else (Color(0.09, 0.13, 0.2, 0.95) if not hov else Color(0.12, 0.17, 0.27, 0.95)), Color(col.r, col.g, col.b, 0.95 if on else 0.35), 10)
		_txt(r.position.x + r.size.x * 0.5, r.position.y + 27, d["name"], 17, Color(0.95, 0.97, 1.0) if on else Color(0.7, 0.8, 0.92), "c")
	var dd: Dictionary = Data.DIFFICULTY[sel_diff]
	_txt(640, DIFF_Y + 66, "反应 %.2fs · 技能命中率 %d%% · 躲技能 %d%% · 残血撤退线 %d%% · Boss 争夺 %s" % [dd["react"], int(float(dd["skill_p"]) * 100.0), int(float(dd["dodge"]) * 100.0), int(float(dd["retreat"]) * 100.0), "参与" if dd["boss"] else "不参与"], 13, Color(0.6, 0.7, 0.85), "c")

	# 开始按钮
	var hov_s := START_RECT.has_point(mouse_pos)
	var pulse: float = 0.5 + 0.5 * sin(_t * 3.2)
	_panel(START_RECT, Color(0.12 + 0.06 * pulse, 0.42 + 0.08 * pulse, 0.68 + 0.1 * pulse, 0.95) if hov_s else Color(0.1, 0.36, 0.6, 0.95), Color(0.55, 0.88, 1.0, 0.95), 14)
	_txt(640, START_RECT.position.y + 36, "开 始 对 战", 22, Color(0.96, 0.98, 1.0), "c")
	_txt(640, 672, "Enter / 空格 开始 · A/D 或 ←/→ 切换英雄 · 1/2/3 切换难度", 12, Color(0.5, 0.6, 0.74), "c")
	_txt(640, 698, "操作：WASD 移动 · 鼠标右键 移动/攻击 · J K L 技能（按住瞄准松开释放）· D 召唤师 · B 回城 · P 商店 · Tab 记分板 · Esc 暂停", 12, Color(0.5, 0.6, 0.74), "c")


func _draw_card(i: int) -> void:
	var hid: String = Data.HERO_ORDER[i]
	var hd: Dictionary = Data.HEROES[hid]
	var sk: Dictionary = Data.SKILLS[hid]
	var r := _card_rect(i)
	var col: Color = hd["color"]
	var on: bool = i == sel_hero
	var hov: bool = i == hover_card
	var bg := Color(0.06, 0.085, 0.14, 0.96)
	if on:
		bg = Color(col.r * 0.16, col.g * 0.16, col.b * 0.22, 0.97)
	elif hov:
		bg = Color(0.09, 0.13, 0.21, 0.96)
	var y := r.position.y
	if on:
		draw_rect(Rect2(r.position.x, y, r.size.x, 4), col)
		# 选中底部光晕
		draw_rect(Rect2(r.position.x, r.end.y - 3, r.size.x, 3), Color(col.r, col.g, col.b, 0.6))
	_panel(r, bg, Color(col.r, col.g, col.b, 0.95 if on else (0.55 if hov else 0.25)), 12)
	var x: float = r.position.x + 14
	# 名字 / 定位
	_txt(x, y + 40, hd["name"], 28, col.lerp(Color.WHITE, 0.25))
	_txt(r.end.x - 14, y + 38, hd["role"], 14, Color(0.9, 0.95, 1.0), "r")
	if on:
		_txt(x, y + 62, "● 已选择", 11, col.lerp(Color.WHITE, 0.2))
	else:
		_txt(x, y + 62, hd["tag"], 12, Color(0.62, 0.72, 0.86))
	# 属性条
	var stats := [
		["生命", float(hd["hp"]), 1400.0],
		["攻击", float(hd["atk"]) * 5.0, 420.0],
		["护甲", float(hd["armor"]) * 5.0, 240.0],
		["移速", float(hd["ms"]), 380.0],
	]
	for k in stats.size():
		var sy: float = y + 78 + k * 16
		_txt(x, sy + 9, stats[k][0], 11, Color(0.55, 0.66, 0.82))
		draw_rect(Rect2(x + 34, sy, 140, 8), Color(0.08, 0.11, 0.18))
		var ratio: float = clampf(float(stats[k][1]) / float(stats[k][2]), 0.08, 1.0)
		draw_rect(Rect2(x + 34, sy, 140 * ratio, 8), col)
	_txt(x, y + 152, "%s · 近战" % hd["role"] if hd["melee"] else "%s · 远程 %d" % [hd["role"], int(hd["range"])], 11, Color(0.5, 0.6, 0.75))
	draw_line(Vector2(x, y + 160), Vector2(r.end.x - 14, y + 160), Color(0.3, 0.42, 0.6, 0.35), 1.0)
	# 被动
	_txt(x, y + 180, "被动 · %s" % sk["passive"]["name"], 13, col.lerp(Color.WHITE, 0.3))
	_wrap(sk["passive"]["desc"], x, y + 197, r.size.x - 28, 11, Color(0.68, 0.77, 0.9))
	# 技能列表
	var names: Array = [["J", sk["s1"]["name"]], ["K", sk["s2"]["name"]], ["L", sk["ult"]["name"]], ["D", Data.SUMMONERS[hd["summoner"]]["name"]]]
	for k2 in names.size():
		var ty: float = y + 250 + k2 * 20
		draw_rect(Rect2(x, ty - 11, 18, 15), Color(col.r * 0.35, col.g * 0.35, col.b * 0.45, 0.95))
		_txt(x + 9, ty + 1, names[k2][0], 11, Color(0.95, 0.97, 1.0), "c")
		_txt(x + 26, ty + 1, names[k2][1], 13, Color(0.88, 0.93, 1.0))
	

# ============================================================ 工具

func _wrap(text: String, x: float, y: float, width: float, size: int, col: Color) -> void:
	var line := ""
	var cy := y
	for i in text.length():
		var ch: String = text.substr(i, 1)
		var test := line + ch
		if font.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
			_txt(x, cy, line, size, col)
			line = ch
			cy += size + 4
		else:
			line = test
	if line != "":
		_txt(x, cy, line, size, col)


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