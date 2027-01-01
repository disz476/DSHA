class_name World
extends Node2D
## 世界根节点：区域装载、区块流式加载、实体管理、战斗胶水、交互与光照。
## 玩法系统（晋升、任务、世界模拟）通过 GameState / QuestSystem / WorldSim 协作，
## 本文件只做「把世界跑起来」这件事。

const TILE := 32
var _building_doors: Array = []
var _door_overlay: Node2D = null
var _waypoint_node: Node2D = null
const PLAYER_RADIUS := 9.0
const NPC_INTERACT_RANGE := 64.0
const OBJECT_INTERACT_RANGE := 56.0
const CivilianActor = preload("res://scripts/actors/civilian.gd")

var chunks: ChunkManager
var player: Player
var camera: Camera2D
var canvas_mod: CanvasModulate
var player_light: PointLight2D

var actors: Array = []        # 所有 Actor（含玩家）
var enemies: Array = []
var npcs: Array = []
var objects: Array = []       # WorldObject

var mode: String = "overworld"     # overworld / fixed / roguelike
var map_id: String = ""
var zone_name: String = ""
var region_id: String = "loen"
var poi_positions: Dictionary = {}
var map_w: int = 0
var map_h: int = 0
var gen: TerrainGen
var hud = null
var time_scale: float = 1.0
var paused: bool = false
var _shake_time: float = 0.0
var _shake_strength: float = 0.0
var _hitstop_time: float = 0.0
var _aggregation_timer: float = 40.0

var run: Dictionary = {}
var run_depth: int = 1
var return_point: Dictionary = {}
var action_state: Dictionary = {}
var action_return: Dictionary = {}
var _action_wave_cd: float = 0.0
var _action_finishing: bool = false

var _spawned_chunks: Dictionary = {}
var _sync_timer: float = 0.0
var _hour_seen: int = -1
var _player_spawn: Vector2 = Vector2.ZERO
var _light_tex: Texture2D
var _fixed_spawn_defs: Array = []
var _fixed_spawn_cd: float = 0.0
var _maintain_timer: float = 0.0
var _cleanup_timer: float = 0.0
var _boss_return_hp: Dictionary = {}
var domain: Dictionary = {}
var _domain_break_cd: float = 0.0
var _domain_fx_cd: float = 0.0
var _rng := RandomNumberGenerator.new()
var needs_chunk_sweep: bool = false
var zoom_level: float = 1.55
var _safe_zones: Array = []
var _handling_death: bool = false
var _was_in_safe: bool = false
var _safe_tick: float = 0.0
var _atlas_mysteries = null  # ATLAS 灵性直觉/卜杖/锚点


func _ready() -> void:
	_rng.randomize()
	Sfx.world = self
	_build_light_texture()
	canvas_mod = CanvasModulate.new()
	canvas_mod.name = "CanvasModulate"
	add_child(canvas_mod)
	chunks = ChunkManager.new()
	chunks.name = "Chunks"
	chunks.z_index = -10
	add_child(chunks)
	chunks.chunk_loaded.connect(_on_chunk_loaded)
	chunks.chunk_unloaded.connect(_on_chunk_unloaded)
	_ensure_player()
	_atlas_mysteries = AtlasMysteries.new()
	add_child(_atlas_mysteries)
	WorldClock.minute_ticked.connect(_on_minute_ticked)
	if Net.has_signal("switch_map_requested") and not Net.switch_map_requested.is_connected(_on_net_switch_map):
		Net.switch_map_requested.connect(_on_net_switch_map)


# ------------------------------------------------------------------ 初始化

func _ensure_player() -> void:
	if is_instance_valid(player):
		return
	player = Player.new()
	player.name = "Player"
	add_child(player)
	player.world = self
	player_light = PointLight2D.new()
	player_light.texture = _light_tex
	player_light.texture_scale = 2.6
	player_light.energy = 1.0
	player_light.color = Color(1.0, 0.88, 0.66)
	player.add_child(player_light)
	camera = Camera2D.new()
	camera.name = "Camera"
	if GameState.flags.has("zoom"):
		zoom_level = clampf(float(GameState.flags["zoom"]), 1.1, 2.65)
	camera.zoom = Vector2(zoom_level, zoom_level)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 6.0
	camera.limit_smoothed = true
	player.add_child(camera)
	camera.make_current()
	add_actor(player)
	player.died.connect(_on_player_died)


func start_new_game(p_name: String, region: String) -> void:
	GameState.new_game(p_name, region)
	_ensure_player()
	player.sync_from_state()
	enter_fixed("tingen")


# ------------------------------------------------------------------ 区域装载

func enter_fixed(id: String) -> void:
	var map: Dictionary = GameData.fixed_maps.get(id, {})
	if map.is_empty():
		notify("找不到地图：%s" % id, "warn")
		return
	Sfx.play("door")
	_clear_zone()
	_fixed_spawn_defs.clear()
	_fixed_spawn_cd = 6.0
	map_id = id
	mode = "fixed"
	zone_name = str(map.get("name", id))
	region_id = str(map.get("region", "loen"))
	map_w = int(map.get("width", 0))
	map_h = int(map.get("height", 0))
	var tiles := _parse_fixed(map)
	chunks.setup_grid(tiles, map_w, map_h)
	poi_positions.clear()
	var spawn_arr: Array = map.get("spawn", [2, 2])
	_player_spawn = Vector2((float(spawn_arr[0]) + 0.5) * TILE, (float(spawn_arr[1]) + 0.5) * TILE)
	player.position = _player_spawn
	_spawn_buildings(map)
	_spawn_decor(map)
	# POI
	for poi in map.get("pois", []):
		var pos_arr: Array = poi.get("pos", [0, 0])
		var wpos := Vector2((float(pos_arr[0]) + 0.5) * TILE, (float(pos_arr[1]) + 0.5) * TILE)
		poi_positions[str(poi.get("id", ""))] = wpos
		var kind := str(poi.get("kind", "poi"))
		var action := "poi"
		if str(poi.get("enter_kind", "")) != "":
			action = "enter_building"
		elif str(poi.get("kind", "poi")) == "poi":
			action = "poi"
		else:
			match kind:
				"shop": action = "shop"
				"study": action = "study"
				"church": action = "church"
				"deity": action = "deity"
				"oracle": action = "oracle"
				"tavern": action = "tavern"
				"service": action = "service"
				"quest": action = "quest"
				"bank": action = "bank"
				"stock": action = "stock"
				"auction": action = "auction"
				"station": action = "station"
				"domain_exit": action = "domain_exit"
				"estate": action = "estate"
				"carriage": action = "carriage"
				"theatre": action = "theatre"
		if poi.has("action") and str(poi.get("action", "")) != "" and str(poi.get("enter_kind", "")) == "":
			action = str(poi.get("action", ""))
		var obj := _add_object("poi", str(poi.get("id", "")), str(poi.get("name", "")), wpos,
			{"action": action, "poi": poi})
		obj.z_index = 2
		GameState.add_marker(str(poi.get("id", "")), str(poi.get("name", "")), wpos, kind)
		if str(poi.get("shop_type", "")) == "food":
			var keeper := _spawn_plain_npc("餐馆老板娘" if (absi(hash(str(poi.get("id", "")))) % 2 == 0) else "面包师",
				"老板", "npc_cook" if (absi(hash(str(poi.get("id", "")))) % 2 == 0) else "npc_baker",
				_free_spot_near(wpos))
			keeper.set_meta("shop_obj", obj)
	# 出口
	for ex in map.get("exits", []):
		var p: Array = ex.get("pos", [1, map_h - 2])
		var epos := Vector2((float(p[0]) + 0.5) * TILE, (float(p[1]) + 0.5) * TILE)
		_add_object("poi", "exit_%s" % str(ex.get("to", "overworld")), str(ex.get("name", "出口")), epos,
			{"action": "exit", "to": str(ex.get("to", "overworld"))})
	# 安全区：教堂、祭坛、商店与出生点。怪物不会在这些区域内刷新或攻击。
	_rebuild_safe_zones()
	# NPC
	for npc_id in map.get("npcs", []):
		_spawn_npc(str(npc_id))
	_spawn_civilians(map)
	_spawn_informants(id)
	_spawn_street_life(map)
	_fixed_spawn_defs = (map.get("threat_packs", map.get("enemies", [])) as Array).duplicate(true)
	var arena_map: bool = bool(map.get("arena", false)) or (map_id in ["cult_ritual", "dream_arena", "rift_arena"])
	var allow_ambient: bool = (arena_map and domain.is_empty()) \
		or (bool(GameState.flags.get("fixed_hunt_" + map_id, false)) and not map.get("threat_packs", []).is_empty())
	if not bool(map.get("no_ambient", false)) or allow_ambient:
		for ent in map.get("enemies", []):
			var ep: Array = ent.get("pos", [0, 0])
			var ew := Vector2((float(ep[0]) + 0.5) * TILE, (float(ep[1]) + 0.5) * TILE)
			var en = _spawn_enemy(str(ent.get("template", "thug")), ew, float(ent.get("scale", 1.0)))
			if bool(ent.get("elite", false)) and en:
				en.make_elite(str(ent.get("affix", "坚韧")))
	if bool(map.get("no_ambient", false)) and not arena_map:
		_spawn_threat_markers(map)
	QuestSystem.ensure_progress_chain()
	for sqid in ["quest_side_roselle_diary", "quest_side_cook_cards"]:
		if str(QuestSystem.state_of(sqid).get("status", "none")) == "none":
			QuestSystem.accept(sqid)
	GameState.enter_zone(id, zone_name, "fixed")
	GameState.zone_region = region_id
	_refresh_camera_limits()
	_update_lighting()
	sync_party()
	if not bool(map.get("no_ambient", false)) or bool(GameState.flags.get("fixed_hunt_" + id, false)):
		_spawn_map_boss(id)
	if id != CultSystem.RITUAL_MAP and not CultSystem.active_cult_id().is_empty():
		CultSystem.fail_raid()
	if id == CultSystem.RITUAL_MAP:
		var cult_id := CultSystem.active_cult_id()
		for n in enemies:
			if n is Enemy and n.is_boss and str(n.template_id) == "cult_officiant":
				CultSystem.empower_boss(n, cult_id)
		if not cult_id.is_empty():
			notify("祭坛的火光照亮了整座大厅。%s 的大主教正在主持仪式。" % str(CultSystem.get_cult(cult_id).get("name", "邪教")), "bad")

	DetectiveSystem.on_world_ready(self)
	EconomicLife.on_world_ready(self)
	CanonStorySystem.resume(self)


func enter_action(kind: String, payload: Dictionary = {}) -> void:
	if mode == "action" or mode == "roguelike":
		notify("你现在无法开始另一场行动。", "warn")
		return
	var day := WorldClock.day_index()
	if kind == "patrol" and int(GameState.stats_counters.get("patrol_day", -1)) == day:
		notify("今天的巡夜已经结束。教会不鼓励无休止地消耗自己。", "warn")
		return
	if kind == "mission":
		var qid := str(payload.get("quest", ""))
		if qid != "" and int(GameState.stats_counters.get("quest_action_%s_day" % qid, -1)) == day:
			notify("这条委托今天已经实地执行过了，明天再来。", "warn")
			return
	if kind == "spar":
		var cid0 := str(payload.get("companion", ""))
		if cid0 != "" and int(GameState.stats_counters.get("spar_%s_day" % cid0, -1)) == day:
			notify("今天已经和这位同伴切磋过了。", "warn")
			return
	action_return = {"mode": mode, "map_id": map_id, "region": region_id, "pos": player.position}
	_clear_zone()
	mode = "action"
	map_id = "action_" + kind
	zone_name = _action_title(kind)
	region_id = str(GameState.zone_region)
	map_w = 44
	map_h = 30
	var map := _make_action_map(kind)
	var tiles := _parse_fixed(map)
	chunks.setup_grid(tiles, map_w, map_h)
	var spawn := Vector2(22.5, 19.5) * TILE
	player.position = spawn
	_player_spawn = spawn
	_spawn_decor(map)
	_rebuild_safe_zones()
	GameState.enter_zone(map_id, zone_name, "action")
	_refresh_camera_limits()
	_update_lighting()
	if kind != "spar":
		sync_party()
	action_state = {
		"kind": kind, "title": _action_title(kind), "wave": 1, "max_wave": (1 if kind == "spar" else 3),
		"alive": 0, "kills": 0, "ritual": 0.0, "time": 125.0, "waiting": false,
		"center": Vector2(22.5, 15.5) * TILE, "payload": payload.duplicate(true),
		"objective": _action_objective(kind), "target": null, "result": "",
	}
	_spawn_action_wave()
	EventBus.action_started.emit(action_state.duplicate(true))
	notify("行动开始：%s。%s" % [str(action_state["title"]), str(action_state["objective"])], "combat")


func _action_title(kind: String) -> String:
	match kind:
		"ritual": return "晋升仪式·灰雾祭坛"
		"ascend": return "服食魔药·特性战场"
		"mission": return "委托行动"
		"patrol": return "教会巡夜"
		"spar": return "同伴切磋"
	return "非凡行动"


func _action_objective(kind: String) -> String:
	match kind:
		"ritual": return "站在祭坛中心维持仪式，击退三波干扰者"
		"ascend": return "在魔药幻境中撑过三波心魔"
		"mission": return "清剿目标区域的三波敌人"
		"patrol": return "巡视街区，击退两波异常"
		"spar": return "将切磋对手压至 15% 生命以下"
	return "完成任务目标"


func _make_action_map(kind: String) -> Dictionary:
	var w := 44
	var h := 30
	var cells: Array = []
	for y in range(h):
		var line: Array = []
		for x in range(w):
			if x == 0 or y == 0 or x == w - 1 or y == h - 1:
				line.append("#")
			elif x in [8, 35] and y in [7, 22]:
				line.append("#")
			else:
				line.append("B")
		cells.append(line)
	for y in range(12, 19):
		for x in range(19, 26):
			cells[y][x] = "B"
	for y in range(24, 28):
		for x in range(4, 9):
			if x in [4, 8] and y in [24, 27]:
				cells[y][x] = "#"
	var rows: Array = []
	for y in range(h):
		var line := ""
		for x in range(w):
			line += str(cells[y][x])
		rows.append(line)
	return {
		"id": "action_" + kind, "name": _action_title(kind), "width": w, "height": h,
		"rows": rows, "spawn": [6, 25], "interior": true, "no_scatter": true,
		"legend": {
			"B": {"kind": "floor", "solid": false},
			"#": {"kind": "wall", "solid": true},
			"A": {"kind": "altar", "solid": false},
		},
		"decor": _action_decor(),
	}


func _action_decor() -> Array:
	return [
		{"kind": "statue", "pos": [12.0, 8.0], "scale": 0.8},
		{"kind": "statue", "pos": [31.0, 8.0], "scale": 0.8},
		{"kind": "statue", "pos": [12.0, 21.0], "scale": 0.8},
		{"kind": "statue", "pos": [31.0, 21.0], "scale": 0.8},
		{"kind": "rubble", "pos": [18.0, 23.0], "scale": 0.7},
		{"kind": "rubble", "pos": [26.0, 23.0], "scale": 0.7},
		{"kind": "ritual_ring", "pos": [22.0, 15.0], "radius": 2.4},
		{"kind": "lamp", "pos": [9.0, 11.0], "scale": 0.8},
		{"kind": "lamp", "pos": [34.0, 11.0], "scale": 0.8},
		{"kind": "lamp", "pos": [9.0, 20.0], "scale": 0.8},
		{"kind": "lamp", "pos": [34.0, 20.0], "scale": 0.8},
	]


func _action_wave_pool(kind: String) -> Array:
	match kind:
		"ritual": return ["cultist", "mad_beyonder", "flesh_crawler", "ritual_guardian"]
		"ascend": return ["inner_demon", "dark_wraith", "inner_demon", "dark_wraith"]
		"mission": return ["thug", "docker_ghoul", "mad_beyonder", "cultist", "sequence5_hunter"]
		"patrol": return ["thug", "docker_ghoul", "mist_sprite", "secret_keeper"]
		"spar": return ["spar_partner"]
	return ["thug", "docker_ghoul"]


func _spawn_action_wave() -> void:
	if action_state.is_empty():
		return
	var kind := str(action_state.get("kind", "mission"))
	var wave := int(action_state.get("wave", 1))
	var max_wave := int(action_state.get("max_wave", 3))
	var pool := _action_wave_pool(kind)
	var center: Vector2 = action_state.get("center", Vector2(map_w, map_h) * 0.5 * TILE)
	var count := 1 if kind == "spar" else (2 + wave)
	var level_scale := clampf(0.78 + float(10 - GameState.sequence) * 0.055, 0.7, 1.25)
	if kind == "ascend":
		level_scale *= 0.9
	# 怪物在玩家视野边缘出现，既不会一出生就贴脸，也不至于让玩家满地图找人。
	var anchor: Vector2 = center if kind == "spar" else player.position
	for i in range(count):
		var tid := str(pool[i % pool.size()])
		if i == 0 and wave >= max_wave and kind != "spar":
			tid = str(pool[pool.size() - 1])
		# 以玩家为锚点的扇形阵位：横向拉开、纵向只做小幅错位，避免刷在屏幕外或被顶部 HUD 盖住。
		var offsets := [Vector2(185, -35), Vector2(235, 75), Vector2(150, 100),
			Vector2(-170, -30), Vector2(-215, 80), Vector2(-140, 110)]
		var off: Vector2 = offsets[i % offsets.size()]
		if kind == "spar":
			off = Vector2(230, 0)
		var pos := anchor + off
		if not is_walkable(pos):
			pos = anchor + Vector2(120.0 + 36.0 * i, 60.0)
		if not is_walkable(pos):
			pos = anchor + Vector2(-120.0, 40.0)
		if not is_walkable(pos):
			pos = anchor
		var e = _spawn_enemy(tid, pos, level_scale)
		if e != null:
			e.set_meta("action_spawn", true)
			action_state["alive"] = int(action_state.get("alive", 0)) + 1
			if kind == "spar":
				action_state["target"] = e
				var cid := str(action_state.get("payload", {}).get("companion", ""))
				if cid != "":
					var cdata := CompanionSystem.def(cid)
					if not cdata.is_empty():
						e.display_name = str(cdata.get("name", e.display_name))
						e.set_meta("companion_id", cid)
		if kind == "spar":
			break
	notify("第 %d / %d 波敌人出现。" % [wave, max_wave], "combat")


func _tick_action(delta: float) -> void:
	if action_state.is_empty():
		return
	action_state["time"] = maxf(0.0, float(action_state.get("time", 0.0)) - delta)
	if float(action_state["time"]) <= 0.0:
		_finish_action(false, "timeout")
		return
	var kind := str(action_state.get("kind", ""))
	if kind == "ritual":
		var center: Vector2 = action_state.get("center", Vector2.ZERO)
		if player.position.distance_to(center) <= 92.0:
			action_state["ritual"] = minf(100.0, float(action_state.get("ritual", 0.0)) + delta * 9.5)
			if int(action_state["ritual"]) % 10 == 0:
				spawn_effect("ritual", center, 58.0, Color(0.62, 0.5, 0.9, 0.5), 0.8)
	elif kind == "spar":
		var target = action_state.get("target")
		if target != null and is_instance_valid(target):
			if bool(target.is_dead):
				action_state["result"] = "你失手杀了切磋对手。"
				_finish_action(false, "spar_kill")
				return
			if float(target.hp) / maxf(float(target.hp_max), 1.0) <= 0.15:
				action_state["result"] = "对手认输。"
				_finish_action(true, "spar")
				return
	if int(action_state.get("alive", 0)) <= 0:
		if int(action_state.get("wave", 1)) >= int(action_state.get("max_wave", 3)):
			if kind == "ritual" and float(action_state.get("ritual", 0.0)) < 100.0:
				return
			if not bool(action_state.get("waiting", false)):
				action_state["waiting"] = true
				_finish_action(true, "clear")
			return
		if not bool(action_state.get("waiting", false)):
			action_state["waiting"] = true
			_action_wave_cd = 2.2
	if bool(action_state.get("waiting", false)) and int(action_state.get("wave", 1)) < int(action_state.get("max_wave", 3)):
		_action_wave_cd -= delta
		if _action_wave_cd <= 0.0:
			action_state["wave"] = int(action_state.get("wave", 1)) + 1
			action_state["waiting"] = false
			_spawn_action_wave()


func _finish_action(success: bool, reason: String) -> void:
	if _action_finishing or mode != "action" or action_state.is_empty():
		return
	_action_finishing = true
	var st: Dictionary = action_state.duplicate(true)
	var kind := str(st.get("kind", ""))
	var result := str(st.get("result", ""))
	var detail := ""
	if success:
		var money := 45 + int(st.get("wave", 1)) * 18
		var dust := 2 + int(st.get("wave", 1))
		GameState.money += money
		GameState.dust += dust
		GameState.gain_xp(30 + int(st.get("kills", 0)) * 8)
		detail = "获得 %d 便士、%d 灵性粉尘。" % [money, dust]
		match kind:
			"ritual":
				var r: Dictionary = Progression.perform_ritual()
				detail = str(r.get("message", detail))
				success = bool(r.get("ok", false))
			"ascend":
				var r2: Dictionary = Progression.advance()
				detail = str(r2.get("message", detail))
				success = bool(r2.get("ok", false))
				if success:
					player.sync_from_state()
					player.refresh_abilities()
			"mission":
				QuestSystem.on_action("mission")
				GameState.add_item("mat_cult_clue", 1)
				var qid := str(st.get("payload", {}).get("quest", ""))
				if qid != "":
					GameState.stats_counters["quest_action_%s_day" % qid] = WorldClock.day_index()
			"patrol":
				ChurchSystem.add_contribution(18)
				GameState.stats_counters["patrol_day"] = WorldClock.day_index()
				detail = "教会贡献 +18。" + detail
			"spar":
				var cid := str(st.get("payload", {}).get("companion", ""))
				if cid != "":
					CompanionSystem.add_affinity(cid, 10)
					GameState.stats_counters["spar_%s_day" % cid] = WorldClock.day_index()
					detail = "好感 +10。" + detail
		success = success
	else:
		GameState.change_sanity(-6.0)
		detail = "行动失败。理智 -6。"
	if result != "":
		detail = result + " " + detail
	notify(("行动完成：" if success else "行动失败：") + detail, "good" if success else "bad")
	EventBus.action_finished.emit(success, st)
	CanonStorySystem.on_action_finished(success, st, self)
	DepartmentSystem.on_action_finished(success, st)
	action_state = {}
	mode = "overworld"
	var rp := action_return
	action_return = {}
	if not rp.is_empty() and str(rp.get("mode", "")) == "fixed":
		enter_fixed(str(rp.get("map_id", "tingen")))
		if is_walkable(rp.get("pos", player.position)):
			player.position = rp.get("pos", player.position)
	elif not rp.is_empty():
		enter_overworld(str(rp.get("region", "loen")), rp.get("pos", Vector2.ZERO))
	else:
		enter_fixed("tingen")
	_action_finishing = false


func abort_action() -> void:
	if mode != "action":
		return
	_finish_action(false, "abort")


func enter_overworld(region: String, pos: Vector2 = Vector2(-1, -1)) -> void:
	var reg: Dictionary = GameData.region(region)
	if reg.is_empty():
		reg = GameData.region("loen")
	region_id = str(reg.get("id", "loen"))
	_clear_zone()
	_safe_zones.clear()
	mode = "overworld"
	map_id = ""
	zone_name = str(reg.get("name", region_id))
	gen = TerrainGen.new(GameState.world_seed)
	chunks.setup_overworld(gen, reg)
	poi_positions.clear()
	if pos.x < 0.0:
		pos = Vector2(8.0 * TILE, 8.0 * TILE)
	player.position = pos
	_player_spawn = pos
	GameState.enter_zone("overworld_%s" % region_id, zone_name, "overworld")
	GameState.zone_region = region_id
	_spawned_chunks.clear()
	chunks.update_around(player.position)
	_rebuild_safe_zones()
	_refresh_camera_limits()
	_update_lighting()
	needs_chunk_sweep = true
	sync_party()
	DetectiveSystem.on_world_ready(self)
	EconomicLife.on_world_ready(self)
	CanonStorySystem.resume(self)


