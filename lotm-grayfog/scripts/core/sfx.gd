extends Node
## 灰雾织机 · 声音与震动层（autoload：Sfx）
## 全部音效与配乐在启动时用代码合成（正弦 / 噪声 / 包络），不依赖任何外部音频文件，
## 因此手机端不需要额外素材体积，也不会因为导入问题而静音。

const RATE := 22050
const MUSIC_RATE := 11025
const SETTINGS_PATH := "user://greyloom_settings.cfg"

var world = null
var sfx_volume: float = 0.9
var music_volume: float = 0.55
var haptic_on: bool = true

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next: int = 0
var _music_cache: Dictionary = {}
var _music_playing: String = ""
var _music_want: String = ""
var _music_player: AudioStreamPlayer = null
var _music_busy: Dictionary = {}
var _threads: Dictionary = {}
var _mutex := Mutex.new()
var _scene_timer: float = 0.0
var _last_play: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_settings()
	_ensure_buses()
	_build_streams()
	for i in range(10):
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	_music_player = AudioStreamPlayer.new()
	_music_player.bus = "Music"
	add_child(_music_player)
	_apply_volume()


func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		sfx_volume = float(cf.get_value("audio", "sfx", 0.9))
		music_volume = float(cf.get_value("audio", "music", 0.55))
		haptic_on = bool(cf.get_value("audio", "haptic", true))


func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("audio", "sfx", sfx_volume)
	cf.set_value("audio", "music", music_volume)
	cf.set_value("audio", "haptic", haptic_on)
	cf.save(SETTINGS_PATH)


func _ensure_buses() -> void:
	for n in ["SFX", "Music"]:
		if AudioServer.get_bus_index(n) < 0:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, n)
			AudioServer.set_bus_send(idx, "Master")


func _apply_volume() -> void:
	var s := AudioServer.get_bus_index("SFX")
	if s >= 0:
		AudioServer.set_bus_volume_db(s, linear_to_db(maxf(0.0001, sfx_volume)))
		AudioServer.set_bus_mute(s, sfx_volume <= 0.001)
	var m := AudioServer.get_bus_index("Music")
	if m >= 0:
		AudioServer.set_bus_volume_db(m, linear_to_db(maxf(0.0001, music_volume)))
		AudioServer.set_bus_mute(m, music_volume <= 0.001)


func set_sfx_volume(v: float) -> void:
	sfx_volume = clampf(v, 0.0, 1.0)
	_apply_volume()
	save_settings()


func set_music_volume(v: float) -> void:
	music_volume = clampf(v, 0.0, 1.0)
	_apply_volume()
	save_settings()


func set_haptic_enabled(on: bool) -> void:
	haptic_on = on
	save_settings()


# ------------------------------------------------------------------ 合成

