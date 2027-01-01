extends "res://scripts/actors/npc_actor.gd"
class_name Civilian
## 城市里的普通人：没有任务，没有商店，只是在街上走动、排队、发呆、抱怨物价。
## 他们让城市看起来像有人住，而不是一张布景。

var wander_center := Vector2.ZERO
var wander_radius := 150.0
var wander_target := Vector2.ZERO
var wait_time := 0.0
var sprite_keys: Array = ["p_m_worker", "p_f_scholar", "p_f_rebel", "p_m_priest", "merchant", "npc_female"]

const FIRST_M := ["约翰", "亨利", "托马斯", "乔治", "威廉", "阿尔文", "伯纳德", "塞缪尔", "弗雷", "奥斯卡"]
const FIRST_F := ["玛丽", "安妮", "伊丽莎白", "凯瑟琳", "艾玛", "萝丝", "克拉拉", "黛西", "海伦", "诺拉"]
const LAST := ["史密斯", "琼斯", "布朗", "泰勒", "威尔逊", "戴维斯", "克拉克", "哈里斯", "米勒", "摩尔"]
const JOBS := ["码头搬运工", "纺织女工", "报童", "车夫", "面包师", "裁缝", "银行职员", "巡警", "清洁工", "学徒", "卖花女", "钟表匠"]
const LINES := [
	"今天的煤烟比昨天淡一点，希望别下雨。",
	"你听说了吗？东区又有人夜里没回家。",
	"面包又涨了一个便士。再涨下去，孩子只能喝汤了。",
	"教堂的钟最近总在半夜响。牧师说是风。",
	"别在街上盯着巡警看，他们会把你当成可疑人物。",
	"我是外地来的。这里的机会多，死人也多。",
	"如果你要去码头，最好结伴。",
	"这年头，能活着领到工钱就算好运。",
]


func setup_civilian(region: String, seed_i: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_i
	var female := rng.randi() % 2 == 0
	var first: Array = FIRST_F if female else FIRST_M
	var nm := "%s·%s" % [str(first[rng.randi() % first.size()]), str(LAST[rng.randi() % LAST.size()])]
	var role := str(JOBS[rng.randi() % JOBS.size()])
	var d := {
		"id": "civilian_%s_%d" % [region, seed_i],
		"name": nm,
		"faction": "",
		"role": role,
		"personality": "普通市民",
		"goal": "把今天过完",
		"knowledge": [],
		"schedule": [],
		"lines": [str(LINES[rng.randi() % LINES.size()]), str(LINES[rng.randi() % LINES.size()])],
	}
	setup_from_data(d)
	sprite_key = str(sprite_keys[seed_i % sprite_keys.size()])
	sprite_height = 50.0
	refresh_sprite()


func start_wander(center: Vector2) -> void:
	wander_center = center
	wander_target = center
	wait_time = randf_range(0.0, 2.5)
	wander_radius = randf_range(90.0, 220.0)


func ai_update(delta: float, _hour: int, _poi_positions: Dictionary) -> void:
	if is_dead:
		return
	if wait_time > 0.0:
		wait_time -= delta
		return
	if position.distance_to(wander_target) < 12.0:
		if randf() < 0.45:
			wait_time = randf_range(1.2, 4.0)
		var a := randf() * TAU
		var r := randf_range(28.0, wander_radius)
		var candidate := wander_center + Vector2(cos(a), sin(a)) * r
		if world and world.has_method("is_walkable") and world.is_walkable(candidate):
			wander_target = candidate
		return
	var dir := (wander_target - position).normalized()
	if world and world.has_method("is_walkable") and not world.is_walkable(position + dir * 26.0):
		wander_target = position
		return
	move_by(dir * 34.0 * delta)
	facing = dir
