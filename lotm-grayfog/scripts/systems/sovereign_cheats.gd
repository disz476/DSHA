class_name SovereignCheats
extends RefCounted
## 作者专属内测金手指能力库：
## 全部方法强制校验 MetaProgress.cheat_active()（需通过服务端/加盐哈希口令鉴权），
## 未授权玩家即使篡改存档里的开关字段也一律拒绝执行或无效化，绝不干扰正常游戏平衡。

const DENIED_MSG := "灰雾未认主：这里只对特定之人回应。"


static func allowed() -> bool:
	return MetaProgress.cheat_active()


static func _deny() -> Dictionary:
	return {"ok": false, "message": DENIED_MSG}


# ------------------------------------------------------------------ 财富与物品

static func grant_money(pence: int) -> Dictionary:
	if not allowed():
		return _deny()
	GameState.money += pence
	if pence > 0:
		GameState.stats_counters["money_earned"] = int(GameState.stats_counters.get("money_earned", 0)) + pence
	Sfx.play("coin", 0.9)
	return {"ok": true, "message": "金镑入账：现金 %d 便士。" % GameState.money}


static func fill_bank() -> Dictionary:
	if not allowed():
		return _deny()
	Finance.ensure_state()
	for b in MetaProgress.banks():
		var bid := str(b.get("id", ""))
		if bid != "":
			GameState.bank[bid] = 24000000  # 10万金镑
	Sfx.play("coin")
	return {"ok": true, "message": "皇家银行各户头已存入巨额信用金（每户 10 万金镑）。"}


static func give_item(item_id: String, count: int = 1) -> Dictionary:
	if not allowed():
		return _deny()
	if GameData.item(item_id).is_empty():
		return {"ok": false, "message": "物品不存在。"}
	var added := GameState.add_item(item_id, maxi(1, count))
	Sfx.play("pickup", 0.8)
	var nm := str(GameData.item(item_id).get("name", item_id))
	return {"ok": true, "message": "获得 %s ×%d%s" % [nm, added, ("（背包已满，剩余未放入）" if added < count else "")]}


static func give_relic_box() -> Dictionary:
	if not allowed():
		return _deny()
	# 内测神器包：许愿神灯、魔镜阿罗德斯、蠕动的饥饿、丧钟、星之杖、亵渎纸牌、生物毒素瓶、太阳胸针等
	var want := [
		"artifact_0_05", "artifact_1_mirror", "artifact_1_glove", "artifact_1_bell",
		"artifact_0_62", "artifact_x_tinder", "wpn_biotoxin", "artifact_x_brooch",
	]
	var got: Array = []
	for iid in want:
		if not GameData.item(iid).is_empty():
			GameState.add_item(iid, 1)
			got.append(str(GameData.item(iid).get("name", iid)))
	Sfx.play("levelup", 0.9)
	return {"ok": true, "message": "内测神器匣已开启（%d 件）：%s。装备到遗物槽/武器槽即可催动。" % [got.size(), "、".join(got.slice(0, 4)) + " 等"]}


# ------------------------------------------------------------------ 途径序列与晋升体验

static func set_pathway_sequence(pid: String, tier: int) -> Dictionary:
	if not allowed():
		return _deny()
	if GameData.pathway(pid).is_empty():
		return {"ok": false, "message": "途径不存在。"}
	var t := clampi(tier, 0, 9)
	GameState.pathway_id = pid
	GameState.set_sequence(pid, t)
	GameState.digestion = 100.0
	# 给属性点支撑高序列体验（内测专属）
	GameState.attrs["str"] = int(GameState.attrs.get("str", 5)) + (20 if t <= 2 else 8)
	GameState.attrs["will"] = int(GameState.attrs.get("will", 5)) + (25 if t <= 2 else 8)
	GameState.attrs["int"] = int(GameState.attrs.get("int", 5)) + (15 if t <= 2 else 6)
	GameState.recompute_derived()
	_refill_internal()
	_refresh_player_skills()
	Sfx.play("levelup", 1.0)
	var pname := str(GameData.pathway(pid).get("name", pid))
	return {"ok": true, "message": "已切换为【%s途径 · 序列 %d】，魔药瞬间消化 100%%，原著该序列全部技能已装载。" % [pname, t]}


