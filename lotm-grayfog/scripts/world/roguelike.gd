class_name RoguelikeGen
extends RefCounted
## Roguelike 地牢生成：房间 + 走廊 + 稀有房间 + 首领房。
## 输出纯数据，交给 ChunkManager.setup_grid 渲染，便于测试。

const T_FLOOR := TerrainGen.T_FLOOR
const T_WALL := TerrainGen.T_WALL
const T_DOOR := TerrainGen.T_DOOR
const T_STAIRS := TerrainGen.T_STAIRS
const T_ALTAR := TerrainGen.T_ALTAR
const T_RUBBLE := TerrainGen.T_RUBBLE

const MODIFIERS := [
	{"id": "spirit_drought", "name": "灵性枯竭", "desc": "灵性消耗提高 50%，但战利品更好。", "cost_mult": 1.5, "loot_mult": 1.3},
	{"id": "thick_fog", "name": "浓雾", "desc": "视野受限，遭遇更频繁。", "encounter": 1.4},
	{"id": "madness_echo", "name": "失控回响", "desc": "每次施法累积少量疯狂。", "madness": 0.6},
	{"id": "blood_moon", "name": "血月", "desc": "敌人更强，但掉落更多非凡特性。", "enemy_mult": 1.25, "loot_mult": 1.4},
	{"id": "relic_abundance", "name": "遗物丰饶", "desc": "宝箱数量翻倍。", "chest_mult": 2.0},
	{"id": "unstable_space", "name": "空间不稳", "desc": "地形会随机重排（每次进入都不同）。", "reshuffle": true},
]

const NAMES := ["灰雾回廊", "无光墓室", "沉没的礼拜堂", "第四纪残响", "缝合的实验场", "失名的档案库", "灵界裂隙"]

var w: int = 60
var h: int = 44
var rng := RandomNumberGenerator.new()
var tiles := PackedByteArray()
var rooms: Array = []
var depth: int = 1
var modifier: Dictionary = {}
var theme: String = "灰雾回廊"


func generate(p_seed: int, p_depth: int) -> Dictionary:
	rng.seed = p_seed
	depth = maxi(1, p_depth)
	theme = NAMES[rng.randi() % NAMES.size()]
	modifier = MODIFIERS[rng.randi() % MODIFIERS.size()].duplicate()
	tiles.resize(w * h)
	tiles.fill(T_WALL)
	rooms.clear()
	var attempts := 0
	while rooms.size() < 9 and attempts < 220:
		attempts += 1
		var rw := rng.randi_range(6, 12)
		var rh := rng.randi_range(5, 10)
		var rx := rng.randi_range(2, w - rw - 3)
		var ry := rng.randi_range(2, h - rh - 3)
		var rect := Rect2i(rx, ry, rw, rh)
		var overlap := false
		for other in rooms:
			if rect.grow(2).intersects(other["rect"]):
				overlap = true
				break
		if overlap:
			continue
		rooms.append({"rect": rect, "center": Vector2i(rx + rw / 2, ry + rh / 2), "kind": "normal"})
		_carve_room(rect)
	for i in range(1, rooms.size()):
		_carve_corridor(rooms[i - 1]["center"], rooms[i]["center"])
	# 起点与终点房
	var start_room: Dictionary = rooms[0]
	start_room["kind"] = "start"
	var boss_room: Dictionary = rooms[rooms.size() - 1]
	boss_room["kind"] = "boss"
	var br: Rect2i = boss_room["rect"]
	tiles[(br.position.y + br.size.y / 2) * w + (br.position.x + br.size.x / 2)] = T_STAIRS
	# 稀有房：祭坛
	if rooms.size() > 3:
		var r: Dictionary = rooms[2]
		var rr: Rect2i = r["rect"]
		tiles[(rr.position.y + 1) * w + (rr.position.x + 1)] = T_ALTAR
		r["kind"] = "altar"
	# 瓦砾装饰
	for i in range(int(w * h * 0.01)):
		var x := rng.randi_range(1, w - 2)
		var y := rng.randi_range(1, h - 2)
		if tiles[y * w + x] == T_FLOOR:
			tiles[y * w + x] = T_RUBBLE
	# 门
	for room in rooms:
		var rr2: Rect2i = room["rect"]
		var door_x := rr2.position.x + rr2.size.x / 2
		tiles[(rr2.position.y + rr2.size.y - 1) * w + door_x] = T_DOOR
	# 敌人与宝箱
	var enemies: Array = []
	var chests: Array = []
	var chest_mult := float(modifier.get("chest_mult", 1.0))
	for i in range(1, rooms.size()):
		var room: Dictionary = rooms[i]
		var rect: Rect2i = room["rect"]
		var count := rng.randi_range(1, 3)
		if room["kind"] == "boss":
			count = 1
		for j in range(count):
			var px := rect.position.x + rng.randi_range(1, maxi(1, rect.size.x - 2))
			var py := rect.position.y + rng.randi_range(1, maxi(1, rect.size.y - 2))
			enemies.append({
				"pos": Vector2((px + 0.5) * TerrainGen.TILE, (py + 0.5) * TerrainGen.TILE),
				"boss": room["kind"] == "boss",
				"depth": depth,
			})
		if rng.randf() < 0.55 * chest_mult:
			var cx := rect.position.x + rng.randi_range(1, maxi(1, rect.size.x - 2))
			var cy := rect.position.y + rng.randi_range(1, maxi(1, rect.size.y - 2))
			chests.append(Vector2((cx + 0.5) * TerrainGen.TILE, (cy + 0.5) * TerrainGen.TILE))
	var spawn_tile: Vector2i = start_room["center"]
	return {
		"tiles": tiles, "w": w, "h": h, "rooms": rooms,
		"spawn": Vector2((spawn_tile.x + 0.5) * TerrainGen.TILE, (spawn_tile.y + 0.5) * TerrainGen.TILE),
		"enemies": enemies, "chests": chests, "modifier": modifier, "theme": theme,
		"exit": Vector2((boss_room["center"].x + 0.5) * TerrainGen.TILE, (boss_room["center"].y + 0.5) * TerrainGen.TILE),
		"depth": depth,
	}


func _carve_room(rect: Rect2i) -> void:
	for y in range(rect.position.y, rect.position.y + rect.size.y):
		for x in range(rect.position.x, rect.position.x + rect.size.x):
			if x > 0 and y > 0 and x < w - 1 and y < h - 1:
				tiles[y * w + x] = T_FLOOR


func _carve_corridor(a: Vector2i, b: Vector2i) -> void:
	var x := a.x
	var y := a.y
	while x != b.x:
		if x > 0 and x < w - 1 and y > 0 and y < h - 1:
			tiles[y * w + x] = T_FLOOR
		x += 1 if b.x > x else -1
	while y != b.y:
		if x > 0 and x < w - 1 and y > 0 and y < h - 1:
			tiles[y * w + x] = T_FLOOR
		y += 1 if b.y > y else -1


func enemy_pool(depth: int) -> Array:
	if depth <= 1:
		return ["thug", "docker_ghoul", "mist_sprite", "mad_beyonder"]
	if depth == 2:
		return ["mad_beyonder", "cultist", "clockwork_puppet", "dark_wraith"]
	if depth == 3:
		return ["clockwork_puppet", "blood_servant", "dark_wraith", "grey_fog_spawn"]
	return ["blood_servant", "grey_fog_spawn", "deep_tentacle", "hellhound"]


func boss_for_depth(depth: int) -> String:
	match depth:
		1: return "secret_keeper"
		2: return "sequence5_hunter"
		3: return "spirit_king"
		_: return "ruin_warden"
