class_name TerrainGen
extends RefCounted
## 程序化地形：确定性噪声 + 地区规则。同一 (seed, 坐标, 地区) 永远得到同一块地。
## 只产出「瓦片号 + 实体列表」，不碰渲染，方便单测。

const TILE := 32
const CHUNK := 16
const TILE_COUNT := 18

# 瓦片编号（与 ChunkManager 的图集顺序一致）
const T_GRASS := 0
const T_ROAD := 1
const T_WATER := 2
const T_TREE := 3
const T_ROCK := 4
const T_FLOOR := 5
const T_WALL := 6
const T_SAND := 7
const T_SNOW := 8
const T_MOOR := 9
const T_RUBBLE := 10
const T_ALTAR := 11
const T_FENCE := 12
const T_HOUSE := 13
const T_DOOR := 14
const T_MARKET := 15
const T_STAIRS := 16
const T_WINDOW := 17

const KIND_TO_TILE := {
	"grass": T_GRASS, "road": T_ROAD, "water": T_WATER, "tree": T_TREE,
	"rock": T_ROCK, "floor": T_FLOOR, "wall": T_WALL, "sand": T_SAND,
	"snow": T_SNOW, "moor": T_MOOR, "rubble": T_RUBBLE, "altar": T_ALTAR,
	"fence": T_FENCE, "house": T_HOUSE, "door": T_DOOR, "market": T_MARKET,
	"stairs": T_STAIRS, "window": T_WINDOW,
}

const TILE_COLORS := {
	T_GRASS: Color(0.16, 0.22, 0.15),
	T_ROAD: Color(0.33, 0.31, 0.27),
	T_WATER: Color(0.09, 0.16, 0.24),
	T_TREE: Color(0.09, 0.16, 0.1),
	T_ROCK: Color(0.24, 0.24, 0.26),
	T_FLOOR: Color(0.24, 0.21, 0.18),
	T_WALL: Color(0.13, 0.12, 0.11),
	T_SAND: Color(0.42, 0.38, 0.29),
	T_SNOW: Color(0.55, 0.58, 0.62),
	T_MOOR: Color(0.2, 0.19, 0.16),
	T_RUBBLE: Color(0.22, 0.2, 0.18),
	T_ALTAR: Color(0.3, 0.24, 0.33),
	T_FENCE: Color(0.26, 0.22, 0.16),
	T_HOUSE: Color(0.2, 0.17, 0.14),
	T_DOOR: Color(0.35, 0.26, 0.15),
	T_MARKET: Color(0.33, 0.28, 0.17),
	T_STAIRS: Color(0.2, 0.19, 0.16),
	T_WINDOW: Color(0.27, 0.32, 0.36),
}

const SOLID_TILES := [T_TREE, T_WALL, T_WATER, T_ROCK, T_HOUSE, T_FENCE, T_WINDOW]

var world_seed: int = 0
var _elev: FastNoiseLite
var _moist: FastNoiseLite
var _detail: FastNoiseLite
var _ruin: FastNoiseLite


func _init(p_seed: int = 20261219) -> void:
	world_seed = p_seed
	_elev = FastNoiseLite.new()
	_elev.seed = p_seed
	_elev.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_elev.frequency = 0.012
	_elev.fractal_octaves = 3
	_moist = FastNoiseLite.new()
	_moist.seed = p_seed + 7717
	_moist.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_moist.frequency = 0.02
	_moist.fractal_octaves = 2
	_detail = FastNoiseLite.new()
	_detail.seed = p_seed + 131
	_detail.noise_type = FastNoiseLite.TYPE_VALUE
	_detail.frequency = 0.09
	_ruin = FastNoiseLite.new()
	_ruin.seed = p_seed + 991
	_ruin.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_ruin.frequency = 0.035
	_ruin.fractal_octaves = 2


func is_solid(tile: int) -> bool:
	return tile in SOLID_TILES


static func tile_kind(tile: int) -> String:
	for k in KIND_TO_TILE.keys():
		if KIND_TO_TILE[k] == tile:
			return k
	return "grass"


func _biome_of(e: float, m: float, region: Dictionary) -> int:
	var biomes: Dictionary = region.get("biomes", {})
	# 用噪声值在各生物群系之间做加权选择，保证「像同一片地貌」而不是拼贴
	var names: Array = biomes.keys()
	if names.is_empty():
		names = ["grassland"]
	var total := 0.0
	var weights: Array = []
	for n in names:
		var w := float(biomes[n])
		weights.append(w)
		total += w
	var pick := (e * 0.5 + 0.5) * total
	var acc := 0.0
	var chosen := str(names[0])
	for i in range(names.size()):
		acc += float(weights[i])
		if pick <= acc:
			chosen = str(names[i])
			break
	match chosen:
		"water": return T_WATER
		"forest": return T_TREE if m > -0.05 else T_GRASS
		"hills": return T_ROCK if e > 0.25 else T_GRASS
		"moor": return T_MOOR
		"swamp": return T_MOOR if m > 0.0 else T_GRASS
		"desert": return T_SAND
		"snow": return T_SNOW
		"tundra": return T_SNOW if e > 0.2 else T_MOOR
		"coast": return T_SAND if e > 0.1 else T_WATER
		"farmland": return T_GRASS
		"city": return T_FLOOR if m > 0.1 else T_GRASS
		"ruins": return T_RUBBLE
		_: return T_GRASS