static func become_true_god(pid: String) -> Dictionary:
	if not allowed():
		return _deny()
	var r := set_pathway_sequence(pid, 0)
	if not bool(r.get("ok", false)):
		return r
	if GameState.has_method("claim_uniqueness"):
		GameState.claim_uniqueness(pid)
	GameState.madness = 0.0
	GameState.sanity = GameState.sanity_max
	# 凝聚该途径常见对应源质或神性
	GameState.add_item("mat_divinity_shard", 10)
	GameState.recompute_derived()
	_refresh_player_skills()
	return {"ok": true, "message": "序列 0 真神权柄加身！唯一性已烙印，神话生物之躯与权柄技能全部解锁。去碾压一切吧。"}


static func _refill_internal() -> void:
	GameState.hp_max = maxf(GameState.hp_max, 120.0)
	GameState.spirit_max = maxf(GameState.spirit_max, 120.0)
	GameState.hp = GameState.hp_max
	GameState.spirit = GameState.spirit_max
	GameState.sanity = GameState.sanity_max
	GameState.madness = 0.0
	GameState.hunger = 100.0


static func refill_all() -> Dictionary:
	if not allowed():
		return _deny()
	_refill_internal()
	if GameData.recipes.size() > GameState.known_recipes.size():
		for rid in GameData.recipes.keys():
			if not (str(rid) in GameState.known_recipes):
				GameState.known_recipes.append(str(rid))
	GameState.recompute_derived()
	_refresh_player_skills()
	EventBus.stats_changed.emit()
	Sfx.play("heal", 0.9)
	return {"ok": true, "message": "状态全满：生命/灵性/理智/饱食拉满、疯狂清零，并解锁全部魔药调配配方。"}


static func instant_digest() -> Dictionary:
	if not allowed():
		return _deny()
	GameState.digestion = 100.0
	EventBus.digestion_changed.emit(100.0)
	Sfx.play("levelup", 0.7)
	return {"ok": true, "message": "当前序列魔药消化度直接 100%（扮演与消化门槛已跨过了，现在可以正常晋升）。"}


static func absorb_harvested_char(pid: String, count: int) -> Dictionary:
	if not allowed():
		return _deny()
	var held: Dictionary = GameState.flags.get("characteristics", {})
	var key := "%s:8" % pid
	held[key] = int(held.get(key, 0)) + maxi(1, count)
	GameState.flags["characteristics"] = held
	CharacteristicSystem.absorb(pid, 8, mini(3, count))
	return {"ok": true, "message": "非凡特性已注入你的特性池（并获得吸收后的消化与经验，理智已回满）。"}


# ------------------------------------------------------------------ 源质与神位

static func claim_all_sefirah() -> Dictionary:
	if not allowed():
		return _deny()
	var n := 0
	for s in DivinitySystem.all_sefirah():
		var sid := str(s.get("id", ""))
		if sid == "":
			continue
		var before: bool = (GameState.flags.get("sefirah_claimed", {}) as Dictionary).has(sid)
		DivinitySystem.call("_claim_source", sid, null)
		if not before:
			n += 1
	GameState.madness = 0.0
	GameState.sanity = GameState.sanity_max
	GameState.recompute_derived()
	_refresh_player_skills()
	return {"ok": true, "message": "九大源质印记已全部凝聚入体（本次新增 %d 份），源质权柄技能已在技能列表中点亮。旧日的低语也伤不了你分毫。" % n}


# ------------------------------------------------------------------ 内测战斗特权（开关存在 flags，但每次 tick/受伤都二次鉴权）

static func toggle_privilege(key: String) -> Dictionary:
	if not allowed():
		return _deny()
	if key not in ["invincible", "one_shot", "auto_refill"]:
		return {"ok": false, "message": "未知内测开关。"}
	var fkey := "sovereign_" + key
	var now := not bool(GameState.flags.get(fkey, false))
	GameState.flags[fkey] = now
	return {"ok": true, "active": now, "message": "已%s。" % ({"invincible": "开启无敌护盾", "one_shot": "开启一念秒杀光环", "auto_refill": "开启无限灵性体力"})[key] if now else "已关闭该内测特权"}


static func tick(world, delta: float) -> void:
	# 安全阀：一旦授权失效，立即把所有内测战斗开关关掉
	if not MetaProgress.cheat_active():
		if bool(GameState.flags.get("sovereign_invincible", false)) or bool(GameState.flags.get("sovereign_one_shot", false)):
			GameState.flags["sovereign_invincible"] = false
			GameState.flags["sovereign_one_shot"] = false
			GameState.flags["sovereign_auto_refill"] = false
		return
	# 实际回满由 combat_pulse 执行，此处仅负责在授权失效时关闭特权


static var _pulse_t: float = 0.0

