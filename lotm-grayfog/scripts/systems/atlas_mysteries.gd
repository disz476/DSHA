class_name AtlasMysteries
extends Node
## ATLAS 2026-12-31 新增三机制（原著依据：灵性直觉/危险预感、卜杖寻物、扮演与锚）：
## 1) 灵性直觉：强敌接近时按灵性/理智/疯狂概率预警，重置闪避冷却。
## 2) 卜杖寻物：世界内生成「灵性残响」，周期脉冲指示方向（误差随属性），抵达得随机奖励。
## 3) 扮演锚点：蜡烛祭坛旁静立引导扮演，每日一次消化+降疯狂+回理智。
## 状态只存 GameState.flags/stats_counters（带默认值，旧存档兼容）。

var _intuition_cd: float = 0.0
var _pulse_cd: float = 2.0
var _echo_node: Node2D = null
var _echo_pos: Vector2 = Vector2.ZERO
var _echo_map: String = ""
var _altar_node: Node2D = null
var _altar_map: String = ""
var _channel: float = 0.0
var _rng := RandomNumberGenerator.new()

const ECHO_TEX := "atlas_crystal_cluster"
const ALTAR_TEX := "atlas_candle_altar"

func _ready() -> void:
	_rng.randomize()

static func intuition_chance() -> float:
	# 灵性越高、理智越稳越准；疯狂侵蚀直觉。凡人也有微弱预感。
	var spirit_pct: float = clampf(GameState.spirit / maxf(1.0, GameState.spirit_max), 0.0, 1.0)
	var sanity_pct: float = clampf(GameState.sanity / maxf(1.0, GameState.sanity_max), 0.0, 1.0)
	var seq_bonus: float = 0.0 if GameState.sequence >= 10 else float(10 - GameState.sequence) * 0.035
	return clampf(0.18 + spirit_pct * 0.3 + sanity_pct * 0.2 + seq_bonus - GameState.madness * 0.003, 0.05, 0.92)

static func dowsing_error_deg() -> float:
	var int_v: float = float(GameState.attrs.get("int", 5))
	var luck_v: float = float(GameState.attrs.get("luck", 5))
	return clampf(46.0 - int_v * 2.2 - luck_v * 1.4 - (0.0 if GameState.sequence >= 10 else float(10 - GameState.sequence) * 2.0), 4.0, 46.0)

func tick(world, delta: float) -> void:
	if world == null or not is_instance_valid(world.player) or world.player.is_dead:
		return
	if world.is_ui_blocking():
		return
	_intuition_cd = maxf(0.0, _intuition_cd - delta)
	_tick_intuition(world)
	_tick_echo(world, delta)
	_tick_altar(world, delta)

func _tick_intuition(world) -> void:
	if _intuition_cd > 0.0:
		return
	var p = world.player
	for e in world.enemies:
		if not is_instance_valid(e) or e.is_dead:
			continue
		var d: float = e.position.distance_to(p.position)
		var threat: bool = (e.is_boss and d < 460.0) or d < 190.0
		if not threat:
			continue
		_intuition_cd = 18.0
		if _rng.randf() <= intuition_chance():
			p.dodge_cd = 0.0
			world.spawn_effect("intuition", p.position + Vector2(0, -34), 30.0, Color(0.72, 0.55, 1.0), 0.9)
			world.float_text(p.position + Vector2(0, -58), "灵性直觉：危险！", Color(0.85, 0.72, 1.0), 16)
			world.notify("灵性直觉刺痛了你——%s正在逼近，闪避已就绪。" % ("强敌" if e.is_boss else "敌人"), "warn")
			GameState.stats_counters["atlas_intuition"] = int(GameState.stats_counters.get("atlas_intuition", 0)) + 1
			Sfx.play("notify", 0.5)
		return

func _ensure_echo(world) -> void:
	if is_instance_valid(_echo_node) and _echo_map == world.map_id:
		return
	if is_instance_valid(_echo_node):
		_echo_node.queue_free()
	_echo_node = null
	_echo_map = world.map_id
	# 在玩家周围 480~920px 找可站立点生成残响
	var found := false
	for i in range(40):
		var ang := _rng.randf() * TAU
		var dist := _rng.randf_range(480.0, 920.0)
		var pos: Vector2 = world.player.position + Vector2(cos(ang), sin(ang)) * dist
		if world.is_walkable(pos):
			_echo_pos = pos
			found = true
			break
	if not found:
		return
	var s := Sprite2D.new()
	s.texture = Art.prop_texture(ECHO_TEX)
	s.position = _echo_pos
	s.scale = Vector2(0.42, 0.42)
	s.z_index = 2
	s.modulate = Color(0.85, 0.75, 1.0, 0.95)
	world.add_child(s)
	_echo_node = s
	world.spawn_effect("echo_pulse", _echo_pos, 46.0, Color(0.65, 0.45, 1.0), 1.1)