func enter_roguelike(depth: int = -1) -> void:
	if mode != "roguelike":
		return_point = {"mode": mode, "map_id": map_id, "region": region_id, "pos": player.position}
		RogueBoon.clear()
	run_depth = maxi(1, depth if depth > 0 else run_depth)
	var rg := RoguelikeGen.new()
	run = rg.generate(GameState.run_seed + run_depth * 977 + int(GameState.playtime), run_depth)
	_clear_zone()
	mode = "roguelike"
	map_id = "roguelike_%d" % run_depth
	zone_name = str(run.get("theme", "遗迹")) + " · 第 %d 层" % run_depth
	region_id = "roguelike"
	map_w = int(run.get("w", 60))
	map_h = int(run.get("h", 44))
	chunks.setup_grid(run.get("tiles", PackedByteArray()), map_w, map_h)
	var spawn: Vector2 = run.get("spawn", Vector2(TILE * 2, TILE * 2))
	player.position = spawn
	_player_spawn = spawn
	poi_positions.clear()
	# 敌人
	var rg2 := RoguelikeGen.new()
	var pool: Array = rg2.enemy_pool(run_depth)
	for e in run.get("enemies", []):
		var epos: Vector2 = e.get("pos", Vector2.ZERO)
		if e.get("boss", false):
			var boss_id := rg2.boss_for_depth(run_depth)
			_spawn_enemy(boss_id, epos, 1.0 + 0.15 * float(run_depth - 1))
		else:
			var tid := str(pool[_rng.randi() % pool.size()])
			_spawn_enemy(tid, epos, 1.0 + 0.1 * float(run_depth - 1))
	# 宝箱
	for c in run.get("chests", []):
		_add_object("chest", "chest_%d" % _rng.randi(), "遗迹宝箱", c, {"table": "loot_roguelike"})
	# 出口
	_add_object("run_exit", "run_exit", "离开遗迹", run.get("exit", Vector2.ZERO), {})
	GameState.enter_zone(map_id, zone_name, "roguelike")
	_refresh_camera_limits()
	_update_lighting()
	notify("进入「%s」。%s" % [zone_name, str(run.get("modifier", {}).get("desc", ""))], "world")


func exit_roguelike(cleared: bool = false) -> void:
	if cleared:
		GameState.dust += 5 + run_depth * 3
		GameState.stats_counters["runs_cleared"] = int(GameState.stats_counters.get("runs_cleared", 0)) + 1
		notify("你清空了这一层，获得灵性粉尘。", "loot")
	run = {}
	run_depth = 1
	RogueBoon.clear()
	if not return_point.is_empty():
		var rp := return_point
		return_point = {}
		if str(rp.get("mode", "")) == "fixed":
			enter_fixed(str(rp.get("map_id", "tingen")))
			player.position = rp.get("pos", player.position)
		else:
			enter_overworld(str(rp.get("region", "loen")), rp.get("pos", Vector2.ZERO))
	else:
		enter_overworld("loen")


var _fx_alive: int = 0
var _building_nodes: Array = []
var _prop_nodes: Array = []


var _remotes: Dictionary = {}


func _on_net_switch_map(mid: String) -> void:
	call_deferred("_switch_coop_map_deferred", mid)


func _switch_coop_map_deferred(mid: String) -> void:
	if mode == "interior" or mid == "" or not GameData.fixed_maps.has(mid):
		return
	if str(GameState.active_zone) != mid:
		enter_fixed(mid)


func _update_remotes(delta: float) -> void:
	for pid in Net.players.keys():
		if int(pid) == multiplayer.get_unique_id() and Net.active:
			continue
		var info: Dictionary = Net.players[pid]
		if str(info.get("map", "")) != str(GameState.active_zone):
			if _remotes.has(pid) and is_instance_valid(_remotes[pid]):
				_remotes[pid].visible = false
			continue
		if not _remotes.has(pid) or not is_instance_valid(_remotes[pid]):
			var a := Actor.new()
			a.display_name = str(info.get("name", "旅人"))
			a.team = Actor.Team.NEUTRAL
			a.sprite_key = "player"
			a.sprite_height = 56.0
			a.configure(a.display_name, Actor.Team.NEUTRAL, 9999.0, 1.0, 0.0)
			add_child(a)
			a.refresh_sprite()
			var lb := Label.new()
			lb.text = "%s · %s" % [a.display_name, str(info.get("title", ""))]
			lb.add_theme_font_size_override("font_size", 11)
			lb.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0))
			lb.position = Vector2(-40, -76)
			lb.custom_minimum_size = Vector2(80, 0)
			lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			a.add_child(lb)
			a.set_meta("label", lb)
			_remotes[pid] = a
		var node = _remotes[pid]
		node.visible = true
		var pos: Array = info.get("pos", [node.position.x, node.position.y])
		var target := Vector2(float(pos[0]), float(pos[1]))
		node.position = node.position.lerp(target, clampf(delta * 10.0, 0.0, 1.0))
		var fac: Array = info.get("facing", [0, 1])
		node.facing = Vector2(float(fac[0]), float(fac[1]))
		var lb2 = node.get_meta("label", null)
		if lb2:
			lb2.text = "%s · %s" % [str(info.get("name", "")), str(info.get("title", ""))]
	for pid in _remotes.keys():
		if not Net.players.has(pid):
			if is_instance_valid(_remotes[pid]):
				_remotes[pid].queue_free()
			_remotes.erase(pid)


func _clear_zone() -> void:
	dismount_carriage(true)
	end_seated_meal(false)
	_interior_tables.clear()
	current_home_prop_id = ""
	home_preview = false
	for a in actors.duplicate():
		if a == player:
			continue
		_remove_actor(a)
	actors = [player] if is_instance_valid(player) else []
	enemies.clear()
	npcs.clear()
	for o in objects.duplicate():
		if is_instance_valid(o):
			o.queue_free()
	objects.clear()
	for b in _building_nodes:
		if is_instance_valid(b):
			b.queue_free()
	_building_nodes.clear()
	for pr in _prop_nodes:
		if is_instance_valid(pr):
			pr.queue_free()
	_prop_nodes.clear()
	for pid in _remotes.keys():
		if is_instance_valid(_remotes[pid]):
			_remotes[pid].queue_free()
	_remotes.clear()
	_spawned_chunks.clear()
	_safe_zones.clear()
	_building_doors.clear()
	if _door_overlay != null and is_instance_valid(_door_overlay):
		_door_overlay.queue_free()
	_door_overlay = null
	if _waypoint_node != null and is_instance_valid(_waypoint_node):
		_waypoint_node.queue_free()
	_waypoint_node = null
	chunks.overrides.clear()


func _parse_fixed(map: Dictionary) -> PackedByteArray:
	var w := int(map.get("width", 0))
	var h := int(map.get("height", 0))
	var tiles := PackedByteArray()
	tiles.resize(w * h)
	var legend: Dictionary = map.get("legend", {})
	var rows: Array = map.get("rows", [])
	for y in range(h):
		var row := str(rows[y]) if y < rows.size() else ""
		for x in range(w):
			var ch := row[x] if x < row.length() else "."
			var info: Dictionary = legend.get(ch, {"kind": "grass"})
			tiles[y * w + x] = int(TerrainGen.KIND_TO_TILE.get(str(info.get("kind", "grass")), 0))
	return tiles


func _refresh_camera_limits() -> void:
	if map_w > 0 and map_h > 0:
		camera.limit_left = 0
		camera.limit_top = 0
		camera.limit_right = map_w * TILE
		camera.limit_bottom = map_h * TILE
	else:
		camera.limit_left = -10000000
		camera.limit_top = -10000000
		camera.limit_right = 10000000
		camera.limit_bottom = 10000000


# ------------------------------------------------------------------ 实体

func add_actor(a) -> void:
	if a == null:
		return
	if a not in actors:
		actors.append(a)
	a.world = self
	if a.get_parent() == null:
		add_child(a)
	if a is Enemy and a not in enemies:
		enemies.append(a)
		a.died.connect(_on_enemy_died)


func _remove_actor(a) -> void:
	actors.erase(a)
	enemies.erase(a)
	npcs.erase(a)
	if is_instance_valid(a):
		a.queue_free()


func _rebuild_safe_zones() -> void:
	_safe_zones.clear()
	for poi in (GameData.fixed_maps.get(map_id, {}) as Dictionary).get("pois", []):
		var kind := str((poi as Dictionary).get("kind", ""))
		var radius := 0.0
		match kind:
			"church", "deity": radius = 8.5 * TILE
			"tavern", "shop", "bank", "stock", "auction", "service", "station": radius = 4.0 * TILE
			_: continue
		var p: Array = (poi as Dictionary).get("pos", [0, 0])
		_safe_zones.append({"pos": Vector2((float(p[0]) + 0.5) * TILE, (float(p[1]) + 0.5) * TILE),
			"radius": radius, "name": str((poi as Dictionary).get("name", "安全区"))})
	if _player_spawn != Vector2.ZERO:
		_safe_zones.append({"pos": _player_spawn, "radius": 4.0 * TILE, "name": "出生庇护"})


func is_safe_position(pos: Vector2) -> bool:
	return nearest_safe_center(pos, -1.0) != Vector2.INF


func nearest_safe_center(pos: Vector2, max_dist: float = 0.0) -> Vector2:
	var best := Vector2.INF
	var bd := 1.0e20
	for z in _safe_zones:
		var d: float = pos.distance_to(z["pos"])
		if d <= float(z["radius"]) and d < bd:
			bd = d
			best = z["pos"]
	if max_dist >= 0.0 and bd > max_dist:
		return Vector2.INF
	return best


func _safe_zone_name(pos: Vector2) -> String:
	for z in _safe_zones:
		if pos.distance_to(z["pos"]) <= float(z["radius"]):
			return str(z["name"])
	return ""


const ZOOM_PRESETS := [1.25, 1.6, 2.0, 2.4]


func cycle_zoom() -> void:
	var idx := 0
	for i in range(ZOOM_PRESETS.size()):
		if zoom_level < float(ZOOM_PRESETS[i]) - 0.05:
			idx = i
			break
		idx = (i + 1) % ZOOM_PRESETS.size()
	set_zoom(float(ZOOM_PRESETS[idx]))


func set_zoom(value: float, silent: bool = false) -> void:
	zoom_level = clampf(value, 1.1, 2.65)
	GameState.flags["zoom"] = zoom_level
	if camera:
		camera.zoom = Vector2(zoom_level, zoom_level)
	if not silent:
		EventBus.notify("镜头缩放：%.0f%%" % (zoom_level * 100.0), "info")


func zoom_by(delta: float) -> void:
	set_zoom(zoom_level + delta)


func _tick_aggregation() -> void:
	if mode not in ["overworld", "roguelike"] or not domain.is_empty():
		return
	if str(GameState.flags.get("wild_threat", "standard")) == "peaceful":
		return
	if is_safe_position(player.position) or CharacteristicSystem.pressure() < 12:
		return
	if enemies.size() >= 34 or randf() > 0.75:
		return
	var tid := CharacteristicSystem.aggregate_spawn(region_id)
	if tid == "":
		return
	var dir := Vector2.RIGHT.rotated(randf() * TAU)
	var pos := player.position + dir * randf_range(360.0, 520.0)
	if not is_walkable(pos):
		pos = player.position + dir * 220.0
	var e = _spawn_enemy(tid, pos, 1.0)
	if e:
		e.make_elite("狂暴")
		notify("非凡特性聚合：一名同途径的非凡者循着气味找上了你。", "warn")


func _spawn_enemy(template_id: String, pos: Vector2, scale: float = 1.0, force: bool = false):
	if enemies.size() > 48:
		return null
	if not force and is_safe_position(pos):
		return null
	var tpl: Dictionary = GameData.enemy(template_id)
	if not bool(tpl.get("boss", false)) and not CharacteristicSystem.can_spawn(template_id):
		var replacement := CharacteristicSystem.substitute(template_id, region_id)
		if replacement == "":
			return null
		template_id = replacement
	var e := Enemy.new()
	e.position = pos
	add_child(e)
	e.setup_from_template(template_id, scale)
	e.home = pos
	if not e.is_boss:
		var h := absi(int(pos.x) * 31 + int(pos.y) * 17 + int(GameState.world_seed))
		if h % 100 < 14:
			var affixes := ["迅捷", "坚韧", "嗜血", "狂暴"]
			e.make_elite(affixes[h % affixes.size()])
	add_actor(e)
	return e


func _spawn_npc(npc_id: String) -> void:
	var d: Dictionary = GameData.npc(npc_id)
	if d.is_empty():
		return
	var n := NPCActor.new()
	n.position = _npc_home_position(d)
	add_child(n)
	n.setup_from_data(d)
	n.home_pos = n.position
	add_actor(n)
	npcs.append(n)


func _spawn_civilians(map: Dictionary) -> void:
	var mid := str(map.get("id", ""))
	if bool(map.get("interior", false)) or mid in ["dream_arena", "rift_arena", "god_realm"]:
		return
	var w := int(map.get("width", 0))
	var h := int(map.get("height", 0))
	var rows: Array = map.get("rows", [])
	var legend: Dictionary = map.get("legend", {})
	if w <= 0 or h <= 0:
		return
	var walkable: Array = []
	for y in range(1, h - 1):
		var row := str(rows[y]) if y < rows.size() else ""
		for x in range(1, w - 1):
			var ch := row[x] if x < row.length() else "."
			var info: Dictionary = legend.get(ch, {})
			if not bool(info.get("solid", false)):
				walkable.append(Vector2i(x, y))
	if walkable.is_empty():
		return
	var count: int = clampi(int(w * h / 360), 18, 40)
	var used := {}
	for i in range(count):
		var pick: Vector2i = walkable[_rng.randi() % walkable.size()]
		var key := "%d_%d" % [pick.x, pick.y]
		if used.has(key):
			continue
		used[key] = true
		var c := CivilianActor.new()
		c.position = Vector2((float(pick.x) + 0.5) * TILE, (float(pick.y) + 0.5) * TILE)
		if c.position.distance_to(_player_spawn) < 90.0:
			continue
		add_child(c)
		c.setup_civilian(str(map.get("region", "loen")), absi(hash(mid + str(i))))
		c.home_pos = c.position
		c.start_wander(c.position)
		add_actor(c)
		npcs.append(c)


func _npc_home_position(d: Dictionary) -> Vector2:
	var schedule: Array = d.get("schedule", [])
	var place := ""
	for s in schedule:
		if int(s.get("start", 0)) <= 9 and int(s.get("end", 24)) > 9:
			place = str(s.get("place", ""))
			break
	if place != "" and poi_positions.has(place):
		return poi_positions[place] + Vector2(_rng.randf_range(-30, 30), _rng.randf_range(-20, 24))
	if not poi_positions.is_empty():
		var keys := poi_positions.keys()
		return poi_positions[keys[_rng.randi() % keys.size()]] + Vector2(_rng.randf_range(-40, 40), 20)
	return _player_spawn + Vector2(_rng.randf_range(-80, 80), _rng.randf_range(-80, 80))


func _add_object(kind: String, id: String, nm: String, pos: Vector2, data: Dictionary = {}) -> WorldObject:
	var o := WorldObject.new()
	o.position = pos
	add_child(o)
	o.setup(kind, id, nm, pos, data)
	objects.append(o)
	return o


func _on_chunk_loaded(coord: Vector2i) -> void:
	if mode != "overworld" or gen == null:
		return
	var key := "%d,%d" % [coord.x, coord.y]
	if _spawned_chunks.has(key):
		return
	_spawned_chunks[key] = true
	var region: Dictionary = GameData.region(region_id)
	# 敌人：密度由玩家选择（和平/稀疏/标准/猎潮），并控制夜间峰值
	var wild_mode := str(GameState.flags.get("wild_threat", "standard"))
	if wild_mode != "peaceful":
		_spawn_wild_chunk_enemies(coord, wild_mode)
	# 资源点
	_spawn_chunk_loot_and_rifts(coord, region)


func _spawn_wild_chunk_enemies(coord: Vector2i, wild_mode: String) -> void:
	if wild_mode == "peaceful":
		return
	var night := WorldClock.is_night()
	var cap := 16
	var spawn_chance := 0.72
	match wild_mode:
		"low":
			cap = 9 if not night else 12
			spawn_chance = 0.50
		"standard":
			cap = 15 if not night else 21
			spawn_chance = 0.72
		"rich":
			cap = 24 if not night else 30
			spawn_chance = 0.92
	if _wild_enemy_count() >= cap or _rng.randf() > spawn_chance:
		return
	var region: Dictionary = GameData.region(region_id)
	for tid in gen.chunk_spawn_table(coord, region):
		if _wild_enemy_count() >= cap:
			break
		var cx := coord.x * ChunkManager.CHUNK + _rng.randi_range(2, ChunkManager.CHUNK - 2)
		var cy := coord.y * ChunkManager.CHUNK + _rng.randi_range(2, ChunkManager.CHUNK - 2)
		var center := Vector2((cx + 0.5) * TILE, (cy + 0.5) * TILE)
		var pack := 1
		var roll := _rng.randf()
		if roll < 0.34:
			pack = 2
		if night and roll > 0.78:
			pack = 3
		for i in range(pack):
			var offset := Vector2.ZERO if i == 0 else Vector2(_rng.randf_range(-70, 70), _rng.randf_range(-46, 46))
			var pos: Vector2 = center + offset
			if not chunks.is_walkable_world(pos) or pos.distance_to(player.position) <= 380.0 or is_safe_position(pos):
				continue
			var e = _spawn_enemy(tid, pos)
			if e != null and night and _rng.randf() < 0.18:
				e.make_elite("迅捷" if _rng.randf() < 0.5 else "嗜血")


func _spawn_chunk_loot_and_rifts(coord: Vector2i, region: Dictionary) -> void:
	if _rng.randf() < 0.55:
		for i in range(_rng.randi_range(1, 2)):
			var tx := coord.x * ChunkManager.CHUNK + _rng.randi_range(1, ChunkManager.CHUNK - 2)
			var ty := coord.y * ChunkManager.CHUNK + _rng.randi_range(1, ChunkManager.CHUNK - 2)
			var p := Vector2((tx + 0.5) * TILE, (ty + 0.5) * TILE)
			if chunks.is_walkable_world(p):
				_add_object("resource", "res_%d_%d_%d" % [tx, ty, i], "可采集物", p,
					{"region": region_id})
	# 区域内的隐秘入口
	if _rng.randf() < 0.16:
		var px := coord.x * ChunkManager.CHUNK + 8
		var py := coord.y * ChunkManager.CHUNK + 8
		var pp := Vector2((px + 0.5) * TILE, (py + 0.5) * TILE)
		if chunks.is_walkable_world(pp):
			_add_object("portal", "rogue_%d_%d" % [coord.x, coord.y], "灵界裂隙", pp, {"depth": 1})


func _wild_enemy_count() -> int:
	var n := 0
	for e in enemies:
		if is_instance_valid(e) and not e.is_dead and not e.is_boss:
			n += 1
	return n


func _on_chunk_unloaded(coord: Vector2i) -> void:
	pass


# ------------------------------------------------------------------ 主循环

func _process(delta: float) -> void:
	if paused or not is_instance_valid(player):
		return
	_update_carriage_rig(delta)
	# 镜头前瞻：朝移动方向略微前移，看得见前面的路；静止时回正
	if camera and mode != "interior":
		var lead := Vector2.ZERO
		var v: Vector2 = player.get("_vel") if player.get("_vel") != null else Vector2.ZERO
		if v.length() > 20.0:
			lead = v.normalized() * 34.0
		camera.offset = camera.offset.lerp(lead, clampf(delta * 7.0, 0.0, 1.0))
	# 世界内物理/移动/战斗速度保持原速；世界时钟由 WorldClock 独立推进，不乘时钟流速
	var dt: float = delta * clampf(time_scale, 0.99, 1.01)
	if mode == "vehicle":
		TransitSystem.tick_ride(delta, self)
	if mode == "action":
		_tick_action(dt)
	if not domain.is_empty() and not is_ui_blocking():
		_tick_domain(delta)
	_domain_break_cd = maxf(0.0, _domain_break_cd - delta)
	if not domain.is_empty() and not bool(domain.get("cleared", false)):
		_domain_fx_cd -= delta
		if _domain_fx_cd <= 0.0:
			_domain_fx_cd = 0.55
			var col: Color = Color(0.72, 0.52, 0.98, 0.42)
			var rr := randf_range(70.0, 150.0)
			spawn_effect("domain", player.position + Vector2(randf_range(-220, 220), randf_range(-150, 90)), rr, col, randf_range(2.0, 3.2))
	_aggregation_timer -= delta
	if _aggregation_timer <= 0.0:
		_aggregation_timer = 40.0
		_tick_aggregation()
	_maintain_timer -= delta
	if _maintain_timer <= 0.0:
		_maintain_timer = 2.0
		_maintain_fixed_spawns()
	_cleanup_timer -= delta
	if _cleanup_timer <= 0.0:
		_cleanup_timer = 5.0
		_cleanup_distant_enemies()
	if _hitstop_time > 0.0:
		_hitstop_time = maxf(0.0, _hitstop_time - delta)
		dt *= 0.12
	if _shake_time > 0.0:
		_shake_time = maxf(0.0, _shake_time - delta)
		var k := _shake_strength * (_shake_time / maxf(0.05, _shake_time + 0.05))
		camera.offset = Vector2(randf_range(-k, k), randf_range(-k, k))
	elif camera.offset != Vector2.ZERO:
		camera.offset = camera.offset.lerp(Vector2.ZERO, minf(1.0, delta * 18.0))
	if not is_ui_blocking():
		player.handle_input(dt)
	var in_safe := is_safe_position(player.position)
	if in_safe and not player.is_dead:
		if not _was_in_safe:
			notify("安全区：%s。这里不会有怪物主动袭击。" % _safe_zone_name(player.position), "good")
		_was_in_safe = true
		_safe_tick += delta
		if _safe_tick >= 1.0:
			_safe_tick = 0.0
			player.heal(player.hp_max * 0.02)
			GameState.change_sanity(0.6)
	else:
		_was_in_safe = false
		_safe_tick = 0.0
	for a in actors:
		if is_instance_valid(a):
			a.tick(dt)
	# AI
	for e in enemies.duplicate():
		if not is_instance_valid(e) or e.is_dead or is_ui_blocking():
			continue
		# 分层 AI：近处全帧战斗，远处降频巡逻；远处不会每帧做全场分离检测。
		var far: bool = e.position.distance_squared_to(player.position) > 1100.0 * 1100.0
		e._ai_accum += dt
		if far and not e.is_boss and e._ai_accum < 0.18:
			continue
		var ai_dt: float = e._ai_accum
		e._ai_accum = 0.0
		e.ai_update(ai_dt, player)
	if mode != "roguelike":
		var hour := WorldClock.hour()
		for n in npcs:
			if is_instance_valid(n) and (n.position.distance_squared_to(player.position) < 950.0 * 950.0 or int(Time.get_ticks_msec() / 200) % 2 == 0):
				n.ai_update(dt, hour, poi_positions)
	# 召唤物/分身的简易 AI
	for a in actors:
		if a == player or a is Enemy or a is NPCActor or not is_instance_valid(a):
			continue
		if a.has_meta("companion"):
			a.ai_update(dt, player)
		elif a.team == player.team and a.has_meta("summon"):
			_summon_ai(a, dt)
	# 玩家状态同步
	Net.refresh_timer(delta)
	DetectiveSystem.tick_world(self, delta)
	EconomicLife.tick_world(self, delta)
	CanonStorySystem.tick_world(self, delta)
	SovereignCheats.combat_pulse(self, delta)
	if _atlas_mysteries != null:
		_atlas_mysteries.tick(self, delta)
	_update_remotes(dt)
	_sync_timer += delta
	if _sync_timer >= 0.5:
		_sync_timer = 0.0
		player.sync_to_state()
		GameState.playtime += 0.5
	if needs_chunk_sweep:
		if chunks.mode == "overworld":
			chunks.update_around(player.position)
			needs_chunk_sweep = false
	# 清理死亡实体
	for e in enemies.duplicate():
		if is_instance_valid(e) and e.is_dead:
			enemies.erase(e)
	_update_lighting()
	if run.get("modifier", {}).get("madness", 0.0) and mode == "roguelike":
		GameState.add_madness(0.02 * delta)


func _summon_ai(a, delta: float) -> void:
	var nearest = null
	var best := 99999.0
	for e in enemies:
		if e.is_dead:
			continue
		var d: float = a.position.distance_to(e.position)
		if d < best:
			best = d
			nearest = e
	if nearest and best < 240.0:
		if best > 40.0:
			a.move_by((nearest.position - a.position).normalized() * 110.0 * delta)
		else:
			var res := Combat.calc_damage(a, nearest, 1.0, "physical")
			nearest.take_damage(res["amount"], "physical", a)


func _on_minute_ticked(total: int) -> void:
	if not is_instance_valid(player):
		return
	WorldSim.tick_minute(total)
	var hour := WorldClock.hour()
	if hour != _hour_seen:
		_hour_seen = hour
		QuestSystem.on_hour(hour)
		if hour == 6:
			GameState.stats_counters["days_survived"] = int(GameState.stats_counters.get("days_survived", 0)) + 1
	# 世界事件的提示
	var ev := WorldSim.consume_pending_notice()
	if ev != "":
		notify(ev, "world")


