extends Control
## 展台叠加 UI：标题、操作提示、当前英雄信息卡（2D 文字层，系统字体）。

var showcase = null
var f_b: SystemFont
var f_r: SystemFont


func _ready() -> void:
	f_b = SystemFont.new()
	f_b.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", "Segoe UI"])
	f_b.font_weight = 700
	f_r = SystemFont.new()
	f_r.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", "Segoe UI"])


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if showcase == null or showcase.heroes.is_empty():
		return
	var W: float = size.x
	var H: float = size.y
	# 标题
	draw_string(f_b, Vector2(34, 50), "峡谷争锋 3D · 英雄与武器试作", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(0.93, 0.96, 1.0))
	draw_string(f_r, Vector2(36, 78), "5 名英雄 · 程序化 3D 建模 + 专属武器 · 按 1-5 / A D 切换 · 空格 或 R 释放终极技能 · Tab 全景 · Esc 退出", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.55, 0.66, 0.86))
	var h: Dictionary = showcase.heroes[showcase.active]
	var col: Color = h["color"]
	# 底部信息卡
	var card := Rect2(W * 0.5 - 330.0, H - 82.0, 660.0, 62.0)
	draw_rect(card, Color(0.02, 0.035, 0.075, 0.78))
	draw_rect(card, Color(col.r, col.g, col.b, 0.8), false, 2.0)
	draw_circle(Vector2(card.position.x + 34.0, card.position.y + 31.0), 18.0, Color(col.r, col.g, col.b, 0.9))
	draw_string(f_b, Vector2(card.position.x + 22.0, card.position.y + 37.0), "%d" % (h["index"] + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.04, 0.05, 0.08))
	draw_string(f_b, Vector2(card.position.x + 64.0, card.position.y + 28.0), "%s · %s" % [h["name"], h["role"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, col)
	draw_string(f_r, Vector2(card.position.x + 64.0, card.position.y + 51.0), "武器：%s    终极技能：%s" % [HeroBuilder.WEAPON_NAMES[h["index"]], HeroBuilder.ULT_NAMES[h["index"]]], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.84, 0.9, 1.0))
	# 右上角 5 个英雄序号点
	for i in showcase.heroes.size():
		var c: Color = showcase.heroes[i]["color"]
		var p := Vector2(W - 44.0 - (4 - i) * 46.0, 46.0)
		if i == showcase.active:
			draw_circle(p, 15.0, Color(c.r, c.g, c.b, 0.95))
		else:
			draw_circle(p, 12.0, Color(0.1, 0.14, 0.22, 0.9))
			draw_arc(p, 12.0, 0.0, TAU, 24, Color(c.r, c.g, c.b, 0.7), 2.0)
		draw_string(f_b, p + Vector2(-5.5, 6.5), "%d" % (i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.05, 0.06, 0.1) if i == showcase.active else Color(c.r, c.g, c.b, 0.9))