extends Node
## 肉鸽祝福：每层首领倒下后三选一，加成在当前一轮遗迹中持续叠加。
## 这些加成直接进入属性重算与命中结算，不是面板上的装饰文字。

const POOL := [
	{"id": "fog_blood", "name": "灰雾之血", "desc": "生命上限 +18%", "rarity": 1, "mods": {"hp_pct": 0.18}},
	{"id": "hunter_lung", "name": "猎人的肺", "desc": "移动速度 +12%，闪避 +4%", "rarity": 1, "mods": {"speed_pct": 0.12, "dodge": 0.04}},
	{"id": "iron_stomach", "name": "铁胃", "desc": "防御 +15%", "rarity": 1, "mods": {"def_pct": 0.15}},
	{"id": "zealot", "name": "狂信者之怒", "desc": "攻击 +18%", "rarity": 1, "mods": {"atk_pct": 0.18}},
	{"id": "gambler", "name": "赌徒之眼", "desc": "暴击率 +8%", "rarity": 1, "mods": {"crit": 0.08}},
	{"id": "leech", "name": "血蛭", "desc": "造成伤害的 8% 转化为生命", "rarity": 2, "mods": {"lifesteal": 0.08}},
	{"id": "spirit_echo", "name": "灵界回响", "desc": "灵性上限 +20%", "rarity": 1, "mods": {"spirit_pct": 0.20}},
	{"id": "shadow_step", "name": "阴影步", "desc": "闪避 +8%", "rarity": 2, "mods": {"dodge": 0.08}},
	{"id": "fate_coin", "name": "命运硬币", "desc": "幸运 +15%，暴击 +3%", "rarity": 2, "mods": {"luck": 15.0, "crit": 0.03}},
	{"id": "ritual_ember", "name": "仪式余烬", "desc": "攻击 +12%，防御 +8%", "rarity": 2, "mods": {"atk_pct": 0.12, "def_pct": 0.08}},
	{"id": "mad_tolerance", "name": "疯狂耐受", "desc": "理智上限 +20%，灵性上限 +10%", "rarity": 2, "mods": {"sanity_pct": 0.20, "spirit_pct": 0.10}},
	{"id": "executioner", "name": "处刑者", "desc": "普通敌人生命低于 12% 时直接处决", "rarity": 3, "mods": {"execute": 0.12}},
	{"id": "giant_vein", "name": "巨人血脉", "desc": "生命 +28%，防御 +10%", "rarity": 3, "mods": {"hp_pct": 0.28, "def_pct": 0.10}},
	{"id": "red_priest", "name": "红祭司的余烬", "desc": "攻击 +25%，暴击 +5%", "rarity": 3, "mods": {"atk_pct": 0.25, "crit": 0.05}},
]

var stacks: Dictionary = {}
var order: Array = []


func clear() -> void:
	stacks.clear()
	order.clear()
	if GameState != null:
		GameState.recompute_derived()


func roll(count: int = 3, depth: int = 1) -> Array:
	var pool := POOL.duplicate(true)
	var out: Array = []
	var idx := 0
	while out.size() < count and not pool.is_empty():
		var weights: Array = []
		var total := 0.0
		for b in pool:
			var r := int(b.get("rarity", 1))
			var w := 1.0
			if r == 2:
				w = 0.55 + depth * 0.06
			elif r == 3:
				w = 0.18 + depth * 0.05
			weights.append(w)
			total += w
		var pick := randf() * total
		for i in range(pool.size()):
			pick -= float(weights[i])
			if pick <= 0.0 or i == pool.size() - 1:
				idx = i
				break
		out.append(pool[idx])
		pool.remove_at(idx)
	return out


func apply(id: String) -> Dictionary:
	for b in POOL:
		if str(b.get("id", "")) == id:
			stacks[id] = int(stacks.get(id, 0)) + 1
			if not order.has(id):
				order.append(id)
			GameState.recompute_derived()
			var hp_ratio := clampf(GameState.hp / maxf(GameState.hp_max, 1.0), 0.05, 1.0)
			GameState.hp = maxf(GameState.hp, GameState.hp_max * hp_ratio)
			return b
	return {}


func mods() -> Dictionary:
	var out := {"hp_pct": 0.0, "spirit_pct": 0.0, "sanity_pct": 0.0, "atk_pct": 0.0, "def_pct": 0.0,
		"speed_pct": 0.0, "crit": 0.0, "dodge": 0.0, "lifesteal": 0.0, "luck": 0.0, "execute": 0.0}
	for id in order:
		var n := int(stacks.get(id, 0))
		for b in POOL:
			if str(b.get("id", "")) != id:
				continue
			for k in b.get("mods", {}).keys():
				out[k] = float(out.get(k, 0.0)) + float(b["mods"][k]) * n
			break
	return out


func summary() -> String:
	if order.is_empty():
		return "本轮尚未取得祝福"
	var parts: Array = []
	for id in order:
		for b in POOL:
			if str(b.get("id", "")) == id:
				var n := int(stacks.get(id, 0))
				parts.append("%s%s" % [str(b.get("name", id)), (" ×%d" % n) if n > 1 else ""])
				break
	return " ｜ ".join(parts)
