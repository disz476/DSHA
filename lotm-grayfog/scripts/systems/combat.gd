class_name Combat
extends RefCounted
## 战斗数学：伤害计算、抗性、状态判定。
## 所有公式集中在此，便于平衡与测试；不持有任何状态。

const ELEMENTS := ["physical", "holy", "silver", "hunter", "bullet", "blade", "fire", "lightning", "shadow", "poison", "mind", "death", "arcane", "spatial", "time", "blood", "nature", "chaos", "order", "truth", "fate"]

## 生物类型 -> 元素倍率
const CREATURE_WEAKNESS := {
	"undead": {"holy": 1.7, "silver": 1.5, "hunter": 1.8, "fire": 1.2, "death": 0.3, "poison": 0.1,
		"physical": 0.15, "bullet": 0.0, "blade": 0.05, "mind": 0.6},
	"spirit": {"silver": 1.5, "holy": 1.6, "hunter": 1.8, "physical": 0.0, "bullet": 0.0, "blade": 0.0,
		"death": 0.4, "mind": 1.2, "fire": 0.6},
	"beast": {"fire": 1.2, "poison": 1.2, "nature": 0.8},
	"human": {"mind": 1.1, "physical": 1.0},
	"construct": {"lightning": 1.6, "acid": 1.4, "mind": 0.0, "poison": 0.0},
	"demon": {"holy": 1.6, "silver": 1.3, "fire": 0.5},
	"angel": {"holy": 0.5, "shadow": 1.3, "truth": 1.2},
	"god": {"all": 0.8},
}


static func element_multiplier(creature_type: String, element: String) -> float:
	var table: Dictionary = CREATURE_WEAKNESS.get(creature_type, {})
	if table.has("all"):
		return float(table["all"])
	if table.has(element):
		return float(table[element])
	return 1.0


## 同途径高位压制（原著：高阶非凡者对同途径低阶有压制力，死神、暴君、倒吊人尤其明显）
const SUPPRESS_HEAVY := ["pathway_death", "pathway_tyrant", "pathway_hanged"]


static func seq_of(a) -> int:
	if a == null:
		return 10
	if "seq" in a:
		return int(a.seq)
	if "sequence" in a:
		return int(a.sequence)
	return 10


static func pathway_of(a) -> String:
	if a == null:
		return ""
	if "path_id" in a and str(a.path_id) != "":
		return str(a.path_id)
	if "pathway_id" in a:
		return str(a.pathway_id)
	return ""


static func suppression(attacker, defender) -> Dictionary:
	if attacker == null or defender == null:
		return {"mult": 1.0, "tag": false}
	var pa := pathway_of(attacker)
	var pd := pathway_of(defender)
	if pa == "" or pa != pd:
		return {"mult": 1.0, "tag": false}
	var diff := seq_of(defender) - seq_of(attacker)
	if diff < 2:
		return {"mult": 1.0, "tag": false}
	var heavy: bool = pa in SUPPRESS_HEAVY
	var mult := 1.0 + (0.22 if heavy else 0.12) * float(diff - 1)
	mult = minf(mult, 2.6 if heavy else 1.8)
	return {"mult": mult, "tag": true, "heavy": heavy, "diff": diff, "pathway": pa}


static func calc_damage(attacker, defender, power: float, element: String = "physical",
		random_source: RandomNumberGenerator = null) -> Dictionary:
	var atk: float = attacker.get_effective_stat("atk") if attacker.has_method("get_effective_stat") else 10.0
	var dfn: float = defender.get_effective_stat("def") if defender.has_method("get_effective_stat") else 0.0
	var raw := atk * power
	var mitigation := dfn / (dfn + 60.0)
	var mult := 1.0
	if defender.has_method("element_multiplier"):
		mult = defender.element_multiplier(element)
	var variance := 1.0
	if random_source:
		variance = 0.92 + random_source.randf() * 0.16
	var crit := false
	var crit_chance: float = attacker.crit_chance if "crit_chance" in attacker else 0.05
	var roll := random_source.randf() if random_source else randf()
	if roll < crit_chance:
		crit = true
		mult *= 1.6
	var sup := suppression(attacker, defender)
	mult *= float(sup["mult"])
	var amount := maxf(1.0, raw * (1.0 - mitigation) * mult * variance)
	if attacker != null and "is_player" in attacker and attacker.is_player:
		amount *= GameState.damage_dealt_mod()
	return {"amount": amount, "crit": crit, "element": element, "multiplier": mult, "suppress": sup}


static func status_power(actor, status_id: String) -> float:
	var total := 0.0
	for s in actor.statuses:
		if s.get("id", "") == status_id:
			total += float(s.get("power", 1.0))
	return total


static func has_control(actor) -> bool:
	for s in actor.statuses:
		if s.get("kind", "") == "control" and float(s.get("remaining", 0.0)) > 0.0:
			return true
	return false


static func control_type(actor) -> String:
	for s in actor.statuses:
		if s.get("kind", "") == "control" and float(s.get("remaining", 0.0)) > 0.0:
			return str(s.get("effect", "stun"))
	return ""


static func cleanse(actor, tags: Array) -> int:
	var removed := 0
	for i in range(actor.statuses.size() - 1, -1, -1):
		var s: Dictionary = actor.statuses[i]
		if tags.is_empty() or str(s.get("tag", "")) in tags or "all" in tags:
			actor.statuses.remove_at(i)
			removed += 1
	return removed
