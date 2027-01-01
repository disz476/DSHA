extends Node
## 教会部门排班与隐秘组织日常：每天真实生成部门工作，完成后支付贡献、薪水、材料和情报。
## 巡夜/押运/异变处理进入 action 实景战斗；档案校阅在面板内进行封印物资料核对。

signal tasks_changed


func today_tasks() -> Array:
	var day: int = WorldClock.day_index()
	var dept := GameState.church_dept if GameState.church_dept != "" else "nighthawk"
	var is_night := "夜" in dept or "夜" in GameState.church_id or dept in ["nighthawk", "punisher", "night"]
	var base: Array = [
		{"id":"dept_patrol","title":"街区巡夜与异常清剿","kind":"patrol","desc":"穿上部门风衣，到固定巡逻场景处理三波异常；回城后结算薪水与贡献。","money":160 + int(maxi(0, 9 - GameState.sequence)) * 20,"rep":12},
		{"id":"dept_escort","title":"押送封印物与档案箱","kind":"mission","desc":"将密封档案箱送往另一处教会据点，现场抵挡邪教徒和失控者的拦截。","money":210 + int(maxi(0, 9 - GameState.sequence)) * 28,"rep":15},
		{"id":"dept_archive","title":"封印物档案校阅","kind":"archive","desc":"在查尼斯门档案室核对三件收容物的等级、代价与使用方式，答对可获研究津贴。","money":70,"rep":7},
	]
	if is_night:
		base[0]["desc"] = "值夜者/红手套专属巡夜：进入街区清剿梦靥与失控者，普通人不会看见你的战斗。"
	for t in base:
		t["day"] = day
		t["completed"] = int(GameState.flags.get("dept_done_%s_%d" % [str(t["id"]), day], 0)) > 0
	return base


func begin_task(t: Dictionary, world) -> Dictionary:
	if not ChurchSystem.is_member():
		return {"ok":false,"message":"先加入一个教会部门，才能接取正式排班。"}
	var tid := str(t.get("id", ""))
	if int(GameState.flags.get("dept_done_%s_%d" % [tid, WorldClock.day_index()], 0)) > 0:
		return {"ok":false,"message":"这项工作今天已经完成，明天再来值班。"}
	if str(t.get("kind", "")) == "archive":
		return {"ok":true,"archive":true,"message":"进入档案校阅：请按封印物图鉴里的真实属性选择。"}
	var payload := {"dept_task":t.duplicate(true),"quest":"dept_" + tid}
	world.enter_action(str(t.get("kind", "patrol")), payload)
	return {"ok":true,"message":"部门排班开始，已进入真实现场。"}


func on_action_finished(success: bool, st: Dictionary) -> void:
	if not success:
		return
	var task: Dictionary = st.get("payload", {}).get("dept_task", {})
	if task.is_empty():
		return
	var tid := str(task.get("id", ""))
	GameState.flags["dept_done_%s_%d" % [tid, WorldClock.day_index()]] = 1
	var money := int(task.get("money", 100))
	GameState.money += money
	GameState.stats_counters["money_earned"] = int(GameState.stats_counters.get("money_earned", 0)) + money
	ChurchSystem.add_contribution(int(task.get("rep", 10)))
	GameState.add_item("item_a823ba1536", 1)
	Progression.register_acting("guard", 2.0)
	EventBus.notify("部门排班完成：%s\n部门薪水 +%d 便士，贡献 +%d，治疗药剂 ×1 已放入背包。" % [str(task.get("title", "部门工作")), money, int(task.get("rep", 10))], "good")
	tasks_changed.emit()


func archive_questions() -> Array:
	# 题目从真实封印物数据库抽取，不编造物品属性。
	var artifacts: Array = []
	for iid in GameData.items.keys():
		var it: Dictionary = GameData.item(str(iid))
		if str(it.get("category", "")) == "artifact" and bool(it.get("artifact", {}).get("is_sealed", false)):
			artifacts.append(it)
	var out: Array = []
	var seed_v := WorldClock.day_index() * 37
	for i in range(3):
		if artifacts.is_empty():
			break
		var it: Dictionary = artifacts[seed_v % artifacts.size()]
		seed_v += 11
		var level := int(it.get("level", 2))
		var options := [0, 1, 2, 3]
		out.append({"item_id":str(it.get("id", "")),"name":str(it.get("name", "")),"level":level,"options":options,"answer":options.find(level)})
	return out


func answer_archive(index: int, choice: int) -> Dictionary:
	var qs := archive_questions()
	if index < 0 or index >= qs.size() or choice != int(qs[index].get("answer", -1)):
		return {"ok":false,"message":"档案核对有误。去封印物图鉴查看真实危险等级后再来。"}
	return {"ok":true,"message":"档案一致。"}


func finish_archive() -> Dictionary:
	var day: int = WorldClock.day_index()
	var tid := "dept_archive"
	if int(GameState.flags.get("dept_done_%s_%d" % [tid, day], 0)) > 0:
		return {"ok":false,"message":"今天的档案校阅已经完成。"}
	GameState.flags["dept_done_%s_%d" % [tid, day]] = 1
	GameState.money += 70
	ChurchSystem.add_contribution(7)
	GameState.add_item("artifact_fragment", 1)
	Progression.register_acting("study", 1.4)
	tasks_changed.emit()
	return {"ok":true,"message":"档案校阅完成：研究津贴 +70 便士，贡献 +7，封印物碎片 ×1。"}