func _synth(dur: float, fn: Callable) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var t := float(i) / float(RATE)
		var v: float = clampf(float(fn.call(t, dur)), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 30000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	return s


func _noise() -> float:
	return randf() * 2.0 - 1.0


func _build_streams() -> void:
	_streams["click"] = _synth(0.06, func(t, d): return sin(TAU * 920.0 * t) * exp(-t * 62.0) * 0.6)
	_streams["confirm"] = _synth(0.16, func(t, d):
		var f: float = 660.0 if t < 0.06 else 990.0
		var lt: float = t if t < 0.06 else t - 0.06
		return sin(TAU * f * t) * exp(-lt * 30.0) * 0.5)
	_streams["error"] = _synth(0.2, func(t, d): return (1.0 if sin(TAU * 140.0 * t) > 0.0 else -1.0) * 0.35 * exp(-t * 11.0))
	_streams["swing"] = _synth(0.16, func(t, d): return _noise() * exp(-t * 24.0) * 0.45 + sin(TAU * (420.0 - 900.0 * t) * t) * 0.2 * exp(-t * 20.0))
	_streams["hit"] = _synth(0.14, func(t, d): return sin(TAU * (120.0 - 200.0 * t) * t) * exp(-t * 28.0) * 0.8 + _noise() * 0.28 * exp(-t * 40.0))
	_streams["hit_heavy"] = _synth(0.26, func(t, d): return sin(TAU * (80.0 - 120.0 * t) * t) * exp(-t * 17.0) * 0.9 + _noise() * 0.4 * exp(-t * 30.0))
	_streams["crit"] = _synth(0.3, func(t, d):
		return (sin(TAU * (140.0 - 150.0 * t) * t) * exp(-t * 20.0) * 0.7 + _noise() * 0.3 * exp(-t * 34.0)
			+ sin(TAU * 1500.0 * t) * exp(-t * 13.0) * 0.3 + sin(TAU * 2250.0 * t) * exp(-t * 18.0) * 0.16))
	_streams["cast"] = _synth(0.36, func(t, d): return sin(TAU * (300.0 + 900.0 * t) * t) * 0.33 * exp(-t * 6.0) * (0.7 + 0.3 * sin(TAU * 18.0 * t)))
	_streams["heal"] = _synth(0.42, func(t, d): return (sin(TAU * 660.0 * t) + sin(TAU * 990.0 * t)) * 0.24 * exp(-t * 7.0))
	_streams["coin"] = _synth(0.2, func(t, d):
		var a: float = sin(TAU * 1320.0 * t) * exp(-t * 30.0) * 0.4
		if t > 0.05:
			a += sin(TAU * 1760.0 * (t - 0.05)) * exp(-(t - 0.05) * 30.0) * 0.4
		return a)
	_streams["pickup"] = _synth(0.12, func(t, d): return sin(TAU * (500.0 + 2500.0 * t) * t) * 0.35 * exp(-t * 20.0))
	_streams["step"] = _synth(0.06, func(t, d): return _noise() * 0.2 * exp(-t * 60.0) + sin(TAU * 90.0 * t) * 0.18 * exp(-t * 50.0))
	_streams["hurt"] = _synth(0.22, func(t, d): return sin(TAU * (320.0 - 600.0 * t) * t) * 0.4 * exp(-t * 10.0))
	_streams["death"] = _synth(0.6, func(t, d): return sin(TAU * (220.0 - 180.0 * t) * t) * 0.4 * exp(-t * 4.0) + _noise() * 0.18 * exp(-t * 6.0))
	_streams["levelup"] = _synth(0.6, func(t, d):
		var notes: Array = [523.25, 659.25, 783.99, 1046.5]
		var idx: int = mini(int(t / 0.13), 3)
		var lt: float = t - float(idx) * 0.13
		return sin(TAU * float(notes[idx]) * t) * 0.32 * exp(-lt * 9.0) + sin(TAU * float(notes[idx]) * 2.0 * t) * 0.1 * exp(-lt * 14.0))
	_streams["boss"] = _synth(1.0, func(t, d): return sin(TAU * 55.0 * t) * (0.6 + 0.4 * sin(TAU * 7.0 * t)) * 0.55 * exp(-t * 2.2) + sin(TAU * 82.4 * t) * 0.28 * exp(-t * 2.5))
	_streams["door"] = _synth(0.4, func(t, d): return sin(TAU * (90.0 + 40.0 * sin(TAU * 3.0 * t)) * t) * 0.28 * exp(-t * 5.0) + _noise() * 0.06)
	_streams["eat"] = _synth(0.34, func(t, d):
		var lt: float = t - floorf(t / 0.11) * 0.11
		return _noise() * 0.45 * exp(-lt * 45.0))
	_streams["warn"] = _synth(0.26, func(t, d):
		var on: bool = (t < 0.1) or (t > 0.14 and t < 0.24)
		return sin(TAU * 520.0 * t) * 0.32 if on else 0.0)
	_streams["bell"] = _synth(1.0, func(t, d): return (sin(TAU * 520.0 * t) * 0.45 + sin(TAU * 1040.0 * t) * 0.22 + sin(TAU * 1560.0 * t) * 0.1) * exp(-t * 3.4))
	_streams["equip"] = _synth(0.16, func(t, d): return sin(TAU * (700.0 - 300.0 * t) * t) * 0.3 * exp(-t * 18.0) + _noise() * 0.1 * exp(-t * 30.0))
	# 各元素独立释放音：同一套「施法」在不同途径听上去不一样
	_streams["e_fire"] = _synth(0.42, func(t, d): return ((_noise() * 0.4 * exp(-t * 9.0) + sin(TAU * (180.0 - 90.0 * t) * t) * 0.34 * exp(-t * 7.0)) * (0.8 + 0.2 * sin(TAU * 26.0 * t))))
	_streams["e_lightning"] = _synth(0.34, func(t, d):
		var crack: float = 1.0 if sin(TAU * 44.0 * t) > 0.55 else 0.18
		return (sin(TAU * 1400.0 * t) * 0.22 + _noise() * 0.34) * crack * exp(-t * 12.0))
	_streams["e_death"] = _synth(0.66, func(t, d): return ((sin(TAU * (110.0 - 40.0 * t) * t) * 0.4 + sin(TAU * 165.0 * t) * 0.18 * sin(TAU * 4.0 * t)) * exp(-t * 3.6)))
	_streams["e_mind"] = _synth(0.5, func(t, d): return sin(TAU * (520.0 + 120.0 * sin(TAU * 9.0 * t)) * t) * 0.28 * exp(-t * 4.5))
	_streams["e_blood"] = _synth(0.44, func(t, d): return ((sin(TAU * (240.0 - 70.0 * t) * t) * 0.3 + _noise() * 0.18 * exp(-t * 8.0)) * (0.75 + 0.25 * sin(TAU * 5.0 * t))))
	_streams["e_spatial"] = _synth(0.4, func(t, d): return (sin(TAU * (900.0 * (1.0 - t * 2.2)) * t) * 0.26 * exp(-t * 5.0) + sin(TAU * 150.0 * t) * 0.16 * exp(-t * 9.0)))
	_streams["e_holy"] = _synth(0.5, func(t, d): return ((sin(TAU * 880.0 * t) + sin(TAU * 1320.0 * t) * 0.6 + sin(TAU * 1760.0 * t) * 0.3) * 0.16 * exp(-t * 4.2)))
	_streams["e_nature"] = _synth(0.4, func(t, d): return ((sin(TAU * 330.0 * t) + sin(TAU * 495.0 * t) * 0.5) * 0.2 * exp(-t * 5.0) + _noise() * 0.08 * exp(-t * 14.0)))
	_streams["e_order"] = _synth(0.36, func(t, d):
		var f: float = 587.33 if int(t / 0.09) % 2 == 0 else 880.0
		return sin(TAU * f * t) * 0.26 * exp(-t * 7.0))
	_streams["e_chaos"] = _synth(0.44, func(t, d): return (sin(TAU * (200.0 + 700.0 * fmod(t * 7.0, 1.0)) * t) * 0.24 * exp(-t * 5.0) + _noise() * 0.14 * exp(-t * 10.0)))
	_streams["e_blade"] = _synth(0.2, func(t, d): return _noise() * 0.5 * exp(-t * 26.0) + sin(TAU * 1600.0 * t) * 0.14 * exp(-t * 22.0))
	_streams["e_bullet"] = _synth(0.18, func(t, d): return _noise() * 0.6 * exp(-t * 34.0) + sin(TAU * 140.0 * t) * 0.3 * exp(-t * 28.0))
	_streams["e_poison"] = _synth(0.5, func(t, d): return (_noise() * 0.22 * exp(-t * 7.0) * (0.6 + 0.4 * sin(TAU * 11.0 * t)) + sin(TAU * 300.0 * t) * 0.12 * exp(-t * 5.0)))
	_streams["e_suppress"] = _synth(0.5, func(t, d): return ((sin(TAU * (70.0 - 25.0 * t) * t) * 0.55 + sin(TAU * 140.0 * t) * 0.22) * exp(-t * 4.0)))
	_streams["fail"] = _synth(0.3, func(t, d):
		var f: float = 392.0 if t < 0.12 else 261.6
		var lt: float = t if t < 0.12 else t - 0.12
		return sin(TAU * f * t) * 0.34 * exp(-lt * 12.0))
	_streams["hoof"] = _synth(0.11, func(t, d):
		var a := _noise() * 0.25 * exp(-t * 90.0) + sin(TAU * 210.0 * t) * 0.32 * exp(-t * 55.0)
		if t > 0.045:
			var lt: float = t - 0.045
			a += _noise() * 0.18 * exp(-lt * 95.0) + sin(TAU * 250.0 * lt) * 0.26 * exp(-lt * 60.0)
		return a)
	_streams["card"] = _synth(0.14, func(t, d):
		return _noise() * 0.36 * sin(TAU * 22.0 * t) * exp(-t * 14.0) + sin(TAU * (1800.0 - 5000.0 * t) * t) * 0.12 * exp(-t * 25.0))
	_streams["sizzle"] = _synth(0.9, func(t, d):
		var pop := 1.0 if sin(TAU * 37.0 * t + _noise() * 2.0) > 0.65 else 0.25
		return _noise() * 0.28 * pop * (0.6 + 0.4 * sin(TAU * 3.0 * t)))
	_streams["page"] = _synth(0.28, func(t, d):
		return _noise() * 0.26 * (0.5 + 0.5 * sin(TAU * 9.0 * t)) * exp(-t * 6.0) + _noise() * 0.12 * exp(-t * 35.0))
	_streams["stove_light"] = _synth(0.45, func(t, d):
		return sin(TAU * (140.0 + 80.0 * sin(TAU * 12.0 * t)) * t) * 0.25 * exp(-t * 7.0) + _noise() * 0.25 * exp(-t * 10.0))


## 元素 → 音效键；没有专属音的走通用 cast
func element_sound(element: String) -> String:
	match element:
		"fire": return "e_fire"
		"lightning": return "e_lightning"
		"death": return "e_death"
		"mind", "truth", "fate": return "e_mind"
		"blood": return "e_blood"
		"spatial", "time": return "e_spatial"
		"holy", "silver": return "e_holy"
		"nature", "hunter": return "e_nature"
		"order", "arcane": return "e_order"
		"chaos", "shadow": return "e_chaos"
		"blade": return "e_blade"
		"bullet", "physical": return "e_bullet" if element == "bullet" else "cast"
		"poison": return "e_poison"
		"ice": return "e_spatial"
		"moon": return "e_blood"
	return "cast"


# ------------------------------------------------------------------ 播放

func play(name: String, vol: float = 1.0, jitter: float = 0.07) -> void:
	if sfx_volume <= 0.001:
		return
	if not _streams.has(name):
		return
	# 同名音效限频，避免一帧内几十次叠成爆音
	var now := Time.get_ticks_msec()
	var last := int(_last_play.get(name, 0))
	if now - last < 40:
		return
	_last_play[name] = now
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[name]
	p.volume_db = linear_to_db(clampf(vol, 0.05, 1.5))
	p.pitch_scale = 1.0 + randf_range(-jitter, jitter)
	p.play()


## 手机震动：tap 轻触 / hit 命中 / crit 暴击 / warn 警告
func haptic(kind: String = "tap") -> void:
	if not haptic_on:
		return
	if not OS.has_feature("mobile"):
		return
	var ms := 12
	match kind:
		"hit": ms = 26
		"crit": ms = 48
		"warn": ms = 70
		"death": ms = 160
	Input.vibrate_handheld(ms)


# ------------------------------------------------------------------ 配乐

const TRACKS := {
	"city": {"root": 146.83, "scale": [0, 2, 3, 5, 7, 8, 10], "beat": 0.62, "style": "calm"},
	"wild": {"root": 110.0, "scale": [0, 2, 3, 5, 7, 8, 10], "beat": 0.75, "style": "sparse"},
	"combat": {"root": 164.81, "scale": [0, 2, 3, 5, 7, 8, 10], "beat": 0.3, "style": "pulse"},
	"gather": {"root": 138.59, "scale": [0, 1, 4, 5, 7, 8, 10], "beat": 0.55, "style": "bell"},
	"dream": {"root": 130.81, "scale": [0, 2, 4, 6, 8, 10], "beat": 0.8, "style": "ethereal"},
}

const PATTERNS := {
	"calm": [0, 2, 4, 2, 5, 4, 2, 1, 0, 2, 4, 6, 5, 4, 2, 0],
	"sparse": [0, -1, -1, 2, -1, 4, -1, -1, 1, -1, -1, 3, -1, -1, 2, -1],
	"pulse": [0, 0, 4, 0, 2, 0, 4, 3, 0, 0, 5, 0, 4, 2, 1, 0],
	"bell": [4, -1, 2, -1, 5, -1, 4, 1, 3, -1, 2, -1, 4, -1, 0, -1],
	"ethereal": [0, 2, 4, 2, 3, 5, 4, 2, 0, 1, 3, 1, 2, 4, 3, 1],
}


func set_scene(track: String) -> void:
	if track == _music_want:
		return
	_music_want = track
	if track == "":
		_stop_music()
		return
	_mutex.lock()
	var have := _music_cache.has(track)
	var busy := _music_busy.has(track)
	_mutex.unlock()
	if have:
		_start_music(track)
	elif not busy:
		_spawn_gen(track)


func _spawn_gen(track: String) -> void:
	_mutex.lock()
	_music_busy[track] = true
	_mutex.unlock()
	var th := Thread.new()
	_threads[track] = th
	th.start(_gen_music.bind(track))


func _exit_tree() -> void:
	for k in _threads.keys():
		var th: Thread = _threads[k]
		if th != null and th.is_started():
			th.wait_to_finish()
	_threads.clear()


func _gen_music(track: String) -> void:
	var st := _build_music(track)
	_mutex.lock()
	_music_cache[track] = st
	_music_busy.erase(track)
	_mutex.unlock()
	call_deferred("_on_music_built", track)


func _on_music_built(track: String) -> void:
	var th: Thread = _threads.get(track, null)
	if th != null and th.is_started():
		th.wait_to_finish()
	_threads.erase(track)
	if track == _music_want:
		_start_music(track)


func _start_music(track: String) -> void:
	if _music_playing == track and _music_player.playing:
		return
	_mutex.lock()
	var st: AudioStreamWAV = _music_cache.get(track, null)
	_mutex.unlock()
	if st == null:
		return
	_music_playing = track
	_music_player.stream = st
	_music_player.volume_db = 0.0
	_music_player.play()


func _stop_music() -> void:
	_music_playing = ""
	if _music_player != null:
		_music_player.stop()


func _build_music(track: String) -> AudioStreamWAV:
	var cfg: Dictionary = TRACKS.get(track, TRACKS["city"])
	var root: float = float(cfg["root"])
	var scale: Array = cfg["scale"]
	var beat: float = float(cfg["beat"])
	var style: String = str(cfg["style"])
	var pat: Array = PATTERNS.get(style, PATTERNS["calm"])
	var beats := 16
	var dur := beat * float(beats)
	var fade := 0.6
	var n := int(dur * MUSIC_RATE)
	var fn := int(fade * MUSIC_RATE)
	var total := n + fn
	var buf := PackedFloat32Array()
	buf.resize(total)
	var s2 := sqrt(2.0)
	var inv := 1.0 / 12.0
	for i in range(total):
		var t := float(i) / float(MUSIC_RATE)
		var bi := int(t / beat)
		var ph := t - float(bi) * beat
		var v := 0.0
		# 低音铺底
		v += 0.16 * sin(TAU * root * 0.5 * t)
		v += 0.11 * sin(TAU * root * t) * (0.6 + 0.4 * sin(TAU * 0.11 * t))
		v += 0.06 * sin(TAU * root * 1.5 * t)
		# 旋律
		var note := int(pat[bi % pat.size()])
		if note >= 0 and note < scale.size():
			var f := root * 2.0 * pow(s2, float(scale[note]) * inv)
			var k := 3.2 if style != "pulse" else 7.0
			var env := exp(-ph * k)
			v += 0.19 * sin(TAU * f * t) * env
			v += 0.07 * sin(TAU * f * 2.0 * t) * env * env
			if style == "bell" or style == "ethereal":
				v += 0.05 * sin(TAU * f * 3.0 * t) * env * env * env
		match style:
			"pulse":
				v += 0.24 * sin(TAU * (62.0 - 90.0 * ph) * ph) * exp(-ph * 13.0)
				var half := fmod(ph, beat * 0.5)
				v += _noise() * 0.05 * exp(-half * 60.0)
			"sparse":
				v += _noise() * 0.03 * (0.5 + 0.5 * sin(TAU * 0.07 * t))
			"ethereal":
				v += 0.05 * sin(TAU * root * 2.0 * 1.26 * t) * (0.5 + 0.5 * sin(TAU * 0.09 * t))
		buf[i] = v
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var v := buf[i]
		if i < fn:
			var w := float(i) / float(fn)
			v = v * w + buf[n + i] * (1.0 - w)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 26000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = MUSIC_RATE
	s.stereo = false
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = n
	s.data = data
	return s


# ------------------------------------------------------------------ 场景配乐自动切换

func _process(delta: float) -> void:
	_scene_timer -= delta
	if _scene_timer > 0.0:
		return
	_scene_timer = 1.0
	if world == null or not is_instance_valid(world):
		return
	var track := "city"
	var wmode: String = str(world.get("mode")) if world.get("mode") != null else ""
	var dom = world.get("domain")
	var has_domain := dom != null and not (dom as Dictionary).is_empty()
	var wmap: String = str(world.get("map_id")) if world.get("map_id") != null else ""
	if has_domain:
		track = "dream"
	elif wmode == "action" or wmode == "roguelike":
		track = "combat"
	elif wmode == "gathering":
		track = "gather"
	elif wmap == "":
		track = "wild"
	else:
		# 固定地图（城市/教堂/副本）用城市曲，附近有敌人时切战斗曲
		var in_combat := false
		var es = world.get("enemies")
		var pl = world.get("player")
		if es != null and pl != null and is_instance_valid(pl):
			for e in es:
				if is_instance_valid(e) and not e.is_dead and e.position.distance_to(pl.position) < 380.0:
					in_combat = true
					break
		track = "combat" if in_combat else "city"
	set_scene(track)
