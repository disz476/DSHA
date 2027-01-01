class_name ChunkManager
extends Node2D
## 区块管理 + TileMapLayer 渲染。
## 三种模式共用一套瓦片：overworld（无限区块）、fixed（手工地图）、roguelike（一局一张图）。

const TILE := 32
const CHUNK := 16

signal chunk_loaded(coord: Vector2i)
signal chunk_unloaded(coord: Vector2i)

var mode: String = "overworld"
var gen: TerrainGen
var region: Dictionary = {}
var load_radius: int = 2
var layers: Dictionary = {}     # coord -> TileMapLayer
var chunk_data: Dictionary = {} # coord -> PackedByteArray
var overrides: Dictionary = {}  # "tx,ty" -> tile id（挖掘/燃烧/建造后的持久覆盖）

var _tile_set: TileSet
var _grid_layer: TileMapLayer
var _grid_tiles: PackedByteArray = PackedByteArray()
var _grid_w: int = 0
var _grid_h: int = 0


func _ready() -> void:
	_build_tile_set()


# ------------------------------------------------------------------ 图集

func _build_tile_set() -> void:
	if _tile_set != null:
		return
	var count := TerrainGen.TILE_COUNT
	var img := Image.create(count * TILE, TILE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for i in range(count):
		_paint_tile(img, i)
	var tex := ImageTexture.create_from_image(img)
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TILE, TILE)
	var src := TileSetAtlasSource.new()
	src.texture = tex
	src.texture_region_size = Vector2i(TILE, TILE)
	for i in range(count):
		src.create_tile(Vector2i(i, 0))
	ts.add_source(src, 0)
	_tile_set = ts


func _paint_tile(img: Image, id: int) -> void:
	var base: Color = TerrainGen.TILE_COLORS.get(id, Color(0.2, 0.2, 0.2))
	for y in range(TILE):
		for x in range(TILE):
			var v := 0.94 + 0.12 * float((x * 7 + y * 13 + id * 31) % 17) / 17.0
			img.set_pixel(id * TILE + x, y, Color(base.r * v, base.g * v, base.b * v, 1.0))
	var ox := id * TILE
	match id:
		TerrainGen.T_GRASS:
			for i in range(10):
				var px := (i * 11 + 3) % (TILE - 2)
				var py := (i * 17 + 7) % (TILE - 2)
				img.set_pixel(ox + px, py, Color(0.2, 0.3, 0.18))
		TerrainGen.T_TREE:
			for y in range(3, TILE - 2):
				for x in range(5, TILE - 5):
					var d := Vector2(x - TILE * 0.5, y - TILE * 0.45).length()
					if d < 9.0:
						img.set_pixel(ox + x, y, Color(0.07, 0.15, 0.09))
			for x in range(TILE / 2 - 2, TILE / 2 + 2):
				for y in range(TILE - 8, TILE):
					img.set_pixel(ox + x, y, Color(0.16, 0.12, 0.08))
		TerrainGen.T_WALL:
			for y in range(0, TILE, 8):
				for x in range(TILE):
					img.set_pixel(ox + x, y, Color(0.09, 0.08, 0.07))
			for i in range(4):
				for y in range(i * 8 + 1, i * 8 + 7):
					var x2 := (i * 7 + 8) % TILE
					img.set_pixel(ox + x2, y, Color(0.09, 0.08, 0.07))
		TerrainGen.T_WATER:
			for i in range(3):
				var y3 := 8 + i * 8
				for x in range(2, TILE - 2):
					if (x + i * 5) % 9 < 5:
						img.set_pixel(ox + x, y3, Color(0.16, 0.26, 0.36))
		TerrainGen.T_ROAD:
			for i in range(14):
				var px := (i * 13) % TILE
				var py := (i * 7) % TILE
				img.set_pixel(ox + px, py, Color(0.27, 0.25, 0.22))
		TerrainGen.T_FLOOR:
			for y in range(0, TILE, 8):
				for x in range(TILE):
					img.set_pixel(ox + x, y, Color(0.18, 0.16, 0.13))
		TerrainGen.T_HOUSE:
			for y in range(TILE):
				for x in range(TILE):
					if x < 2 or x > TILE - 3 or y < 2:
						img.set_pixel(ox + x, y, Color(0.12, 0.1, 0.08))
			for i in range(3):
				img.set_pixel(ox + 8 + i * 6, TILE - 8, Color(0.55, 0.42, 0.2))
		TerrainGen.T_WINDOW:
			for y in range(6, TILE - 6):
				for x in range(6, TILE - 6):
					img.set_pixel(ox + x, y, Color(0.55, 0.5, 0.3))
		TerrainGen.T_ALTAR:
			for y in range(8, TILE - 4):
				for x in range(8, TILE - 8):
					img.set_pixel(ox + x, y, Color(0.45, 0.3, 0.5))
		TerrainGen.T_STAIRS:
			for i in range(4):
				for x in range(4 + i * 2, TILE - 4 - i * 2):
					img.set_pixel(ox + x, 6 + i * 5, Color(0.32, 0.3, 0.26))
		TerrainGen.T_DOOR:
			for y in range(2, TILE - 2):
				for x in range(10, TILE - 10):
					img.set_pixel(ox + x, y, Color(0.42, 0.3, 0.16))
		TerrainGen.T_MARKET:
			for x in range(2, TILE - 2):
				img.set_pixel(ox + x, 6, Color(0.6, 0.2, 0.18))
				img.set_pixel(ox + x, 20, Color(0.7, 0.6, 0.2))
		TerrainGen.T_FENCE:
			for x in range(0, TILE, 6):
				for y in range(4, TILE - 4):
					img.set_pixel(ox + x, y, Color(0.32, 0.26, 0.18))
		TerrainGen.T_RUBBLE:
			for i in range(18):
				var px := (i * 13 + 5) % (TILE - 1)
				var py := (i * 19 + 3) % (TILE - 1)
				img.set_pixel(ox + px, py, Color(0.32, 0.29, 0.26))
		_:
			pass


