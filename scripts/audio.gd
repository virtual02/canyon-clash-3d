extends Node
## 程序化音效：运行时合成短 WAV，不依赖任何音频文件（与 Neon Drift 同一做法）。

const RATE := 22050
const VOICES := 10

var muted := false

var _players: Array = []
var _cache := {}
var _next := 0
var _last_play := {}


func _ready() -> void:
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.volume_db = -12.0
		add_child(p)
		_players.append(p)
	_cache["basic"] = _sfx_basic()
	_cache["cast"] = _sfx_cast()
	_cache["hit"] = _sfx_hit()
	_cache["kill"] = _sfx_kill()
	_cache["tower"] = _sfx_tower()
	_cache["boss"] = _sfx_boss()
	_cache["recall"] = _sfx_recall()
	_cache["buy"] = _sfx_buy()
	_cache["levelup"] = _sfx_levelup()
	_cache["win"] = _sfx_chord(true)
	_cache["lose"] = _sfx_chord(false)


func play(sound: String, min_gap := 0.0) -> void:
	if muted:
		return
	var s: AudioStreamWAV = _cache.get(sound, null)
	if s == null:
		return
	if min_gap > 0.0:
		var now := Time.get_ticks_msec() / 1000.0
		if now - float(_last_play.get(sound, -9.0)) < min_gap:
			return
		_last_play[sound] = Time.get_ticks_msec() / 1000.0
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % VOICES
	p.stream = s
	p.pitch_scale = randf_range(0.95, 1.05)
	p.play()


func toggle_mute() -> bool:
	muted = not muted
	return muted


# ---------------------------------------------------------------- 波形工具

func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		var v := int(clampf(samples[i], -1.0, 1.0) * 30000.0)
		data.encode_s16(i * 2, v)
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	return s


func _blank(dur: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(RATE * dur))
	return out


func _tone(out: PackedFloat32Array, start: float, dur: float, f0: float, f1: float, amp: float, wave := "sine") -> void:
	var i0 := int(start * RATE)
	var n := int(dur * RATE)
	var phase := 0.0
	for i in n:
		var idx := i0 + i
		if idx >= out.size():
			break
		var k := 1.0 - float(i) / float(n)
		var f := lerpf(f0, f1, float(i) / float(n))
		phase += TAU * f / RATE
		var v := 0.0
		if wave == "sine":
			v = sin(phase)
		elif wave == "sq":
			v = 1.0 if sin(phase) > 0.0 else -1.0
		elif wave == "saw":
			v = fmod(phase / PI, 2.0) - 1.0
		elif wave == "noise":
			v = randf_range(-1.0, 1.0)
		out[idx] += v * k * amp


func _sfx_basic() -> AudioStreamWAV:
	var out := _blank(0.07)
	_tone(out, 0.0, 0.07, 980.0, 340.0, 0.22, "sq")
	return _wav(out)


func _sfx_cast() -> AudioStreamWAV:
	var out := _blank(0.22)
	_tone(out, 0.0, 0.22, 240.0, 1150.0, 0.2, "saw")
	_tone(out, 0.0, 0.22, 480.0, 2300.0, 0.08, "sine")
	return _wav(out)


func _sfx_hit() -> AudioStreamWAV:
	var out := _blank(0.08)
	_tone(out, 0.0, 0.08, 1.0, 1.0, 0.26, "noise")
	_tone(out, 0.0, 0.08, 300.0, 120.0, 0.2, "sine")
	return _wav(out)


func _sfx_kill() -> AudioStreamWAV:
	var out := _blank(0.34)
	_tone(out, 0.0, 0.14, 523.25, 523.25, 0.24, "sq")
	_tone(out, 0.14, 0.2, 783.99, 783.99, 0.26, "sq")
	_tone(out, 0.14, 0.2, 1046.5, 1046.5, 0.12, "sine")
	return _wav(out)


func _sfx_tower() -> AudioStreamWAV:
	var out := _blank(0.7)
	_tone(out, 0.0, 0.7, 130.0, 42.0, 0.4, "saw")
	_tone(out, 0.0, 0.7, 60.0, 38.0, 0.3, "sine")
	_tone(out, 0.0, 0.25, 1.0, 1.0, 0.2, "noise")
	return _wav(out)


func _sfx_boss() -> AudioStreamWAV:
	var out := _blank(0.6)
	for i in 3:
		_tone(out, i * 0.2, 0.12, 440.0, 440.0, 0.25, "sq")
		_tone(out, i * 0.2 + 0.1, 0.1, 620.0, 620.0, 0.18, "sq")
	return _wav(out)


func _sfx_recall() -> AudioStreamWAV:
	var out := _blank(0.6)
	var notes := [392.0, 493.88, 587.33, 783.99]
	for i in notes.size():
		_tone(out, i * 0.1, 0.32, notes[i], notes[i], 0.14, "sine")
	return _wav(out)


func _sfx_buy() -> AudioStreamWAV:
	var out := _blank(0.16)
	_tone(out, 0.0, 0.07, 880.0, 880.0, 0.2, "sq")
	_tone(out, 0.07, 0.09, 1320.0, 1320.0, 0.2, "sq")
	return _wav(out)


func _sfx_levelup() -> AudioStreamWAV:
	var out := _blank(0.42)
	var notes := [523.25, 659.25, 783.99, 1046.5]
	for i in notes.size():
		_tone(out, i * 0.08, 0.2, notes[i], notes[i], 0.16, "sine")
	return _wav(out)


func _sfx_chord(won: bool) -> AudioStreamWAV:
	var out := _blank(1.1)
	var notes := [523.25, 659.25, 783.99, 1046.5] if won else [392.0, 466.16, 587.33, 698.46]
	for i in notes.size():
		_tone(out, i * 0.06, 1.0, notes[i], notes[i], 0.12, "sine")
		_tone(out, i * 0.06, 1.0, notes[i] * 0.5, notes[i] * 0.5, 0.07, "saw")
	return _wav(out)