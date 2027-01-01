extends RefCounted
## 占卜系统（原著核心手段之一）。
## 四种占卜方法 × 六个主题，结果不是纯文本：明确启示会真实作用于
## 任务进度、物品鉴定、战斗增益、消化进度与理智；失败可能反噬。

const METHODS := {
	"pendulum": {
		"name": "灵摆占卜", "cost": 6.0, "base": 0.55, "time": 1.2,
		"desc": "最常见的方式：悬起灵摆，默念问题七遍。快，但容易被干扰。",
	},
	"astral": {
		"name": "星灵体占卜", "cost": 12.0, "base": 0.70, "time": 1.6,
		"desc": "让星灵体升入灵界俯瞰命运之河。较准，消耗更大。",
	},
	"dream": {
		"name": "梦境占卜", "cost": 18.0, "base": 0.85, "time": 2.0, "need_safe": true,
		"desc": "在梦中获得启示。最准，但必须身处安全之地。",
	},
	"fog": {
		"name": "灰雾之上占卜", "cost": 0.0, "base": 0.95, "time": 2.2, "need_fog": true,
		"desc": "登上灰雾之上再占卜：不受干扰、不消耗灵性。需灰雾权限。",
	},
}

const TOPICS := {
	"quest": {"name": "任务线索", "desc": "占卜追踪中的任务目标下落。", "hard": 0.05},
	"danger": {"name": "危险来源", "desc": "占卜周围的致命危险来自哪里。", "hard": 0.0},
	"item": {"name": "物品来历", "desc": "占卜手中物品的来历与隐患。", "hard": 0.08},
	"ritual": {"name": "仪式可行", "desc": "占卜仪式与晋升是否可行。", "hard": 0.05},
	"fate": {"name": "前路吉凶", "desc": "占卜接下来一段时间的运势。", "hard": 0.0},
	"self": {"name": "自身隐患", "desc": "占卜自己身上的失控征兆。", "hard": 0.0},
}

const PATH_BONUS := ["pathway_hermit", "pathway_fate", "pathway_spectator", "pathway_fool", "pathway_door"]

static var history: Array = []
static var cooldown: float = 0.0


static func method_list() -> Array:
	return ["pendulum", "astral", "dream", "fog"]


static func topic_list() -> Array:
	return ["quest", "danger", "item", "ritual", "fate", "self"]


static func tick(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)


static func check(method: String, world) -> Dictionary:
	var m: Dictionary = METHODS.get(method, {})
	if m.is_empty():
		return {"ok": false, "reason": "未知的占卜方法"}
	if cooldown > 0.0:
		return {"ok": false, "reason": "刚占卜过，心绪未宁（还需 %d 秒）" % int(ceil(cooldown))}
	if bool(m.get("need_fog", false)) and not GatheringSystem.has_sefirah_access():
		return {"ok": false, "reason": "你还没有登上灰雾之上的权限"}
	if bool(m.get("need_safe", false)) and not _is_safe(world):
		return {"ok": false, "reason": "周围有敌意目标，无法入睡入梦"}
	var cost: float = float(m.get("cost", 0.0))
	if GameState.spirit < cost:
		return {"ok": false, "reason": "灵性不足（需要 %d）" % int(cost)}
	return {"ok": true}


static func _is_safe(world) -> bool:
	if world == null:
		return true
	for a in world.actors:
		if a.is_dead or a.is_player:
			continue
		if a.team != world.player.team and a.position.distance_to(world.player.position) < 320.0:
			return false
	return true


static func chance(method: String, topic: String) -> float:
	var m: Dictionary = METHODS.get(method, {})
	var t: Dictionary = TOPICS.get(topic, {})
	var c: float = float(m.get("base", 0.5)) - float(t.get("hard", 0.0))
	c += float(GameState.attrs.get("will", 5)) * 0.012
	c += float(GameState.attrs.get("luck", 5)) * 0.006
	if GameState.pathway_id in PATH_BONUS:
		c += 0.12
		if GameState.is_beyonder():
			c += float(9 - GameState.sequence) * 0.015
	if GameState.sanity < 40.0:
		c -= 0.15
	if GameState.madness > 30:
		c -= 0.10
	return clampf(c, 0.05, 0.97)


