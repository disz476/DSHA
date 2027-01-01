extends Node
## 生存系统（autoload：SurvivalSystem）—— 饥饿、进食与饿死。
## 饥饿随游戏时间流逝；饱足时扮演消化更快，饥饿时战力下降，
## 饿到 0 会持续掉血直至饿死（走正常的死亡/复活/删档流程）。

signal hunger_changed(value: float)

## 每游戏分钟消耗的饱食度。100 点约等于 5 个游戏日（约 2 小时现实时间，60 倍速），
## 再按途径与序列折算——高序列非凡者几乎不需要进食。
const PER_MINUTE := 0.014

var _starve_minutes: int = 0
var _last_warn: String = ""
var _last_min_seen: int = -1


func _ready() -> void:
	WorldClock.minute_ticked.connect(_on_minute)
	EventBus.game_loaded.connect(func(_slot): _last_min_seen = int(WorldClock.total_minutes))


# ------------------------------------------------------------------ 状态

## 途径与序列对饥饿的影响（原著：圣者十天半月不进食也能承受；完整神话生物进食只是爱好；
## 死神途径「不死者」起不再依赖食物；月亮/药师途径的血族以鲜血为食）。
func pathway_rate() -> float:
	var seq: int = GameState.sequence
	if seq <= 1:
		return 0.0
	if seq <= 3:
		return 0.2
	if seq <= 5:
		return 0.5
	if seq <= 7:
		return 0.8
	return 1.0


func needs_food() -> bool:
	if GameState.pathway_id == "pathway_death" and GameState.sequence <= 4:
		return false
	if GameState.sequence <= 1:
		return false
	return true


func is_blood_feeder() -> bool:
	return GameState.pathway_id in ["pathway_moon", "pathway_apothecary"] and GameState.sequence <= 7


func pathway_hint() -> String:
	if not needs_food():
		return "死亡已不再是你的终点，食物只是习惯。"
	if is_blood_feeder():
		return "血族的喉咙只认鲜血：普通食物只能垫一垫，生肉与血才顶用。"
	if GameState.sequence <= 3:
		return "半神之躯，十天半月不进食也能承受。"
	return ""


func state() -> String:
	var h := GameState.hunger
	if h >= 70.0:
		return "full"
	if h >= 30.0:
		return "ok"
	if h >= 12.0:
		return "hungry"
	if h > 0.0:
		return "starving"
	return "dying"


func state_name() -> String:
	match state():
		"full": return "饱足"
		"ok": return "正常"
		"hungry": return "饥饿"
		"starving": return "饥饿难耐"
	return "饿殍"


func state_color() -> Color:
	match state():
		"full": return Color(0.45, 0.7, 0.4)
		"ok": return Color(0.8, 0.68, 0.32)
		"hungry": return Color(0.85, 0.5, 0.25)
	return Color(0.8, 0.25, 0.22)


func dealt_mod() -> float:
	match state():
		"hungry": return 0.92
		"starving": return 0.82
		"dying": return 0.7
	return 1.0


func taken_mod() -> float:
	match state():
		"starving": return 1.08
		"dying": return 1.18
	return 1.0


func digestion_mod() -> float:
	match state():
		"full": return 1.2
		"hungry": return 0.85
		"starving": return 0.6
		"dying": return 0.4
	return 1.0


func spirit_mod() -> float:
	match state():
		"full": return 1.15
		"hungry": return 0.7
		"starving": return 0.45
		"dying": return 0.25
	return 1.0


# ------------------------------------------------------------------ 时间流逝

func _on_minute(_total: int) -> void:
	var cur_min := int(WorldClock.total_minutes) if _total <= 0 else _total
	if _total <= 0 and cur_min == 0:
		cur_min = 0
	if _last_min_seen < 0:
		_last_min_seen = cur_min
	var delta_m := clampi(cur_min - _last_min_seen, 1, 2880)
	ArtifactSystem.on_time_passed(delta_m)
	_last_min_seen = cur_min
	if not GameState.hunger_enabled:
		return
	if not needs_food():
		GameState.hunger = 100.0
		return
	var before := GameState.hunger
	var rate := PER_MINUTE * float(GameState.difficulty_mod("hunger", 1.0)) * pathway_rate()
	GameState.hunger = clampf(before - rate * float(delta_m), 0.0, 100.0)
	var st := state()
	if st != _last_warn:
		match st:
			"hungry":
				EventBus.notify("你的肚子开始叫了。找点吃的，否则灵性与力量都会下滑。", "warn")
			"starving":
				EventBus.notify("你饿得眼前发黑，手脚发软。再不吃东西，会死。", "warn")
				Sfx.haptic("warn")
			"dying":
				EventBus.notify("你已经饿到极限，生命正在一点点流失。", "death")
				Sfx.haptic("warn")
		_last_warn = st
	# 掉血
	if GameState.hunger <= 0.0:
		var prev_half := int(_starve_minutes / 2)
		_starve_minutes += delta_m
		var new_half := int(_starve_minutes / 2)
		var ticks := mini(new_half - prev_half, 120)
		for i in range(maxi(0, ticks)):
			GameState.take_damage(GameState.hp_max * 0.012, "starve")
	elif GameState.hunger < 12.0:
		_starve_minutes += delta_m
		if int(_starve_minutes / 12) > int((_starve_minutes - delta_m) / 12):
			GameState.take_damage(GameState.hp_max * 0.012 * mini(20, delta_m / 12.0), "starve")
	else:
		_starve_minutes = 0
	hunger_changed.emit(GameState.hunger)


# ------------------------------------------------------------------ 进食

func food_value(item_id: String) -> float:
	var it: Dictionary = GameData.item(item_id)
	if it.is_empty():
		return 0.0
	if it.has("food_value"):
		return float(it.get("food_value", 0.0))
	var tags: Array = it.get("tags", [])
	if "food" in tags:
		return 20.0
	if "鱼" in str(it.get("name", "")) or "面包" in str(it.get("name", "")):
		return 18.0
	return 0.0


func is_food(item_id: String) -> bool:
	return food_value(item_id) > 0.0


func eat(item_id: String) -> Dictionary:
	var it: Dictionary = GameData.item(item_id)
	if it.is_empty():
		return {"ok": false, "message": "没有这样东西。"}
	var val := food_value(item_id)
	if val <= 0.0:
		return {"ok": false, "message": "这不是能吃的东西。"}
	if is_blood_feeder() and not ("blood" in str(it.get("id", "")) or "生肉" in str(it.get("name", ""))):
		val *= 0.35
	if GameState.hunger >= 96.0:
		return {"ok": false, "message": "你还不饿，撑得难受。"}
	if not GameState.remove_item(item_id, 1):
		return {"ok": false, "message": "背包里没有它。"}
	var before := GameState.hunger
	GameState.hunger = clampf(before + val, 0.0, 100.0)
	_last_warn = state()
	var healed := 0.0
	var world = Sfx.world
	if world != null and is_instance_valid(world) and is_instance_valid(world.player):
		healed = world.player.heal(float(it.get("heal", 0.0)))
	if it.has("sanity"):
		GameState.change_sanity(float(it.get("sanity", 0.0)))
	if it.has("spirit"):
		GameState.restore_spirit(float(it.get("spirit", 0.0)))
	Sfx.play("eat")
	Sfx.haptic("tap")
	hunger_changed.emit(GameState.hunger)
	return {"ok": true, "message": "你吃下了 %s，饱食度 +%d%s。" % [
		str(it.get("name", item_id)), int(val),
		"" if healed <= 0.0 else "，生命 +%d" % int(healed)]}