func _update_lighting() -> void:
	if not is_instance_valid(canvas_mod):
		return
	if mode == "vehicle":
		canvas_mod.color = Color(1.0, 0.96, 0.9)
		return
	if mode == "interior":
		canvas_mod.color = Color(1.0, 0.98, 0.94)
		return
	if not domain.is_empty():
		var tint: Array = domain.get("tint", [0.62, 0.5, 0.86])
		canvas_mod.color = Color(float(tint[0]), float(tint[1]), float(tint[2]))
		return
	var hour := WorldClock.hour()
	var minute := WorldClock.minute()
	var t := float(hour) + float(minute) / 60.0
	var c := Color(1, 1, 1)
	if t < 5.0 or t >= 22.0:
		c = Color(0.30, 0.34, 0.5)
	elif t < 7.0:
		c = Color(0.30, 0.34, 0.5).lerp(Color(1, 0.92, 0.85), (t - 5.0) / 2.0)
	elif t < 9.0:
		c = Color(1, 0.92, 0.85).lerp(Color(1, 1, 1), (t - 7.0) / 2.0)
	elif t >= 18.0 and t < 20.0:
		c = Color(1, 1, 1).lerp(Color(1, 0.8, 0.62), (t - 18.0) / 2.0)
	elif t >= 20.0:
		c = Color(1, 0.8, 0.62).lerp(Color(0.30, 0.34, 0.5), (t - 20.0) / 2.0)
	var weather := WorldClock.weather
	match weather:
		"大雾": c = c.darkened(0.18)
		"暴雨", "雷雨": c = c.darkened(0.22)
		"小雪", "暴雪": c = c.lerp(Color(0.85, 0.88, 0.95), 0.2)
	canvas_mod.color = c
	if is_instance_valid(player_light):
		var night := 1.0 if (t < 6.5 or t >= 19.5) else 0.0
		player_light.energy = lerp(0.45, 1.5, night)
		player_light.visible = true


# ------------------------------------------------------------------ 移动与碰撞

func is_walkable(pos: Vector2) -> bool:
	return _can_stand(pos, PLAYER_RADIUS)


func _can_stand(pos: Vector2, radius: float) -> bool:
	for oy in [-radius, 0.0, radius]:
		for ox in [-radius, 0.0, radius]:
			var p := pos + Vector2(ox, oy)
			if chunks.is_solid_tile(int(floor(p.x / TILE)), int(floor(p.y / TILE))):
				return false
	return true


func try_move_actor(actor, delta: Vector2) -> void:
	var r := PLAYER_RADIUS if actor == player else 8.0
	var nx: float = actor.position.x + delta.x
	if _can_stand(Vector2(nx, actor.position.y), r):
		actor.position.x = nx
	var ny: float = actor.position.y + delta.y
	if _can_stand(Vector2(actor.position.x, ny), r):
		actor.position.y = ny
	if actor == player:
		GameState.player_pos = actor.position


func move_actor_to(actor, pos: Vector2) -> void:
	if _can_stand(pos, 8.0):
		actor.position = pos
		if actor == player:
			GameState.player_pos = pos
	else:
		# 找最近的可站立点
		for i in range(8):
			var ang := TAU * float(i) / 8.0
			var p: Vector2 = pos + Vector2(cos(ang), sin(ang)) * 24.0
			if _can_stand(p, 8.0):
				actor.position = p
				return


func screen_to_world(pos: Vector2) -> Vector2:
	return pos


func is_ui_blocking() -> bool:
	if hud != null and hud.has_method("is_blocking"):
		return bool(hud.is_blocking())
	return false


# ------------------------------------------------------------------ 战斗胶水（供 AbilityEngine 调用）

func actors_in_radius(pos: Vector2, radius_px: float) -> Array:
	var out: Array = []
	for a in actors:
		if not is_instance_valid(a) or a.is_dead:
			continue
		if a.position.distance_to(pos) <= radius_px:
			out.append(a)
	return out


func shake(strength: float, duration: float = 0.22) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_time = maxf(_shake_time, duration)


func hitstop(duration: float) -> void:
	_hitstop_time = maxf(_hitstop_time, duration)


func spawn_effect(kind: String, pos: Vector2, radius: float, color: Color, duration: float = 0.5,
		origin: Vector2 = Vector2.INF) -> void:
	# 手机端限制同屏程序化特效数，避免大范围技能连发时粒子对象堆积造成卡顿。
	if _fx_alive >= (40 if bool(GameState.flags.get("fx_low", false)) else 96) and kind not in ["crit", "ritual", "domain"]:
		return
	var fx := FX.new()
	_fx_alive += 1
	_spawn_particle_burst(kind, pos, radius, color)
	fx.tree_exited.connect(func(): _fx_alive = maxi(0, _fx_alive - 1))
	add_child(fx)
	fx.setup(kind, pos, radius, color, duration, origin)


## ATLAS 粒子爆发层：暴击/仪式/治疗/锚点等关键时刻的 CPUParticles2D（精简档减半）。
func _spawn_particle_burst(kind: String, pos: Vector2, radius: float, color: Color) -> void:
	if kind not in ["crit", "ritual", "heal", "revive", "anchor", "intuition", "echo_pulse", "summon", "domain"]:
		return
	var low: bool = bool(GameState.flags.get("fx_low", false))
	var p := CPUParticles2D.new()
	p.position = pos
	p.z_index = 61
	p.amount = 10 if low else 24
	p.lifetime = 0.85
	p.one_shot = true
	p.explosiveness = 0.92
	p.direction = Vector2(0, -1)
	p.spread = 180.0
	p.initial_velocity_min = radius * 0.7
	p.initial_velocity_max = radius * 1.7
	p.gravity = Vector2(0, 130.0) if kind in ["crit", "domain"] else Vector2(0, -46.0)
	p.damping_min = 40.0
	p.damping_max = 90.0
	p.scale_amount_min = 1.6
	p.scale_amount_max = 3.4
	p.color = Color(color.r, color.g, color.b, 0.9)
	add_child(p)
	p.emitting = true
	var tw := create_tween()
	tw.tween_interval(1.1)
	tw.tween_callback(p.queue_free)

## 技能释放特效：以技能图标为中心做一次放大淡出，配合程序化圆环。
func spawn_ability_fx(icon_key: String, pos: Vector2, color: Color, kind: String = "") -> void:
	_spawn_kind_shape(kind, pos, color)
	if icon_key == "":
		return
	var tex: Texture2D = Art._tex("res://assets/art/icons/abilities/%s.png" % icon_key)
	if tex == null:
		return
	var s := Sprite2D.new()
	s.texture = tex
	s.position = pos + Vector2(0, -10)
	s.modulate = Color(color.r, color.g, color.b, 0.78)
	s.scale = Vector2(0.18, 0.18)
	s.z_index = 6
	add_child(s)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(s, "scale", Vector2(0.46, 0.46), 0.40).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "position:y", pos.y - 34.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "modulate:a", 0.0, 0.30).set_delay(0.16)
	tw.chain().tween_callback(s.queue_free)
	spawn_effect("ability", pos, 28.0, color, 0.40)


func _spawn_kind_shape(kind: String, pos: Vector2, color: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	var r := 34.0
	match kind:
		"damage", "drain", "curse":
			for i in range(3):
				var y := -18.0 + i * 18.0
				pts.append(Vector2(-r, y - 10))
				pts.append(Vector2(r, y + 10))
		"mind", "dream":
			for i in range(28):
				var t := float(i) / 27.0
				var ang := t * TAU * 1.7
				pts.append(Vector2(cos(ang), sin(ang)) * (4.0 + t * r))
		"summon", "summon_minion", "puppeteer":
			for i in range(6):
				var ang := -PI / 2.0 + float(i) * TAU * 2.0 / 5.0
				pts.append(Vector2(cos(ang), sin(ang)) * r)
			pts.append(pts[0])
		"teleport":
			for i in range(20):
				pts.append(Vector2(cos(float(i) / 19.0 * TAU), sin(float(i) / 19.0 * TAU)) * r * 0.6)
			pts.append(Vector2(0, 0))
			pts.append(Vector2(r, 0))
		"shield", "aura":
			for i in range(7):
				var ang := -PI / 2.0 + float(i) * TAU / 6.0
				pts.append(Vector2(cos(ang), sin(ang)) * r * 0.8)
		"control":
			for i in range(4):
				var ang := float(i) * TAU / 4.0
				var c := Vector2(cos(ang), sin(ang)) * r * 0.7
				pts.append(c + Vector2(-8, -8))
				pts.append(c + Vector2(8, 8))
		"steal":
			for i in range(3):
				var ox := -22.0 + i * 22.0
				pts.append(Vector2(ox, -12))
				pts.append(Vector2(ox + 8, 0))
				pts.append(Vector2(ox, 12))
				pts.append(Vector2(ox - 8, 0))
				pts.append(Vector2(ox, -12))
		"heal", "revive":
			pts.append(Vector2(-20, 0)); pts.append(Vector2(20, 0))
			pts.append(Vector2(0, 0)); pts.append(Vector2(0, -22))
			pts.append(Vector2(0, 22))
		"stealth":
			for i in range(16):
				var a := float(i) / 16.0 * TAU
				pts.append(Vector2(cos(a) * r * (0.35 + 0.5 * fmod(float(i), 3.0) / 2.0), sin(a) * r * 0.55))
		"transform":
			for i in range(28):
				var t := float(i) / 27.0
				pts.append(Vector2(sin(t * TAU * 1.5) * r * 0.75, -r * 0.8 + t * r * 1.6))
		"terrain":
			for i in range(9):
				pts.append(Vector2(-r + float(i) * r * 0.25, sin(float(i) * 1.2) * 10.0))
		"movement":
			for i in range(4):
				var ox := -r + float(i) * 20.0
				pts.append(Vector2(ox, -8)); pts.append(Vector2(ox + 8, 0)); pts.append(Vector2(ox, 8))
		"mark":
			for i in range(8):
				var a2 := float(i) / 8.0 * TAU
				var rr := r * (0.9 if i % 2 == 0 else 0.35)
				pts.append(Vector2(cos(a2), sin(a2)) * rr)
			pts.append(pts[0])
		"luck":
			for i in range(10):
				var a3 := float(i) / 10.0 * TAU
				var rr2 := r * (0.85 if i % 2 == 0 else 0.3)
				pts.append(Vector2(cos(a3), sin(a3)) * rr2)
			pts.append(pts[0])
		"dispel", "resource", "craft", "ritual", "divination", "buff", "debuff":
			for i in range(40):
				var t2 := float(i) / 39.0
				var a4 := t2 * TAU
				var rad := r * (0.35 + 0.55 * t2)
				pts.append(Vector2(cos(a4), sin(a4)) * rad)
		_:
			for i in range(24):
				pts.append(Vector2(cos(float(i) / 24.0 * TAU), sin(float(i) / 24.0 * TAU)) * r * 0.75)
	if pts.size() < 2:
		return
	var line := Line2D.new()
	line.points = pts
	line.width = 2.6
	line.default_color = Color(color.r, color.g, color.b, 0.85)
	line.position = pos + Vector2(0, -6)
	line.z_index = 5
	line.antialiased = true
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	add_child(line)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(line, "scale", Vector2(1.35, 1.35), 0.42)
	tw.tween_property(line, "modulate:a", 0.0, 0.42)
	tw.chain().tween_callback(line.queue_free)


func _spawn_buildings(map: Dictionary) -> void:
	for b in map.get("buildings", []):
		var key := str(b.get("kind", ""))
		var tex: Texture2D = Art.building_texture(key)
		if tex == null:
			print("[bld] missing ", key)
			continue
		var p: Array = b.get("pos", [0, 0])
		var s := Sprite2D.new()
		s.texture = tex
		var target_w := float(b.get("width", 150.0))
		var k := target_w / maxf(1.0, float(tex.get_width()))
		s.scale = Vector2(k, k)
		s.position = Vector2((float(p[0]) + 0.5) * TILE, (float(p[1]) + 0.5) * TILE)
		s.position.y -= tex.get_height() * k * 0.42
		s.z_index = 1
		var base_tint: Array = b.get("tint", map.get("style_tint", [0.95, 0.95, 0.98]))
		if base_tint.size() >= 3:
			s.modulate = Color(float(base_tint[0]), float(base_tint[1]), float(base_tint[2]), 0.98)
		_spawn_building_shadow(s.position + Vector2(0, tex.get_height() * k * 0.39), target_w * 0.9)
		if key in ["church", "shop", "tavern", "bookshop", "apothecary", "theatre", "police", "intis_ivory",
				"fortress_sun", "port_colonial", "cult_blood", "steam_brass", "death_obsidian", "lighthouse"]:
			var lbl := Label.new()
			lbl.text = str(b.get("label", {"church":"教堂","shop":"商铺","tavern":"酒馆","bookshop":"书店",
				"apothecary":"药剂","theatre":"剧院","police":"警署","lighthouse":"灯塔"}.get(key, "")))
			if lbl.text != "":
				lbl.add_theme_font_size_override("font_size", 11)
				lbl.add_theme_color_override("font_color", Color(0.95, 0.88, 0.68, 0.92))
				lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.06, 0.9))
				lbl.add_theme_constant_override("outline_size", 3)
				lbl.position = Vector2(-24.0, tex.get_height() * k * 0.40)
				s.add_child(lbl)
		add_child(s)
		_building_nodes.append(s)
		_register_building_door(key, p, b, s, target_w, tex.get_height() * k)
	_spawn_props(map)
	if _building_doors.size() > 0 and not bool(map.get("interior", false)):
		_door_overlay = load("res://scripts/world/door_overlay.gd").new()
		_door_overlay.world_ref = self
		_door_overlay.z_index = 0
		add_child(_door_overlay)


const PROP_HINTS := {
	"church": ["lamp", "bush", "statue", "atlas_candle_altar", "atlas_gargoyle"],
	"tavern": ["barrel", "bench", "sign", "atlas_cauldron"],
	"shop": ["sign", "crate", "lamp", "atlas_pocket_watch"],
	"manor": ["fence", "fountain", "bush"],
	"tenement": ["crate", "barrel", "bench"],
	"police": ["lamp", "fence"],
	"cemetery": ["statue", "fence", "rubble", "atlas_gravestone", "atlas_coffin"],
	"warehouse": ["crate", "cart", "rubble"],
	"factory": ["barrel", "rubble", "cart", "atlas_steam_valve"],
	"bookshop": ["sign", "bench", "atlas_bookshelf"],
	"apothecary": ["sign", "bush", "atlas_cauldron", "atlas_crystal_cluster"],
	"theatre": ["lamp", "bush", "bench", "atlas_tarot_table"],
	"clocktower": ["lamp", "planter", "atlas_pocket_watch"],
	"lighthouse": ["rubble", "crate"],
	"ruin": ["rubble", "fence", "atlas_crystal_cluster", "atlas_gargoyle"],
	"carriage": ["crate"],
}

func _spawn_decor(map: Dictionary) -> void:
	for d in map.get("decor", []):
		var key := str(d.get("kind", "rubble"))
		var p0: Array = d.get("pos", [0, 0])
		if key == "ritual_ring":
			var radius := float(d.get("radius", 3.0)) * TILE
			for rr in [[radius, Color(0.62, 0.46, 0.9, 0.55), 4.0], [radius * 0.72, Color(0.72, 0.55, 0.95, 0.28), 2.0]]:
				var ring := Line2D.new()
				ring.width = float(rr[2])
				ring.default_color = rr[1]
				for i in range(49):
					var a := TAU * float(i) / 48.0
					ring.add_point(Vector2(cos(a), sin(a)) * float(rr[0]))
				ring.position = Vector2((float(p0[0]) + 0.5) * TILE, (float(p0[1]) + 0.5) * TILE)
				ring.z_index = 0
				add_child(ring)
				_prop_nodes.append(ring)
			continue
		var tex: Texture2D = Art.prop_texture(key)
		if tex == null:
			continue
		var p: Array = d.get("pos", [0, 0])
		var s := Sprite2D.new()
		s.texture = tex
		var k := float(d.get("scale", 1.0))
		s.scale = Vector2(k, k)
		s.position = Vector2((float(p[0]) + 0.5) * TILE, (float(p[1]) + 0.5) * TILE)
		s.position.y -= tex.get_height() * k * 0.25
		s.z_index = 1
		s.modulate = Color(0.9, 0.85, 0.9, 0.96)
		add_child(s)
		_prop_nodes.append(s)


func _spawn_props(map: Dictionary) -> void:
	if bool(map.get("interior", false)):
		return
	_rng.seed = hash(str(map.get("id", "map")))
	var idx := 0
	for b in map.get("buildings", []):
		var kind := str(b.get("kind", ""))
		var hints: Array = PROP_HINTS.get(kind, ["lamp", "bush"])
		var p: Array = b.get("pos", [0, 0])
		var half := float(b.get("width", 150.0)) * 0.5
		var key := str(hints[_rng.randi() % hints.size()])
		var tex: Texture2D = Art.prop_texture(key)
		if tex == null:
			idx += 1
			continue
		var s := Sprite2D.new()
		s.texture = tex
		var side := -1.0 if idx % 2 == 0 else 1.0
		var px := (float(p[0]) + 0.5) * TILE + side * half * 0.62
		var py := (float(p[1]) + 1.0) * TILE + _rng.randf_range(8.0, 22.0)
		s.position = Vector2(px, py)
		var k := 0.78 if key in ["tree", "statue"] else (0.62 if key == "fountain" else (0.34 if key.begins_with("atlas_") else 0.46))
		s.scale = Vector2(k, k)
		s.z_index = 0
		s.modulate = Color(0.88, 0.89, 0.94, 0.96)
		add_child(s)
		_prop_nodes.append(s)
		idx += 1
	if bool(map.get("no_scatter", false)):
		return
	# 街区散置物：路灯、行道树、长椅、灌木
	var scatter := ["lamppost", "lamppost", "tree", "bush", "bench", "lamp", "atlas_gas_lamp", "atlas_fog_lantern", "atlas_gas_lamp"]
	var placed_n := 0
	var tries := 0
	while placed_n < 18 and tries < 140:
		tries += 1
		var tx := _rng.randi_range(2, maxi(3, int(map.get("width", 32)) - 3))
		var ty := _rng.randi_range(2, maxi(3, int(map.get("height", 32)) - 3))
		var wp := Vector2(tx * TILE + TILE * 0.5, ty * TILE + TILE * 0.5)
		if not is_walkable(wp):
			continue
		var key2 := str(scatter[_rng.randi() % scatter.size()])
		var tex2: Texture2D = Art.prop_texture(key2)
		if tex2 == null:
			continue
		var sp := Sprite2D.new()
		sp.texture = tex2
		sp.position = wp
		var k2 := 0.70 if key2 == "tree" else (0.34 if key2.begins_with("atlas_") else 0.46)
		sp.scale = Vector2(k2, k2)
		sp.z_index = 0
		sp.modulate = Color(0.86, 0.88, 0.92, 0.94)
		add_child(sp)
		_prop_nodes.append(sp)
		placed_n += 1


