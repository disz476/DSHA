extends Node
## 存档系统：多槽位、自动存档、版本迁移。
## 存档格式为纯 JSON，便于调试与后续工具化（存档编辑器/迁移脚本）。

const SAVE_DIR := "user://saves"
const COOP_SESSION_PATH := "user://saves/coop_session.json"
const SAVE_VERSION := 1
const SLOT_COUNT := 5
const AUTOSAVE_SLOT := 0
const AUTOSAVE_INTERVAL_MIN := 720   ## 每 12 游戏小时自动存档


var _autosave_elapsed := 0
var _last_day := -1


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	EventBus.day_passed.connect(_on_day_passed)
	WorldClock.minute_ticked.connect(_on_minute)


func _on_minute(total: int) -> void:
	_autosave_elapsed += 1
	if _autosave_elapsed >= AUTOSAVE_INTERVAL_MIN:
		_autosave_elapsed = 0
		save_game(AUTOSAVE_SLOT, true)


func _on_day_passed(day: int) -> void:
	_last_day = day
	GameState.stats_counters["days_survived"] = int(GameState.stats_counters.get("days_survived", 0)) + 1


func slot_path(slot: int) -> String:
	return "%s/slot_%d.json" % [SAVE_DIR, slot]


func save_game(slot: int, silent: bool = false) -> bool:
	if bool(GameState.flags.get("in_transit", false)):
		if not silent:
			EventBus.notify("正在车厢旅途中，不能写下档案；到站后再记录吧。", "warn")
		return false
	if Net.active:
		return save_coop_session(silent)
	var payload := {
		"version": SAVE_VERSION,
		"meta": {
			"name": GameState.player_name,
			"sequence": GameState.sequence_title(),
			"date": WorldClock.date_string() + " " + WorldClock.time_string(),
			"playtime": GameState.playtime,
			"zone": GameState.active_zone,
			"saved_at": Time.get_datetime_string_from_system(),
		},
		"state": GameState.to_dict(),
		"world": WorldSim.export_state() if WorldSim.has_method("export_state") else {},
	}
	var f := FileAccess.open(slot_path(slot), FileAccess.WRITE)
	if f == null:
		EventBus.notify("存档失败：无法写入槽位 %d" % slot, "bad")
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	EventBus.game_saved.emit(slot)
	if not silent:
		EventBus.notify("已保存到槽位 %d。" % slot, "good")
	return true


func load_game(slot: int) -> bool:
	var path := slot_path(slot)
	if not FileAccess.file_exists(path):
		EventBus.notify("槽位 %d 没有存档。" % slot, "bad")
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var text := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		EventBus.notify("存档已损坏。", "bad")
		return false
	var payload: Dictionary = _migrate(parsed)
	GameState.from_dict(payload.get("state", {}))
	if WorldSim.has_method("import_state"):
		WorldSim.import_state(payload.get("world", {}))
	GameState.flags["loaded_slot"] = slot
	EventBus.game_loaded.emit(slot)
	EventBus.notify("已读取槽位 %d。" % slot, "good")
	return true


func _migrate(payload: Dictionary) -> Dictionary:
	var v := int(payload.get("version", 0))
	## v0 -> v1：早期存档没有世界模拟状态与 flags_world
	if v < 1:
		payload["version"] = 1
		var st: Dictionary = payload.get("state", {})
		if not st.has("flags_world"):
			st["flags_world"] = {}
		payload["state"] = st
		if not payload.has("world"):
			payload["world"] = {}
	# 未来版本迁移在此追加
	return payload


func has_save(slot: int) -> bool:
	return FileAccess.file_exists(slot_path(slot))