static func perform(method: String, topic: String, world) -> Dictionary:
	var chk: Dictionary = check(method, world)
	if not bool(chk.get("ok", false)):
		return {"ok": false, "grade": "reject", "title": "无法占卜", "lines": [str(chk.get("reason", ""))], "rewards": []}
	var m: Dictionary = METHODS[method]
	var t: Dictionary = TOPICS[topic]
	var cost: float = float(m.get("cost", 0.0))
	if cost > 0.0:
		GameState.use_spirit(cost)
	var p: float = chance(method, topic)
	var roll: float = randf()
	var grade := "fail"
	if roll < p * 0.72:
		grade = "clear"
	elif roll < p:
		grade = "vague"
	elif randf() < (0.5 if GameState.sanity < 40.0 else 0.22):
		grade = "backlash"
	cooldown = 14.0
	QuestSystem.on_action("divination")
	var res := {"ok": true, "grade": grade, "method": method, "topic": topic,
		"title": "", "lines": [], "rewards": [], "chance": p}
	match grade:
		"clear":
			res["title"] = "启示明确"
			_apply(world, topic, res, true)
		"vague":
			res["title"] = "启示模糊"
			_apply(world, topic, res, false)
		"fail":
			res["title"] = "占卜失败"
			res["lines"].append("灵界一片沉寂，你没有得到任何回应。")
			res["rewards"].append("损失灵性 %d" % int(cost))
		"backlash":
			res["title"] = "占卜反噬"
			res["lines"].append("你看见了不该看的东西——帷幕之后有目光回望了你。")
			var loss: float = minf(18.0, GameState.sanity)
			GameState.sanity = maxf(0.0, GameState.sanity - loss)
			GameState.madness = int(GameState.madness) + 4
			if world and world.player:
				world.player.add_status({
					"id": "div_backlash", "name": "心神不宁", "kind": "debuff", "duration": 18.0,
					"mods": [{"stat": "crit", "mode": "flat", "value": -0.12},
						{"stat": "dodge", "mode": "flat", "value": -0.10}],
				})
			res["rewards"].append("理智 -%d，疯狂 +4，18 秒内暴击与闪避下降" % int(loss))
	history.push_front({"method": m["name"], "topic": t["name"], "grade": grade, "title": res["title"]})
	if history.size() > 8:
		history.resize(8)
	return res


static func _apply(world, topic: String, res: Dictionary, clear: bool) -> void:
	var pl = world.player if world else null
	match topic:
		"quest":
			var q: Dictionary = QuestSystem.tracked()
			if q.is_empty():
				res["lines"].append("你目前没有追踪中的任务，启示指向一片空白。")
				res["rewards"].append("灵性 +10")
				GameState.spirit = minf(GameState.spirit_max, GameState.spirit + 10.0)
				return
			var qid: String = str(q.get("id", ""))
			var obj: Dictionary = QuestSystem._objective(qid)
			res["lines"].append("「%s」——%s" % [str(q.get("name", qid)), str(obj.get("text", obj.get("desc", obj.get("type", "目标就在附近"))))])
			if clear:
				QuestSystem._bump(qid, 1)
				res["rewards"].append("任务目标推进 1 步")
			else:
				res["rewards"].append("只得到大致方向，目标未推进")
		"danger":
			var names: Array = []
			if world:
				for a in world.actors:
					if a.is_dead or a.is_player or a.team == pl.team:
						continue
					if a.position.distance_to(pl.position) < 520.0 and not names.has(a.display_name):
						names.append(a.display_name)
			if names.is_empty():
				res["lines"].append("启示告诉你：附近没有能威胁你的东西。")
			else:
				res["lines"].append("危险来自：%s" % "、".join(names.slice(0, 4)))
			if pl:
				pl.add_status({
					"id": "div_alert", "name": "警觉", "kind": "buff",
					"duration": 30.0 if clear else 12.0,
					"mods": [{"stat": "crit", "mode": "flat", "value": 0.15 if clear else 0.06},
						{"stat": "dodge", "mode": "flat", "value": 0.12 if clear else 0.05}],
				})
			res["rewards"].append("获得「警觉」%d 秒：暴击与闪避提升" % (30 if clear else 12))
		"item":
			var done: Array = []
			for slot in GameState.inventory.list():
				var iid: String = str(slot.get("id", ""))
				if iid == "" or GameState.identified.has(iid):
					continue
				GameState.identified[iid] = true
				done.append(str(GameData.item(iid).get("name", iid)))
				if not clear:
					break
			if done.is_empty():
				res["lines"].append("你手中的东西都已被你看穿，启示转向了别处。")
				GameState.dust += 20
				res["rewards"].append("粉尘 +20")
			else:
				res["lines"].append("你看穿了：%s" % "、".join(done))
				res["rewards"].append("鉴定 %d 件物品（已识破其隐患）" % done.size())
		"ritual":
			var gain: float = 6.0 if clear else 2.0
			GameState.add_digestion(gain)
			if clear:
				GameState.spirit = GameState.spirit_max
			res["lines"].append("启示确认：你选择的道路走得通，仪式没有偏离。")
			res["rewards"].append("消化进度 +%.0f%%%s" % [gain, "，灵性回满" if clear else ""])
		"fate":
			if pl:
				pl.add_status({
					"id": "div_luck", "name": "好运", "kind": "buff",
					"duration": 45.0 if clear else 15.0,
					"mods": [{"stat": "crit", "mode": "flat", "value": 0.20 if clear else 0.08},
						{"stat": "dodge", "mode": "flat", "value": 0.10 if clear else 0.04}],
				})
			res["lines"].append("命运之河在这一段偏向了你。" if clear else "命运之河只泛起了微弱的涟漪。")
			res["rewards"].append("获得「好运」%d 秒" % (45 if clear else 15))
		"self":
			var heal: float = 25.0 if clear else 8.0
			GameState.sanity = minf(GameState.sanity_max, GameState.sanity + heal)
			GameState.madness = maxi(0, int(GameState.madness) - (4 if clear else 1))
			res["lines"].append("你审视自身：疯狂尚未失控，但锚需要更稳。" if clear else "你隐约察觉到心底的躁动。")
			res["rewards"].append("理智 +%d，疯狂 -%d" % [int(heal), 4 if clear else 1])