func _spawn_building_shadow(pos: Vector2, w: float) -> void:
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0.42))
	grad.set_color(1, Color(0, 0, 0, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 128
	gt.height = 64
	var sh := Sprite2D.new()
	sh.texture = gt
	sh.position = pos + Vector2(0, 6)
	sh.scale = Vector2(maxf(1.0, w / 128.0), 0.55)
	sh.z_index = 0
	add_child(sh)
	_building_nodes.append(sh)


func float_text(pos: Vector2, text: String, color: Color, size: int = 15) -> void:
	var ft := FloatingText.new()
	add_child(ft)
	ft.setup(text, pos, color, size)


func notify(text: String, kind: String = "info") -> void:
	EventBus.notify(text, kind)


func add_madness(amount: float) -> void:
	GameState.add_madness(amount)


func on_player_hurt(_source = null) -> void:
	GameState.hp = player.hp
	GameState.spirit = player.spirit
	if GameState.sanity > 0.0 and _rng.randf() < 0.15:
		GameState.change_sanity(-0.4)


func divine(_caster, reveal: String, accuracy: float) -> Array:
	var lines: Array = []
	match reveal:
		"poi", "lore", "forbidden":
			var found := 0
			for o in objects:
				if not is_instance_valid(o):
					continue
				if o.kind == "portal" and o.position.distance_to(player.position) < 1200.0:
					if _rng.randf() < accuracy:
						GameState.add_marker(o.obj_id, o.obj_name, o.position, "portal")
						lines.append("占卜指向：%s（%d, %d）" % [o.obj_name, int(o.position.x), int(o.position.y)])
						found += 1
			if found == 0:
				lines.append("占卜没有给出清晰的方向，只有一片灰。")
		"future":
			var danger := 0
			for e in enemies:
				if e.position.distance_to(player.position) < 400.0:
					danger += 1
			lines.append("未来片刻：周围有 %d 个敌意存在。" % danger)
			lines.append("天气：%s；此刻%s。" % [WorldClock.weather, "夜晚" if WorldClock.is_night() else "白昼"])
		"all":
			lines.append("你看见了全部：%d 个实体，%d 个可交互物，%d 个已发现地点。" % [
				actors.size(), objects.size(), GameState.discovered.size()])
	for l in lines:
		notify(l, "divination")
	return lines


func spawn_summon(caster, ability: Dictionary, pos: Vector2):
	var s := Actor.new()
	s.position = pos
	add_child(s)
	var power := float(ability.get("power", 1.0))
	s.configure("召唤物", caster.team, caster.hp_max * 0.25 * power, caster.get_effective_stat("atk") * 0.4, 2.0, 120.0)
	s.creature_type = "spirit"
	s.visual_shape = "spirit"
	s.visual_color = Color(0.65, 0.6, 0.9)
	s.set_meta("summon", true)
	s.set_meta("expire", 30.0)
	add_actor(s)
	# 到期消失
	var timer := get_tree().create_timer(30.0)
	timer.timeout.connect(func():
		if is_instance_valid(s):
			s.die(null)
			s.queue_free())
	return s


func spawn_signature_summon(caster, ability: Dictionary, pos: Vector2, special: String, source = null):
	var s := Actor.new()
	s.position = pos
	add_child(s)
	var dur := float(ability.get("duration", 35.0))
	var power := float(ability.get("power", 0.7))
	var nm := "召唤物"
	match special:
		"skeleton":
			nm = "骷髅仆从"
			s.configure(nm, caster.team, caster.hp_max * 0.32 * power,
				caster.get_effective_stat("atk") * 0.45 * power, 2.0, 95.0)
			s.creature_type = "undead"
			s.visual_shape = "human"
			s.visual_color = Color(0.78, 0.75, 0.66)
			dur = 45.0
		"spirit":
			nm = "被驱使的灵体"
			s.configure(nm, caster.team, caster.hp_max * 0.22 * power,
				caster.get_effective_stat("atk") * 0.6 * power, 0.0, 120.0)
			s.creature_type = "spirit"
			s.visual_shape = "spirit"
			s.visual_color = Color(0.55, 0.78, 0.85, 0.85)
			dur = 35.0
		"projection":
			nm = "历史投影"
			s.configure(nm, caster.team, caster.hp_max * 0.5,
				caster.get_effective_stat("atk") * 0.85, caster.get_effective_stat("def") * 0.8, 130.0)
			s.visual_shape = "human"
			s.visual_color = Color(0.68, 0.62, 0.85, 0.8)
			dur = 30.0
		"avatar":
			nm = "降神之躯"
			s.configure(nm, caster.team, caster.hp_max * 0.8,
				caster.get_effective_stat("atk") * 1.4, caster.get_effective_stat("def") * 1.2, 140.0)
			s.visual_shape = "spirit"
			s.visual_color = Color(0.9, 0.85, 0.6)
			dur = 25.0
		"puppet_from":
			nm = "秘偶"
			var base_hp: float = float(source.hp_max) if source != null else caster.hp_max * 0.5
			var base_atk: float = float(source.get_effective_stat("atk")) if source != null else caster.get_effective_stat("atk") * 0.6
			s.configure(nm, caster.team, maxf(40.0, base_hp * 0.65), maxf(8.0, base_atk * 0.7), 2.0, 110.0)
			s.visual_shape = str(source.visual_shape) if source != null else "human"
			s.visual_color = Color(0.62, 0.55, 0.62)
			dur = 70.0
		_:
			nm = "秘偶"
			s.configure(nm, caster.team, caster.hp_max * 0.45,
				caster.get_effective_stat("atk") * 0.7, 2.0, 110.0)
			s.visual_shape = "human"
			s.visual_color = Color(0.7, 0.65, 0.75)
			dur = 60.0
	s.display_name = nm
	s.set_meta("summon", true)
	s.z_index = 2
	add_actor(s)
	var timer := get_tree().create_timer(dur)
	timer.timeout.connect(func():
		if is_instance_valid(s) and not s.is_dead:
			s.take_damage(9999.0, "death", null))
	return s


func spawn_clone(caster, ability: Dictionary):
	var c := Actor.new()
	c.position = caster.position + Vector2(28, 0)
	add_child(c)
	c.configure("替身", caster.team, caster.hp_max * float(ability.get("hp_ratio", 0.3)),
		caster.get_effective_stat("atk") * 0.3, 2.0, 100.0)
	c.visual_shape = "human"
	c.visual_color = Color(0.6, 0.58, 0.7)
	c.set_meta("summon", true)
	add_actor(c)
	return c


func spawn_zone(caster, ability: Dictionary, pos: Vector2) -> void:
	var z := ZoneEffect.new()
	add_child(z)
	var radius := float(ability.get("radius", 4.0)) * TILE
	var duration := float(ability.get("duration", 10.0))
	z.setup(caster, ability, pos, radius, duration, self)
	if bool(ability.get("follow", false)):
		z.follow_caster = true


func spawn_aura(caster, ability: Dictionary) -> void:
	var a := ability.duplicate(true)
	a["type"] = str(a.get("type", "aura_zone"))
	a["follow"] = true
	spawn_zone(caster, a, caster.position)


func craft_action(caster, ability: Dictionary) -> Dictionary:
	notify("「%s」需要在工作台前完成。" % str(ability.get("name", "制作")), "warn")
	return {"ok": true, "craft": ability.get("name", "")}


func utility_action(caster, ability: Dictionary, _pos: Vector2) -> Dictionary:
	notify("你使用了「%s」。" % str(ability.get("name", "技巧")), "info")
	return {"ok": true}


func domain_active() -> bool:
	return not domain.is_empty()


func _tick_domain(delta: float) -> void:
	if domain.has("pack_refs") and not bool(domain.get("cleared", false)):
		if _packs_alive(domain) == 0:
			domain["cleared"] = true
			domain["win_wait"] = 4.0
			notify("梦境里的邪祟被清空了。灰雾正把你送回现实……", "good")
	if bool(domain.get("cleared", false)):
		domain["win_wait"] = float(domain.get("win_wait", 4.5)) - delta
		if float(domain["win_wait"]) <= 0.0 and not bool(domain.get("ending", false)):
			domain["ending"] = true
			call_deferred("finish_domain", true, "slain")
		return
	domain["timer"] = float(domain.get("timer", 0.0)) - delta
	var rule: Dictionary = domain.get("rule", {})
	GameState.change_sanity(-float(domain.get("sanity", 1.0)) * float(rule.get("drain", 1.0)) * 0.35 * delta)
	if float(domain["timer"]) <= 0.0 and not bool(domain.get("ending", false)):
		domain["ending"] = true
		call_deferred("finish_domain", false, "timeout")


func begin_domain(boss) -> void:
	if not domain.is_empty():
		return
	if not is_instance_valid(boss) or not boss.is_boss:
		return
	var d: Dictionary = boss.domain_def
	if d.is_empty():
		var to_rift := str(boss.template_id).hash() % 2 == 0
		d = {"map": "rift_arena" if to_rift else "dream_arena",
			"name": "异空间·裂隙回廊" if to_rift else "梦境·灰雾深处",
			"duration": 100.0, "sanity": 1.1,
			"tint": [0.72, 0.52, 0.92] if to_rift else [0.5, 0.62, 0.9],
			"intro": "你诵出锚定灵性的咒文，灰雾对折了现实——把目标拖进了另一层空间！"}
	boss.domain_def = d
	if not GameData.fixed_maps.has(str(d.get("map", "dream_arena"))):
		return
	boss.domain_used = true
	var src_oid: String = str(boss.get_meta("threat_obj", "")) if boss.has_meta("threat_obj") else ""
	_remove_actor(boss)
	var rule: Dictionary = _pick_domain_rule(str(boss.template_id))
	domain = {
		"map": str(d.get("map", "dream_arena")),
		"name": str(d.get("name", "梦境")),
		"intro": str(d.get("intro", "世界像一张纸一样被折了过去。")),
		"boss_template": boss.template_id,
		"boss_name": boss.display_name,
		"hp": boss.hp,
		"hp_max": boss.hp_max,
		"scale": boss.spawn_scale,
		"timer": float(d.get("duration", 95)),
		"duration": float(d.get("duration", 95)),
		"sanity": float(d.get("sanity", 1.0)),
		"tint": d.get("tint", [0.62, 0.5, 0.86]),
		"return_mode": mode,
		"return_map": map_id,
		"return_region": region_id,
		"return_pos": player.position,
		"cleared": false,
		"ending": false,
		"anchor": "domain_anchor",
		"rule": rule,
		"threat_obj": src_oid,
	}
	GameState.stats_counters["domain_day_" + boss.template_id] = WorldClock.day_index()
	GameState.stats_counters["domains_entered"] = int(GameState.stats_counters.get("domains_entered", 0)) + 1
	GameState.stats_counters["domains_cleared"] = int(GameState.stats_counters.get("domains_cleared", 0))
	if str(QuestSystem.state_of("quest_dream_01").get("status", "none")) == "none":
		QuestSystem.accept("quest_dream_01")
	QuestSystem.on_action("domain_enter")
	notify(domain["intro"], "danger")
	notify("梦境规则「%s」：%s" % [str(rule.get("name", "无名")), str(rule.get("desc", ""))], "warn")
	if hud and hud.has_method("banner"):
		hud.banner("你被拖入了「%s」 · %s" % [domain["name"], str(rule.get("name", "无名"))], Color(0.72, 0.5, 0.95))
	call_deferred("_enter_domain_map")


func _enter_domain_map() -> void:
	if domain.is_empty():
		return
	var d := domain
	enter_fixed(str(d["map"]))
	for n in enemies.duplicate():
		if is_instance_valid(n):
			_remove_actor(n)
	var e = _spawn_enemy(str(d["boss_template"]), Vector2(24.5, 10.5) * TILE, float(d.get("scale", 1.0)), true)
	if e == null:
		finish_domain(false, "spawn_failed")
		return
	var rule: Dictionary = d.get("rule", {})
	var hp_scale := float(rule.get("hp", 1.0))
	if not is_equal_approx(hp_scale, 1.0):
		e.hp_max = maxf(50.0, e.hp_max * hp_scale)
	e.hp = clampf(float(d.get("hp", e.hp_max)) * hp_scale, 1.0, e.hp_max)
	e.base_atk *= float(rule.get("atk", 1.0))
	e.base_speed *= float(rule.get("speed", 1.0))
	e.resume_from_hp()
	e.display_name = str(d.get("boss_name", e.display_name)) + " · 梦境投影"
	e.domain_def = {}
	e.domain_used = true
	d["boss"] = e
	domain = d
	player.invulnerable_time = 1.4
	GameState.change_sanity(-6.0)
	shake(8.0, 0.45)
	hitstop(0.12)
	notify("梦境规则：灵性持续流失。击败首领，或从「%s」离开。" % str(d.get("name", "梦境")), "warn")


func finish_domain(victory: bool, reason: String = "") -> void:
	if domain.is_empty():
		return
	DivinitySystem.cancel_pending()
	var d := domain
	domain = {}
	var tid := str(d.get("boss_template", ""))
	var boss = d.get("boss")
	var hp_left := float(d.get("hp", 0.0))
	if boss != null and is_instance_valid(boss):
		hp_left = boss.hp
	if victory:
		GameState.stats_counters["boss_killed_" + tid] = 1
		GameState.stats_counters["boss_killed_" + tid + "_day"] = WorldClock.day_index()
		_boss_return_hp.erase(tid)
		if str(d.get("threat_obj", "")) != "":
			GameState.flags["threat_cd_" + str(d.get("return_map", "")) + "_" + tid] = WorldClock.day_index()
		var rule: Dictionary = d.get("rule", {})
		GameState.dust += 4 + int(rule.get("dust", 0))
		GameState.change_sanity(10.0 + float(rule.get("sanity_restore", 0.0)))
		notify("梦境崩解。你从「%s」里带回了不属于现实的战利品。" % str(d.get("name", "梦境")), "good")
	else:
		if tid != "":
			_boss_return_hp[tid] = maxf(1.0, hp_left)
		GameState.change_sanity(-8.0)
		if reason == "timeout":
			notify("梦境的时间用完了。你被灰雾吐了出来。", "danger")
		elif reason == "death":
			notify("你在梦境里死去，又在原地醒来。", "danger")
		else:
			QuestSystem.on_action("domain_escape")
			notify("你从梦境的边缘挣脱，身后的门立刻合上。", "warn")
	var rm := str(d.get("return_mode", "fixed"))
	if rm == "fixed":
		enter_fixed(str(d.get("return_map", "tingen")))
	elif rm == "overworld":
		enter_overworld(str(d.get("return_region", "loen")), d.get("return_pos", Vector2.ZERO))
	else:
		enter_fixed(str(d.get("return_map", "tingen")))
	if is_instance_valid(player):
		player.position = d.get("return_pos", player.position)
		player.invulnerable_time = 1.2
		_refresh_camera_limits()
	refresh_domain_after_exit()


# ------------------------------------------------------------------ 凶兆线索点（玩家主动触发战斗，不在固定图撒怪）

func _threat_walkable_pos(tx: int, ty: int) -> Vector2:
	for r in range(0, 18):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var x := clampi(tx + dx, 1, map_w - 2)
				var y := clampi(ty + dy, 1, map_h - 2)
				var wp := Vector2((float(x) + 0.5) * TILE, (float(y) + 0.5) * TILE)
				if is_walkable(wp) and not is_safe_position(wp):
					return wp
	return _free_spot_near(player.position)


func _spawn_threat_markers(map: Dictionary) -> void:
	var mid := str(map.get("id", map_id))
	for binfo in map.get("threat_bosses", []):
		var tid := str(binfo.get("template", ""))
		if tid == "" or GameData.enemy(tid).is_empty():
			continue
		var cd_key := "threat_cd_%s_%s" % [mid, tid]
		var killed_day := int(GameState.stats_counters.get("boss_killed_" + tid + "_day", -99))
		var cleared_day := int(GameState.flags.get(cd_key, -99))
		if WorldClock.day_index() - maxi(killed_day, cleared_day) < 3:
			continue
		var pa: Array = binfo.get("pos", [map_w / 2, map_h / 2])
		var wpos := _threat_walkable_pos(int(pa[0]), int(pa[1]))
		var nm := str(GameData.enemy(tid).get("name", tid))
		var clue := ""
		match tid:
			"sharon_lady", "ins_zangwill", "divine_child": clue = "tingen_manor"
			"river_cardinal": clue = "tingen_east_dock"
			"cathedral_watcher": clue = "cathedral_crypt"
		_add_object("poi", "threat_%s_%s" % [mid, tid], "凶兆：" + nm, wpos,
			{"action": "threat_site", "poi_kind": "boss", "boss": tid,
			 "scale": float(binfo.get("scale", 1.0)), "clue": clue})
	var packs: Array = map.get("threat_packs", [])
	if not packs.is_empty():
		var groups: Array = []
		for ent in packs:
			var ep: Array = ent.get("pos", [10, 10])
			var epos := Vector2(float(ep[0]), float(ep[1]))
			var merged := false
			for g in groups:
				if (g["center"] as Vector2).distance_to(epos) < 14.0 and (g["units"] as Array).size() < 4:
					g["units"].append(ent)
					merged = true
					break
			if not merged and groups.size() < 3:
				groups.append({"center": epos, "units": [ent]})
		var gi := 0
		for g in groups:
			var cw := _threat_walkable_pos(int(g["center"].x), int(g["center"].y))
			var tid0 := str(g["units"][0].get("template", "cultist"))
			_add_object("poi", "threat_pack_%s_%d" % [mid, gi], "暗流窝点（%d 敌）" % (g["units"] as Array).size(), cw,
				{"action": "threat_site", "poi_kind": "pack", "units": g["units"], "clue": ""})
			gi += 1


func pull_threat_local(obj_id: String) -> Dictionary:
	var o: WorldObject = _find_object(obj_id)
	if o == null:
		return {"ok": false, "message": "线索已经消散。"}
	var base: Vector2 = o.position
	if is_safe_position(base):
		base = _outside_safe_point(player.position)
	if str(o.data.get("poi_kind", "boss")) == "boss":
		var tid := str(o.data.get("boss", ""))
		var pos2 := _outside_safe_point(base)
		if player.position.distance_to(pos2) > 900.0:
			player.position = base + Vector2(-120.0, 40.0) if is_walkable(base + Vector2(-120.0, 40.0)) else _free_spot_near(base)
		var e = _spawn_enemy(tid, pos2, float(o.data.get("scale", 1.0)), true)
		if e == null:
			return {"ok": false, "message": "该存在暂时没有回应。"}
		if _boss_return_hp.has(tid):
			e.hp = clampf(float(_boss_return_hp[tid]), 1.0, e.hp_max)
		_arm_threat_carrier(e, o)
		notify("你没有退避——%s 从阴影里走了出来！（战斗开始）" % e.display_name, "danger")
		if hud and hud.has_method("banner"):
			hud.banner("迎战 · " + str(e.display_name), Color(0.95, 0.35, 0.3))
		return {"ok": true}
	var spawned := 0
	for u in o.data.get("units", []):
		var pos := _outside_safe_point(base + Vector2(randf_range(-90, 90), randf_range(-90, 90)))
		var en = _spawn_enemy(str(u.get("template", "cultist")), pos, float(u.get("scale", 1.0)), true)
		if en != null:
			spawned += 1
	if spawned > 0:
		_consume_threat_site(o, false)
		notify("你主动踏入了窝点，%d 名敌人围了上来！" % spawned, "danger")
		return {"ok": true}
	return {"ok": false, "message": "周围没有可落脚的空地。"}


func pull_threat_realm(obj_id: String, realm: String) -> Dictionary:
	var o: WorldObject = _find_object(obj_id)
	if o == null:
		return {"ok": false, "message": "线索已经消散。"}
	if domain_active():
		return {"ok": false, "message": "你已经在梦境或异空间里了。"}
	var cost := 20.0 if realm == "dream" else 26.0
	if GameState.spirit < cost:
		return {"ok": false, "message": "灵性不足（需要 %d）。" % int(cost)}
	GameState.use_spirit(cost)
	var tid := str(o.data.get("boss", "faceless_bishop"))
	if str(o.data.get("poi_kind", "boss")) != "boss":
		# 窝点整巢拖入异空间梦境
		_consume_threat_site(o, false)
		domain = {
			"map": "dream_arena" if realm == "dream" else "rift_arena",
			"name": "梦境·灰雾围猎场" if realm == "dream" else "异空间·裂隙回廊",
			"intro": "地面化作薄纸翻开，整片窝点连同你一起坠进了另一层世界。",
			"boss_template": "", "boss_name": "窝点邪祟", "hp": 1.0, "hp_max": 1.0, "scale": 1.0,
			"timer": 120.0, "duration": 120.0, "sanity": 1.0, "tint": [0.6, 0.5, 0.88],
			"return_mode": "fixed", "return_map": map_id, "return_region": region_id,
			"return_pos": o.position, "cleared": false, "ending": false,
			"anchor": "domain_anchor", "rule": {"drain": 0.7, "hp": 1.0, "atk": 1.0, "dust": 3},
			"pack_units": o.data.get("units", []).duplicate(true),
		}
		QuestSystem.on_action("domain_enter")
		notify(domain["intro"], "danger")
		call_deferred("_enter_domain_pack")
		return {"ok": true}
	var e = _spawn_enemy(tid, o.position, float(o.data.get("scale", 1.0)), true)
	if e == null:
		return {"ok": false, "message": "无法锚定这个目标。"}
	var rmap := "dream_arena" if realm == "dream" else "rift_arena"
	var rname := "梦境·灰雾深处" if realm == "dream" else "异空间·裂隙回廊"
	e.domain_def = {"map": rmap, "name": rname, "duration": 105.0, "sanity": 1.0,
		"tint": [0.55, 0.5, 0.88], "intro": "你抓住目标的灵体之线，现实像幕布一样被撕开——"}
	_set_meta_threat(e, obj_id)
	begin_domain(e)
	return {"ok": true, "started_domain": true}


func _enter_domain_pack() -> void:
	if domain.is_empty():
		return
	enter_fixed(str(domain["map"]))
	for n in enemies.duplicate():
		if is_instance_valid(n):
			_remove_actor(n)
	var units: Array = domain.get("pack_units", [])
	var last_e = null
	for i in range(units.size()):
		var u: Dictionary = units[i]
		var pos := Vector2(24.5 + (i % 3 - 1) * 3.0, 10.5 + (i / 3.0) * 2.5) * TILE
		var e = _spawn_enemy(str(u.get("template", "cultist")), pos, float(u.get("scale", 1.0)), true)
		if e != null:
			e.display_name = str(e.display_name) + " · 梦境投影"
			last_e = e
	# 用最后一只作为追踪锚（全部死亡则清完）
	domain["pack_refs"] = enemies.duplicate()
	domain["boss"] = last_e
	domain["win_wait"] = 9999.0


func _set_meta_threat(e, oid: String) -> void:
	if e != null:
		e.set_meta("threat_obj", oid)


func _arm_threat_carrier(e, o) -> void:
	_set_meta_threat(e, o.obj_id)


func _find_object(oid: String) -> WorldObject:
	for o in objects:
		if is_instance_valid(o) and str(o.obj_id) == oid:
			return o
	return null


func _consume_threat_site(o, respawn_cd: bool) -> void:
	if o == null or not is_instance_valid(o):
		return
	if respawn_cd:
		GameState.flags["threat_cd_" + map_id + "_" + str(o.data.get("boss", ""))] = WorldClock.day_index()
	objects.erase(o)
	o.queue_free()


func _outside_safe_point(pos: Vector2) -> Vector2:
	if not is_safe_position(pos) and is_walkable(pos):
		return pos
	for r in range(1, 30):
		var rad := 90.0 * r
		for a in range(0, 360, 30):
			var p := pos + Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a))) * rad
			if is_walkable(p) and not is_safe_position(p) and p.distance_to(player.position) > 120.0:
				return p
	return pos


func _packs_alive(domain_dict: Dictionary) -> int:
	var n := 0
	for e in domain_dict.get("pack_refs", []):
		if is_instance_valid(e) and not e.is_dead:
			n += 1
	return n


func refresh_domain_after_exit() -> void:
	_update_lighting()
	if hud and hud.has_method("banner"):
		hud.banner("你回到了现实", Color(0.8, 0.78, 0.68))


func _pick_domain_rule(template_id: String) -> Dictionary:
	var rules := [
		{"id": "whisper", "name": "低语回廊", "desc": "灵性流失 +60%，但梦境首领更虚弱（生命 -10%）", "drain": 1.6, "hp": 0.9, "dust": 2},
		{"id": "mirror", "name": "镜面回响", "desc": "首领生命 -15%，攻击 +25%，移速 +15%", "hp": 0.85, "atk": 1.25, "speed": 1.15},
		{"id": "toll", "name": "沉钟葬列", "desc": "首领生命 +30%，击杀后额外获得 4 份灰雾粉尘", "hp": 1.3, "dust": 4},
	]
	var h := absi(hash(template_id)) + WorldClock.day_index() * 7 + int(GameState.stats_counters.get("domains_entered", 0))
	return rules[h % rules.size()]


func break_dream() -> bool:
	if domain.is_empty() or bool(domain.get("cleared", false)):
		return false
	if _domain_break_cd > 0.0:
		notify("梦境还太厚，等 %.1f 秒再撕。" % _domain_break_cd, "warn")
		return false
	if GameState.sanity < 25.0:
		notify("灵性不足，无法撕开梦境。", "warn")
		return false
	GameState.change_sanity(-25.0)
	_domain_break_cd = 15.0
	var boss = domain.get("boss")
	if boss != null and is_instance_valid(boss):
		boss.take_damage(boss.hp_max * 0.08, "mind", player)
		boss.basic_cd = 2.0
		spawn_ability_fx("", boss.position, Color(0.75, 0.55, 1.0), "mind")
		float_text(boss.position + Vector2(0, -40), "梦境撕裂", Color(0.8, 0.6, 1.0), 18)
	shake(5.0, 0.3)
	hitstop(0.06)
	notify("你撕开一道梦境的缝。首领的轮廓晃了一下。", "combat")
	return true


func _maintain_fixed_spawns() -> void:
	if mode != "fixed" or map_id == "" or domain_active():
		return
	var m: Dictionary = GameData.fixed_maps.get(map_id, {})
	if bool(m.get("domain_arena", false)) or bool(m.get("arena", false)):
		return
	# 固定城市/教堂默认不刷野；只有玩家在地图设置里亲手开启本地狩猎才补充。
	if not bool(GameState.flags.get("fixed_hunt_" + map_id, false)):
		return
	if _fixed_spawn_defs.is_empty():
		return
	_fixed_spawn_cd = maxf(0.0, _fixed_spawn_cd - 2.0)
	if _fixed_spawn_cd > 0.0:
		return
	var alive := 0
	for e in enemies:
		if is_instance_valid(e) and not e.is_dead and not e.is_boss:
			alive += 1
	var hunt_cap := maxi(3, mini(8, _fixed_spawn_defs.size()))
	if alive >= hunt_cap:
		_fixed_spawn_cd = 5.0
		return
	var options: Array = []
	for def in _fixed_spawn_defs:
		var p: Array = def.get("pos", [0, 0])
		var wp := Vector2((float(p[0]) + 0.5) * TILE, (float(p[1]) + 0.5) * TILE)
		if wp.distance_to(player.position) < 210.0 or is_safe_position(wp):
			continue
		var occupied := false
		for e in enemies:
			if is_instance_valid(e) and not e.is_dead and e.position.distance_to(wp) < 70.0:
				occupied = true
				break
		if not occupied:
			options.append({"def": def, "pos": wp})
	if options.is_empty():
		_fixed_spawn_cd = 5.0
		return
	var pick: Dictionary = options[_rng.randi() % options.size()]
	var def: Dictionary = pick["def"]
	var en = _spawn_enemy(str(def.get("template", "thug")), pick["pos"], float(def.get("scale", 1.0)))
	if en:
		if bool(def.get("elite", false)):
			en.make_elite(str(def.get("affix", "坚韧")))
		en.home = pick["pos"]
	_fixed_spawn_cd = _rng.randf_range(18.0, 28.0)


func _cleanup_distant_enemies() -> void:
	if mode != "overworld" or not is_instance_valid(player):
		return
	for e in enemies.duplicate():
		if not is_instance_valid(e) or e.is_dead or e.is_boss:
			continue
		if e.position.distance_to(player.position) > 2800.0:
			enemies.erase(e)
			_remove_actor(e)


func _spawn_map_boss(map_id: String) -> void:
	var bosses := {
		"pridemoor": ["deep_high_priest", Vector2(30, 30)],
		"constantin": ["mist_butcher", Vector2(20, 24)],
		"trier": ["blood_earl", Vector2(46, 12)],
		"backlund_east": ["faceless_bishop", Vector2(26, 12)],
		"backlund_west": ["sharon_lady", Vector2(12, 20)],
		"tingen": ["ins_zangwill", Vector2(8, 30)],
		"tingen_east": ["river_cardinal", Vector2(30, 34)],
		"bayam_port": ["divine_child", Vector2(40, 26)],
		"st_selena_cathedral": ["cathedral_watcher", Vector2(27, 14)],
	}
	if not bosses.has(map_id):
		return
	var arr: Array = bosses[map_id]
	var boss_id := str(arr[0])
	var key := "boss_killed_" + boss_id
	if int(GameState.stats_counters.get(key, 0)) > 0:
		var killed_day := int(GameState.stats_counters.get(key + "_day", 0))
		if killed_day <= 0 or WorldClock.day_index() - killed_day < 3:
			return
		GameState.stats_counters[key] = 0
		GameState.stats_counters[key + "_revives"] = int(GameState.stats_counters.get(key + "_revives", 0)) + 1
		notify("灰雾里的旧伤口又裂开了：%s 回来了。" % str(GameData.enemy(boss_id).get("name", boss_id)), "danger")
	var p: Vector2 = arr[1]
	var e = _spawn_enemy(boss_id, p * TILE, 1.0)
	if e == null:
		for r in range(1, 16):
			for ang in range(0, 360, 45):
				var q := p + Vector2.RIGHT.rotated(deg_to_rad(float(ang))) * float(r)
				if q.x < 2 or q.y < 2 or q.x >= map_w - 2 or q.y >= map_h - 2:
					continue
				e = _spawn_enemy(boss_id, q * TILE, 1.0)
				if e != null:
					break
			if e != null:
				break
	if e == null:
		return
	var revives := int(GameState.stats_counters.get(key + "_revives", 0))
	if revives > 0:
		var boost := minf(1.0 + 0.12 * float(revives), 1.6)
		e.hp_max *= boost
		e.hp = e.hp_max
		e.base_atk *= boost
		e.display_name = "回响·" + e.display_name
		e.xp_value = int(e.xp_value * (1.0 + 0.1 * revives))
	if _boss_return_hp.has(boss_id):
		e.hp = clampf(float(_boss_return_hp[boss_id]), 1.0, e.hp_max)
		_boss_return_hp.erase(boss_id)