func list_saves() -> Array:
	var out: Array = []
	for slot in range(SLOT_COUNT):
		var path := slot_path(slot)
		var info := {"slot": slot, "exists": false, "meta": {}}
		if FileAccess.file_exists(path):
			var f := FileAccess.open(path, FileAccess.READ)
			if f:
				var parsed = JSON.parse_string(f.get_as_text())
				f.close()
				if typeof(parsed) == TYPE_DICTIONARY:
					info["exists"] = true
					info["meta"] = parsed.get("meta", {})
		out.append(info)
	return out


func delete_save(slot: int) -> void:
	var path := slot_path(slot)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func quick_save() -> void:
	save_game(1)


func quick_load() -> void:
	load_game(1)


# ------------------------------------------------------------------ 联机独立存档与单机快照

func has_coop_session() -> bool:
	return FileAccess.file_exists(COOP_SESSION_PATH)


func save_coop_session(silent: bool = false) -> bool:
	DirAccess.make_dir_recursive_absolute("user://saves")
	var payload := {
		"version": SAVE_VERSION,
		"coop": true,
		"meta": {
			"name": GameState.player_name,
			"sequence": GameState.sequence_title(),
			"date": WorldClock.date_string() + " " + WorldClock.time_string(),
			"playtime": GameState.playtime,
			"zone": GameState.active_zone,
			"saved_at": Time.get_datetime_string_from_system(),
		},
		"state": GameState.to_dict(),
		"world": WorldSim.export_state() if WorldSim.has_method("export_state") else {},
	}
	var f := FileAccess.open(COOP_SESSION_PATH, FileAccess.WRITE)
	if f == null:
		if not silent:
			EventBus.notify("联机存档写入失败。", "bad")
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	EventBus.game_saved.emit(-2)
	if not silent:
		EventBus.notify("已保存到联机独立档案（未触碰任何单机槽位）。", "good")
	return true


func load_coop_session() -> bool:
	if not has_coop_session():
		EventBus.notify("还没有联机独立存档。", "warn")
		return false
	var f := FileAccess.open(COOP_SESSION_PATH, FileAccess.READ)
	if f == null:
		return false
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	GameState.from_dict(parsed.get("state", {}))
	if WorldSim.has_method("import_state"):
		WorldSim.import_state(parsed.get("world", {}))
	GameState.flags["in_coop_save"] = true
	EventBus.game_loaded.emit(-2)
	return true


func import_single_slot_into_current_world(slot: int) -> Dictionary:
	# 只读取单机槽文件里的角色数据，绝不动该文件本身，也不改动联机所在地图坐标
	var path := slot_path(slot)
	if not FileAccess.file_exists(path):
		return {"ok": false, "message": "单机槽位 %d 里没有存档，请先在单机模式保存。" % slot}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false, "message": "无法读取单机槽位 %d。" % slot}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("state"):
		return {"ok": false, "message": "单机槽位 %d 存档格式异常。" % slot}
	var keep_zone := str(GameState.active_zone)
	var st: Dictionary = parsed["state"]
	GameState.from_dict(st)
	GameState.active_zone = keep_zone
	GameState.flags["in_coop_save"] = true
	GameState.recompute_derived()
	EventBus.game_loaded.emit(-2)
	return {"ok": true, "name": GameState.player_name, "sequence": GameState.sequence_title(),
		"message": "已将单机槽位 %d 的【%s · %s】角色数据完整接进当前联机档（单机槽文件未做任何改动）。" % [slot, GameState.player_name, GameState.sequence_title()]}


func capture_memory_snapshot() -> Dictionary:
	return {
		"state": GameState.to_dict(),
		"world": WorldSim.export_state() if WorldSim.has_method("export_state") else {},
		"zone": GameState.active_zone,
	}


func restore_memory_snapshot(snap: Dictionary) -> bool:
	if snap.is_empty() or not snap.has("state"):
		return false
	GameState.from_dict(snap["state"])
	if WorldSim.has_method("import_state"):
		WorldSim.import_state(snap.get("world", {}))
	GameState.flags["in_coop_save"] = false
	GameState.recompute_derived()
	EventBus.game_loaded.emit(-1)
	return true