func tile_at(tx: int, ty: int, region: Dictionary) -> int:
	var e := _elev.get_noise_2d(float(tx), float(ty))
	var m := _moist.get_noise_2d(float(tx), float(ty))
	var d := _detail.get_noise_2d(float(tx), float(ty))
	var tile := _biome_of(e, m, region)

	# 河流：沿一条等值线切出水道
	var river := absf(e - 0.06)
	if river < 0.022:
		return T_WATER
	# 道路：稀疏的路网，按地区密度控制
	var rules: Dictionary = region.get("rules", {})
	var road_density := float(rules.get("road_density", 0.4))
	if road_density > 0.0:
		var period := int(round(lerp(46.0, 18.0, clampf(road_density, 0.0, 1.0))))
		var warp := int(_detail.get_noise_2d(float(tx) * 0.6, float(ty) * 0.6) * 5.0)
		if (tx + warp) % period == 0 or (ty + warp) % period == 0:
			if tile != T_WATER:
				return T_ROAD
	# 聚落 / 遗迹：成片出现，而不是孤立瓦片
	var settle := float(rules.get("settlement_density", 0.1))
	if settle > 0.0:
		var s := _ruin.get_noise_2d(float(tx) * 0.7, float(ty) * 0.7)
		if s > 0.58 and settle > 0.08 and d > -0.55:
			if d > 0.35:
				return T_HOUSE
			if d < -0.4:
				return T_FENCE
			return T_FLOOR
	var ruin := float(rules.get("ruins_density", 0.05))
	if ruin > 0.0:
		var r := _ruin.get_noise_2d(float(tx) * 1.6 + 300.0, float(ty) * 1.6 - 200.0)
		if r > 0.62:
			if d > 0.55:
				return T_WALL
			if d < -0.5:
				return T_ALTAR
			return T_RUBBLE
	if tile == T_TREE and d < -0.45:
		return T_GRASS
	return tile


func chunk_tiles(coord: Vector2i, region: Dictionary) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(CHUNK * CHUNK)
	for y in range(CHUNK):
		for x in range(CHUNK):
			out[y * CHUNK + x] = tile_at(coord.x * CHUNK + x, coord.y * CHUNK + y, region)
	return out


func chunk_pois(coord: Vector2i, region: Dictionary) -> Array:
	"""每个区块按坐标哈希决定是否有 POI，保证「回来还是那个地方」。"""
	var pois: Array = []
	var h := _hash(coord.x, coord.y, world_seed)
	var chance := 0.22 + float(region.get("rules", {}).get("ruins_density", 0.05))
	if float(h % 1000) / 1000.0 > chance:
		return pois
	var kinds := ["ruin", "shrine", "cave", "camp", "rare"]
	var k: String = kinds[int((h >> 8) % kinds.size())]
	var lx := int((h >> 3) % CHUNK)
	var ly := int((h >> 11) % CHUNK)
	pois.append({
		"id": "poi_%d_%d" % [coord.x * CHUNK + lx, coord.y * CHUNK + ly],
		"kind": k,
		"tile": Vector2i(lx, ly),
		"pos": Vector2((coord.x * CHUNK + lx + 0.5) * TILE, (coord.y * CHUNK + ly + 0.5) * TILE),
		"chunk": coord,
	})
	return pois


func chunk_spawn_table(coord: Vector2i, region: Dictionary) -> Array:
	"""返回本区块可能出现的敌人模板 id（由地区危险度与噪声决定）。"""
	var out: Array = []
	var danger := int(region.get("danger", 1))
	var h := _hash(coord.x * 3, coord.y * 7, world_seed + 5)
	var pools := {
		1: ["thug", "docker_ghoul", "mist_sprite", "mist_wolf"],
		2: ["thug", "docker_ghoul", "mad_beyonder", "cultist", "mist_sprite", "mist_wolf", "moor_hound"],
		3: ["mad_beyonder", "cultist", "clockwork_puppet", "blood_servant", "dark_wraith", "moor_hound", "mist_wolf"],
		4: ["blood_servant", "dark_wraith", "deep_tentacle", "hellhound", "moor_hound"],
		5: ["grey_fog_spawn", "deep_tentacle", "dark_wraith"],
	}
	var pool: Array = pools.get(clampi(danger, 1, 5), pools[2])
	if pool.is_empty():
		return out
	var n := 1 + int(h % 2)
	for i in range(n):
		out.append(str(pool[int((h >> (i * 5 + 3)) % pool.size())]))
	return out


func _hash(x: int, y: int, s: int) -> int:
	var h: int = x * 374761393 + y * 668265263 + s * 2246822519
	h = (h ^ (h >> 13)) * 1274126177
	return absi(h ^ (h >> 16))