func sync_party() -> void:
	CompanionSystem.ensure_state()
	for c in get_tree().get_nodes_in_group("companions"):
		if is_instance_valid(c):
			c.queue_free()
	for cid in GameState.party:
		spawn_companion(str(cid))


func spawn_companion(cid: String) -> void:
	if not is_instance_valid(player):
		return
	var d := CompanionSystem.def(cid)
	if d.is_empty():
		return
	var c := Companion.new()
	c.setup_from_def(cid)
	c.position = player.position + Vector2(randf_range(-40, 40), randf_range(20, 50))
	add_child(c)
	add_actor(c)
	notify("%s 跟了上来。" % str(d.get("name", cid)), "social")


func _spawn_cult_incursion() -> void:
	var inc := CultSystem.incursion_for(region_id)
	if inc.is_empty():
		return
	CultSystem.clear_incursion()
	var power := float(inc.get("power", 1.0))
	var spawned := 0
	for i in range(3):
		for attempt in range(24):
			var ang := randf() * TAU
			var dist := randf_range(300.0, 620.0)
			var pos := player.position + Vector2(cos(ang), sin(ang)) * dist
			if is_walkable(pos) and not is_safe_position(pos):
				var e = _spawn_enemy("cult_zealot", pos, power)
				if e:
					spawned += 1
				break
	if spawned > 0:
		notify("%s 的信徒在街角拦住了你——他们还在找人补全仪式。" % str(inc.get("cult_name", "邪教")), "bad")


func _on_rogue_floor_clear() -> void:
	if run_depth >= 5:
		notify("第五层的看守者倒下。遗迹深处安静下来。", "legend")
		exit_roguelike(true)
		return
	var choices: Array = RogueBoon.roll(3, run_depth)
	if hud != null and hud.has_method("show_boon_choice"):
		hud.show_boon_choice(choices, run_depth)
	else:
		run_depth += 1
		enter_roguelike(run_depth)


func continue_roguelike() -> void:
	run_depth += 1
	enter_roguelike(run_depth)


func _finish_cult_raid() -> void:
	CultSystem.complete_raid(self)


func _on_enemy_died(e) -> void:
	if e != null and bool(e.is_boss):
		MetaProgress.record_clear(GameState.difficulty_id)
		GameState.stats_counters["boss_killed_" + str(e.template_id)] = 1
		GameState.stats_counters["boss_killed_" + str(e.template_id) + "_day"] = WorldClock.day_index()
		if not domain.is_empty() and e == domain.get("boss"):
			domain["cleared"] = true
			domain["timer"] = minf(float(domain.get("timer", 30.0)), 30.0)
			GameState.stats_counters["domain_cleared"] = int(GameState.stats_counters.get("domain_cleared", 0)) + 1
			GameState.stats_counters["domains_cleared"] = int(GameState.stats_counters.get("domains_cleared", 0)) + 1
			QuestSystem.on_action("domain_clear")
			notify("梦境的核心碎了。拾取战利品，从锚点离开。", "good")
		_boss_return_hp.erase(str(e.template_id))
	if not is_instance_valid(e):
		return
	if mode == "action" and bool(e.get_meta("action_spawn", false)) and not action_state.is_empty():
		action_state["alive"] = maxi(0, int(action_state.get("alive", 1)) - 1)
		action_state["kills"] = int(action_state.get("kills", 0)) + 1
	GameState.stats_counters["kills"] = int(GameState.stats_counters.get("kills", 0)) + 1
	if e.has_meta("threat_obj"):
		var oid := str(e.get_meta("threat_obj"))
		GameState.flags["threat_cd_" + map_id + "_" + str(e.template_id)] = WorldClock.day_index()
		var tobj: WorldObject = _find_object(oid)
		if tobj != null:
			_consume_threat_site(tobj, true)
	CharacteristicSystem.record_kill(e)
	DivinitySystem.on_enemy_slain(e)
	if e.is_boss and not str(e.template_id).begins_with("god_avatar_") and not str(e.template_id).begins_with("source_guardian_"):
		GameState.add_item("mat_divinity_shard", 1)
		notify("首领体内析出一枚神性碎片。", "legend")
	if str(e.template_id) in ["cultist", "cult_zealot", "secret_keeper"] and randf() < 0.45:
		CultSystem.add_clue(1)
		notify("你从尸体上搜到一份「邪教仪式线索」。", "loot")
	GameState.money += e.money_value
	GameState.gain_xp(e.xp_value)
	GameState.stats_counters["money_earned"] = int(GameState.stats_counters.get("money_earned", 0)) + e.money_value
	if e.is_boss and _has_party():
		_roll_dice_loot(e.loot_table_id, e.position)
	else:
		roll_loot(e.loot_table_id, e.position)
	QuestSystem.on_kill(e)
	LootRollSystem.on_enemy_loot(self, e)
	DetectiveSystem.on_enemy_killed(e)
	EconomicLife.on_enemy_killed(e)
	# 扮演：击杀属于某些序列的扮演方式
	Progression.register_acting("kill", 0.6)
	float_text(e.position + Vector2(0, -30), "+%d 便士" % e.money_value, Color(0.95, 0.82, 0.35), 13)
	# 首领：Roguelike 通关 / 掉落
	if e.is_boss:
		if str(e.template_id) == "cult_officiant" and map_id == CultSystem.RITUAL_MAP:
			call_deferred("_finish_cult_raid")
		_maybe_drop_uniqueness(e)
		if mode == "roguelike":
			notify("你击败了这一层的看守者。", "combat")
			_on_rogue_floor_clear()
		else:
			roll_loot("loot_roguelike", e.position)


func _has_party() -> bool:
	return GameState.party.size() > 0 or Net.players.size() > 1


func _roll_dice_loot(table_id: String, pos: Vector2) -> void:
	"""队伍掉落：每人掷 1d100 + 幸运，点数最高者拿走装备；结果公开可复核。"""
	var table: Dictionary = GameData.loot_table(table_id)
	var entries: Array = table.get("entries", [])
	if entries.is_empty():
		roll_loot(table_id, pos)
		return
	var total := 0
	for e in entries:
		total += int(e.get("weight", 1))
	var pick := _rng.randi_range(0, maxi(total - 1, 0))
	var chosen: Dictionary = entries[0]
	var acc := 0
	for e in entries:
		acc += int(e.get("weight", 1))
		if pick < acc:
			chosen = e
			break
	var item_id := str(chosen.get("item", "mat_book"))
	var item_name := str(GameData.item(item_id).get("name", "战利品"))
	var rolls: Array = []
	rolls.append({"name": GameState.player_name + "（你）", "roll": _rng.randi_range(1, 100) + int(GameState.attrs.get("luck", 5))})
	for cid in GameState.party:
		var d := CompanionSystem.def(str(cid))
		rolls.append({"name": str(d.get("name", cid)) + "（同伴）", "roll": _rng.randi_range(1, 100), "cid": str(cid)})
	for pid in Net.players.keys():
		if int(pid) == 1:
			continue
		var pdata: Dictionary = Net.players[pid]
		rolls.append({"name": str(pdata.get("name", "旅人")) + "（联机）", "roll": _rng.randi_range(1, 100), "peer": int(pid)})
	rolls.sort_custom(func(a, b): return int(a["roll"]) > int(b["roll"]))
	var lines: PackedStringArray = []
	for r in rolls:
		lines.append("%s：%d" % [str(r["name"]), int(r["roll"])])
	notify("战利品「%s」投骰——%s" % [item_name, " ｜ ".join(lines)], "loot")
	var winner: Dictionary = rolls[0]
	if winner.has("peer"):
		notify("「%s」由 %s 取得，等对方靠近后交易。" % [item_name, str(winner["name"])], "warn")
	elif winner.has("cid"):
		CompanionSystem.add_affinity(str(winner["cid"]), 2)
		GameState.dust += 5
		notify("%s 拿走了「%s」，把材料换成了 5 份灵性粉尘留给你。" % [str(winner["name"]), item_name], "loot")
	else:
		GameState.add_item(item_id, 1)
		float_text(pos + Vector2(0, -30), "获得 %s" % item_name, Color(0.95, 0.9, 0.6), 14)


func _maybe_drop_uniqueness(e) -> void:
	var chance := 0.18 if mode == "roguelike" else 0.05
	if _rng.randf() > chance:
		return
	var ids: Array = GameData.pathway_ids()
	ids.sort()
	var start := _rng.randi_range(0, ids.size() - 1)
	for i in range(ids.size()):
		var pid := str(ids[(start + i) % ids.size()])
		if GameState.owns_uniqueness(pid):
			continue
		var uniq: Dictionary = GameData.pathway(pid).get("uniqueness", {})
		var iid := str(uniq.get("id", ""))
		if iid == "":
			continue
		if GameState.add_item(iid, 1) == 0:
			return
		notify("「%s」落入你手中。灰雾之上，有什么东西睁开了眼。" % str(uniq.get("name", "")), "legend")
		float_text(e.position + Vector2(0, -40), "唯一性", Color(0.95, 0.85, 0.5), 16)
		WorldSim.history.append({"day": WorldClock.day_index(),
			"text": "「%s」现世，被一位旅人取走。" % str(uniq.get("name", ""))})
		return


func _on_player_died(_p) -> void:
	if _handling_death:
		return
	_handling_death = true
	if not domain.is_empty():
		finish_domain(false, "death")
	GameState.stats_counters["deaths"] = int(GameState.stats_counters.get("deaths", 0)) + 1
	GameState.change_sanity(-10.0)
	GameState.add_madness(6.0)
	var lost := int(GameState.money * 0.2)
	GameState.money -= lost
	GameState.flags["last_death_day"] = WorldClock.day_index()
	if GameState.revives_left > 0:
		var left := GameState.consume_revive()
		var respawn := _safe_respawn_point()
		player.is_dead = false
		player.hp = player.hp_max * 0.6
		player.spirit = player.spirit_max * 0.5
		player.statuses.clear()
		player.position = respawn
		GameState.hp = player.hp
		GameState.spirit = player.spirit
		GameState.player_pos = player.position
		GameState.flags["last_death"] = "灰雾送回"
		notify("你倒下了。灰雾把你送回最近的安全区，损失 %d 便士。剩余复活：%d / %d。" % [lost, left, GameState.revives_max], "danger")
		EventBus.player_revived.emit(left, GameState.revives_max)
		if mode == "action":
			_finish_action(false, "death")
	else:
		GameState.flags["permadeath_reason"] = "复活次数耗尽"
		GameState.flags["permadeath_day"] = WorldClock.day_index()
		notify("最后一次复活已经用完。灰雾合拢，这个人的故事到此为止。", "bad")
		var slot := int(GameState.flags.get("current_slot", 1))
		SaveManager.delete_save(slot)
		SaveManager.delete_save(0)
		GameState.flags["deleted_slot"] = slot
		EventBus.permadeath.emit("复活次数耗尽")
	_handling_death = false


func _safe_respawn_point() -> Vector2:
	var best := _player_spawn
	var best_score := -1.0
	for z in _safe_zones:
		var nm := str(z.get("name", ""))
		var score := 0.0
		if nm.find("教堂") >= 0 or nm.find("大教堂") >= 0 or nm.find("祭坛") >= 0:
			score = 100.0
		elif nm.find("出生点") >= 0:
			score = 40.0
		else:
			score = 20.0
		# 优先离出生点近的安全区，避免复活后被丢到地图另一端
		score -= best.distance_to(z["pos"]) / maxf(1.0, float(map_w + map_h) * TILE) * 10.0
		if score > best_score:
			best_score = score
			best = z["pos"]
	if best == _player_spawn:
		return _player_spawn
	for off in [Vector2(0, 2.2 * TILE), Vector2(0, -2.2 * TILE), Vector2(2.2 * TILE, 0), Vector2(-2.2 * TILE, 0)]:
		var p: Vector2 = best + off
		if chunks.is_walkable_world(p):
			return p
	return best


# ------------------------------------------------------------------ 物品与掉落

func roll_loot(table_id: String, pos: Vector2) -> void:
	var table: Dictionary = GameData.loot_table(table_id)
	if table.is_empty():
		return
	Sfx.play("pickup")
	var rolls: Array = table.get("rolls", [1, 1])
	var n := _rng.randi_range(int(rolls[0]), int(rolls[1]))
	var entries: Array = table.get("entries", [])
	if entries.is_empty():
		return
	var total := 0
	for e in entries:
		total += int(e.get("weight", 1))
	for i in range(n):
		var pick := _rng.randi_range(0, maxi(total - 1, 0))
		var acc := 0
		for e in entries:
			acc += int(e.get("weight", 1))
			if pick < acc:
				var cnt_range: Array = e.get("count", [1, 1])
				var cnt := _rng.randi_range(int(cnt_range[0]), int(cnt_range[1]))
				var added := GameState.add_item(str(e.get("item", "")), cnt)
				var left := cnt - added
				var nm := str(GameData.item(str(e.get("item", ""))).get("name", "物品"))
				if left > 0:
					LootRollSystem.spawn_ground_items(self, pos, {str(e.get("item", "")): left}, "掉落包裹（背包已满）")
					notify("背包已满，%s ×%d 掉在地上（可稍后再捡）。" % [nm, left], "warn")
				else:
					float_text(pos + Vector2(0, -14), "%s ×%d" % [nm, cnt], Color(0.85, 0.9, 0.7), 13)
				break


# ------------------------------------------------------------------ 交互

func interact(p) -> void:
	# NPC 优先
	var best_npc = null
	var best_d := NPC_INTERACT_RANGE
	for n in npcs:
		if not is_instance_valid(n):
			continue
		var d: float = n.position.distance_to(p.position)
		if d < best_d:
			best_d = d
			best_npc = n
	if best_npc and best_npc.has_meta("gather_id") and hud and hud.has_method("open_gather_npc"):
		GameState.stats_counters["tut_interact"] = 1
		hud.open_gather_npc(best_npc)
		return
	if best_npc and best_npc.has_meta("informant_id") and hud and hud.has_method("open_informant"):
		GameState.stats_counters["tut_interact"] = 1
		hud.open_informant(best_npc)
		return
	if best_npc and best_npc.has_meta("interior_keeper") and hud:
		GameState.stats_counters["tut_interact"] = 1
		var ik := str(best_npc.get_meta("interior_keeper"))
		var poi_d: Dictionary = best_npc.get_meta("interior_poi", {})
		if ik == "secret_host" and hud.has_method("open_org_deal"):
			hud.open_org_deal(str(poi_d.get("secret_oid", "")), true)
		elif ik in ["shop", "restaurant", "tavern"]:
			_use_poi_counter(ik, poi_d)
		elif ik == "detective":
			hud.open_panel("detective")
		elif ik in ["bank", "stock", "auction", "estate", "carriage"]:
			hud.open_panel(ik)
		elif hud.has_method("open_local_service"):
			hud.open_local_service(ik, poi_d)
		return
	if best_npc and best_npc.has_meta("journey_role") and hud and hud.has_method("open_journey_npc"):
		GameState.stats_counters["tut_interact"] = 1
		hud.open_journey_npc(str(best_npc.get_meta("journey_role")), TransitSystem)
		return
	if best_npc and best_npc.has_meta("shop_obj") and hud and hud.has_method("open_shop"):
		GameState.stats_counters["tut_interact"] = 1
		Sfx.play("door")
		hud.open_shop(best_npc.get_meta("shop_obj"))
		return
	if best_npc and best_npc.has_meta("vendor_role") and hud and hud.has_method("open_local_service"):
		var vr := str(best_npc.get_meta("vendor_role"))
		hud.open_local_service(vr, {"id": "vendor_" + vr, "name": "报童小汤姆·今日早报" if vr == "news_boy" else "街角的流浪乞丐"})
		return
	if best_npc and hud and hud.has_method("open_dialogue"):
		GameState.stats_counters["tut_interact"] = 1
		hud.open_dialogue(best_npc)
		return
	var best_obj: WorldObject = null
	var best_od := OBJECT_INTERACT_RANGE
	for o in objects:
		if not is_instance_valid(o):
			continue
		var d: float = o.position.distance_to(p.position)
		if d < best_od:
			best_od = d
			best_obj = o
	var door_d: Dictionary = nearby_building_door(p.position)
	var door_near: bool = not door_d.is_empty()
	if best_obj and door_near:
		if Vector2(door_d["pos"]).distance_to(p.position) < best_od:
			best_obj = null
	if best_obj:
		GameState.stats_counters["tut_interact"] = 1
		use_object(best_obj)
		return
	if door_near:
		GameState.stats_counters["tut_interact"] = 1
		Sfx.play("door")
		enter_interior(str(door_d.get("kind", "shop")), door_d.get("poi", {}))
		return
	notify("这里没有可以互动的东西（走到挂着铜牌的建筑门口或金色圆章旁再按交互）。", "info")


func use_object(o: WorldObject) -> void:
	match o.kind:
		"resource":
			_gather(o)
		"chest":
			roll_loot(str(o.data.get("table", "loot_common")), o.position)
			notify("你打开了宝箱。", "loot")
			objects.erase(o)
			o.queue_free()
		"portal":
			enter_roguelike(int(o.data.get("depth", 1)))
		"run_exit":
			exit_roguelike(false)
		"domain_exit":
			if not domain.is_empty():
				if bool(domain.get("cleared", false)):
					QuestSystem.on_action("domain_leave")
					finish_domain(true, "anchor")
				else:
					notify("锚点还在沉睡。先击碎这里的主人，或者用 Y 破梦。", "warn")
		"poi":
			_use_poi(o)


func _gather(o: WorldObject) -> void:
	var region := str(o.data.get("region", region_id))
	var pool: Array = []
	for id in GameData.items.keys():
		var it: Dictionary = GameData.items[id]
		if str(it.get("category", "")) in ["material", "mystic_material"] and int(it.get("rarity", 1)) <= 2:
			pool.append(id)
	if pool.is_empty():
		notify("这里什么也没有。", "info")
		return
	pool.sort()
	var pick := str(pool[absi(o.obj_id.hash()) % pool.size()])
	var n := _rng.randi_range(1, 3)
	GameState.add_item(pick, n)
	var nm := str(GameData.item(pick).get("name", "材料"))
	notify("采集到 %s ×%d。" % [nm, n], "loot")
	float_text(o.position + Vector2(0, -18), "+%d %s" % [n, nm], Color(0.8, 0.95, 0.7), 12)
	Progression.register_acting("gather", 0.3)
	o.charges -= 1
	if o.charges <= 0:
		objects.erase(o)
		o.queue_free()


func _use_poi(o: WorldObject) -> void:
	var action := str(o.data.get("action", "poi"))
	var poi: Dictionary = o.data.get("poi", {})
	if action == "ground_loot":
		LootRollSystem.pickup_ground_items(o, self)
		return
	if action == "canon_clue":
		CanonStorySystem.collect_clue(o, self)
		return
	if action == "canon_support":
		CanonStorySystem.support_interact(self)
		return
	if action == "canon_story_gate":
		if hud and hud.has_method("open_panel"):
			hud.open_panel("canon_story")
		return
	if action == "det_clue":
		DetectiveSystem.collect_clue(o, self)
		return
	if action == "det_target_pet":
		var rp := DetectiveSystem.pickup_target(self)
		notify(str(rp.get("message", "")), "good")
		return
	if action == "det_turnin":
		DetectiveSystem.settle_case(true, self, true)
		return
	if action in ["detective_board", "detective_deduce"]:
		if hud and hud.has_method("open_panel"):
			hud.open_panel("detective")
		return
	if action == "wanted_board":
		if hud and hud.has_method("open_panel"):
			hud.open_panel("wanted")
		return
	if action == "open_race":
		if hud and hud.has_method("open_panel"):
			hud.open_panel("race")
		return
	if action == "open_lottery":
		if hud and hud.has_method("open_panel"):
			hud.open_panel("lottery")
		return
	if action == "fortune_open":
		if hud and hud.has_method("open_panel"):
			hud.open_panel("fortune")
		return
	if action == "home_bed":
		if home_preview:
			notify("样板房的床不能真睡——满意的话找房产经纪人签合同买下它，这里就是你的卧室了。", "info")
		elif hud and hud.has_method("try_sleep_at_home"):
			hud.try_sleep_at_home(current_home_prop_id, false)
		return
	if action == "home_stove":
		if home_preview:
			notify("样板房的灶具尚未开通煤气管道，买下房产后就能亲手生火做饭了。", "info")
		elif hud:
			hud.open_panel("kitchen")
		return
	if action == "home_dine":
		if hud:
			hud.open_panel("dine")
		return
	if action == "home_study":
		WorldClock.fast_forward(45)
		GameState.change_sanity(6.0)
		Progression.register_acting("study", 1.5)
		Sfx.play("page")
		notify("你在自家书桌前静心研读了 45 分钟典籍：理智 +6，对扮演的理解更深了一层。", "good")
		return
	if action == "gather_exit":
		exit_gathering()
		return
	if action == "gather_host":
		if hud and hud.has_method("open_gather_host"):
			hud.open_gather_host()
		return
	if action == "secret_deal_direct":
		if hud and hud.has_method("open_org_deal"):
			hud.open_org_deal(str(o.data.get("oid", poi.get("secret_oid", ""))), true)
		return
	if action == "secret_contact":
		var oid_c := str(o.data.get("oid", ""))
		QuestSystem.on_interact("secret_contact_" + oid_c)
		enter_secret_contact_room(oid_c)
		return
	if action == "threat_site":
		if str(poi.get("clue", "")) != "":
			QuestSystem.on_interact(str(poi.get("clue", "")))
		if hud and hud.has_method("open_threat"):
			hud.open_threat(o)
		return
	if action == "theatre":
		if GameState.money < 6:
			notify("剧院门票要 6 便士。门房上下打量了你一眼。", "warn")
			return
		GameState.money -= 6
		GameState.change_sanity(20.0)
		GameState.reduce_madness(6.0)
		GameState.hunger = maxf(0.0, GameState.hunger - 4.0)
		Progression.register_acting("entertain", 1.2)
		Sfx.play("levelup", 0.5)
		notify("幕布起落，弦乐在胸腔里回响。你随着全场观众一起大笑、屏息——理智回升，扮演也有了新的体悟。", "good")
		return
	if action == "interior_exit":
		exit_interior()
		return
	if action == "enter_building":
		var ek := str(poi.get("enter_kind", "shop"))
		if str(poi.get("id", "")) != "":
			QuestSystem.on_interact(str(poi.get("id", "")))
		enter_interior(ek, poi)
		return
	if action == "journey_exit":
		TransitSystem.disembark(self)
		return
	if action == "journey_sit":
		WorldClock.fast_forward(5)
		GameState.change_sanity(3.0)
		player.spirit = minf(player.spirit_max, player.spirit + 4.0)
		Sfx.play("heal", 0.35)
		notify("你靠进椅背坐稳，透过车窗看着风景向后掠去。理智 +3，灵性微涨。", "heal")
		return
	if action == "dine":
		if hud and hud.has_method("open_panel"):
			GameState.stats_counters["tut_interact"] = 1
			hud.open_panel("dine")
		return
	if action == "service_desk":
		if str(poi.get("secret_oid", "")) != "" and hud and hud.has_method("open_org_deal"):
			hud.open_org_deal(str(poi.get("secret_oid", "")), true)
			return
		if hud and hud.has_method("open_local_service"):
			hud.open_local_service(interior_kind, poi)
		return
	if action == "sit_rest":
		WorldClock.fast_forward(20)
		GameState.change_sanity(6.0)
		GameState.reduce_madness(2.0)
		player.spirit = minf(player.spirit_max, player.spirit + 8.0)
		Sfx.play("heal", 0.5)
		notify("你坐了一会儿，肩背松弛下来。理智 +6，灵性回复（时间过去 20 分钟）。", "heal")
		return
	# 城市里：走到店门口 → 走进室内；室内：柜台上交易
	if mode != "interior" and action in ["shop", "bank", "stock", "auction", "tavern", "estate", "carriage"]:
		var ik := str(poi.get("shop_type", "")) if action == "shop" else action
		if action == "shop":
			ik = "restaurant" if ik == "food" else "shop"
		enter_interior(ik, poi)
		return
	match action:
		"exit":
			var to := str(o.data.get("to", "overworld"))
			if to == "overworld":
				enter_overworld(str(GameState.zone_region))
			elif to == "back":
				enter_fixed(CultSystem.return_map())
			else:
				enter_fixed(to)
		"shop":
			if hud and hud.has_method("open_shop"):
				hud.open_shop(o)
		"study":
			_study(o)
		"deity":
			QuestSystem.on_interact(str(poi.get("id", "")))
			if hud and hud.has_method("open_panel"):
				hud.open_panel("deities")
		"oracle":
			QuestSystem.on_interact(str(poi.get("id", "")))
			if hud and hud.has_method("show_divine_vision"):
				var god: Dictionary = DeitySystem.god_by_name("黑夜女神")
				if god.is_empty() and not DeitySystem.all().is_empty():
					god = DeitySystem.all()[0]
				hud.show_divine_vision(god)
		"church":
			if GameState.money >= 5:
				GameState.money -= 5
				player.heal(player.hp_max * 0.5)
				GameState.change_sanity(12.0)
				GameState.reduce_madness(5.0)
				notify("你在教堂里坐了一会儿。灵性平静下来。", "heal")
			else:
				notify("牧师看了你一眼：『主不拒绝穷人，但灯油要钱。』", "warn")
		"tavern":
			if GameState.money >= 4:
				GameState.money -= 4
				player.heal(player.hp_max)
				player.spirit = player.spirit_max
				WorldClock.fast_forward(360)
				var fed := false
				if GameState.hunger < 70.0:
					GameState.hunger = 70.0
					fed = true
				var rb := EstateSystem.consume_rest_bonus()
				if rb > 0.0:
					GameState.change_sanity(8.0 * rb * 2.0)
					player.heal(player.hp_max * rb)
				Sfx.play("eat")
				notify("你在酒馆睡了一觉%s%s。天亮了。" % ["，老板端来一份热炖肉" if fed else "",
					"，梦里都是自家屋顶的安宁" if rb > 0.0 else ""], "heal")
				if hud and hud.has_method("open_panel"):
					hud.open_panel("party")
			else:
				notify("老板摇了摇头：『两个便士，一个子儿都不能少。』", "warn")
		"service":
			_turn_in_quests()
		"quest":
			var obj := o.obj_id
			QuestSystem.on_interact(obj)
			notify(str(poi.get("desc", "这里有些不对劲。")), "quest")
		"bank":
			if hud: hud.open_panel("bank")
		"stock":
			if hud: hud.open_panel("stock")
		"auction":
			if hud: hud.open_panel("auction")
		"station":
			if hud: hud.open_panel("travel")
		_:
			notify(str(poi.get("desc", "这里没有什么特别的。")), "info")
	Progression.register_acting("explore", 0.2)


