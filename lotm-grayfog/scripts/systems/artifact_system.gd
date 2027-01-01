class_name ArtifactSystem
extends RefCounted
## 封印物：装备在 relic 槽，被动属性由 GameState 计入；
## 主动能力直接复用 AbilityEngine（因此自带范围圈、特效、元素音效），
## 代价按每件封印物自己的 cost 字段施加，并带专属副作用。

const PRESETS := {}


static func equipped() -> Dictionary:
	var id := str(GameState.equipment.get("relic", ""))
	if id == "":
		return {}
	return GameData.item(id)


static func cooldown_left(item_id: String) -> float:
	var ready := float(GameState.flags.get("artifact_ready_" + item_id, 0.0))
	return maxf(0.0, ready - WorldClock.total_minutes * 60.0)


static func is_relic_item(item_id: String) -> bool:
	var it: Dictionary = GameData.item(item_id)
	if it.is_empty():
		return false
	var art: Dictionary = it.get("artifact", {})
	return not art.is_empty()


static func use(item_id: String, world_ref = null) -> Dictionary:
	var it := GameData.item(item_id)
	if not is_relic_item(item_id):
		return {"ok": false, "message": "这不是可催动的神奇物品或封印物。"}
	if str(GameState.equipment.get("relic", "")) != item_id:
		return {"ok": false, "message": "请先把它装备到「遗物/封印物」槽（装备栏 relic），再催动它。"}
	if cooldown_left(item_id) > 0.0:
		return {"ok": false, "message": "尚未冷却（还需 %.0f 秒）。" % cooldown_left(item_id)}
	var art: Dictionary = it.get("artifact", {})
	var world = world_ref if world_ref != null else _world()
	var p = world.player if world else null
	if p == null:
		return {"ok": false, "message": "不在世界中。"}
	var active := str(art.get("active", ""))
	var ability: Dictionary = art.get("ability", {})
	# 灵性消耗：先检查够不够，绝不在放不出来时白扣代价和冷却
	var spirit_cost := float(art.get("spirit_cost", int(ability.get("cost", 20.0))))
	spirit_cost = maxf(spirit_cost, float(ability.get("cost", 0.0)))
	if p.spirit < spirit_cost:
		return {"ok": false, "message": "灵性不足：催动「%s」需要 %.0f 点灵性（当前 %.0f）。" % [str(it.get("name", "")), spirit_cost, p.spirit]}
	# 许愿神灯十次上限
	if active == "wish" and int(GameState.flags.get("wish_lamp_used", 0)) >= 10:
		return {"ok": false, "message": "许愿神灯已被许满十个愿望，灯焰陷入长久的沉寂。"}
	var ok := true
	if active == "wish":
		_wish(p, world)
	elif active == "mirror":
		_arodes(p, world)
	elif not ability.is_empty():
		var res: Dictionary = AbilityEngine.execute(p, ability, p.aim_of_mouse(), world)
		ok = bool(res.get("ok", false))
		if not ok:
			return {"ok": false, "message": "能力未能发动（可能缺少目标或释放条件不满足），未扣除代价。"}
	else:
		return {"ok": false, "message": "这件物品暂时没有可用的主动效果。"}
	# 成功后统一扣灵性、写冷却、结算代价与专属副作用
	p.spirit = maxf(0.0, p.spirit - spirit_cost)
	GameState.flags["artifact_ready_" + item_id] = WorldClock.total_minutes * 60.0 + float(art.get("cooldown", 60.0))
	var cost: Dictionary = art.get("cost", {})
	_apply_cost(p, cost, world)
	var sp := str(cost.get("special", ""))
	if sp != "":
		_apply_special(p, sp, world, it)
	if world and world.has_method("shake"):
		world.shake(3.0, 0.15)
	Sfx.haptic("warn")
	EventBus.notify("你催动了「%s」（消耗灵性 %d）" % [str(it.get("name", "")), int(spirit_cost)], "ritual")
	return {"ok": true, "message": "ok"}


## 编号封印物随身佩戴的持续污染（非编号非凡物品在日常佩戴中污染极小，符合官方手册口径）。
## 玩家可把封印物放在背包里密封保管，战斗前再装备上身——形成原著式的风险取舍。
static func on_time_passed(delta_minutes: int) -> void:
	var eq_id := str(GameState.equipment.get("relic", ""))
	if eq_id == "" or delta_minutes <= 0:
		return
	var it := GameData.item(eq_id)
	var art: Dictionary = it.get("artifact", {})
	if art.is_empty() or not bool(art.get("is_sealed", true)):
		return
	var hours := minf(float(delta_minutes) / 60.0, 3.0)
	var lv := int(art.get("level", 2))
	var s_per_h := 0.55 if lv == 0 else (0.3 if lv == 1 else (0.12 if lv == 2 else 0.04))
	var m_per_h := 0.35 if lv == 0 else (0.2 if lv == 1 else 0.06)
	GameState.change_sanity(-s_per_h * hours)
	GameState.add_madness(m_per_h * hours)


