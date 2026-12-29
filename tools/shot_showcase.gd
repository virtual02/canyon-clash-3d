extends Node
## 展台截图工具：全景 1 张 + 5 名英雄特写 + 5 个终极技能演出，保存到 res://screenshots
## 用法：godot --path <工程> res://tools/shot_showcase.tscn

const WAIT_ULT := {"tiebi": 0.64, "yanshuang": 0.9, "lingyu": 0.47, "wuhen": 0.51, "xi": 0.74}
const WAIT_LINEUP := 0.25

var out_dir := "res://screenshots"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	DisplayServer.window_set_size(Vector2i(1280, 720))
	var sc = load("res://showcase.tscn").instantiate()
	add_child(sc)
	while not sc.is_node_ready():
		await get_tree().process_frame
	await _frames(4)
	sc.snap = true
	sc.set_lineup()
	await _sleep(WAIT_LINEUP)
	await _shot("01_lineup.png")
	for i in 5:
		var id: String = sc.heroes[i]["id"]
		sc.focus_hero(i, false)
		await _sleep(0.2)
		await _shot("%02d_hero_%s.png" % [i + 2, id])
	for i in 5:
		var id2: String = sc.heroes[i]["id"]
		sc.focus_hero(i, true)
		await _sleep(0.2)
		sc.play_ult(i)
		await _sleep(float(WAIT_ULT[id2]))
		await _shot("%02d_ult_%s.png" % [i + 7, id2])
		await _sleep(2.5)
	# 额外动作瞬间：铁壁举锤蓄力 / 炎霜双陨星坠落中途
	await _sleep(0.4)
	sc.focus_hero(0, true)
	await _sleep(0.15)
	sc.play_ult(0)
	await _sleep(0.27)
	await _shot("12_ult_tiebi_raise.png")
	await _sleep(2.7)
	sc.focus_hero(1, true)
	await _sleep(0.15)
	sc.play_ult(1)
	await _sleep(0.63)
	await _shot("13_ult_yanshuang_fall.png")
	await _sleep(2.7)
	print("SHOT_SHOWCASE_DONE")
	get_tree().quit()


func _sleep(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var path: String = out_dir.path_join(file_name)
	img.save_png(path)
	print("SHOT %s %dx%d" % [ProjectSettings.globalize_path(path), img.get_width(), img.get_height()])