## 柜台上直接买卖（室内）
func _use_poi_counter(kind: String, poi: Dictionary) -> void:
	if hud == null:
		return
	match kind:
		"shop", "restaurant":
			var obj := WorldObject.new()
			obj.data = {"action": "shop", "poi": poi}
			if hud.has_method("open_shop"):
				hud.open_shop(obj)
			obj.free()
		"tavern":
			if hud.has_method("open_panel"):
				hud.open_panel("dine")
		_:
			if hud.has_method("open_panel"):
				hud.open_panel(kind)


# ------------------------------------------------------------------ 建筑门（推门进屋，不弹纯文字）

const BUILDING_ENTER_MAP := {
	"church": "church", "tavern": "tavern", "shop": "shop", "bookshop": "bookshop",
	"apothecary": "apothecary", "bank": "bank", "theatre": "theatre", "police": "police",
	"manor": "manor", "tenement": "tenement", "factory": "factory", "carriage": "carriage",
	"clocktower": "study", "intis_ivory": "manor", "port_colonial": "tavern",
	"fortress_sun": "church", "steam_brass": "factory", "lighthouse": "study",
	"warehouse": "warehouse",
}


func _register_building_door(bkey: String, p: Array, b: Dictionary, spr: Sprite2D, w_px: float, h_px: float) -> void:
	var fm0: Dictionary = GameData.fixed_maps.get(map_id, {})
	if bool(fm0.get("interior", false)) or map_id in ["god_realm", "dream_arena", "rift_arena", "cult_ritual"]:
		return
	var center := Vector2((float(p[0]) + 0.5) * TILE, (float(p[1]) + 0.5) * TILE)
	var door_pos := _free_spot_near(center + Vector2(0, h_px * 0.38))
	if not is_walkable(door_pos):
		return
	var kind := str(BUILDING_ENTER_MAP.get(bkey, ""))
	if b.has("enter_kind"):
		kind = str(b.get("enter_kind", ""))
	if kind == "":
		return
	for ob in objects:
		if is_instance_valid(ob) and str(ob.kind) == "poi" and ob.position.distance_to(door_pos) < 72.0:
			return
	var label := str(b.get("label", ""))
	if label == "":
		label = {
			"church": "教堂", "tavern": "酒馆", "shop": "杂货铺", "bookshop": "旧书店",
			"apothecary": "药剂铺", "bank": "银行", "theatre": "剧院", "police": "警务所",
			"manor": "私宅府邸", "tenement": "公寓楼", "factory": "蒸汽工厂", "carriage": "马车行",
			"clocktower": "钟楼值守室", "intis_ivory": "白殿公馆", "port_colonial": "海港旅店",
			"fortress_sun": "太阳圣堂", "steam_brass": "机械工坊", "lighthouse": "灯塔守塔室",
			"warehouse": "货栈仓房",
		}.get(bkey, "宅院")
	var door_id := "bld_door_%d_%d" % [int(p[0]), int(p[1])]
	var poi := {"id": door_id, "name": label, "kind": kind, "pos": [p[0], p[1]]}
	_building_doors.append({"pos": door_pos, "kind": kind, "name": label, "poi": poi})


func nearby_building_door(pos: Vector2 = Vector2.INF) -> Dictionary:
	if pos == Vector2.INF:
		if player == null or not is_instance_valid(player):
			return {}
		pos = player.position
	if mode != "fixed":
		return {}
	var best: Dictionary = {}
	var best_d := 78.0
	for d in _building_doors:
		var dist: float = Vector2(d["pos"]).distance_to(pos)
		if dist < best_d:
			best_d = dist
			best = d
	return best


func set_waypoint(target: Vector2, label_text: String = "") -> void:
	if _waypoint_node != null and is_instance_valid(_waypoint_node):
		_waypoint_node.queue_free()
	var wp = load("res://scripts/world/waypoint_guide.gd").new()
	wp.target = target
	wp.player_ref = player
	wp.world_ref = self
	add_child(wp)
	_waypoint_node = wp
	notify("地面亮起金色引路光轨，跟着光轨自己走过去%s。" % ("（目标：%s）" % label_text if label_text != "" else ""), "guide")


func _auto_set_or_clear_waypoint_near(target_pos: Vector2) -> bool:
	return _building_doors.size() >= 0 and player.position.distance_to(target_pos) < 60.0


func _study(o: WorldObject) -> void:
	var unknown: Array = []
	for lid in GameData.lore.keys():
		if lid not in GameState.known_lore:
			unknown.append(lid)
	if unknown.is_empty():
		notify("这里的书你已经读完了。", "info")
		return
	unknown.sort()
	var pick := str(unknown[absi(o.obj_id.hash() + int(GameState.playtime)) % unknown.size()])
	GameState.learn_lore(pick)
	var l: Dictionary = GameData.lore_entry(pick)
	notify("你读到：%s —— %s" % [str(l.get("title", pick)), str(l.get("summary", ""))], "lore")
	Progression.register_acting("study", 0.8)


func _turn_in_quests() -> void:
	var turned := 0
	for qid in GameState.quest_state.keys():
		var st: Dictionary = GameState.quest_state[qid]
		if str(st.get("status", "")) == "completed":
			QuestSystem.claim(qid)
			turned += 1
	if turned == 0:
		notify("暂时没有可以交付的委托。", "info")


# ------------------------------------------------------------------ 存档

func to_dict() -> Dictionary:
	return {
		"mode": mode,
		"map_id": map_id,
		"region_id": region_id,
		"zone_name": zone_name,
		"player_pos": [player.position.x, player.position.y] if is_instance_valid(player) else [0, 0],
		"run_depth": run_depth,
	}


func from_dict(d: Dictionary) -> void:
	var m := str(d.get("mode", "overworld"))
	var pos_arr: Array = d.get("player_pos", [512, 512])
	var pos := Vector2(float(pos_arr[0]), float(pos_arr[1]))
	if m == "fixed":
		enter_fixed(str(d.get("map_id", "tingen")))
		player.position = pos
	elif m == "interior":
		enter_overworld(str(d.get("region_id", GameState.zone_region)))
	elif m == "roguelike":
		enter_roguelike(int(d.get("run_depth", 1)))
	else:
		enter_overworld(str(d.get("region_id", "loen")), pos)


# ------------------------------------------------------------------ 光照贴图

func _build_light_texture() -> void:
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(size * 0.5, size * 0.5)
	for y in range(size):
		for x in range(size):
			var d: float = Vector2(x - c.x, y - c.y).length() / (size * 0.5)
			var a: float = clampf(1.0 - d, 0.0, 1.0)
			a = a * a * a
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_light_tex = ImageTexture.create_from_image(img)


# ------------------------------------------------------------------ 组织聚会

var gather_return: Dictionary = {}
var active_gathering: String = ""


func _make_gathering_map(d: Dictionary) -> Dictionary:
	var w := 34
	var h := 24
	var tarot := str(d.get("access", "")) == "sefirah"
	var cells: Array = []
	for y in range(h):
		var line: Array = []
		for x in range(w):
			if x == 0 or y == 0 or x == w - 1 or y == h - 1:
				line.append("#")
			else:
				line.append("B")
		cells.append(line)
	# 中央长桌（不可穿过）
	for y in range(9, 15):
		for x in range(13, 22):
			cells[y][x] = "T"
	# 主持人席位
	for x in range(15, 20):
		cells[5][x] = "T"
	# 门口两侧的屏风
	for y in range(18, 22):
		cells[y][11] = "#"
		cells[y][23] = "#"
	var rows: Array = []
	for y in range(h):
		var line := ""
		for x in range(w):
			line += str(cells[y][x])
		rows.append(line)
	var decor: Array = [
		{"kind": "lamp", "pos": [5.0, 6.0], "scale": 0.9},
		{"kind": "lamp", "pos": [29.0, 6.0], "scale": 0.9},
		{"kind": "lamp", "pos": [5.0, 16.0], "scale": 0.9},
		{"kind": "lamp", "pos": [29.0, 16.0], "scale": 0.9},
		{"kind": "crate", "pos": [3.0, 20.0], "scale": 0.8},
		{"kind": "barrel", "pos": [31.0, 20.0], "scale": 0.8},
		{"kind": "bench", "pos": [8.0, 3.0], "scale": 0.9},
		{"kind": "bench", "pos": [26.0, 3.0], "scale": 0.9},
	]
	if tarot:
		decor.append({"kind": "statue", "pos": [4.0, 11.0], "scale": 0.9})
		decor.append({"kind": "statue", "pos": [30.0, 11.0], "scale": 0.9})
	return {
		"id": "gathering", "name": str(d.get("name", "聚会")), "width": w, "height": h,
		"rows": rows, "spawn": [17, 21], "interior": true, "no_scatter": true,
		"legend": {
			"B": {"kind": "floor", "solid": false, "color": "#5b4a5e" if tarot else "#4a4038"},
			"#": {"kind": "wall", "solid": true, "color": "#211d1b"},
			"T": {"kind": "wall", "solid": true, "color": "#3b3340" if tarot else "#5a4636"},
		},
		"decor": decor,
	}


func _add_poly(points: PackedVector2Array, col: Color, z: int = 1) -> void:
	var poly := Polygon2D.new()
	poly.polygon = points
	poly.color = col
	poly.z_index = z
	add_child(poly)
	_prop_nodes.append(poly)


func _add_outline(r: Rect2, col: Color, width: float = 3.0, z: int = 2) -> void:
	var line := Line2D.new()
	line.width = width
	line.default_color = col
	line.closed = true
	line.z_index = z
	line.add_point(r.position)
	line.add_point(Vector2(r.end.x, r.position.y))
	line.add_point(r.end)
	line.add_point(Vector2(r.position.x, r.end.y))
	add_child(line)
	_prop_nodes.append(line)


func _add_disc(center: Vector2, r: float, col: Color, z: int = 2) -> void:
	var pts := PackedVector2Array()
	for i in range(14):
		var a := TAU * float(i) / 14.0
		pts.append(center + Vector2(cos(a), sin(a)) * r)
	_add_poly(pts, col, z)


func _spawn_gathering_furniture(tarot: bool) -> void:
	var wood := Color(0.3, 0.2, 0.14) if not tarot else Color(0.27, 0.25, 0.32)
	var edge := wood.darkened(0.5)
	var runner := Color(0.45, 0.13, 0.15) if not tarot else Color(0.5, 0.42, 0.66)
	var main := Rect2(13 * TILE, 9 * TILE, 9 * TILE, 6 * TILE)
	var desk := Rect2(15 * TILE, 5 * TILE, 5 * TILE, TILE)
	for r in [main, desk]:
		_add_poly(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), wood)
		_add_outline(r, edge, 3.0)
	# 桌旗
	var run := Rect2(main.position.x + 8, main.position.y + main.size.y * 0.5 - 10, main.size.x - 16, 20)
	_add_poly(PackedVector2Array([run.position, Vector2(run.end.x, run.position.y), run.end, Vector2(run.position.x, run.end.y)]),
		Color(runner.r, runner.g, runner.b, 0.85))
	# 椅子
	var seats := [Vector2(11.0, 9.5), Vector2(11.0, 11.5), Vector2(11.0, 13.5), Vector2(11.0, 15.5),
		Vector2(23.0, 9.5), Vector2(23.0, 11.5), Vector2(23.0, 13.5), Vector2(23.0, 15.5)]
	for sp in seats:
		var c: Vector2 = sp * TILE
		var r2 := Rect2(c + Vector2(-15, -11), Vector2(30, 22))
		_add_poly(PackedVector2Array([r2.position, Vector2(r2.end.x, r2.position.y), r2.end, Vector2(r2.position.x, r2.end.y)]),
			wood.darkened(0.25))
		_add_outline(r2, edge, 2.0)
	# 烛台
	for cp in [Vector2(15.5, 10.2), Vector2(20.5, 10.2), Vector2(15.5, 13.8), Vector2(20.5, 13.8), Vector2(17.5, 5.5)]:
		var pos: Vector2 = cp * TILE
		_add_disc(pos, 11.0, Color(1.0, 0.72, 0.32, 0.16))
		_add_disc(pos, 4.0, Color(0.95, 0.82, 0.55))
		_add_disc(pos + Vector2(0, -3), 2.2, Color(1.0, 0.95, 0.7))


func _spawn_plain_npc(nm: String, role: String, sprite_key: String, pos: Vector2) -> NPCActor:
	var n := NPCActor.new()
	n.position = pos
	add_child(n)
	n.npc_id = "plain_%d" % randi()
	n.display_name = nm
	n.role = role
	n.team = Actor.Team.NEUTRAL
	n.creature_type = "human"
	n.visual_shape = "human"
	n.visual_color = Color(0.4, 0.38, 0.45)
	n.configure(nm, Actor.Team.NEUTRAL, 150.0, 12.0, 3.0, 0.0)
	n.sprite_key = sprite_key
	n.sprite_height = 54.0
	n.refresh_sprite()
	add_actor(n)
	npcs.append(n)
	return n


func _free_spot_near(center: Vector2) -> Vector2:
	for r in range(1, 9):
		for i in range(12):
			var ang := TAU * float(i) / 12.0
			var p := center + Vector2(cos(ang), sin(ang)) * float(r) * TILE
			if is_walkable(p):
				return p
	return center


func _spawn_informants(mid: String) -> void:
	for inf in GatheringSystem.informants:
		if str(inf.get("map_id", "")) != mid:
			continue
		var off: Array = inf.get("offset", [2, 2])
		var pos := _player_spawn + Vector2(float(off[0]), float(off[1])) * TILE
		if not is_walkable(pos):
			pos = _free_spot_near(_player_spawn)
		var n := _spawn_plain_npc(str(inf.get("name", "线人")), str(inf.get("role", "线人")),
			str(inf.get("sprite", "inf_newsboy")), pos)
		n.set_meta("informant_id", str(inf.get("id", "")))


func enter_gathering(gid: String) -> bool:
	var d: Dictionary = GatheringSystem.def(gid)
	if d.is_empty():
		notify("没有这场聚会。", "warn")
		return false
	var acc: Dictionary = GatheringSystem.access_state(gid)
	if not bool(acc.get("ok", false)):
		notify(str(acc.get("reason", "现在进不去。")), "warn")
		return false
	if mode == "gathering" or mode == "action" or mode == "roguelike":
		notify("你现在没法去参加聚会。", "warn")
		return false
	var fee := int(d.get("fee", 0))
	if fee > 0:
		GameState.money -= fee
	GatheringSystem.mark_attended(gid)
	gather_return = {"mode": mode, "map_id": map_id, "region": region_id, "pos": player.position}
	_clear_zone()
	active_gathering = gid
	mode = "gathering"
	map_id = "gathering_" + gid
	zone_name = str(d.get("name", "聚会"))
	region_id = GatheringSystem.region_of(gid)
	map_w = 34
	map_h = 24
	var map := _make_gathering_map(d)
	var tiles := _parse_fixed(map)
	chunks.setup_grid(tiles, map_w, map_h)
	player.position = Vector2(17.0, 21.0) * TILE
	_player_spawn = player.position
	var tarot := str(d.get("access", "")) == "sefirah"
	_spawn_decor(map)
	_spawn_gathering_furniture(tarot)
	_rebuild_safe_zones()
	GameState.enter_zone(map_id, zone_name, "gathering")
	_refresh_camera_limits()
	_update_lighting()
	if not tarot:
		var host := _spawn_plain_npc(str(d.get("host", "主持人")), str(d.get("host_title", "主持者")),
			str(d.get("host_sprite", "merchant")), Vector2(17.0, 7.0) * TILE)
		host.set_meta("gather_id", gid)
		host.set_meta("gather_role", "host")
	else:
		var desk := _add_object("poi", "tarot_desk", "青铜长桌（愚者席位）", Vector2(17.0, 6.5) * TILE,
			{"action": "gather_host"})
		desk.z_index = 2
	var ses: Dictionary = GatheringSystem.session(gid)
	var seats := [Vector2(11.0, 9.5), Vector2(11.0, 11.5), Vector2(11.0, 13.5), Vector2(11.0, 15.5),
		Vector2(23.0, 9.5), Vector2(23.0, 11.5), Vector2(23.0, 13.5), Vector2(23.0, 15.5)]
	var members: Array = ses.get("members", [])
	for i in range(mini(members.size(), seats.size())):
		var m: Dictionary = members[i]
		var n := _spawn_plain_npc(str(m.get("alias", "参与者")), "聚会成员",
			str(m.get("sprite", "gather_mask_m")), seats[i] * TILE)
		n.set_meta("gather_id", gid)
		n.set_meta("gather_role", "member")
		n.set_meta("gather_slot", int(m.get("slot", i)))
	var servant := _spawn_plain_npc("侍者", "传递物品", "npc_female", Vector2(17.0, 19.0) * TILE)
	servant.set_meta("gather_id", gid)
	servant.set_meta("gather_role", "servant")
	var door := _add_object("poi", "gather_exit", "离开聚会", Vector2(17.0, 22.4) * TILE, {"action": "gather_exit"})
	door.z_index = 2
	if fee > 0:
		notify("你交了 %d 便士入场费。" % fee, "trade")
	notify("你走进了%s。" % str(d.get("place", "会场")), "info")
	notify(str(d.get("intro_line", "")), "mystic")
	return true


func exit_gathering() -> void:
	if mode != "gathering":
		return
	var gid := active_gathering
	active_gathering = ""
	var ret: Dictionary = gather_return
	gather_return = {}
	var ambush := gid != "" and GatheringSystem.ambush_expected(gid)
	var pos: Vector2 = ret.get("pos", player.position)
	if str(ret.get("mode", "")) == "fixed" and GameData.fixed_maps.has(str(ret.get("map_id", ""))):
		enter_fixed(str(ret.get("map_id", "")))
	else:
		enter_overworld(str(ret.get("region", GameState.zone_region)), pos)
	if is_walkable(pos):
		player.position = pos
	if ambush:
		var d: Dictionary = GatheringSystem.def(gid)
		var tier := int(d.get("tier", 0))
		var templates := ["thug", "cult_zealot", "mad_beyonder"]
		var tpl: String = templates[clampi(tier, 0, 2)]
		for i in range(3):
			var p := _free_spot_near(player.position + Vector2(0, 96))
			_spawn_enemy(tpl, p, 1.0, true)
		notify("你被盯上了——有人在散场后缀上了你。", "bad")
	else:
		notify("你安全地离开了聚会。", "info")


# ------------------------------------------------------------------ 室内场景
## 商店 / 餐馆 / 银行 / 酒馆 / 交易所 / 拍卖行 / 房产中介 / 马车行都是可走进去的室内地图：
## 有柜台、桌椅、老板与客人，柜台交互才开买卖面板，餐桌可以直接坐下吃东西。

var interior_return: Dictionary = {}
var interior_kind: String = ""
var _zoom_before_interior: float = 0.0



# ------------------------------------------------------------------ 私人车驾与入座吃饭、街头日常

var _carriage_rig: Node2D = null
var _hoof_accum: float = 0.0
var _meal_node: Node2D = null
var _meal_item_id: String = ""
var _meal_bites: int = 0
var _meal_from_bag: bool = false
var _interior_tables: Array = []
var current_home_prop_id: String = ""
var home_preview: bool = false


func _spawn_street_life(map: Dictionary) -> void:
	if bool(map.get("arena", false)) or map.get("pois", []).is_empty():
		return
	if not TransitSystem.is_public_destination(map_id):
		return
	var nb_pos := _free_spot_near(_player_spawn + Vector2(125, -35))
	var nb = _spawn_plain_npc("报童小汤姆", "报童", "inf_newsboy", nb_pos)
	if nb != null:
		nb.set_meta("vendor_role", "news_boy")
	var bg_pos := _free_spot_near(_player_spawn + Vector2(-130, -35))
	var bg = _spawn_plain_npc("街角老乞丐", "乞丐", "p_m_worker", bg_pos)
	if bg != null:
		bg.set_meta("vendor_role", "beggar")
		bg.modulate = Color(0.78, 0.74, 0.7)


func mount_carriage() -> Dictionary:
	if GameState.flags.get("riding_carriage", false):
		return {"ok": true, "message": "已在车上。"}
	if mode not in ["fixed", "overworld"] or bool(GameState.flags.get("in_transit", false)):
		return {"ok": false, "message": "只能在城市街道或野外驾车上路（室内与车厢内请先步行）。"}
	var best := EstateSystem.best_carriage()
	if best.is_empty():
		return {"ok": false, "message": "你还没有私人车骑，可去「马车行」买一辆自行车、私人双轮马车或蒸汽汽车。"}
	var cid := str(best["id"])
	GameState.flags["riding_carriage"] = true
	GameState.flags["riding_cid"] = cid
	var mult := 1.4
	if cid == "car_private_hansom":
		mult = 1.68
	elif cid == "car_steam":
		mult = 1.92
	GameState.flags["ride_speed_mult"] = mult
	_spawn_rig_node(cid)
	if is_instance_valid(player):
		player.visible = false
	Sfx.play("hoof")
	Sfx.haptic("tap")
	notify("你登上了%s——用摇杆驾驭它穿街过巷，想停下时点屏幕下方的「下车」。" % str(best["name"]), "good")
	return {"ok": true, "message": "已上车"}


func _spawn_rig_node(cid: String) -> void:
	if _carriage_rig != null and is_instance_valid(_carriage_rig):
		_carriage_rig.queue_free()
	_carriage_rig = load("res://scripts/world/carriage_rig.gd").new()
	_carriage_rig.set("ride_kind", cid)
	_carriage_rig.set("heading", player.facing.angle())
	_carriage_rig.z_index = player.z_index - 1
	add_child(_carriage_rig)
	_carriage_rig.position = player.position


func dismount_carriage(silent: bool = false) -> void:
	var was_riding := bool(GameState.flags.get("riding_carriage", false))
	GameState.flags.erase("riding_carriage")
	GameState.flags.erase("ride_speed_mult")
	GameState.flags.erase("riding_cid")
	if _carriage_rig != null and is_instance_valid(_carriage_rig):
		_carriage_rig.queue_free()
	_carriage_rig = null
	if is_instance_valid(player):
		player.visible = true
	if was_riding and not silent:
		Sfx.play("door", 0.6)
		notify("你勒住车缰稳稳落地，双脚踩回了石板路。", "info")