func _tick_echo(world, delta: float) -> void:
	_ensure_echo(world)
	if not is_instance_valid(_echo_node):
		return
	var p = world.player
	var d: float = p.position.distance_to(_echo_pos)
	_pulse_cd -= delta
	if _pulse_cd <= 0.0:
		_pulse_cd = 6.0
		# 卜杖脉冲：朝残响方向偏移误差角的指示光点，越近越密
		var err := deg_to_rad(_rng.randf_range(-dowsing_error_deg(), dowsing_error_deg()))
		var dir: Vector2 = (_echo_pos - p.position).normalized().rotated(err)
		var hint_pos: Vector2 = p.position + dir * 92.0
		world.spawn_effect("echo_pulse", hint_pos, 26.0, Color(0.62, 0.85, 1.0), 0.85)
		if d < 260.0:
			world.float_text(p.position + Vector2(0, -52), "卜杖震颤：残响就在附近", Color(0.62, 0.88, 1.0), 14)
	if d < 64.0:
		_collect_echo(world)

func _collect_echo(world) -> void:
	var roll := _rng.randf()
	var msg := ""
	if roll < 0.4:
		var gain := _rng.randi_range(3, 14)
		GameState.money += gain
		msg = "灵性残响凝成 %d 镑旧币与票据。" % gain
	elif roll < 0.7:
		var gain2 := _rng.randi_range(2, 7)
		GameState.dust += gain2
		msg = "你收束了残响，得到灵性粉尘 ×%d。" % gain2
	elif roll < 0.88:
		GameState.restore_spirit(_rng.randf_range(14.0, 30.0))
		GameState.change_sanity(_rng.randf_range(3.0, 8.0))
		msg = "残响中的启示抚平了灵性与理智。"
	else:
		# 高风险启示：消化加速但疯狂上涨（扮演/失控的代价）
		if GameState.sequence < 10:
			GameState.add_digestion(_rng.randf_range(1.5, 3.5))
		GameState.add_madness(_rng.randf_range(2.0, 5.0))
		msg = "你直视了残响深处——消化加速，耳边却多了低语。"
	world.spawn_effect("anchor", _echo_pos, 58.0, Color(0.75, 0.55, 1.0), 1.2)
	world.float_text(_echo_pos + Vector2(0, -44), "灵性残响", Color(0.88, 0.78, 1.0), 16)
	world.notify(msg, "loot")
	Sfx.play("levelup", 0.45)
	GameState.stats_counters["atlas_echo"] = int(GameState.stats_counters.get("atlas_echo", 0)) + 1
	if is_instance_valid(_echo_node):
		_echo_node.queue_free()
	_echo_node = null
	_echo_map = ""  # 下一 tick 在别处重生

func _ensure_altar(world) -> void:
	if is_instance_valid(_altar_node) and _altar_map == world.map_id:
		return
	if is_instance_valid(_altar_node):
		_altar_node.queue_free()
	_altar_node = null
	_altar_map = world.map_id
	for i in range(40):
		var ang := _rng.randf() * TAU
		var pos: Vector2 = world.player.position + Vector2(cos(ang), sin(ang)) * _rng.randf_range(300.0, 520.0)
		if world.is_walkable(pos):
			var s := Sprite2D.new()
			s.texture = Art.prop_texture(ALTAR_TEX)
			s.position = pos
			s.scale = Vector2(0.5, 0.5)
			s.z_index = 2
			world.add_child(s)
			_altar_node = s
			return

func _tick_altar(world, delta: float) -> void:
	_ensure_altar(world)
	if not is_instance_valid(_altar_node):
		return
	var p = world.player
	if p.position.distance_to(_altar_node.position) > 78.0:
		_channel = 0.0
		return
	var today := WorldClock.day_index()
	if int(GameState.flags.get("atlas_anchor_day", -999)) == today:
		return
	_channel += delta
	if int(_channel * 2.0) != int((_channel - delta) * 2.0):
		world.spawn_effect("anchor", _altar_node.position + Vector2(0, -18), 40.0, Color(1.0, 0.78, 0.42), 0.8)
		world.float_text(p.position + Vector2(0, -52), "扮演引导中…静立 %d/3" % mini(3, int(_channel) + 1), Color(1.0, 0.85, 0.55), 14)
	if _channel >= 3.0:
		_channel = 0.0
		GameState.flags["atlas_anchor_day"] = today
		if GameState.sequence < 10:
			GameState.add_digestion(_rng.randf_range(2.0, 4.5))
		GameState.reduce_madness(_rng.randf_range(4.0, 9.0))
		GameState.change_sanity(_rng.randf_range(5.0, 11.0))
		GameState.restore_spirit(_rng.randf_range(10.0, 22.0))
		world.spawn_effect("anchor", p.position, 72.0, Color(1.0, 0.82, 0.45), 1.5)
		world.float_text(p.position + Vector2(0, -60), "锚点稳固：记住你是谁", Color(1.0, 0.88, 0.6), 16)
		world.notify("扮演锚点完成：消化推进、疯狂消退。记住——扮演，但不要迷失。", "good")
		Sfx.play("levelup", 0.55)
		GameState.stats_counters["atlas_anchor"] = int(GameState.stats_counters.get("atlas_anchor", 0)) + 1
