extends Node
## 全局事件总线
## 设计约束：所有系统之间不直接互相持有引用，一律通过本总线广播。
## 新增系统时只在这里登记信号，避免出现隐式耦合。

# --- 世界与时间 ---
signal world_time_changed(day: int, hour: int, minute: int)
signal day_passed(day: int)
signal weather_changed(weather: String)
signal season_changed(season: String)

# --- 地图与区块 ---
signal chunk_loaded(coord: Vector2i)
signal chunk_unloaded(coord: Vector2i)
signal zone_entered(zone_id: String, zone_name: String)
signal zone_exited(zone_id: String)
signal map_revealed(coord: Vector2i, kind: String)
signal fast_travel_requested(zone_id: String)

# --- 玩家与角色 ---
signal stats_changed()
signal hp_changed(current: int, max_hp: int)
signal spirit_changed(current: float, max_spirit: float)
signal sanity_changed(value: float)
signal sequence_changed(pathway_id: String, seq: int)
signal digestion_changed(value: float)
signal acting_logged(text: String, gained: float)
signal player_died(cause: String)
signal player_revived(left: int, max_revives: int)
signal permadeath(cause: String)
signal lost_control(reason: String)
signal level_up_text(text: String)

# --- 物品与魔药 ---
signal inventory_changed()
signal item_gained(item_id: String, count: int)
signal item_lost(item_id: String, count: int)
signal potion_built(result: Dictionary)
signal potion_drunk(potion_id: String)
signal recipe_learned(recipe_id: String)

# --- 战斗 ---
signal combat_started(enemy_id: String)
signal combat_ended(result: String)
signal damage_dealt(target_id: String, amount: int, damage_type: String)
signal status_applied(target_id: String, status_id: String)
signal ability_used(ability_id: String, caster_id: String)

# --- 世界模拟 ---
signal world_event(event_data: Dictionary)
signal faction_reputation_changed(faction_id: String, value: float)
signal npc_relationship_changed(npc_id: String, value: float)
signal region_state_changed(region_id: String, state: Dictionary)
signal history_entry(entry: Dictionary)

# --- 任务 ---
signal quest_accepted(quest_id: String)
signal quest_updated(quest_id: String, stage: int)
signal quest_completed(quest_id: String)

# --- 行动场景 ---
signal action_started(data: Dictionary)
signal action_finished(success: bool, data: Dictionary)

# --- 杂项 ---
signal notification(text: String, kind: String)
signal ui_refresh()
signal game_saved(slot: int)
signal game_loaded(slot: int)


## 统一的提示出口：kind 取 info / good / bad / mystic
func notify(text: String, kind: String = "info") -> void:
	notification.emit(text, kind)
	if OS.is_debug_build():
		print("[%s] %s" % [kind, text])