func _update_carriage_rig(delta: float) -> void:
	var riding := bool(GameState.flags.get("riding_carriage", false))
	if riding and mode not in ["fixed", "overworld"]:
		dismount_carriage(true)
		return
	if riding and (_carriage_rig == null or not is_instance_valid(_carriage_rig)):
		_spawn_rig_node(str(GameState.flags.get("riding_cid", "car_private_hansom")))
	if riding and _carriage_rig != null and is_instance_valid(_carriage_rig) and is_instance_valid(player):
		var vel: Vector2 = player.get("_vel")
		var is_moving := vel.length() > 22.0
		var face := vel.normalized() if is_moving else player.facing
		_carriage_rig.call("tick_at", player.position, face, is_moving, delta)
		if is_moving:
			_hoof_accum += delta
			var interval := 0.22 if str(GameState.flags.get("riding_cid", "")) == "car_private_hansom" else 0.4
			if _hoof_accum >= interval:
				_hoof_accum = 0.0
				if str(GameState.flags.get("riding_cid", "")) == "car_private_hansom":
					Sfx.play("hoof", 0.42)


func start_seated_meal(item_id: String, price: int, from_bag: bool = false) -> Dictionary:
	if not (mode == "interior" and interior_kind in ["restaurant", "tavern", "home"]):
		return {"ok": false, "message": "要坐在餐馆、酒馆或自家餐桌旁，才能这样点热菜慢慢吃。"}
	if bool(GameState.flags.get("sitting_at_table", false)):
		return {"ok": false, "message": "你已经在桌边吃着了，先把眼前这盘吃完吧。"}
	var it: Dictionary = GameData.item(item_id)
	if it.is_empty() or float(SurvivalSystem.food_value(item_id)) <= 0.0:
		return {"ok": false, "message": "这不是能端上桌吃的食物。"}
	if from_bag:
		if GameState.inventory.count_of(item_id) < 1:
			return {"ok": false, "message": "背包里没有这份食物了。"}
		if not GameState.remove_item(item_id, 1):
			return {"ok": false, "message": "取出食物时出了点差错。"}
	else:
		if GameState.money < price:
			return {"ok": false, "message": "钱不够：这道菜要 %d 便士。" % price}
		GameState.money -= price
	# 找最近的餐桌，走到桌边椅子上坐下
	var table_pos := Vector2(player.position.x, player.position.y)
	var best_d := 1.0e12
	for tv in _interior_tables:
		var tc := (tv as Vector2) * TILE
		var d := tc.distance_to(player.position)
		if d < best_d:
			best_d = d
			table_pos = tc
	var chair := table_pos + Vector2(0, 30)
	for cand in [table_pos + Vector2(0, 30), table_pos + Vector2(34, 0), table_pos + Vector2(-34, 0)]:
		if is_walkable(cand as Vector2):
			chair = cand
			break
	player.position = chair
	player.facing = (table_pos - chair).normalized() if table_pos.distance_to(chair) > 1.0 else Vector2(0, -1)
	player.set("_vel", Vector2.ZERO)
	GameState.flags["sitting_at_table"] = true
	_meal_item_id = item_id
	_meal_bites = 5
	_meal_from_bag = from_bag
	if _meal_node != null and is_instance_valid(_meal_node):
		_meal_node.queue_free()
	_meal_node = load("res://scripts/world/meal_plate_node.gd").new()
	_meal_node.set("item_id", item_id)
	_meal_node.set("bites_left", 5)
	add_child(_meal_node)
	_meal_node.position = table_pos
	Sfx.play("eat", 0.7)
	notify("热腾腾的「%s」端到了桌上。你拉开椅子坐下，点「吃一口」慢慢品尝。" % str(it.get("name", item_id)), "good")
	return {"ok": true, "message": "已上桌入座"}


func take_meal_bite() -> Dictionary:
	if _meal_node == null or not is_instance_valid(_meal_node) or _meal_bites <= 0:
		return {"ok": false, "message": "桌上现在没有正在吃的菜。"}
	var it: Dictionary = GameData.item(_meal_item_id)
	var food_v := float(SurvivalSystem.food_value(_meal_item_id))
	if SurvivalSystem.needs_food():
		GameState.hunger = clampf(GameState.hunger + food_v / 5.0, 0.0, 100.0)
	var heal_amt := float(it.get("heal", 0.0)) / 5.0
	if heal_amt > 0.0 and is_instance_valid(player):
		player.heal(heal_amt)
	if it.has("sanity"):
		GameState.change_sanity(float(it.get("sanity", 0.0)) / 5.0)
	if it.has("spirit") and float(it["spirit"]) > 0.0:
		GameState.restore_spirit(float(it["spirit"]) / 5.0)
	WorldClock.fast_forward(4)
	_meal_bites -= 1
	_meal_node.set("bites_left", _meal_bites)
	_meal_node.set("pulse", 1.0)
	Sfx.play("eat", 0.85)
	Sfx.haptic("tap")
	if has_method("float_text"):
		float_text(player.position + Vector2(0, -38), "好吃！+%d" % int(round(food_v / 5.0)), Color(1.0, 0.86, 0.5), 12)
	if _meal_bites <= 0:
		GameState.change_sanity(3.0)
		GameState.reduce_madness(2.0)
		QuestSystem.on_action("eat_hot_meal")
		notify("光盘了！你把最后一口吃得干干净净，满足地靠上椅背（额外理智 +3、疯狂 -2）。", "heal")
		end_seated_meal(false)
	return {"ok": true, "bites_left": _meal_bites}


func end_seated_meal(pack_leftovers: bool = false) -> void:
	var had_meal := _meal_node != null or bool(GameState.flags.get("sitting_at_table", false))
	if pack_leftovers and _meal_bites > 0 and _meal_item_id != "":
		GameState.add_item(_meal_item_id, 1)
		if had_meal:
			notify("你把没吃完的热菜仔细收回了背包里的食盒。", "info")
	if _meal_node != null and is_instance_valid(_meal_node):
		_meal_node.queue_free()
	_meal_node = null
	_meal_bites = 0
	GameState.flags.erase("sitting_at_table")
	if hud != null and hud.has_method("hide_meal_widget"):
		hud.hide_meal_widget()


const INTERIOR_NAMES := {
	"restaurant": "餐馆", "shop": "杂货铺", "bank": "银行", "tavern": "酒馆",
	"stock": "证券交易所", "auction": "拍卖行", "estate": "房产中介", "carriage": "马车行",
	"church": "教堂圣殿", "study": "书房讲堂", "library": "市立图书馆", "bookshop": "旧书店",
	"apothecary": "草药与药剂铺", "clinic": "诊所", "police": "警务所", "theatre": "剧院",
	"manor": "宅邸客厅", "tenement": "公寓出租屋", "factory": "蒸汽工厂车间", "museum": "博物馆展厅",
	"station": "火车站候车厅", "warehouse": "码头货栈", "home": "私人宅邸内室",
	"detective": "私家侦探事务所",
}

const INTERIOR_KEEPER := {
	"restaurant": ["餐馆老板娘", "npc_cook"], "shop": ["店主", "merchant"],
	"bank": ["银行柜员", "npc_female"], "tavern": ["酒保", "pc_m_sailor"],
	"stock": ["交易员", "npc_male"], "auction": ["拍卖师", "merchant"],
	"estate": ["房产经纪人", "pc_m_detective"], "carriage": ["马车行老板", "p_m_worker"],
	"church": ["圣坛神父", "p_m_priest"], "study": ["老教授", "p_f_scholar"],
	"library": ["图书管理员", "p_f_scholar"], "bookshop": ["旧书店老板", "p_f_scholar"],
	"apothecary": ["药剂师", "merchant"], "clinic": ["坐诊医生", "npc_female"],
	"police": ["值班警员", "npc_police"], "theatre": ["剧院经理", "merchant"],
	"manor": ["宅邸管家", "p_m_priest"], "tenement": ["房东太太", "npc_female"],
	"factory": ["车间工头", "p_m_worker"], "museum": ["讲解员", "pc_m_detective"],
	"station": ["售票员", "npc_police"], "warehouse": ["货栈管事", "p_m_worker"],
	"home": ["老管家", "p_m_priest"],
	"detective": ["侦探社社长哈维", "pc_m_detective"],
}


func _interior_map(kind: String, title: String) -> Dictionary:
	var w := 22
	var h := 15
	var cells: Array = []
	for y in range(h):
		var line: Array = []
		for x in range(w):
			if x == 0 or y == 0 or x == w - 1 or y == h - 1:
				line.append("#")
			else:
				line.append("B")
		cells.append(line)
	# 开门：底部中间
	for x in range(10, 13):
		cells[h - 1][x] = "D"
	# 柜台（教堂/剧院/车站/民居不设商店柜台，改用圣坛、舞台或讲台）
	var counter_y := 3
	var has_counter := kind not in ["church", "theatre", "station", "tenement", "museum", "study", "library", "manor", "factory", "police", "clinic", "home"]
	if has_counter:
		for x in range(4, 18):
			cells[counter_y][x] = "T"
		for x in range(10, 13):
			cells[counter_y][x] = "B"
	else:
		# 圣坛 / 讲台 / 舞台后桌
		for x in range(9, 14):
			cells[2][x] = "T"
	var tables: Array = []
	match kind:
		"restaurant", "tavern":
			for tx in [5, 15]:
				for ty in [7, 11]:
					cells[ty][tx] = "T"
					tables.append(Vector2(tx, ty))
		"bank":
			for x in [7, 14]:
				for y in range(3, 6):
					cells[y][x] = "#"
			tables.append(Vector2(6, 5))
			tables.append(Vector2(13, 5))
		"shop":
			for y in range(6, 12):
				cells[y][2] = "T"
				cells[y][19] = "T"
		"auction":
			for x in [2, 3, 18, 19]:
				for y in [8, 9]:
					cells[y][x] = "#"
		"estate":
			cells[9][6] = "T"
			cells[9][15] = "T"
			tables.append(Vector2(6, 9))
			tables.append(Vector2(15, 9))
		"carriage":
			cells[10][6] = "T"
			cells[10][15] = "T"
		"church":
			for ty in [6, 8, 10]:
				for tx in [5, 15]:
					cells[ty][tx] = "T"
					tables.append(Vector2(tx, ty))
		"theatre":
			for ty in [7, 9, 11]:
				for tx in [4, 7, 15, 18]:
					cells[ty][tx] = "T"
					tables.append(Vector2(tx, ty))
		"station":
			for tx in [5, 15]:
				cells[8][tx] = "T"
				tables.append(Vector2(tx, 8))
		"tenement":
			cells[7][6] = "T"
			cells[7][15] = "T"
			tables.append(Vector2(6, 7))
			tables.append(Vector2(15, 7))
		"library", "study", "bookshop":
			for tx in [2, 19]:
				for ty in range(4, 12):
					cells[ty][tx] = "T"
			if kind in ["study", "library"]:
				cells[9][8] = "T"
				cells[9][13] = "T"
				tables.append(Vector2(8, 9))
		"museum":
			for px in [5, 10, 15]:
				for py in [7, 10]:
					cells[py][px] = "#"
		"clinic":
			for ty in [6, 9]:
				cells[ty][5] = "T"
				cells[ty][16] = "T"
		"factory":
			for tx in [5, 10, 15]:
				for ty in [6, 9]:
					cells[ty][tx] = "T"
		"detective":
			cells[9][6] = "T"
			cells[9][15] = "T"
			tables.append(Vector2(6, 9))
			tables.append(Vector2(15, 9))
		"home":
			cells[5][3] = "T"
			cells[6][3] = "T"
			cells[3][18] = "T"
			cells[3][19] = "T"
			cells[10][16] = "T"
			cells[10][17] = "T"
			cells[9][11] = "T"
			tables.append(Vector2(11, 9))
	var rows: Array = []
	for y in range(h):
		var line := ""
		for x in range(w):
			line += str(cells[y][x])
		rows.append(line)
	var decor: Array = [
		{"kind": "lamp", "pos": [3.0, 3.0], "scale": 0.9},
		{"kind": "lamp", "pos": [24.0, 3.0], "scale": 0.9},
		{"kind": "lamp", "pos": [3.0, 17.0], "scale": 0.9},
		{"kind": "lamp", "pos": [24.0, 17.0], "scale": 0.9},
		{"kind": "crate", "pos": [2.5, 18.0], "scale": 0.7},
		{"kind": "barrel", "pos": [25.5, 18.0], "scale": 0.7},
		{"kind": "bench", "pos": [10.0, 2.0], "scale": 0.8},
		{"kind": "bench", "pos": [18.0, 2.0], "scale": 0.8},
	]
	return {
		"id": "interior_" + kind, "name": title, "width": w, "height": h,
		"rows": rows, "spawn": [11, 12], "interior": true, "no_scatter": true,
		"legend": {
			"B": {"kind": "floor", "solid": false, "color": "#4a3c30"},
			"#": {"kind": "wall", "solid": true, "color": "#221d19"},
			"T": {"kind": "wall", "solid": true, "color": "#5a4636"},
			"D": {"kind": "door", "solid": false, "color": "#6a5230"},
		},
		"decor": decor,
		"tables": tables,
	}


func enter_interior(kind: String, poi: Dictionary = {}, from_obj = null) -> bool:
	if mode in ["action", "roguelike", "gathering"]:
		notify("现在不适合进店。", "warn")
		return false
	if kind in ["manor", "tenement"] and not bool(poi.get("preview", false)) and not bool(poi.get("force_other_home", false)) and mode != "interior" and EstateSystem.owned_in_region(GameState.zone_region):
		var oh_list := DailyLifeSystem.owned_props_in_current_region()
		if not oh_list.is_empty():
			var hd: Dictionary = oh_list[0]
			kind = "home"
			poi = {"id": "myhome_" + str(hd["id"]), "name": str(hd["name"]), "prop_id": str(hd["id"]), "preview": false}
	var title := str(poi.get("name", INTERIOR_NAMES.get(kind, "屋内")))
	var map := _interior_map(kind, title)
	interior_return = {"mode": mode, "map_id": map_id, "region": region_id, "pos": player.position}
	interior_kind = kind
	current_home_prop_id = str(poi.get("prop_id", ""))
	home_preview = bool(poi.get("preview", false))
	_clear_zone()
	_fixed_spawn_defs.clear()
	mode = "interior"
	map_id = "interior_%s_%s" % [kind, str(poi.get("id", "x"))]
	zone_name = title
	region_id = GameState.zone_region
	map_w = int(map.get("width", 22))
	map_h = int(map.get("height", 15))
	var tiles := _parse_fixed(map)
	chunks.setup_grid(tiles, map_w, map_h)
	_interior_tables = (map.get("tables", []) as Array).duplicate(true)
	player.position = Vector2(11.5, 12.2) * TILE
	_zoom_before_interior = zoom_level
	set_zoom(1.45, true)
	if camera and camera.get_parent() == player:
		camera.reparent(self, false)
	camera.position = Vector2(map_w, map_h) * TILE * 0.5
	if camera.has_method("reset_smoothing"):
		camera.reset_smoothing()
	_player_spawn = player.position
	_spawn_decor(map)
	_spawn_interior_furniture(kind, map)
	_rebuild_safe_zones()
	GameState.enter_zone(map_id, title, "interior")
	# 存档安全：室内只记录为门外主地图（读档回到推门前的街上，不丢进荒野也不卡室内ID）
	GameState.active_zone = str(interior_return.get("map_id", "")) if str(interior_return.get("mode", "")) == "fixed" else str(GameState.active_zone)
	if GameState.active_zone == map_id:
		GameState.active_zone = ""
	GameState.mode = str(interior_return.get("mode", "fixed")) if GameState.active_zone != "" else "overworld"
	_refresh_camera_limits()
	_update_lighting()
	Sfx.play("door")
	# 柜台：交互开面板
	var counter_pos := Vector2(10.5, 4.1) * TILE
	var counter_label := "%s柜台" % title
	var counter_act := "service_desk"
	if kind in ["shop", "restaurant"]:
		counter_act = "shop"
	elif kind in ["bank", "stock", "auction", "tavern"]:
		counter_act = kind
	elif kind == "home":
		counter_label = "管家账簿"
		counter_pos = Vector2(11.5, 2.4) * TILE
		counter_act = "service_desk"
	elif str(poi.get("secret_oid", "")) != "":
		counter_label = "接头密约与暗号（点此交谈）"
	elif kind == "detective":
		counter_label = "委托受理台"
		counter_act = "detective_board"
		counter_pos = Vector2(11.5, 3.5) * TILE
		counter_pos = Vector2(11.5, 3.5) * TILE
		counter_label = "圣坛与忏悔室"
	elif kind in ["theatre", "station", "police", "clinic"]:
		counter_label = "%s服务台" % title
		counter_pos = Vector2(11.5, 4.2) * TILE
	var counter := _add_object("poi", "counter", counter_label, counter_pos,
		{"action": counter_act, "poi": poi})
	counter.z_index = 2
	if kind == "detective":
		_add_object("poi", "wanted_board_poi", "警方与海军通缉榜", Vector2(3.2, 5.4) * TILE, {"action": "wanted_board", "poi": {}})
		_add_object("poi", "deduce_desk_poi", "演绎推理书桌", Vector2(18.6, 11.5) * TILE, {"action": "detective_deduce", "poi": {}})
	elif kind in ["tavern", "restaurant"]:
		_add_object("poi", "race_desk_poi", "赛马博彩投注台", Vector2(3.2, 5.2) * TILE, {"action": "open_race", "poi": {}})
		_add_object("poi", "lottery_desk_poi", "罗塞尔乐透彩票柜", Vector2(18.8, 5.2) * TILE, {"action": "open_lottery", "poi": {}})
	# 老板 / 柜员
	var keeper_def: Array = INTERIOR_KEEPER.get(kind, ["店主", "merchant"])
	if str(poi.get("secret_oid", "")) != "":
		keeper_def = ["蒙面接头人", "gather_mask_m"]
	var kpos := Vector2(11.5, 1.5) * TILE if not (kind in ["church", "theatre", "station", "police", "clinic", "tenement", "manor", "factory", "museum", "study", "library", "home", "detective"]) else Vector2(13.5, 3.5) * TILE
	if str(poi.get("secret_oid", "")) != "":
		kpos = Vector2(10.5, 3.5) * TILE
	var keeper := _spawn_plain_npc(str(keeper_def[0]), "接头人" if str(poi.get("secret_oid", "")) != "" else "店员", str(keeper_def[1]), kpos)
	keeper.set_meta("interior_keeper", "secret_host" if str(poi.get("secret_oid", "")) != "" else kind)
	keeper.set_meta("interior_poi", poi)
	# 客人 / 职员（画面不空）
	var guests := {
		"restaurant": [["食客", "npc_male", Vector2(5.0, 8.0)], ["食客", "npc_female", Vector2(15.0, 8.0)]],
		"tavern": [["酒客", "npc_male", Vector2(5.0, 12.0)], ["酒客", "npc_female", Vector2(15.0, 12.0)]],
		"bank": [["排队的市民", "npc_male", Vector2(8.0, 6.4)], ["排队的市民", "npc_female", Vector2(15.0, 6.4)]],
		"shop": [["顾客", "npc_female", Vector2(5.0, 8.0)]],
		"stock": [["经纪人", "npc_male", Vector2(6.0, 7.0)], ["看盘的绅士", "npc_male", Vector2(16.0, 7.0)]],
		"auction": [["举牌人", "gather_mask_m", Vector2(6.0, 11.0)], ["举牌人", "gather_mask_f", Vector2(16.0, 11.0)]],
		"estate": [["看房的夫妇", "npc_female", Vector2(9.0, 10.0)]],
		"carriage": [["车夫", "p_m_worker", Vector2(9.0, 11.2)]],
		"church": [["忏悔信徒", "pc_f_worker", Vector2(6.0, 9.2)], ["老教友", "p_m_worker", Vector2(15.0, 7.2)]],
		"tavern_extra": [],
		"detective": [["焦急的委托人", "npc_male", Vector2(7.0, 7.4)], ["翻阅卷宗的助手", "p_f_scholar", Vector2(15.4, 7.0)]],
		"theatre": [["看戏绅士", "pc_m_detective", Vector2(7.0, 9.2)], ["看戏淑女", "pc_f_noble", Vector2(15.0, 11.2)]],
		"station": [["候车旅客", "p_m_worker", Vector2(6.0, 8.2)], ["抱孩子的妇人", "npc_female", Vector2(16.0, 8.2)]],
		"police": [["报案市民", "pc_m_detective", Vector2(7.5, 5.8)]],
		"clinic": [["候诊病人", "pc_f_worker", Vector2(8.5, 8.0)]],
		"manor": [["来访绅士", "pc_m_detective", Vector2(6.5, 8.0)]],
		"library": [["借阅学生", "p_f_scholar", Vector2(6.0, 8.0)], ["查资料的老者", "p_m_priest", Vector2(15.5, 8.0)]],
		"study": [["听讲学生", "p_f_scholar", Vector2(7.0, 10.0)]],
		"factory": [["工人", "p_m_worker", Vector2(8.0, 11.0)], ["女工", "pc_f_worker", Vector2(15.0, 11.0)]],
		"museum": [["参观学者", "p_f_scholar", Vector2(8.0, 8.0)]],
		"warehouse": [["搬运工人", "p_m_worker", Vector2(8.0, 10.0)]],
	}
	for g in guests.get(kind, []):
		_spawn_plain_npc(str(g[0]), "路人", str(g[1]), (g[2] as Vector2) * TILE)
	# 餐桌：可坐下吃饭
	# 只有餐饮场所的桌子是「吃饭」；教堂与剧院与车站的是坐下休息；其余家具不弹假按钮
	var table_action := ""
	var table_name := "座位"
	if kind in ["restaurant", "tavern"]:
		table_action = "dine"
		table_name = "餐桌"
	elif kind in ["church", "theatre", "station", "tenement"]:
		table_action = "sit_rest"
		table_name = {"church": "祈祷长椅", "theatre": "观众席", "station": "候车长椅", "tenement": "壁炉座椅"}[kind]
	elif kind == "home":
		table_action = "home_dine"
		table_name = "自家餐桌"
	for tpos in map.get("tables", []):
		if table_action == "":
			continue
		var tp: Vector2 = tpos
		var tbl := _add_object("poi", "table_%d_%d" % [int(tp.x), int(tp.y)], table_name, tp * TILE + Vector2(0, 26),
			{"action": table_action, "poi": poi})
		tbl.z_index = 1
	if kind == "home":
		var bed_o := _add_object("poi", "home_bed", "柔软大床", Vector2(4.8, 7.4) * TILE, {"action": "home_bed"})
		bed_o.z_index = 3
		var stove_o := _add_object("poi", "home_stove", "铸铁灶台", Vector2(18.3, 4.8) * TILE, {"action": "home_stove"})
		stove_o.z_index = 3
		var desk_o := _add_object("poi", "home_study", "书房书桌", Vector2(17.2, 11.6) * TILE, {"action": "home_study"})
		desk_o.z_index = 3
	# 出口：靠近门内侧偏右一点，避开屏幕正下方技能组页签按钮
	var door := _add_object("poi", "interior_exit", "出门", Vector2(14.4, 12.6) * TILE, {"action": "interior_exit"})
	door.z_index = 2
	notify("你走进了%s。" % title, "info")
	return true


