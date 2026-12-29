extends Node
## 全局单例（Autoload "Game"）：输入映射、开局参数、存档、场景切换。

const SAVE_PATH := "user://canyon_clash.cfg"
const HERO_IDS := ["tiebi", "yanshuang", "lingyu", "wuhen", "xi"]

var hero_id := "tiebi"
var difficulty := 1
var wins := 0
var matches := 0
var best_kda := 0.0
var sim_mode := false


func _enter_tree() -> void:
	_setup_input()


func _ready() -> void:
	_load()
	_fit_window()


func start_match(hid: String, diff: int) -> void:
	hero_id = hid
	difficulty = diff
	get_tree().paused = false
	get_tree().change_scene_to_file("res://battle.tscn")


func restart_match() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func back_to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://menu.tscn")


func record_result(won: bool, kda: float) -> void:
	if sim_mode:
		return
	matches += 1
	if won:
		wins += 1
	best_kda = maxf(best_kda, kda)
	var cfg := ConfigFile.new()
	cfg.set_value("record", "wins", wins)
	cfg.set_value("record", "matches", matches)
	cfg.set_value("record", "best_kda", best_kda)
	cfg.save(SAVE_PATH)


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		wins = int(cfg.get_value("record", "wins", 0))
		matches = int(cfg.get_value("record", "matches", 0))
		best_kda = float(cfg.get_value("record", "best_kda", 0.0))


func _fit_window() -> void:
	if OS.get_cmdline_user_args().has("--shot"):
		return
	var screen := DisplayServer.screen_get_usable_rect()
	var target := Vector2i(1280, 720)
	if screen.size.x < target.x + 40 or screen.size.y < target.y + 80:
		var k := minf(float(screen.size.x - 40) / 1280.0, float(screen.size.y - 80) / 720.0)
		k = maxf(k, 0.4)
		target = Vector2i(int(1280.0 * k), int(720.0 * k))
	DisplayServer.window_set_size(target)
	DisplayServer.window_set_position(screen.position + (screen.size - target) / 2)


func _setup_input() -> void:
	# 移动
	_bind_keys("move_left", [KEY_A, KEY_LEFT])
	_bind_keys("move_right", [KEY_D, KEY_RIGHT])
	_bind_keys("move_up", [KEY_W, KEY_UP])
	_bind_keys("move_down", [KEY_S, KEY_DOWN])
	# 技能
	_bind_keys("skill_1", [KEY_J])
	_bind_keys("skill_2", [KEY_K])
	_bind_keys("skill_3", [KEY_L])
	_bind_keys("summoner", [KEY_D])
	# 其他
	_bind_keys("recall", [KEY_B])
	_bind_keys("shop", [KEY_P])
	_bind_keys("scoreboard", [KEY_TAB])
	_bind_keys("center_cam", [KEY_SPACE])
	_bind_keys("pause", [KEY_ESCAPE])
	_bind_keys("restart", [KEY_R])
	_bind_keys("quick_cast", [KEY_T])
	_bind_mouse("attack", MOUSE_BUTTON_RIGHT)


func _bind_keys(action: StringName, keys: Array) -> void:
	if InputMap.has_action(action):
		InputMap.erase_action(action)
	InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)
		var ev2 := InputEventKey.new()
		ev2.keycode = k
		InputMap.action_add_event(action, ev2)


func _bind_mouse(action: StringName, button: int) -> void:
	if InputMap.has_action(action):
		InputMap.erase_action(action)
	InputMap.add_action(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)