static func _apply_cost(p, cost: Dictionary, world) -> void:
	var lv := int(GameData.item(str(GameState.equipment.get("relic", ""))).get("artifact", {}).get("level", 2))
	var base_s := 10.0 if lv == 0 else (5.0 if lv == 1 else 2.0)
	var base_m := 8.0 if lv == 0 else (4.0 if lv == 1 else 2.0)
	var s := float(cost.get("sanity", base_s))
	var m := float(cost.get("madness", base_m))
	if s != 0.0:
		GameState.change_sanity(-absf(s))
	if m != 0.0:
		GameState.add_madness(absf(m))
	var hr := float(cost.get("hp_ratio", 0.0))
	if hr > 0.0:
		p.take_damage(p.hp_max * hr, "physical", null)
	if lv == 0 and randf() < 0.25:
		p.add_status({"id": "artifact_backlash", "name": "反噬", "kind": "control",
			"effect": "stun", "duration": 2.0, "remaining": 2.0})
	if world and world.has_method("float_text"):
		world.float_text(p.position + Vector2(0, -44), "代价", Color(0.9, 0.45, 0.5), 12)


## 专属副作用：每件封印物用它自己的方式折磨持有者
static func _apply_special(p, key: String, world, it: Dictionary) -> void:
	var nm := str(it.get("name", "封印物"))
	match key:
		"bleed":
			p.add_status({"id": "art_bleed", "name": "失血", "kind": "dot", "element": "blood",
				"duration": 10.0, "remaining": 10.0, "power": 0.02})
			EventBus.notify("%s 在抽取你的鲜血。" % nm, "danger")
		"reveal_all":
			for m in GameState.markers:
				GameState.discovered[str(m.get("id", ""))] = true
			for o in world.objects:
				if is_instance_valid(o) and o.kind == "portal":
					GameState.add_marker(o.obj_id, o.obj_name, o.position, "portal")
			EventBus.notify("黄铜书翻开了。地图上的迷雾暂时退去。", "divination")
		"story":
			EventBus.notify("你忽然觉得，自己正被写进某个故事里。", "mystic")
			GameState.flags["story_mark"] = int(GameState.flags.get("story_mark", 0)) + 1
		"spirit_drain":
			p.spirit = maxf(0.0, p.spirit - p.spirit_max * 0.6)
			EventBus.notify("盛宴抽空了了你的灵性。", "warn")
		"vanish":
			p.add_status({"id": "art_vanish", "name": "被隐秘", "kind": "control",
				"effect": "stun", "duration": 2.5, "remaining": 2.5})
			EventBus.notify("你被黑夜一并抹去了片刻。", "mystic")
		"blind":
			if world and world.has_method("set_zoom"):
				world.set_zoom(0.95, true)
				GameState.flags["blind_until"] = WorldClock.total_minutes + 3.0
			EventBus.notify("你一时分不清哪边是现实，视野收窄了。", "warn")
		"teleport_random":
			var maps: Array = []
			for mid in GameData.fixed_maps.keys():
				if str(mid) not in ["god_realm", "dream_arena", "rift_arena", "cult_ritual"]:
					maps.append(str(mid))
			maps.sort()
			if not maps.is_empty():
				var pick := str(maps[randi() % maps.size()])
				world.enter_fixed(pick)
				EventBus.notify("旧日之盒把你抛到了%s。" % str(GameData.fixed_maps[pick].get("name", pick)), "mystic")
		"hostile_summon":
			if world.has_method("_spawn_enemy"):
				var pos: Vector2 = p.position + Vector2(120, 0)
				world._spawn_enemy("mad_beyonder", pos, 1.0, true)
				EventBus.notify("画里的人物走了出来——它不认得你。", "danger")
		"misfortune":
			p.add_status({"id": "art_misfortune", "name": "厄运", "kind": "debuff",
				"duration": 60.0, "remaining": 60.0,
				"mods": [{"stat": "crit", "mode": "flat", "value": -0.3},
					{"stat": "luck", "mode": "flat", "value": -10}]})
			EventBus.notify("好运之后，厄运如约而至。", "warn")
		"root_self":
			p.add_status({"id": "art_root", "name": "牢笼", "kind": "control",
				"effect": "root", "duration": 6.0, "remaining": 6.0})
		"digestion_loss":
			GameState.digestion = maxf(0.0, GameState.digestion - 25.0)
			EventBus.notify("你的非凡特性被一点点析出，消化度倒退了。", "danger")
		"forget":
			p.add_status({"id": "art_forget", "name": "失忆", "kind": "debuff",
				"duration": 20.0, "remaining": 20.0,
				"mods": [{"stat": "int", "mode": "flat", "value": -10}]})
			EventBus.notify("你忘了自己刚才要做什么。", "warn")
		"backstab":
			if randf() < 0.35:
				p.take_damage(p.hp_max * 0.18, "holy", null)
				EventBus.notify("剑柄上的人头雕像突然松了手。", "danger")
		"scream":
			GameState.change_sanity(-12.0)
			EventBus.notify("冥界深处的尖啸在你耳畔回荡。", "danger")
		"mutate":
			GameState.add_madness(15.0)
			p.add_status({"id": "art_mutate", "name": "异变", "kind": "debuff",
				"duration": 45.0, "remaining": 45.0,
				"mods": [{"stat": "hp", "mode": "pct", "value": -0.12}]})
			EventBus.notify("你的手臂上长出了一小丛青苔。", "danger")
		"chaos_field":
			p.add_status({"id": "art_chaos", "name": "异变场", "kind": "buff",
				"duration": 8.0, "remaining": 8.0,
				"mods": [{"stat": "atk", "mode": "pct", "value": 0.3},
					{"stat": "def", "mode": "pct", "value": -0.3}]})
			EventBus.notify("怀表里的发条乱了套，你的力量也在乱窜。", "warn")
		"pollute":
			GameState.add_madness(20.0)
			EventBus.notify("有什么东西从星空投下了目光。", "danger")
		"shame":
			GameState.change_sanity(-6.0)
			EventBus.notify("阿罗德斯问了一个让你恨不得钻地缝的问题。", "mystic")
		"berserk":
			p.add_status({"id": "art_berserk", "name": "暴躁", "kind": "buff",
				"duration": 15.0, "remaining": 15.0,
				"mods": [{"stat": "atk", "mode": "pct", "value": 0.35},
					{"stat": "def", "mode": "pct", "value": -0.35}]})
		"stun_self":
			p.add_status({"id": "art_dizzy", "name": "眩晕", "kind": "control",
				"effect": "stun", "duration": 1.5, "remaining": 1.5})
		"starve":
			GameState.hunger = maxf(0.0, GameState.hunger - 30.0)
			EventBus.notify("蠕动的饥饿在吞食你的胃。", "warn")
		"tempt":
			if randf() < 0.3:
				p.take_damage(p.hp_max * 0.15, "poison", null)
				EventBus.notify("你差一点就把那杯东西喝了下去。", "danger")
		"age":
			p.add_status({"id": "art_age", "name": "衰老", "kind": "debuff",
				"duration": 60.0, "remaining": 60.0,
				"mods": [{"stat": "hp", "mode": "pct", "value": -0.2},
					{"stat": "speed", "mode": "pct", "value": -0.2}]})
			EventBus.notify("你的头发在一瞬间白了一半。", "danger")
		"weak_point":
			p.add_status({"id": "art_weak", "name": "弱点", "kind": "debuff",
				"duration": 90.0, "remaining": 90.0,
				"mods": [{"stat": "def", "mode": "pct", "value": -0.35}]})
			EventBus.notify("丧钟在你身上留下了一个不存在的弱点。", "warn")
		"mute":
			GameState.flags["mute_until"] = WorldClock.total_minutes + 2.0
			EventBus.notify("你暂时说不出话来。", "warn")
		"devotion":
			GameState.sanity_max = maxf(40.0, GameState.sanity_max - 4.0)
			EventBus.notify("你忽然很想赞美太阳。", "mystic")
		"heat":
			GameState.hunger = maxf(0.0, GameState.hunger - 12.0)
			EventBus.notify("盛夏的燥热让你口干舌燥。", "warn")
		"song":
			for e in world.enemies:
				if is_instance_valid(e) and not e.is_dead and e.position.distance_to(p.position) < 320.0:
					e.add_status({"id": "art_song", "name": "歌声", "kind": "control",
						"effect": "stun", "duration": 1.5, "remaining": 1.5})
			EventBus.notify("海之言开始唱歌——不分敌我。", "warn")
		"thirst":
			GameState.hunger = maxf(0.0, GameState.hunger - 20.0)
			p.take_damage(p.hp_max * 0.06, "blood", null)
			EventBus.notify("你的血液在发烫，需要鲜血。", "danger")
		"lose_ability":
			p.add_status({"id": "art_lose", "name": "能力丢失", "kind": "debuff",
				"duration": 60.0, "remaining": 60.0,
				"mods": [{"stat": "atk", "mode": "pct", "value": -0.2}]})
			EventBus.notify("你暂时想不起自己惯用的那一招了。", "warn")
		"poison_self":
			p.add_status({"id": "art_biotox", "name": "毒气侵体", "kind": "debuff",
				"duration": 20.0, "remaining": 20.0,
				"mods": [{"stat": "def", "mode": "pct", "value": -0.12}]})
			p.take_damage(p.hp_max * 0.04, "poison", null)
			EventBus.notify("你自己也吸进了几口毒素，感到一阵虚弱。", "warn")
		"night_grace":
			p.spirit = minf(p.spirit_max, p.spirit + p.spirit_max * 0.35)
			GameState.reduce_madness(8.0)
			EventBus.notify("黑夜纹章传来一缕安宁的隐秘力量，灵性回复、疯狂下降。", "heal")