func _spawn_interior_furniture(kind: String, map: Dictionary) -> void:
	var wood := Color(0.31, 0.21, 0.14)
	var edge := wood.darkened(0.45)
	# 柜台台面
	var cbar := Rect2(4 * TILE, 3 * TILE + 6, 14 * TILE, TILE - 12)
	_add_poly(PackedVector2Array([cbar.position, Vector2(cbar.end.x, cbar.position.y), cbar.end, Vector2(cbar.position.x, cbar.end.y)]), wood)
	_add_outline(cbar, edge, 2.5)
	# 台面上的器物
	for cx in range(5, 18, 3):
		_add_disc(Vector2(float(cx) * TILE + 16, 3 * TILE + 16), 4.0, Color(0.85, 0.78, 0.55))
	# 地板木条
	for y in range(1, 14, 1):
		var col := Color(0.28, 0.22, 0.17, 0.25) if y % 2 == 0 else Color(0.33, 0.26, 0.2, 0.18)
		_add_poly(PackedVector2Array([
			Vector2(1, y * TILE), Vector2(21 * TILE, y * TILE),
			Vector2(21 * TILE, y * TILE + 2), Vector2(1, y * TILE + 2)]), col, 0)
	# 餐桌与椅
	for tpos in map.get("tables", []):
		var p: Vector2 = (tpos as Vector2) * TILE
		var r := Rect2(p + Vector2(-26, -16), Vector2(52, 32))
		_add_poly(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), wood.lightened(0.08))
		_add_outline(r, edge, 2.0)
		_add_disc(p + Vector2(0, -2), 3.0, Color(0.9, 0.82, 0.6, 0.9))
		for off in [Vector2(-34, 0), Vector2(34, 0), Vector2(0, 30)]:
			_add_disc(p + off, 7.0, Color(0.24, 0.16, 0.12))
	# 侦探事务所：深绿地毯、绿罩台灯暖光、卷宗铁柜
	if kind == "detective":
		var rug := Rect2(5 * TILE, 6 * TILE, 12 * TILE, 7 * TILE)
		_add_poly(PackedVector2Array([rug.position, Vector2(rug.end.x, rug.position.y), rug.end, Vector2(rug.position.x, rug.end.y)]), Color(0.14, 0.28, 0.22, 0.55), 0)
		_add_outline(rug, Color(0.55, 0.45, 0.22, 0.6), 2.0)
		for lp in [Vector2(6.5, 9.0), Vector2(15.5, 9.0), Vector2(11.5, 3.5)]:
			_add_disc((lp as Vector2) * TILE + Vector2(10, -6), 34.0, Color(0.95, 0.85, 0.45, 0.12), 0)
			_add_disc((lp as Vector2) * TILE + Vector2(10, -8), 5.0, Color(0.3, 0.65, 0.4, 0.95), 2)
		for fx in [2.2, 19.2]:
			var cab := Rect2(float(fx) * TILE - 10, 4.0 * TILE, 22, 66)
			_add_poly(PackedVector2Array([cab.position, Vector2(cab.end.x, cab.position.y), cab.end, Vector2(cab.position.x, cab.end.y)]), Color(0.2, 0.21, 0.23))
			_add_outline(cab, Color(0.5, 0.45, 0.3), 1.5)
	# 酒馆/餐馆：吊灯的光
	if kind in ["restaurant", "tavern"]:
		for lp in [Vector2(7.0, 8.0), Vector2(15.0, 8.0), Vector2(7.0, 12.0), Vector2(15.0, 12.0)]:
			_add_disc((lp as Vector2) * TILE, 44.0, Color(1.0, 0.74, 0.36, 0.07), 0)
	# 银行：保险柜排
	if kind == "bank":
		for bx in range(3, 19, 2):
			var br := Rect2(float(bx) * TILE, 2.2 * TILE, TILE * 1.2, TILE * 0.9)
			_add_poly(PackedVector2Array([br.position, Vector2(br.end.x, br.position.y), br.end, Vector2(br.position.x, br.end.y)]),
				Color(0.22, 0.23, 0.26))
			_add_outline(br, Color(0.5, 0.45, 0.3), 1.5)
	# 马车行：马车剪影
	if kind == "carriage":
		for cp in [Vector2(6.0, 10.0), Vector2(15.0, 10.0)]:
			var c: Vector2 = (cp as Vector2) * TILE
			_add_poly(PackedVector2Array([c + Vector2(-34, -26), c + Vector2(34, -26), c + Vector2(30, 8), c + Vector2(-30, 8)]),
				Color(0.2, 0.16, 0.14))
			_add_outline(Rect2(c + Vector2(-34, -26), Vector2(68, 34)), Color(0.55, 0.44, 0.28), 2.0)
			_add_disc(c + Vector2(-20, 14), 9.0, Color(0.15, 0.13, 0.12))
			_add_disc(c + Vector2(20, 14), 9.0, Color(0.15, 0.13, 0.12))
	# 教堂：圣坛与彩绘玻璃光斑；剧院：红绒舞台；工厂：锅炉蒸汽管；诊所：病床药箱
	if kind == "church":
		_add_disc(Vector2(11.5, 2.3) * TILE, 22.0, Color(1.0, 0.85, 0.42, 0.32), 1)
		for cx in [9.0, 14.0]:
			_add_disc(Vector2(cx, 2.2) * TILE, 4.0, Color(1.0, 0.92, 0.6))
		for wx in [5.5, 11.5, 17.5]:
			_add_poly(PackedVector2Array([Vector2(wx - 1.5, 0.4) * TILE, Vector2(wx + 1.5, 0.4) * TILE,
				Vector2(wx + 3.2, 12.0) * TILE, Vector2(wx - 3.2, 12.0) * TILE]), Color(0.45, 0.62, 0.95, 0.06), 0)
	elif kind == "theatre":
		var stg := Rect2(4 * TILE, 1.6 * TILE, 14 * TILE, TILE * 1.8)
		_add_poly(PackedVector2Array([stg.position, Vector2(stg.end.x, stg.position.y), stg.end, Vector2(stg.position.x, stg.end.y)]), Color(0.42, 0.10, 0.14))
		_add_outline(stg, Color(0.85, 0.68, 0.3), 2.5)
	elif kind == "factory":
		for fx in [4.5, 9.5, 14.5, 18.0]:
			_add_disc(Vector2(fx, 5.0) * TILE, 11.0, Color(0.55, 0.56, 0.6, 0.22), 1)
			_add_disc(Vector2(fx, 5.0) * TILE, 4.5, Color(1.0, 0.62, 0.2, 0.45), 1)
	elif kind == "museum":
		for mpos in [Vector2(5, 7), Vector2(10, 7), Vector2(15, 7), Vector2(5, 10), Vector2(10, 10), Vector2(15, 10)]:
			_add_disc((mpos as Vector2) * TILE + Vector2(16, -14), 7.0, Color(0.8, 0.76, 0.6, 0.65), 2)
	# 拍卖行：拍品台
	if kind == "auction":
		var pod := Rect2(9 * TILE, 9 * TILE, 4 * TILE, TILE)
		_add_poly(PackedVector2Array([pod.position, Vector2(pod.end.x, pod.position.y), pod.end, Vector2(pod.position.x, pod.end.y)]),
			Color(0.36, 0.26, 0.18))
		_add_disc(Vector2(14 * TILE, 10.4 * TILE), 12.0, Color(1.0, 0.8, 0.4, 0.25))
	# 餐馆与酒馆：桌面上铺干净台布、摆瓷盘与热菜杯盏
	if kind in ["restaurant", "tavern"]:
		for tpos2 in map.get("tables", []):
			var tp2: Vector2 = tpos2
			var c2: Vector2 = tp2 * TILE
			_add_poly(PackedVector2Array([c2 + Vector2(-22, -13), c2 + Vector2(22, -13), c2 + Vector2(22, 13), c2 + Vector2(-22, 13)]), Color(0.82, 0.80, 0.74, 0.95))
			_add_disc(c2 + Vector2(-8, -2), 6.0, Color(0.94, 0.92, 0.86))
			_add_disc(c2 + Vector2(-8, -2), 3.6, Color(0.68, 0.38, 0.16))
			_add_disc(c2 + Vector2(11, 3), 3.2, Color(0.58, 0.32, 0.16))
	# 自家宅邸：地毯、木床被褥、铸铁炉膛火光铜锅、壁炉、书柜与挂画
	if kind == "home":
		_add_poly(PackedVector2Array([Vector2(6.5, 7) * TILE, Vector2(14.5, 7) * TILE, Vector2(14.5, 12) * TILE, Vector2(6.5, 12) * TILE]), Color(0.36, 0.12, 0.14, 0.65))
		_add_poly(PackedVector2Array([Vector2(7.2, 7.5) * TILE, Vector2(13.8, 7.5) * TILE, Vector2(13.8, 11.5) * TILE, Vector2(7.2, 11.5) * TILE]), Color(0.48, 0.18, 0.18, 0.45))
		# 床架 + 床垫 + 被子 + 枕头
		var bp := Vector2(3 * TILE - 10, 4.4 * TILE)
		var br := Rect2(bp, Vector2(62, 92))
		_add_poly(PackedVector2Array([br.position, Vector2(br.end.x, br.position.y), br.end, Vector2(br.position.x, br.end.y)]), Color(0.28, 0.16, 0.10))
		_add_poly(PackedVector2Array([br.position + Vector2(6, 6), Vector2(br.end.x - 6, bp.y + 6), br.end - Vector2(6, 6), Vector2(bp.x + 6, br.end.y - 6)]), Color(0.86, 0.84, 0.78))
		_add_poly(PackedVector2Array([Vector2(bp.x + 6, bp.y + 34), Vector2(br.end.x - 6, bp.y + 34), Vector2(br.end.x - 6, br.end.y - 6), Vector2(bp.x + 6, br.end.y - 6)]), Color(0.24, 0.32, 0.46))
		_add_poly(PackedVector2Array([Vector2(bp.x + 10, bp.y + 10), Vector2(bp.x + 26, bp.y + 10), Vector2(bp.x + 26, bp.y + 28), Vector2(bp.x + 10, bp.y + 28)]), Color(0.97, 0.95, 0.9))
		_add_poly(PackedVector2Array([Vector2(bp.x + 34, bp.y + 10), Vector2(bp.x + 50, bp.y + 10), Vector2(bp.x + 50, bp.y + 28), Vector2(bp.x + 34, bp.y + 28)]), Color(0.97, 0.95, 0.9))
		# 厨房灶台与铜锅炉火
		for sx in [18.0, 19.2]:
			var sp := Vector2(sx * TILE, 3 * TILE - 4)
			_add_disc(sp, 18.0, Color(0.14, 0.14, 0.16))
			_add_disc(sp, 9.0, Color(0.66, 0.36, 0.16))
			_add_disc(sp + Vector2(0, 12), 7.0, Color(1.0, 0.48, 0.12, 0.85))
			_add_disc(sp + Vector2(0, -10), 14.0, Color(1.0, 0.8, 0.45, 0.12), 0)
		# 壁炉火焰暖光
		_add_disc(Vector2(11.5, 2.2) * TILE, 56.0, Color(1.0, 0.62, 0.24, 0.13), 0)
		_add_disc(Vector2(11.5, 2.1) * TILE, 12.0, Color(1.0, 0.45, 0.12, 0.85), 1)
		_add_disc(Vector2(11.5, 2.2) * TILE, 7.0, Color(1.0, 0.82, 0.36, 0.95), 1)
		# 墙边书柜与彩色书脊
		for bx2 in [5, 6, 7, 8]:
			_add_poly(PackedVector2Array([Vector2(bx2, 0.7) * TILE, Vector2(bx2 + 0.85, 0.7) * TILE, Vector2(bx2 + 0.85, 1.6) * TILE, Vector2(bx2, 1.6) * TILE]), Color(0.2, 0.14, 0.1))
			_add_poly(PackedVector2Array([Vector2(bx2 + 0.1, 0.85) * TILE, Vector2(bx2 + 0.75, 0.85) * TILE, Vector2(bx2 + 0.75, 1.3) * TILE, Vector2(bx2 + 0.1, 1.3) * TILE]), Color(0.45, 0.2 + 0.08 * bx2, 0.25))
		# 地毯之后再叠画自家餐桌与铺布果盘（避免地毯盖住桌面）
		var htp := Vector2(11, 9) * TILE
		_add_poly(PackedVector2Array([htp + Vector2(-28, -17), htp + Vector2(28, -17), htp + Vector2(28, 17), htp + Vector2(-28, 17)]), wood.lightened(0.1))
		_add_outline(Rect2(htp + Vector2(-28, -17), Vector2(56, 34)), edge, 2.0)
		_add_poly(PackedVector2Array([htp + Vector2(-18, -10), htp + Vector2(18, -10), htp + Vector2(18, 10), htp + Vector2(-18, 10)]), Color(0.88, 0.85, 0.78, 0.95))
		_add_disc(htp + Vector2(0, 0), 5.0, Color(0.86, 0.42, 0.22))
		_add_disc(htp + Vector2(-6, -3), 2.6, Color(0.95, 0.78, 0.24))
		for hoff in [Vector2(-34, 0), Vector2(34, 0), Vector2(0, 32)]:
			_add_disc(htp + hoff, 6.5, Color(0.26, 0.17, 0.12))


func exit_interior() -> void:
	if mode != "interior":
		return
	var ret: Dictionary = interior_return
	interior_return = {}
	interior_kind = ""
	if _zoom_before_interior > 0.0:
		set_zoom(_zoom_before_interior, true)
		_zoom_before_interior = 0.0
	if camera and camera.get_parent() == self and is_instance_valid(player):
		camera.reparent(player, false)
		camera.position = Vector2.ZERO
		if camera.has_method("reset_smoothing"):
			camera.reset_smoothing()
	Sfx.play("door")
	if str(ret.get("mode", "")) == "fixed" and GameData.fixed_maps.has(str(ret.get("map_id", ""))):
		enter_fixed(str(ret.get("map_id", "")))
	else:
		enter_overworld(str(ret.get("region", GameState.zone_region)), ret.get("pos", player.position))
	var pos: Vector2 = ret.get("pos", player.position)
	if is_walkable(pos):
		player.position = pos


# ------------------------------------------------------------------ 车厢 / 船舱乘坐场景

var _vehicle_scenery: Node2D = null
var _vehicle_props: Array = []
var _zoom_before_vehicle: float = 0.0


func enter_vehicle_scene(journey: Dictionary) -> void:
	var mk := str(journey.get("mode_kind", "train"))
	var w := 26 if mk in ["train", "ship"] else 18
	var h := 12 if mk == "train" else (13 if mk == "ship" else 11)
	_clear_zone()
	_clear_vehicle_visuals()
	mode = "vehicle"
	map_id = "vehicle_" + mk
	zone_name = "%s：%s → %s" % [str(journey.get("mode_label", "")), str(journey.get("from_name", "")), str(journey.get("to_name", ""))]
	region_id = str(GameState.zone_region)
	map_w = w
	map_h = h
	var rows: Array = []
	for y in range(h):
		var line := ""
		for x in range(w):
			if x == 0 or y == 0 or x == w - 1 or y == h - 1:
				line += "#"
			elif y == h - 2 and x in [int(w * 0.2), int(w * 0.5), int(w * 0.8)] and mk != "carriage":
				line += "T"  # 立柱之间不堵路（T在底部非主通道）
			else:
				line += "B"
		rows.append(line)
	# 座椅排：上下两侧各几排双人座（占 T 固体格，走道 y=4..h-5 全部畅通）
	for x in range(4, w - 3, 3):
		if x in [int(w * 0.5), int(w * 0.5) - 1]:
			continue
		var r1: String = str(rows[2])
		rows[2] = r1.substr(0, x) + "T" + r1.substr(x + 1)
		rows[2] = rows[2].substr(0, x + 1) + "T" + rows[2].substr(x + 2)
		var rb: String = str(rows[h - 3])
		rows[h - 3] = rb.substr(0, x) + "T" + rb.substr(x + 1) + "T" + rb.substr(x + 3)
	# 车门处地面 D
	var midy := int(h * 0.5)
	var rr: String = str(rows[h - 1])
	rows[h - 1] = rr.substr(0, w - 5) + "DDD" + rr.substr(w - 2)
	var map := {
		"id": map_id, "name": zone_name, "width": w, "height": h, "rows": rows,
		"legend": {
			"B": {"kind": "floor", "solid": false, "color": "#3b2e24" if mk != "ship" else "#394047"},
			"#": {"kind": "wall", "solid": true, "color": "#1d1712"},
			"T": {"kind": "wall", "solid": true, "color": "#5b2b2b" if mk != "ship" else "#2c4a5a"},
			"D": {"kind": "door", "solid": false, "color": "#6b5230"},
		},
	}
	chunks.setup_grid(_parse_fixed(map), w, h)
	# 绘制车厢内饰：地毯走道、木墙护板、黄铜扶手、座椅软垫与吊灯
	var rug := Rect2(1.5 * TILE, (midy - 1) * TILE, (w - 3) * TILE, 3 * TILE)
	_add_poly(PackedVector2Array([rug.position, Vector2(rug.end.x, rug.position.y), rug.end, Vector2(rug.position.x, rug.end.y)]),
		Color(0.30, 0.12, 0.14) if mk == "train" else (Color(0.16, 0.24, 0.32) if mk == "ship" else Color(0.32, 0.22, 0.13)), 0)
	_add_outline(rug, Color(0.72, 0.55, 0.25, 0.7), 1.5)
	for x in range(4, w - 3, 3):
		if x in [int(w * 0.5), int(w * 0.5) - 1]:
			continue
		for sy in [2, h - 3]:
			var sp := Vector2(x * TILE + 6, sy * TILE - 12)
			var sr := Rect2(sp, Vector2(TILE * 2 - 12, TILE - 2))
			_add_poly(PackedVector2Array([sr.position, Vector2(sr.end.x, sr.position.y), sr.end, Vector2(sr.position.x, sr.end.y)]),
				Color(0.48, 0.18, 0.20) if mk != "ship" else Color(0.20, 0.36, 0.48), 1)
			_add_outline(sr, Color(0.72, 0.55, 0.28), 1.5)
			_add_disc(Vector2(sr.get_center().x, sp.y - 4), 2.2, Color(0.95, 0.86, 0.62), 2)
	# 吊灯暖光
	for lx in range(3, w - 2, 5):
		var lp := Vector2(float(lx) * TILE, float(midy) * TILE)
		_add_disc(lp, 60.0, Color(1.0, 0.82, 0.45, 0.07), 0)
	# 小桌与茶具点缀
	for tx in range(5, w - 4, 3):
		if tx % 6 != 2:
			_add_disc(Vector2(float(tx) * TILE, 3.2 * TILE), 5.0, Color(0.82, 0.76, 0.62), 2)
	# 车窗流动风景
	_vehicle_scenery = load("res://scripts/world/journey_scenery.gd").new()
	_vehicle_scenery.kind = mk
	_vehicle_scenery.z_index = 6
	var wins: Array = []
	if mk == "carriage":
		wins.append(Rect2(2.0 * TILE, 0.12 * TILE, 5.5 * TILE, 0.92 * TILE))
		wins.append(Rect2(10.0 * TILE, 0.12 * TILE, 5.5 * TILE, 0.92 * TILE))
	elif mk == "ship":
		for i in range(5):
			var px := (2.2 + i * 4.8) * TILE
			wins.append(Rect2(px, 0.2 * TILE, 1.5 * TILE, 0.85 * TILE))
	else:
		for i in range(5):
			var px := (2.0 + i * 4.5) * TILE
			wins.append(Rect2(px, 0.14 * TILE, 3.0 * TILE, 0.94 * TILE))
	_vehicle_scenery.windows = wins
	add_child(_vehicle_scenery)
	_vehicle_props.append(_vehicle_scenery)
	# 玩家登车位置：车厢左端车门旁
	player.position = Vector2(2.4, float(midy)) * TILE
	_player_spawn = player.position
	_rebuild_safe_zones()
	# 出口 / 车门（到站后交互下车）
	var door_left := _add_object("poi", "vehicle_door_l", "车门（到站下车）", Vector2(1.5, float(midy)) * TILE, {"action": "journey_exit"})
	door_left.z_index = 2
	var door_right := _add_object("poi", "vehicle_door_r", "车门（到站下车）", Vector2(float(w - 1.5), float(midy)) * TILE, {"action": "journey_exit"})
	door_right.z_index = 2
	# 座位交互（坐下休息，不弹吃饭）
	for sx in [5, 11, 17, 21]:
		if sx < w - 3:
			var sobj := _add_object("poi", "seat_%d" % sx, "软座 · 坐下看窗外", Vector2(float(sx), 3.3) * TILE, {"action": "journey_sit"})
			sobj.z_index = 1
	# 车厢人物：乘务员、茶车侍者、乘客
	var st := _spawn_plain_npc("乘务长" if mk == "train" else ("水手长" if mk == "ship" else "车夫"), "乘务", "npc_police" if mk == "train" else ("pc_m_sailor" if mk == "ship" else "p_m_worker"), Vector2(6.5, float(midy) - 0.6) * TILE)
	st.set_meta("journey_role", "steward")
	var cook := _spawn_plain_npc("餐车侍者" if mk != "carriage" else "随行侍从", "茶点", "npc_cook", Vector2(float(w * 0.5) + 2.0, float(midy)) * TILE)
	cook.set_meta("journey_role", "tea_cart")
	var p1 := _spawn_plain_npc("看报的绅士", "乘客", "pc_m_detective", Vector2(8.5, 3.6) * TILE)
	p1.set_meta("journey_role", "passenger")
	var p2 := _spawn_plain_npc("戴羽饰帽的女士", "乘客", "pc_f_noble", Vector2(14.5, float(h - 2.4)) * TILE)
	p2.set_meta("journey_role", "passenger")
	# 相机固定在车厢中央，让玩家自己在车内走动
	_zoom_before_vehicle = zoom_level
	if camera:
		if camera.get_parent() == player:
			camera.reparent(self, false)
		camera.position = Vector2(map_w, map_h) * TILE * 0.5
		if camera.has_method("reset_smoothing"):
			camera.reset_smoothing()
	set_zoom(1.35, true)
	_refresh_camera_limits()
	_update_lighting()
	GameState.flags["in_transit"] = true
	# 不污染 GameState.active_zone：保留出发站城市地图供存档定位
	GameState.active_zone = str(journey.get("from_mid", GameState.active_zone))
	GameState.mode = "fixed"
	# 不弹模态框，让玩家一进车厢就能自由走动


func mark_vehicle_arrived() -> void:
	if _vehicle_scenery != null and is_instance_valid(_vehicle_scenery):
		_vehicle_scenery.set_process(false)
	# 车门泛起金色光圈，一眼能看到该下车了
	for pos0 in [Vector2(1.5, 6.0), Vector2(float(map_w - 1.5), float(int(map_h * 0.5)))]:
		spawn_effect("holy", pos0 * TILE, 38.0, Color(1.0, 0.86, 0.4, 0.7), 2.4)
	Sfx.play("bell", 0.8)


func _clear_vehicle_visuals() -> void:
	for n in _vehicle_props:
		if is_instance_valid(n):
			n.queue_free()
	_vehicle_props.clear()
	_vehicle_scenery = null


func leave_vehicle_scene(to_mid: String) -> void:
	_clear_vehicle_visuals()
	GameState.flags["in_transit"] = false
	if _zoom_before_vehicle > 0.0:
		set_zoom(_zoom_before_vehicle, true)
		_zoom_before_vehicle = 0.0
	if camera and camera.get_parent() == self and is_instance_valid(player):
		camera.reparent(player, false)
		camera.position = Vector2.ZERO
		if camera.has_method("reset_smoothing"):
			camera.reset_smoothing()
	enter_fixed_at_station(to_mid)


func enter_fixed_at_station(mid: String) -> void:
	if not GameData.fixed_maps.has(mid):
		enter_overworld(str(GameState.zone_region))
		return
	enter_fixed(mid)
	var target_pos := _player_spawn
	for poi in GameData.fixed_maps[mid].get("pois", []):
		if str(poi.get("kind", "")) == "station":
			target_pos = _free_spot_near(Vector2((float(poi["pos"][0]) + 0.5) * TILE, (float(poi["pos"][1]) + 1.4) * TILE))
			break
	player.position = target_pos
	_player_spawn = target_pos
	if camera:
		camera.position = Vector2.ZERO
		if camera.has_method("reset_smoothing"):
			camera.reset_smoothing()
	GameState.player_pos = target_pos
	spawn_effect("holy", target_pos, 40.0, Color(0.95, 0.88, 0.6, 0.5), 1.2)
	notify("车门打开，蒸汽与人潮扑面而来。你已抵达 %s。" % str(GameData.fixed_maps[mid].get("name", mid)), "good")


func place_secret_contact(oid: String, oname: String) -> Vector2:
	# 清掉旧接头点，保证场景清爽
	for ob in objects.duplicate():
		if is_instance_valid(ob) and str(ob.data.get("action", "")) == "secret_contact":
			objects.erase(ob)
			ob.queue_free()
	var best := Vector2.ZERO
	for i in range(40):
		var ang := float(i) * 0.72 + float(absi(oid.hash()) % 11) * 0.31
		var rad := TILE * (6.0 + float(i % 6) * 1.2)
		var cand := player.position + Vector2(cos(ang), sin(ang)) * rad
		if is_walkable(cand) and player.position.distance_to(cand) < 18.0 * TILE:
			best = cand
			break
	if best == Vector2.ZERO:
		return Vector2.ZERO
	var poi := {"id": "sc_point_" + oid, "name": "隐秘接头点（暗号）", "oid": oid}
	var obj := _add_object("poi", "sc_point_" + oid, "隐秘接头点", best, {"action": "secret_contact", "oid": oid, "poi": poi})
	obj.z_index = 2
	spawn_effect("portal", best, 30.0, Color(0.7, 0.4, 0.95, 0.6), 1.6)
	notify("暗号已递出。去找那个浮着紫光的墙角，接头人在暗处等你。", "info")
	return best


func enter_secret_contact_room(oid: String) -> void:
	var oname := str(SecretOrgSystem.org(oid).get("name", "隐秘组织"))
	Sfx.play("door", 0.8)
	var poi := {"id": "secret_room_" + oid, "name": "接头人的密室（%s）" % oname, "secret_oid": oid, "enter_kind": "manor"}
	enter_interior("manor", poi)
	# 在房间中央放一块发光的密约信标，玩家也可直接点信标交谈
	var center_pos := Vector2(11.5, 6.8) * TILE
	var sig := _add_object("poi", "secret_sigil_" + oid, "亮出组织信物", center_pos, {"action": "secret_deal_direct", "oid": oid, "poi": poi})
	sig.z_index = 2
	notify("你闪身钻进挂着厚绒帘的里屋。蒙面人坐在烛光后，抬手示意你亮出信物。", "info")