static func combat_pulse(world, delta: float) -> void:
	if not MetaProgress.cheat_active() or world == null or not is_instance_valid(world.player):
		return
	_pulse_t -= delta
	if bool(GameState.flags.get("sovereign_auto_refill", false)):
		GameState.hp = GameState.hp_max
		GameState.spirit = GameState.spirit_max
		GameState.sanity = GameState.sanity_max
	if not bool(GameState.flags.get("sovereign_one_shot", false)) or _pulse_t > 0.0:
		return
	_pulse_t = 0.4
	for e in world.enemies:
		if is_instance_valid(e) and not bool(e.is_dead) and e.position.distance_to(world.player.position) < 900.0:
			if "take_damage" in e:
				e.take_damage(99999999.0, "arcane", world.player)


# ------------------------------------------------------------------ 陪练召唤与传送（内测特权）

static func summon_training(tier: String, world) -> Dictionary:
	if not allowed():
		return _deny()
	if world == null:
		return {"ok": false, "message": "需要处于场景世界中。"}
	var pool: Array = []
	if tier == "low":
		pool = ["thug", "mad_beyonder", "cultist", "thug", "docker_ghoul"]
	elif tier == "high":
		pool = ["blood_earl", "faceless_bishop", "sequence5_hunter", "sharon_lady"]
	else:
		pool = ["spirit_king"]
	var base: Vector2 = world.player.position
	var n := 0
	for i in range(pool.size()):
		var tid := str(pool[i])
		if GameData.enemy(tid).is_empty():
			continue
		var pos := Vector2(base.x + 140.0 + (i % 3) * 80.0, base.y - 100.0 + float(i / 3) * 90.0)
		# 内测陪练强制刷出用于测技能特效与范围（普通游戏永不走 force=true）
		var e = world._spawn_enemy(tid, pos, 0.85, true)
		if e != null:
			if "display_name" in e and not e.is_boss:
				e.display_name = "内测陪练·" + str(e.display_name)
			n += 1
	return {"ok": true, "message": "已召唤 %d 个内测陪练目标在你身边，放技能试特效吧！" % n if n > 0 else "召唤受当前区域限制，请换到野外再试。"}


static func summon_deity(gid: String, world) -> Dictionary:
	if not allowed():
		return _deny()
	if world == null:
		return {"ok": false}
	var gods: Array = DivinitySystem.get("gods") if DivinitySystem.get("gods") != null else []
	var found: Dictionary = {}
	for g in gods:
		if str(g.get("id", "")) == gid:
			found = g
			break
	if found.is_empty():
		return {"ok": false, "message": "神祇 ID 不存在。"}
	var tid: String = str(DivinitySystem.call("_ensure_god_template", found))
	var pos := Vector2(world.player.position.x, world.player.position.y - 200.0)
	var e = world._spawn_enemy(tid, pos, 0.6, true)
	if e == null:
		return {"ok": false, "message": "神祇降临失败（同屏单位已满）。"}
	world.notify("【内测神降】%s的神国虚影在你面前撕开——祂的气息让你瞬间窒息，理性值受到冲击。" % str(found.get("name", "神明")), "legend")
	GameState.madness = minf(100.0, GameState.madness + 10.0)
	return {"ok": true, "message": "神祇【%s】已降临眼前！试着用刚拿到的权柄和封印物挑战祂吧。（击杀祂可触发取代神位流程）" % str(found.get("name", "神明"))}


static func warp_to_map(map_id: String, world) -> Dictionary:
	if not allowed():
		return _deny()
	if world == null or not world.has_method("enter_fixed"):
		return {"ok": false, "message": "不在可进入固定地图的场景。"}
	var ok: bool = bool(world.enter_fixed(map_id))
	return {"ok": ok, "message": "内测门扉已开启，你一步跨入了 %s。" % map_id if ok else "地图 %s 无法打开。" % map_id}


static func recruit_full_party() -> Dictionary:
	if not allowed():
		return _deny()
	var n := 0
	for d in CompanionSystem.all():
		var cid := str(d.get("id", ""))
		if cid == "":
			continue
		CompanionSystem.recruit(cid)
		CompanionSystem.add_affinity(cid, 50)
		n += 1
	return {"ok": true, "message": "所有可用同伴已加入你的队伍并满好感（共处理 %d 人）。" % n}


static func _refresh_player_skills() -> void:
	if GameState.has_method("refresh_abilities"):
		GameState.call("refresh_abilities")
	var scene = Engine.get_main_loop().current_scene
	if scene != null and "world" in scene and scene.world != null and scene.world.player != null:
		scene.world.player.sync_from_state()
		scene.world.player.refresh_abilities()