# ------------------------------------------------------------------ 模式

func setup_overworld(p_gen: TerrainGen, p_region: Dictionary) -> void:
	mode = "overworld"
	gen = p_gen
	region = p_region
	_clear_layers()


func setup_grid(tiles: PackedByteArray, w: int, h: int) -> void:
	mode = "grid"
	_clear_layers()
	_grid_tiles = tiles
	_grid_w = w
	_grid_h = h
	_grid_layer = TileMapLayer.new()
	_grid_layer.tile_set = _tile_set
	add_child(_grid_layer)
	for y in range(h):
		for x in range(w):
			var t := int(tiles[y * w + x])
			_grid_layer.set_cell(Vector2i(x, y), 0, Vector2i(t, 0))


func _clear_layers() -> void:
	for c in layers.keys():
		if is_instance_valid(layers[c]):
			layers[c].queue_free()
	layers.clear()
	chunk_data.clear()
	if is_instance_valid(_grid_layer):
		_grid_layer.queue_free()
	_grid_layer = null
	_grid_tiles = PackedByteArray()


# ------------------------------------------------------------------ 查询

func tile_at(tx: int, ty: int) -> int:
	if mode == "grid":
		if tx < 0 or ty < 0 or tx >= _grid_w or ty >= _grid_h:
			return TerrainGen.T_WALL
		return int(_grid_tiles[ty * _grid_w + tx])
	var key := _key(tx, ty)
	if overrides.has(key):
		return int(overrides[key])
	var coord := Vector2i(floori(float(tx) / CHUNK), floori(float(ty) / CHUNK))
	if chunk_data.has(coord):
		var lx := tx - coord.x * CHUNK
		var ly := ty - coord.y * CHUNK
		var arr: PackedByteArray = chunk_data[coord]
		var idx := ly * CHUNK + lx
		if idx >= 0 and idx < arr.size():
			return int(arr[idx])
	if gen:
		return gen.tile_at(tx, ty, region)
	return TerrainGen.T_GRASS


func is_solid_tile(tx: int, ty: int) -> bool:
	return TerrainGen.SOLID_TILES.has(tile_at(tx, ty))


func set_tile(tx: int, ty: int, tile: int) -> void:
	overrides[_key(tx, ty)] = tile
	if mode == "grid":
		if tx >= 0 and ty >= 0 and tx < _grid_w and ty < _grid_h:
			_grid_tiles[ty * _grid_w + tx] = tile
			if _grid_layer:
				_grid_layer.set_cell(Vector2i(tx, ty), 0, Vector2i(tile, 0))
		return
	var coord := Vector2i(floori(float(tx) / CHUNK), floori(float(ty) / CHUNK))
	if layers.has(coord) and is_instance_valid(layers[coord]):
		(layers[coord] as TileMapLayer).set_cell(Vector2i(tx, ty), 0, Vector2i(tile, 0))


func _key(tx: int, ty: int) -> String:
	return "%d,%d" % [tx, ty]


func world_to_tile(pos: Vector2) -> Vector2i:
	return Vector2i(floori(pos.x / TILE), floori(pos.y / TILE))


func tile_center(t: Vector2i) -> Vector2:
	return Vector2((t.x + 0.5) * TILE, (t.y + 0.5) * TILE)


func is_walkable_world(pos: Vector2) -> bool:
	var t := world_to_tile(pos)
	return not is_solid_tile(t.x, t.y)


# ------------------------------------------------------------------ 区块生命周期

func update_around(pos: Vector2) -> void:
	if mode != "overworld" or gen == null:
		return
	var center := Vector2i(floori(pos.x / float(TILE * CHUNK)), floori(pos.y / float(TILE * CHUNK)))
	for dy in range(-load_radius, load_radius + 1):
		for dx in range(-load_radius, load_radius + 1):
			var c := Vector2i(center.x + dx, center.y + dy)
			if not layers.has(c):
				_load_chunk(c)
	for c in layers.keys():
		if absi(c.x - center.x) > load_radius + 1 or absi(c.y - center.y) > load_radius + 1:
			_unload_chunk(c)


func _load_chunk(coord: Vector2i) -> void:
	if gen == null:
		return
	var tiles := gen.chunk_tiles(coord, region)
	chunk_data[coord] = tiles
	var layer := TileMapLayer.new()
	layer.tile_set = _tile_set
	layer.name = "chunk_%d_%d" % [coord.x, coord.y]
	add_child(layer)
	for y in range(CHUNK):
		for x in range(CHUNK):
			var tx := coord.x * CHUNK + x
			var ty := coord.y * CHUNK + y
			var t := int(tiles[y * CHUNK + x])
			if overrides.has(_key(tx, ty)):
				t = int(overrides[_key(tx, ty)])
			layer.set_cell(Vector2i(tx, ty), 0, Vector2i(t, 0))
	layers[coord] = layer
	chunk_loaded.emit(coord)


func _unload_chunk(coord: Vector2i) -> void:
	if layers.has(coord):
		var l = layers[coord]
		if is_instance_valid(l):
			l.queue_free()
		layers.erase(coord)
	chunk_data.erase(coord)
	chunk_unloaded.emit(coord)


func loaded_chunk_count() -> int:
	return layers.size()