static func _wish(p, world) -> void:
	var cnt := int(GameState.flags.get("wish_lamp_used", 0)) + 1
	GameState.flags["wish_lamp_used"] = cnt
	if world and world.has_method("spawn_effect"):
		world.spawn_effect("luck", p.position, 120.0, Color(1.0, 0.85, 0.4), 1.0)
	if cnt <= 2:
		# 前两个愿望可用语言与准备规避扭曲：给强力干净的神灯赐福（按愿望序号给不同侧重）
		p.heal(p.hp_max * 0.7)
		p.spirit = minf(p.spirit_max, p.spirit + p.spirit_max * 0.6)
		p.add_status({"id": "wish_boon_%d" % cnt, "name": "灯神赐福", "kind": "buff",
			"duration": 60.0, "remaining": 60.0,
			"mods": [{"stat": "atk", "mode": "pct", "value": 0.65}, {"stat": "def", "mode": "pct", "value": 0.4}]})
		EventBus.notify("第 %d 个愿望被精准地实现了。灯焰温柔，赐福加身（持续60秒）。" % cnt, "good")
	elif cnt == 3:
		# 第三个愿望绝对危险——给出极致力量同时扭曲命运
		p.heal(p.hp_max)
		p.add_status({"id": "wish_3_twist", "name": "扭曲的命运", "kind": "debuff",
			"duration": 120.0, "remaining": 120.0,
			"mods": [{"stat": "atk", "mode": "pct", "value": 0.9}, {"stat": "def", "mode": "pct", "value": -0.45}]})
		GameState.change_sanity(-25.0)
		GameState.add_madness(28.0)
		p.take_damage(p.hp_max * 0.28, "chaos", null)
		EventBus.notify("第三个愿望——灯神狞笑起来。你得到了压倒性的力量，但命运随即向你索要扭曲的代价！", "death")
	else:
		# 4~10 个愿望：随机实现并伴随越来越深的扭曲
		var roll := randf()
		if roll < 0.5:
			p.heal(p.hp_max * 0.6)
			p.add_status({"id": "wish_mid", "name": "强运的余晖", "kind": "buff",
				"duration": 40.0, "remaining": 40.0, "mods": [{"stat": "atk", "mode": "pct", "value": 0.5}]})
			EventBus.notify("第 %d 个愿望以一种勉强说得通的方式实现了。但你隐约觉得哪里不对。" % cnt, "warn")
		else:
			p.take_damage(p.hp_max * (0.12 + cnt * 0.02), "chaos", null)
			GameState.change_sanity(-10.0)
			GameState.add_madness(12.0)
			EventBus.notify("第 %d 个愿望被灯神恶意地曲解了！现实扭曲着向你合拢。" % cnt, "death")
	# 官方手册：持有者≠拥有者提示（非首任持有状态提醒）
	EventBus.notify("（许愿神灯累计已许 %d / 10 个愿望；持有者不等于拥有者。）" % cnt, "mystic")


static func _arodes(p, world) -> void:
	var revealed := 0
	if world != null:
		for e in world.enemies:
			if is_instance_valid(e) and not e.is_dead and e.position.distance_to(p.position) <= 14.0 * 32.0:
				revealed += 1
				if revealed <= 4:
					e.add_status({"id": "arodes_mark", "name": "被看穿", "kind": "debuff",
						"duration": 20.0, "remaining": 20.0,
						"mods": [{"stat": "def", "mode": "pct", "value": -0.3}]})
		if world.has_method("spawn_effect"):
			world.spawn_effect("mirror", p.position, 14.0 * 32.0, Color(0.78, 0.88, 1.0), 0.9)
	EventBus.notify("阿罗德斯运转银镜，映照出周围 %d 名敌人的弱点，同时用只有你听得见的声音追问了一个羞耻的问题。" % revealed, "divination")


static func _weakness(ctype: String) -> String:
	match ctype:
		"undead": return "净化弹、银弹、猎魔弹与神圣伤害"
		"spirit": return "净化弹、猎魔弹与银制武器（普通子弹无效）"
		"construct": return "闪电与酸蚀"
		"demon": return "神圣与银"
		"human": return "常规武器即可"
	return "未知"


static func _world():
	var scene = Engine.get_main_loop().current_scene
	if scene != null and "world" in scene:
		return scene.world
	return null
