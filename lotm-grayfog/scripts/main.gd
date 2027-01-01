extends Node
## 入口：标题画面 → 角色创建 → 进入世界；全局快捷键与暂停。

var world: World
var hud: HUD
var touch_ui: Control
var title: Control
var title_layer: CanvasLayer
var world_layer: Node2D
var _in_game := false
var _paused := false
var _title_note: String = ""


func _ready() -> void:
	_setup_input_actions()
	var args: Array = OS.get_cmdline_user_args()
	if "--test" in args or "--run-tests" in args:
		_build_game()
		var t := Tests.new()
		add_child(t)
		t.run_all(self)
		return
	if "--shots-jf" in args:
		_build_game()
		_jf_shot_mode()
		return
	if "--shots-new" in args:
		_build_game()
		_new_shot_mode()
		return
	if "--shots-canon" in args:
		_build_game()
		_canon_shot_mode()
		return
	if "--shots-atlas" in args:
		_build_game()
		_atlas_shot_mode()
		return
	if "--shots" in args:
		_build_game()
		_shot_mode()
		return
	_build_game()
	EventBus.permadeath.connect(_on_permadeath)
	_show_title()


func _atlas_shot_mode() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/screens"))
	_start_game("灰雾旅人", "loen")
	await _settle(20)
	# 在玩家周围摆一圈 Blender 新道具 + 三种新特效，实拍验证
	var keys := ["atlas_gas_lamp", "atlas_crystal_cluster", "atlas_candle_altar", "atlas_gargoyle", "atlas_tarot_table", "atlas_cauldron", "atlas_bookshelf", "atlas_fog_lantern"]
	for i in range(keys.size()):
		var a := TAU * float(i) / float(keys.size())
		var sp := Sprite2D.new()
		sp.texture = Art.prop_texture(keys[i])
		sp.position = world.player.position + Vector2(cos(a), sin(a) * 0.62) * 150.0
		sp.scale = Vector2(0.42, 0.42)
		sp.z_index = 3
		world.add_child(sp)
	world.spawn_effect("intuition", world.player.position + Vector2(0, -40), 34.0, Color(0.72, 0.55, 1.0), 2.5)
	world.spawn_effect("anchor", world.player.position, 76.0, Color(1.0, 0.82, 0.45), 2.5)
	world.spawn_effect("echo_pulse", world.player.position + Vector2(110, -30), 40.0, Color(0.62, 0.85, 1.0), 2.5)
	world.float_text(world.player.position + Vector2(0, -74), "灵性直觉：危险！", Color(0.88, 0.76, 1.0), 17)
	await _settle(6)
	await _capture("atlas_props_fx")
	print("[shots-atlas] done")
	get_tree().quit(0)


func _shot_mode() -> void:
	print("[shots] enter")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/screens"))
	_show_title()
	print("[shots] title built")
	await _settle(6)
	print("[shots] settled")
	await _capture("01_title")
	_show_creation()
	await _settle(6)
	await _capture("01b_creation")
	_start_game("灰雾旅人", "loen")
	hud._growth_seq = 9
	GameState.set_sequence("pathway_fool", 9)
	world.player.sync_from_state()
	world.player.refresh_abilities()
	GameState.add_item("mat_da040245b3", 2)
	GameState.add_item("mat_ee06ae8b1e", 3)
	GameState.add_item("mat_30c22f5c61", 1)
	GameState.add_item("gear_rifle_lee", 1)
	GameState.add_item("gear_silver_rapier", 1)
	GameState.add_item("ammo_normal", 30)
	GameState.add_item("ammo_silver", 12)
	GameState.add_item("ammo_holy", 8)
	GameState.add_item("ammo_hunter", 4)
	GameState.add_item("artifact_1_mirror", 1)
	GameState.add_item("artifact_1_63", 1)
	GameState.add_item("gear_c9261dd71f", 1)
	GameState.equip("gear_rifle_lee")
	GameState.equip("gear_c9261dd71f")
	world.player.sync_from_state()
	ChurchSystem.join("church_night_tingen", "nighthawk")
	ChurchSystem.add_contribution(185)
	await _settle()
	await _capture("02_tingen")
	for pid in ["character", "pathway", "inventory", "craft", "advance", "map", "quest", "codex", "artifacts", "church", "deities", "net", "world", "save", "settings", "party", "bank", "stock", "auction", "travel"]:
		hud.open_panel(pid)
		await _settle()
		await _capture("panel_" + pid)
		hud.close_panel()
		await get_tree().process_frame
	if world.npcs.size() > 0:
		var npc = world.npcs[0]
		world.player.position = npc.position + Vector2(12, 0)
		world.interact(world.player)
		await _settle()
		await _capture("03_dialogue")
		hud.close_panel()
	world.enter_overworld("loen", Vector2(320, 320))
	await _settle(20)
	await _capture("04_overworld")
	world.enter_roguelike(2)
	await _settle(20)
	await _capture("05_roguelike")
	world.exit_roguelike(false)
	await _settle(5)
	await _capture("06_back")
	world.enter_fixed("bayam_port")
	await _settle(12)
	await _capture("07_bayam")
	world.enter_fixed("tingen_north")
	await _settle(4)
	world.player.position = Vector2(230, 430)
	await _settle(8)
	await _capture("08_tingen_north")
	world.enter_fixed("backlund_west")
	await _settle(4)
	world.player.position = Vector2(660, 430)
	await _settle(8)
	await _capture("09_backlund_west")
	world.enter_fixed("tingen_east")
	await _settle(10)
	await _capture("15_tingen_east")
	var shot_boss = null
	for e in world.enemies:
		if is_instance_valid(e) and e.is_boss:
			shot_boss = e
			break
	if shot_boss != null:
		world.begin_domain(shot_boss)
		await _settle(16)
		if is_instance_valid(world.player):
			world.player.position = Vector2(28.5, 11.5) * 32.0
			world.player.invulnerable_time = 2.0
		await _settle(8)
		await _capture("16_dream_arena")
		world.break_dream()
		await _settle(4)
		await _capture("17_dream_break")
		world.finish_domain(false, "shot")
		await _settle(10)
	world.enter_fixed("st_selena_cathedral")
	await _settle(8)
	world.player.position = Vector2(27.5, 10.5) * 32.0
	await _settle(6)
	GameState.player_pos = world.player.position
	await _capture("18_cathedral")
	hud.open_panel("deities")
	await _settle(6)
	await _capture("19_deities")
	hud.open_panel("divinity")
	await _settle(6)
	await _capture("19b_divinity")
	hud.open_panel("characteristics")
	await _settle(6)
	await _capture("19c_characteristics")
	hud.open_panel("codex")
	await _settle(10)
	await _capture("19f_codex")
	hud.open_panel("cults")
	await _settle(6)
	await _capture("19d_cults")
	hud.show_boon_choice(RogueBoon.roll(3, 3), 3)
	await _settle(6)
	await _capture("19e_boon")
	hud._boon_choices.clear()
	hud.close_panel()
	await get_tree().process_frame
	world.enter_fixed("cult_ritual")
	await _settle(8)
	world.player.position = Vector2(28.5, 17.0) * 32.0
	world.player.invulnerable_time = 3.0
	await _settle(4)
	await _capture("24_cult_ritual")
	hud.close_panel()
	await get_tree().process_frame
	world.enter_action("mission")
	await _settle(10)
	world.player.invulnerable_time = 99.0
	await _settle(12)
	await _capture("25_action_mission")
	world._finish_action(true, "shot")
	await _settle(12)
	await _capture("25c_action_result")
	hud._result_panel.visible = false
	await _settle(4)
	world.enter_action("ascend")
	await _settle(8)
	world.player.invulnerable_time = 99.0
	await _settle(16)
	await _capture("25b_action_ascend")
	world.abort_action()
	await _settle(8)
	await get_tree().process_frame
	var shot_god := DeitySystem.god("night")
	hud.show_divine_vision(shot_god)
	await _settle(8)
	await _capture("20_divine_vision")
	hud._resolve_vision(false)
	await _settle(4)
	hud.close_panel()
	await _settle(2)
	for pair in [["st_millom", "21_st_millom"], ["lenburg_city", "22_lenburg"], ["feynapotter_city", "23_feynapotter"]]:
		world.enter_fixed(str(pair[0]))
		await _settle(6)
		await _capture(str(pair[1]))
	if is_instance_valid(world.player) and world.player.is_dead:
		world.player.is_dead = false
	world.enter_fixed("pridemoor")
	await _settle(10)
	await _capture("12_pridemoor")
	world.enter_fixed("trier")
	await _settle(10)
	await _capture("13_trier")
	# 技能特效
	GameState.equip("artifact_1_mirror")
	GameState.add_item("artifact_1_mirror", 1)
	world.player.sync_from_state()
	world.player.cast_at_slot(1, world.player.position + Vector2(80, 0))
	await _settle(3)
	await _capture("10_ability_fx")
	GameState.money = 5000
	CompanionSystem.recruit("comp_anna")
	world.sync_party()
	await _settle(12)
	await _capture("14_companion")
	if is_instance_valid(touch_ui):
		touch_ui.visible = true
		await _settle(3)
		await _capture("11_touch_ui")
	touch_ui.visible = false
	hud._div_method = "astral"
	hud._div_topic = "quest"
	hud._div_result = {}
	hud.open_panel("divination")
	await _settle(6)
	await _capture("46_divination")
	hud.close_panel()
	# 附魔 · 符咒 · 神奇物品
	GameState.set_sequence("pathway_fool", 8)
	GameState.dust = 600
	GameState.spirit = GameState.spirit_max
	var ws = load("res://scripts/systems/wonder_system.gd")
	for i in GameData.items.values():
		var wd: Dictionary = i.get("wonder", {})
		if wd.is_empty():
			continue
		if str(i.get("slot", "")) == "weapon" and not GameState.equipment.has("weapon"):
			GameState.add_item(str(i.get("id", "")), 1)
			GameState.equip(str(i.get("id", "")))
		elif str(i.get("slot", "")) == "accessory" and not GameState.equipment.has("accessory"):
			GameState.add_item(str(i.get("id", "")), 1)
			GameState.equip(str(i.get("id", "")))
	ws.craft("tal_sleep", null)
	ws.craft("tal_sunfire", null)
	var enc_abs: Array = ws.enchantable_abilities()
	if enc_abs.size() > 0 and GameState.equipment.has("weapon"):
		ws.enchant("weapon", str(enc_abs[0].get("id", "")))
	await _settle(8)
	hud._growth.visible = false
	hud._enc_slot = "weapon"
	hud.open_panel("wonder")
	await _settle(8)
	hud._growth.visible = false
	await _capture("47_wonder")
	hud.modal_scroll.scroll_vertical = 99999
	await _settle(6)
	await _capture("48_wonder_talisman")
	hud.modal_scroll.scroll_vertical = 0
	hud.close_panel()
	# 凶兆抉择面板（Boss 立绘 + 梦境/异空间/原地三选一）
	world.enter_fixed("bayam_port")
	await _settle(10)
	var threat_obj = null
	for ob in world.objects:
		if is_instance_valid(ob) and str(ob.data.get("action", "")) == "threat_site":
			threat_obj = ob
			break
	if threat_obj != null:
		world.player.position = world._free_spot_near(threat_obj.position + Vector2(0, 150.0))
		hud.open_threat(threat_obj)
		await _settle(6)
		await _capture("49_threat_choice")
		hud.close_panel()
		await _settle(8)
		await _capture("50_city_safe_threat_marker")
	# 源质场景图卡片
	hud.open_panel("divinity")
	await _settle(6)
	for c in hud.modal_body.get_children():
		if c is Label and str(c.text) == "九大源质":
			hud.modal_scroll.scroll_vertical = maxi(0, int(c.position.y) - 10)
			break
	await _settle(4)
	await _capture("51_sefirah_cards")
	for c in hud.modal_body.get_children():
		if c is Label and str(c.text) == "外神·旧日":
			hud.modal_scroll.scroll_vertical = maxi(0, int(c.position.y) - 10)
			break
	await _settle(4)
	await _capture("52_outer_gods")
	hud.close_panel()
	hud.open_panel("map")
	await _settle(6)
	for c in hud.modal_body.get_children():
		if c is Label and str(c.text).begins_with("刷野与区域安全"):
			hud.modal_scroll.scroll_vertical = maxi(0, int(c.position.y) - 20)
			break
	await _settle(4)
	await _capture("53_map_spawn_controls")
	hud.close_panel()
	GameState.flags["tutorial_done"] = false
	hud.begin_tutorial()
	await _settle(6)
	await _capture("54_new_tutorial")
	hud._finish_tutorial()
	# 触屏摇杆 + 技能组翻页按钮 + 角色消化加成面板实拍
	if touch_ui != null and is_instance_valid(touch_ui):
		touch_ui.visible = true
	world.enter_fixed("tingen")
	GameState.set_sequence("pathway_fool", 7)
	GameState.digestion = 68.0
	world.player.sync_from_state()
	world.player.refresh_abilities()
	await _settle(12)
	hud._growth.visible = false
	await _settle(4)
	await _capture("55_touch_hotbar_digest")
	hud.open_panel("pathway")
	await _settle(6)
	await _capture("56_pathway_canon_skills")
	hud.close_panel()
	# ---------------- 本轮新增实拍：折叠菜单、推门、车厢乘坐、祈祷手势、隐秘组织 ----------------
	GameState.flags["in_transit"] = false
	TransitSystem.reset_state()
	world.enter_fixed("tingen")
	GameState.player_name = "灰雾旅人"
	await _settle(10)
	if touch_ui != null and is_instance_valid(touch_ui):
		touch_ui.visible = true
		touch_ui.set_menu_expanded(false)
		await _settle(4)
		await _capture("57_menu_collapsed")
		touch_ui.set_menu_expanded(true)
		await _settle(4)
		await _capture("58_menu_expanded")
		touch_ui.set_menu_expanded(false)
	# 建筑门口「进门」提示与门阶
	if world._building_doors.size() > 0:
		var d0: Dictionary = world._building_doors[0]
		world.player.position = world._free_spot_near(Vector2(d0["pos"]) + Vector2(0, 10))
		await _settle(8)
		await _capture("59_building_door_prompt")
	# 蒸汽列车车厢乘坐
	GameState.money = 5000
	hud.close_panel()
	TransitSystem.reset_state()
	GameState.flags["in_transit"] = false
	world.enter_fixed("tingen")
	await _settle(6)
	TransitSystem.start_journey(world, "backlund_west")
	await _settle(12)
	hud.close_panel()
	await _capture("60_train_carriage")
	for i in range(40):
		hud.close_panel()
		TransitSystem.tick_ride(2.0, world)
	await _settle(6)
	await _capture("61_train_arrived")
	TransitSystem.disembark(world)
	await _settle(8)
	# 同城出租马车车厢（先从贝克兰德返回廷根，再叫同城马车）
	hud.close_panel()
	TransitSystem.reset_state()
	GameState.flags["in_transit"] = false
	world.enter_fixed("tingen")
	await _settle(6)
	TransitSystem.start_journey(world, "tingen_east")
	await _settle(12)
	hud.close_panel()
	await _capture("62_carriage_cabin")
	for i in range(30):
		hud.close_panel()
		TransitSystem.tick_ride(2.0, world)
	TransitSystem.disembark(world)
	hud.close_panel()
	world.enter_fixed("tingen")
	await _settle(6)
	# 祈祷手势面板
	hud.open_prayer_gesture("黑夜女神")
	await _settle(6)
	await _capture("63_prayer_gesture")
	hud.close_panel()
	# 隐秘组织面板与密室洽谈
	hud.open_panel("secret_orgs")
	await _settle(6)
	await _capture("64_secret_orgs")
	hud.close_panel()
	world.enter_secret_contact_room("moss_ascetics")
	await _settle(8)
	hud.open_org_deal("moss_ascetics", true)
	await _settle(6)
	await _capture("65_org_deal")
	hud.close_panel()
	world.exit_interior()
	await _settle(4)
	world.enter_fixed("tingen")
	await _settle(10)
	GameState.set_sequence("pathway_fool", 8)
	await _settle(16)
	await _capture("26_sequence_growth")
	hud._growth.visible = false
	# 组织聚会
	world.enter_fixed("backlund_bridge")
	await _settle(6)
	var gdef: Dictionary = GatheringSystem.def("backlund_wise_eye")
	var gday := GatheringSystem.next_session_day("backlund_wise_eye")
	WorldClock.total_minutes = gday * 1440 + int(gdef.get("hour", 20)) * 60 + 10
	var gs: Dictionary = GatheringSystem.st("backlund_wise_eye")
	gs["known"] = true
	gs["pass_day"] = WorldClock.day_index()
	gs["blocked_day"] = -999
	GameState.money = 9000
	world.player.money = 9000
	hud._shop_target = null
	hud.open_panel("shop")
	await _settle(6)
	await _capture("panel_shop")
	hud.open_panel("gatherings")
	await _settle(6)
	await _capture("27_gatherings")
	hud._gather_gid = "backlund_wise_eye"
	hud.open_panel("gather_cipher")
	await _settle(6)
	await _capture("27b_cipher")
	hud.close_panel()
	await get_tree().process_frame
	if world.enter_gathering("backlund_wise_eye"):
		await _settle(10)
		world.player.position = Vector2(17.0, 17.0) * 32.0
		await _settle(8)
		await _capture("27c_gathering_room")
		for n in world.npcs:
			if is_instance_valid(n) and n.has_meta("gather_role") and str(n.get_meta("gather_role", "")) == "member":
				world.player.position = n.position + Vector2(0, 34)
				world.interact(world.player)
				break
		await _settle(6)
		await _capture("27d_member")
		hud.open_gather_host()
		await _settle(6)
		await _capture("27e_host")
		hud.open_panel("gather_auction")
		await _settle(6)
		await _capture("27f_auction")
		hud.close_panel()
		await get_tree().process_frame
		world.exit_gathering()
		await _settle(8)
	hud.open_panel("informant")
	await _settle(4)
	await _capture("27g_informant")
	hud.close_panel()
	await get_tree().process_frame
	# 1.2.6：饥饿条、声音设置、餐馆与进食
	GameState.hunger = 22.0
	GameState.add_item("food_stew", 2)
	GameState.add_item("food_bread_white", 3)
	GameState.add_item("food_tea", 2)
	world.enter_fixed("tingen")
	await _settle(10)
	await _capture("30_hunger_hud")
	hud.open_panel("settings")
	await _settle(6)
	await _capture("30b_settings_audio")
	hud.close_panel()
	await get_tree().process_frame
	for o in world.objects:
		if is_instance_valid(o) and typeof(o.data) == TYPE_DICTIONARY:
			var poi: Dictionary = (o.data as Dictionary).get("poi", {})
			if str(poi.get("shop_type", "")) == "food":
				world.player.position = o.position + Vector2(0, 40)
				await _settle(4)
				hud.open_shop(o)
				await _settle(6)
				await _capture("30c_food_shop")
				hud.close_panel()
				break
	await get_tree().process_frame
	hud.open_panel("inventory")
	await _settle(6)
	await _capture("30d_inventory_food")
	hud.close_panel()
	await get_tree().process_frame
	# 室内场景：餐馆 → 柜台 → 餐桌用餐
	var food_poi := {}
	for mid in ["tingen", "backlund_east"]:
		if GameData.fixed_maps.has(mid):
			world.enter_fixed(mid)
			await _settle(6)
			for p in (GameData.fixed_maps[mid].get("pois", []) as Array):
				if str(p.get("kind", "")) == "shop" and str(p.get("shop_type", "")) == "food":
					food_poi = p
					break
			if not food_poi.is_empty():
				break
	if not food_poi.is_empty():
		world.enter_interior("restaurant", food_poi)
		await _settle(8)
		await _capture("31_interior_restaurant")
		hud.open_panel("dine")
		await _settle(6)
		await _capture("31b_dine_table")
		hud.close_panel()
		await get_tree().process_frame
		world.exit_interior()
		await _settle(4)
	# 新地图巡览
	for pair in [["backlund_north", "40_map_backlund_north"], ["white_river", "41_map_white_river"],
			["gold_coast", "42_map_gold_coast"], ["aurora_hq", "43_map_aurora_hq"],
			["black_emperor", "44_map_black_emperor"], ["kaldorain", "45_map_kaldorain"]]:
		if GameData.fixed_maps.has(pair[0]):
			world.exit_interior()
			WorldClock.total_minutes = int(WorldClock.total_minutes / 1440) * 1440 + 12 * 60
			world.enter_fixed(pair[0])
			await _settle(8)
			await _capture(pair[1])
	# 银行室内
	if GameData.fixed_maps.has("tingen"):
		world.enter_fixed("tingen")
		await _settle(4)
		world.enter_interior("bank", {"id": "tingen_bank", "name": "提根银行"})
		await _settle(8)
		await _capture("31c_interior_bank")
		world.exit_interior()
		await _settle(4)
	# 房产中介与马车行面板
	hud.open_panel("estate")
	await _settle(6)
	await _capture("31d_estate_panel")
	hud.close_panel()
	await get_tree().process_frame
	hud.open_panel("carriage")
	await _settle(6)
	await _capture("31e_carriage_panel")
	hud.close_panel()

	await _run_new_shots()
	print("[shots] done")
	get_tree().quit()


func _settle(frames: int = 8) -> void:
	for i in range(frames):
		await get_tree().process_frame


func _capture(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://docs/screens/%s.png" % shot_name)
	print("[shots] ", shot_name)


func _setup_input_actions() -> void:
	var map := {
		"move_left": ["A", "LEFT"], "move_right": ["D", "RIGHT"],
		"move_up": ["W", "UP"], "move_down": ["S", "DOWN"],
		"interact": ["E"], "ability_1": ["1"], "ability_2": ["2"], "ability_3": ["3"],
		"ability_4": ["4"], "ability_5": ["5"],
		"toggle_inventory": ["I", "TAB"], "character": ["C"], "pathway": ["P"],
		"advance": ["G"], "map": ["M"], "quest": ["J"], "codex": ["K"],
		"craft": ["B"], "world_view": ["V"], "wait": ["T"], "fish": ["F"],
		"quick_save": ["F5"], "quick_load": ["F9"], "pause": ["ESCAPE"],
		"reload": ["R"], "dodge": ["SHIFT", "SPACE"], "lock_on": ["Q"], "ultimate": ["X"], "break_dream": ["Y"],
		"zoom_in": ["EQUAL", "KP_ADD"], "zoom_out": ["MINUS", "KP_SUBTRACT"],
	}
	for action in map.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key in map[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = OS.find_keycode_from_string(key)
			InputMap.action_add_event(action, ev)
	if not InputMap.has_action("attack"):
		InputMap.add_action("attack")
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("attack", mb)


func _build_game() -> void:
	world_layer = Node2D.new()
	world_layer.name = "WorldLayer"
	add_child(world_layer)
	world = World.new()
	world.name = "World"
	world_layer.add_child(world)
	world.visible = false
	if world.canvas_mod:
		world.canvas_mod.visible = false
	hud = HUD.new()
	hud.name = "HUD"
	hud.setup(world)
	add_child(hud)
	world.hud = hud
	hud.visible = false
	var args: Array = OS.get_cmdline_user_args()
	if DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") or "--touch" in args:
		var layer := CanvasLayer.new()
		layer.name = "TouchLayer"
		layer.layer = 30
		add_child(layer)
		touch_ui = load("res://scripts/ui/touch_controls.gd").new()
		touch_ui.setup(world, hud)
		if hud and hud.has_method("set_touch_mode"):
			hud.set_touch_mode(true)
		layer.add_child(touch_ui)
		touch_ui.visible = false


# ------------------------------------------------------------------ 标题

func _show_title() -> void:
	# 标题界面放在独立 CanvasLayer：否则会被世界里的 Camera2D 一起变换掉。
	if is_instance_valid(title_layer):
		title_layer.queue_free()
	title_layer = CanvasLayer.new()
	title_layer.name = "TitleLayer"
	title_layer.layer = 5
	add_child(title_layer)
	title = Control.new()
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.theme = UITheme.build()
	title_layer.add_child(title)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.035, 0.038, 0.05)
	title.add_child(bg)
	var art_bg := TextureRect.new()
	art_bg.texture = Art.ui_texture("title_bg_v127")
	if art_bg.texture == null:
		art_bg.texture = Art.ui_texture("title_bg")
	art_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	art_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art_bg.modulate = Color(0.84, 0.86, 0.94, 0.97)
	title.add_child(art_bg)
	var scrim := ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.02, 0.025, 0.04, 0.36)
	title.add_child(scrim)
	# 背景雾
	for i in range(14):
		var fog := ColorRect.new()
		fog.color = Color(0.5, 0.55, 0.7, 0.012 + 0.004 * i)
		fog.position = Vector2(-100 + i * 90, 200 + (i % 4) * 60)
		fog.size = Vector2(320, 180)
		fog.pivot_offset = Vector2(160, 90)
		fog.rotation = 0.15 * float(i % 3 - 1)
		title.add_child(fog)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.add_child(center)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(520, 0)
	v.add_theme_constant_override("separation", 14)
	center.add_child(v)
	var t1 := Label.new()
	t1.text = "诡 秘 之 主"
	t1.add_theme_font_size_override("font_size", 54)
	t1.add_theme_color_override("font_color", Color(0.85, 0.78, 0.6))
	t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t1)
	var t2 := Label.new()
	t2.text = "灰 雾 之 下"
	t2.add_theme_font_size_override("font_size", 22)
	t2.add_theme_color_override("font_color", Color(0.6, 0.55, 0.45))
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t2)
	var t3 := Label.new()
	t3.text = "v%s ｜ 22 途径序列 · 私家侦探 · 源质权柄 · 联机协作" % str(ProjectSettings.get_setting("application/config/version", "1.2.7"))
	t3.add_theme_font_size_override("font_size", 13)
	t3.add_theme_color_override("font_color", Color(0.45, 0.44, 0.4))
	t3.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t3)
	if _title_note != "":
		var tn := Label.new()
		tn.text = _title_note
		tn.add_theme_font_size_override("font_size", 12)
		tn.add_theme_color_override("font_color", Color(0.86, 0.36, 0.32))
		tn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(tn)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 24)
	v.add_child(spacer)
	var b1 := Button.new()
	b1.text = "新的旅程"
	b1.custom_minimum_size = Vector2(0, 42)
	b1.pressed.connect(_show_creation)
	v.add_child(b1)
	var b2 := Button.new()
	b2.text = "继续（槽位 1）"
	b2.custom_minimum_size = Vector2(0, 42)
	b2.disabled = not SaveManager.has_save(1)
	b2.pressed.connect(func(): _continue_game(1))
	v.add_child(b2)
	var b_coop := Button.new()
	b_coop.text = "联机大厅（独立联机存档 / 接入单机角色）"
	b_coop.custom_minimum_size = Vector2(0, 42)
	b_coop.add_theme_color_override("font_color", Color(0.96, 0.84, 0.5))
	b_coop.pressed.connect(_show_title_coop_chooser)
	v.add_child(b_coop)
	var b3 := Button.new()
	b3.text = "离开"
	b3.custom_minimum_size = Vector2(0, 42)
	b3.pressed.connect(func(): get_tree().quit())
	v.add_child(b3)
	var foot := Label.new()
	foot.text = "作者 %s ｜ 制作工具 %s ｜ 基于《诡秘之主》世界观的非商业同人作品" % [MetaProgress.author(), MetaProgress.tool_name()]
	foot.add_theme_font_size_override("font_size", 11)
	foot.add_theme_color_override("font_color", Color(0.35, 0.34, 0.32))
	foot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	foot.position = Vector2(0, -30)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_child(foot)



func _show_title_coop_chooser() -> void:
	var old_ov: Node = title_layer.get_node_or_null("TitleCoopOverlay")
	if old_ov != null:
		old_ov.queue_free()
	var ov := Control.new()
	ov.name = "TitleCoopOverlay"
	ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_layer.add_child(ov)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.02, 0.04, 0.72)
	ov.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.add_child(cc)
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(560, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.075, 0.08, 0.115, 1.0)
	sb.border_color = Color(0.62, 0.52, 0.3, 1.0)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	pc.add_theme_stylebox_override("panel", sb)
	cc.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	pc.add_child(vb)
	var t := Label.new()
	t.text = "进入联机大厅"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 22)
	t.add_theme_color_override("font_color", Color(0.9, 0.8, 0.5))
	vb.add_child(t)
	var d := Label.new()
	d.text = "联机使用独立存档，不会覆盖你的单机槽位。你可以新建旅人直接联机，或读取单机槽位 1 的角色带进联机。"
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.add_theme_font_size_override("font_size", 13)
	vb.add_child(d)
	var b_fresh := Button.new()
	b_fresh.text = "新建旅人并进联机大厅"
	b_fresh.custom_minimum_size = Vector2(0, 44)
	b_fresh.pressed.connect(func():
		ov.queue_free()
		_start_game("灰雾旅人", "loen", {})
		Net.begin_isolated_coop(world, "from_current", 1)
		hud.open_panel("net")
	)
	vb.add_child(b_fresh)
	var b_s1 := Button.new()
	b_s1.text = "读取单机槽位 1 角色并进联机大厅" + ("" if SaveManager.has_save(1) else "（槽1暂无单机存档）")
	b_s1.custom_minimum_size = Vector2(0, 44)
	b_s1.disabled = not SaveManager.has_save(1)
	b_s1.pressed.connect(func():
		ov.queue_free()
		_continue_game(1)
		Net.begin_isolated_coop(world, "from_current", 1)
		hud.open_panel("net")
	)
	vb.add_child(b_s1)
	var b_back := Button.new()
	b_back.text = "返回主界面"
	b_back.custom_minimum_size = Vector2(0, 40)
	b_back.pressed.connect(func(): ov.queue_free())
	vb.add_child(b_back)


func _show_creation() -> void:
	for c in title.get_children():
		c.queue_free()
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.035, 0.038, 0.05)
	title.add_child(bg)
	var art_bg := TextureRect.new()
	art_bg.texture = Art.ui_texture("title_bg")
	art_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	art_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art_bg.modulate = Color(0.55, 0.60, 0.72, 0.75)
	title.add_child(art_bg)
	var scrim := ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.02, 0.025, 0.04, 0.62)
	title.add_child(scrim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.add_child(cc)
	var vw := get_viewport().get_visible_rect().size.x
	var vh := get_viewport().get_visible_rect().size.y
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(760.0, vw - 24.0), 0)
	cc.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(minf(760.0, vw - 24.0), minf(760.0, vh - 32.0))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	var h1 := Label.new()
	h1.text = "你是谁？"
	h1.add_theme_font_size_override("font_size", 26)
	h1.add_theme_color_override("font_color", UITheme.C_GOLD)
	v.add_child(h1)
	v.add_child(_label("名字会被灰雾记住。初始只是凡人，天赋决定你从哪里出发。", 12, UITheme.C_TEXT_DIM))

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)
	grid.add_child(_form_label("姓名", 12))
	var name_edit := LineEdit.new()
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.text = "无面之人"
	name_edit.max_length = 16
	name_edit.custom_minimum_size = Vector2(0, 32)
	grid.add_child(name_edit)

	grid.add_child(_form_label("年龄", 12))
	var age_spin := SpinBox.new()
	age_spin.min_value = 16
	age_spin.max_value = 80
	age_spin.value = 22
	age_spin.custom_minimum_size = Vector2(140, 32)
	grid.add_child(age_spin)

	grid.add_child(_form_label("性别", 12))
	var gender := OptionButton.new()
	gender.add_item("男", 0)
	gender.add_item("女", 1)
	gender.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(gender)

	grid.add_child(_form_label("形象", 12))
	var portrait := OptionButton.new()
	var plist := MetaProgress.portraits()
	for i in range(plist.size()):
		portrait.add_item("%s（%s）" % [str(plist[i].get("name", "")), str(plist[i].get("gender", ""))], i)
	portrait.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(portrait)

	grid.add_child(_form_label("出身", 12))
	var bg_opt := OptionButton.new()
	var blist := MetaProgress.backgrounds()
	for i in range(blist.size()):
		bg_opt.add_item("%s · %s" % [str(blist[i].get("name", "")), str(blist[i].get("desc", ""))], i)
	bg_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(bg_opt)

	grid.add_child(_form_label("天赋", 12))
	var tal_opt := OptionButton.new()
	var tlist := MetaProgress.talents()
	for i in range(tlist.size()):
		tal_opt.add_item("%s · %s" % [str(tlist[i].get("name", "")), str(tlist[i].get("desc", ""))], i)
	tal_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(tal_opt)

	grid.add_child(_form_label("难度", 12))
	var diff_opt := OptionButton.new()
	var dlist := MetaProgress.difficulties()
	for i in range(dlist.size()):
		var d: Dictionary = dlist[i]
		var label := "%s · %s" % [str(d.get("name", "")), str(d.get("sub", ""))]
		if not MetaProgress.is_unlocked(str(d.get("id", ""))):
			label += "（未解锁）"
		diff_opt.add_item(label, i)
	diff_opt.select(1)
	diff_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(diff_opt)

	var preview_row := HBoxContainer.new()
	preview_row.add_theme_constant_override("separation", 12)
	v.add_child(preview_row)
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(110, 132)
	preview_row.add_child(frame)
	var preview := TextureRect.new()
	preview.custom_minimum_size = Vector2(100, 124)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.texture = Art.actor_texture(str(plist[0].get("texture", "player"))) if not plist.is_empty() else null
	frame.add_child(preview)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_row.add_child(info)
	var desc := _label("", 12, UITheme.C_TEXT_DIM)
	info.add_child(desc)
	var solo_check := CheckBox.new()
	solo_check.text = "独自升级模式（通关任意非休闲难度后解锁）"
	solo_check.disabled = not MetaProgress.solo_unlocked()
	solo_check.add_theme_font_size_override("font_size", 12)
	info.add_child(solo_check)

	var cheat_row := HBoxContainer.new()
	cheat_row.add_theme_constant_override("separation", 8)
	v.add_child(cheat_row)
	cheat_row.add_child(_form_label("隐秘低语"))
	var cheat_edit := LineEdit.new()
	cheat_edit.placeholder_text = "非神主无需理会"
	cheat_edit.secret = true
	cheat_edit.secret_character = "•"
	cheat_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cheat_edit.custom_minimum_size = Vector2(180, 32)
	cheat_row.add_child(cheat_edit)
	var cheat_btn := Button.new()
	cheat_btn.text = "低语"
	cheat_btn.pressed.connect(func():
		cheat_btn.disabled = true
		MetaProgress.authenticate_authority(cheat_edit.text, func(r: Dictionary):
			cheat_edit.text = ""
			if is_instance_valid(cheat_btn):
				cheat_btn.disabled = false
			EventBus.notify(str(r.get("message", "")), "good" if bool(r.get("ok", false)) else "warn")
			if bool(r.get("ok", false)) and is_instance_valid(solo_check):
				solo_check.disabled = false
				for i in range(diff_opt.item_count):
					diff_opt.set_item_disabled(i, false)))
	cheat_row.add_child(cheat_btn)

	diff_opt.item_selected.connect(func(i: int):
		if not MetaProgress.is_unlocked(str(dlist[i].get("id", ""))):
			diff_opt.select(1)
			EventBus.notify("该难度尚未解锁：先通关前置难度。", "warn")
			return
		desc.text = str(dlist[i].get("desc", "")))
	tal_opt.item_selected.connect(func(i: int):
		desc.text = str(tlist[i].get("desc", "")))
	portrait.item_selected.connect(func(i: int):
		preview.texture = Art.actor_texture(str(plist[i].get("texture", "player"))))
	gender.item_selected.connect(func(i: int):
		var want := "女" if i == 1 else "男"
		for j in range(plist.size()):
			if str(plist[j].get("gender", "")) == want:
				portrait.select(j)
				preview.texture = Art.actor_texture(str(plist[j].get("texture", "player")))
				break)
	bg_opt.item_selected.connect(func(i: int):
		desc.text = "%s · %s" % [str(blist[i].get("desc", "")), str(blist[i].get("name", ""))])
	desc.text = str(tlist[0].get("desc", "")) if not tlist.is_empty() else ""

	var hv := HBoxContainer.new()
	hv.add_theme_constant_override("separation", 10)
	var start := Button.new()
	start.text = "踏入灰雾"
	start.custom_minimum_size = Vector2(200, 40)
	start.pressed.connect(func():
		var nm := name_edit.text.strip_edges()
		if nm == "":
			nm = "无面之人"
		var di: int = diff_opt.selected
		var did := str(dlist[di].get("id", "normal")) if di >= 0 and di < dlist.size() else "normal"
		if not MetaProgress.is_unlocked(did):
			EventBus.notify("该难度尚未解锁。", "warn")
			return
		var opts := {
			"age": int(age_spin.value),
			"gender": "女" if gender.selected == 1 else "男",
			"portrait": str(plist[portrait.selected].get("id", "p_m_gent")),
			"portrait_texture": str(plist[portrait.selected].get("texture", "player")),
			"background": str(blist[bg_opt.selected].get("id", "bg_clerk")),
			"talent": str(tlist[tal_opt.selected].get("id", "")),
			"difficulty": did,
			"solo": solo_check.button_pressed,
			"cheat": MetaProgress.cheat_active(),
		}
		_start_game(nm, str(MetaProgress.background(str(opts["background"])).get("region", "loen")), opts))
	hv.add_child(start)
	var back := Button.new()
	back.text = "返回"
	back.custom_minimum_size = Vector2(120, 40)
	back.pressed.connect(func(): title.queue_free(); _show_title())
	hv.add_child(back)
	v.add_child(hv)
	var mark := _label("作者 %s ｜ 制作工具：%s ｜ 同人非商业作品" % [MetaProgress.author(), MetaProgress.tool_name()], 10, Color(0.42, 0.40, 0.36))
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(mark)


func _form_label(text: String, size: int = 12, color: Color = UITheme.C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.custom_minimum_size = Vector2(66, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _label(text: String, size: int = 13, color: Color = UITheme.C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _start_game(p_name: String, region: String, opts: Dictionary = {}) -> void:
	if is_instance_valid(title):
		title.queue_free()
	if is_instance_valid(world_layer):
		world_layer.visible = true
	world.visible = true
	hud.visible = true
	if is_instance_valid(touch_ui):
		touch_ui.visible = true
	if world.canvas_mod:
		world.canvas_mod.visible = true
	world.start_new_game(p_name, region)
	if not opts.is_empty():
		GameState.apply_creation(opts)
	for pr in MetaProgress.portraits():
		if str(pr.get("id", "")) == GameState.portrait_id:
			world.player.sprite_key = str(pr.get("texture", "player"))
			world.player.refresh_sprite()
			break
	world.player.sync_from_state()
	# 初始物资：一点绷带与必需的材料清单
	GameState.add_item("item_3694640b09", 3)
	QuestSystem.ensure_main_started()
	GameState.add_marker("tingen_manor", "旧宅", world.poi_positions.get("tingen_manor", Vector2.ZERO), "quest")
	GameState.fast_travel_points.append("tingen_manor")
	_in_game = true
	GameState.flags["current_slot"] = 1
	world.paused = false
	if hud and hud.has_method("begin_tutorial"):
		hud.begin_tutorial()
	EventBus.notify("你在廷根醒来。雾很重，钟声很远。按 C 查看角色，按 J 看任务。", "world")
	EventBus.notify("提示：先找集市买材料，或在旧宅附近找线索。", "info")


func _continue_game(slot: int) -> void:
	if is_instance_valid(title):
		title.queue_free()
	if is_instance_valid(world_layer):
		world_layer.visible = true
	world.visible = true
	hud.visible = true
	if is_instance_valid(touch_ui):
		touch_ui.visible = true
	if world.canvas_mod:
		world.canvas_mod.visible = true
	if not SaveManager.load_game(slot):
		EventBus.notify("没有可读取的存档。", "warn")
		world.enter_fixed("tingen")
	else:
		world.from_dict({"mode": GameState.mode, "map_id": GameState.active_zone,
			"region_id": GameState.zone_region,
			"player_pos": [GameState.player_pos.x, GameState.player_pos.y]})
	world.player.sync_from_state()
	_in_game = true
	GameState.flags["current_slot"] = slot
	world.paused = false


func _on_permadeath(reason: String) -> void:
	var slot := int(GameState.flags.get("current_slot", 1))
	_title_note = "存档已删除：%s（槽位 %d）。灰雾不会为同一个人第二次让路。" % [reason, slot]
	_in_game = false
	if is_instance_valid(touch_ui):
		touch_ui.visible = false
	if is_instance_valid(hud):
		hud.visible = false
	if is_instance_valid(world):
		world.paused = true
		world.visible = false
	if is_instance_valid(world_layer):
		world_layer.visible = false
	_show_title()


# ------------------------------------------------------------------ 输入

func _unhandled_input(event: InputEvent) -> void:
	if not _in_game:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			world.zoom_by(0.10)
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			world.zoom_by(-0.10)
			return
	if event.is_action_pressed("zoom_in"):
		world.zoom_by(0.10)
		return
	if event.is_action_pressed("zoom_out"):
		world.zoom_by(-0.10)
		return
	if event.is_action_pressed("pause"):
		if hud.is_blocking():
			hud.close_panel()
		else:
			hud.toggle_panel("settings")
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("quick_save"):
		world.player.sync_to_state()
		SaveManager.quick_save()
		return
	if event.is_action_pressed("quick_load"):
		if SaveManager.has_save(1):
			SaveManager.quick_load()
			world.from_dict({"mode": GameState.mode, "map_id": GameState.active_zone,
				"region_id": GameState.zone_region,
				"player_pos": [GameState.player_pos.x, GameState.player_pos.y]})
			world.player.sync_from_state()
		return
	if event.is_action_pressed("wait"):
		if not hud.is_blocking():
			WorldClock.fast_forward(60)
			EventBus.notify("你原地等了一小时。", "info")
		return
	if event.is_action_pressed("reload"):
		GameState.cycle_ammo()
		return
	if event.is_action_pressed("fish"):
		if not hud.is_blocking():
			var r: Dictionary = LifeSim.fish(world)
			EventBus.notify(str(r.get("message", "")), "loot" if r.get("ok", false) else "info")
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_N:
		hud.toggle_panel("gatherings")
		get_viewport().set_input_as_handled()
		return
	var panels := {
		"toggle_inventory": "inventory", "character": "character", "pathway": "pathway",
		"advance": "advance", "map": "map", "quest": "quest", "codex": "codex",
		"craft": "craft", "world_view": "world",
	}
	for action in panels.keys():
		if event.is_action_pressed(action):
			hud.toggle_panel(str(panels[action]))
			get_viewport().set_input_as_handled()
			return



func _jf_shot_mode() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/screens"))
	_show_title()
	await _settle(8)
	await _capture("80_title_screen_jf")
	_show_title_coop_chooser()
	await _settle(6)
	await _capture("81_title_coop_chooser")
	if is_instance_valid(title_layer) and title_layer.get_node_or_null("TitleCoopOverlay") != null:
		title_layer.get_node("TitleCoopOverlay").queue_free()
	_show_title()
	await _settle(3)
	_start_game("灰雾旅人", "loen")
	GameState.set_sequence("pathway_fool", 8)
	GameState.digestion = 0.0
	world.player.sync_from_state()
	world.player.refresh_abilities()
	hud._growth.visible = false
	hud.close_panel()
	GameState.money = 6500
	world.enter_fixed("tingen")
	await _settle(10)

	# 82 侦探事务所内景
	world.enter_interior("detective", {"id": "det_shot", "name": "私家侦探事务所"})
	world.player.position = Vector2(11.2, 8.2) * 32.0
	await _settle(12)
	await _capture("82_detective_office_interior")
	hud.open_panel("detective")
	await _settle(8)
	await _capture("83_detective_board")
	hud.close_panel()
	world.exit_interior()
	await _settle(5)
	world.enter_fixed("tingen")
	await _settle(8)

	# 84 街道线索勘查与金色引路
	var cat_card: Dictionary = (DetectiveSystem.CASE_TEMPLATES[0] as Dictionary).duplicate(true)
	DetectiveSystem.accept_case(cat_card, world)
	for o in world.objects:
		if is_instance_valid(o) and str(o.data.get("action", "")) == "det_clue":
			world.player.position = o.position + Vector2(-95.0, 55.0)
			break
	await _settle(12)
	await _capture("84_detective_clue_scene")

	# 85 线索集齐后的演绎推理指认界面
	for o in world.objects.duplicate():
		if is_instance_valid(o) and str(o.data.get("action", "")) == "det_clue":
			DetectiveSystem.collect_clue(o, world)
	DetectiveSystem.abandon_case()
	var inv_c: Dictionary = (DetectiveSystem.CASE_TEMPLATES[2] as Dictionary).duplicate(true)
	DetectiveSystem.accept_case(inv_c, world)
	for o in world.objects.duplicate():
		if is_instance_valid(o) and str(o.data.get("action", "")) == "det_clue":
			DetectiveSystem.collect_clue(o, world)
	hud.open_panel("detective")
	await _settle(8)
	await _capture("85_detective_deduce")
	hud.close_panel()
	DetectiveSystem.abandon_case()

	# 86 赏金通缉榜
	hud.open_panel("wanted")
	await _settle(6)
	await _capture("86_wanted_board")
	hud.close_panel()

	# 87 赛马实时奔跑动画
	hud.open_panel("race")
	await _settle(5)
	var r := EconomicLife.create_race(100, 1)
	r["positions"] = [54.0, 48.0, 62.0, 40.0]
	hud.set_meta("_race_obj", r)
	var track = hud.get_meta("_race_track", null)
	if track != null:
		track.start_data(r)
	await _settle(10)
	await _capture("87_horse_race_live")
	EconomicLife.step_race(r, 20.0)
	hud.close_panel()

	# 88 刮刮乐刮开一部分的真实涂层效果
	hud.open_panel("lottery")
	await _settle(4)
	var tlot: Dictionary = EconomicLife.new_lottery_ticket()
	hud.set_meta("_lot_ticket", tlot)
	hud.open_panel("lottery")
	await _settle(4)
	for ch in hud.modal_body.get_children():
		if ch is ScratchCardView:
			# 模拟手指在左侧来回擦几道，露出部分奖金文字（控制不到阈值以下 38%）
			for k in range(10):
				ch._erased[k * 3 + 2] = true
			# 重新用真实擦除接口小面积擦
			ch.setup_ticket(tlot)
			var rr: Rect2 = ch._cell_rect()
			# 横向在奖金文字行擦出一道约 26% 面积的刮痕（看得到文字又未达自动全开阈值）
			for col in range(26):
				ch._erase_at(rr.position + Vector2(float(col) * 14.0, rr.size.y * 0.5))
			break
	await _settle(6)
	await _capture("88_scratch_lottery_half")
	hud.close_panel()

	# 89 塔罗翻牌解卜
	hud.open_panel("fortune")
	var fst: Dictionary = EconomicLife.start_fortune()
	for fi in range(3):
		EconomicLife.flip_fortune_card(fst, fi)
	hud.set_meta("_fortune_st", fst)
	hud.open_panel("fortune")
	await _settle(10)
	await _capture("89_tarot_fortune_cards")
	hud.close_panel()

	# 90 / 91 Roll 分配选择与结果
	LootRollSystem.queue.clear()
	LootRollSystem.active_card = {}
	LootRollSystem.offer_items([{"item_id": "gear_silver_rapier", "count": 1}, {"item_id": "artifact_fragment", "count": 1}], "首领「血伯爵」")
	hud.open_panel("loot_roll")
	await _settle(8)
	await _capture("90_loot_roll_choose")
	LootRollSystem.choose("need")
	hud.open_panel("loot_roll")
	await _settle(8)
	await _capture("91_loot_roll_result")
	LootRollSystem.queue.clear()
	LootRollSystem.active_card = {}
	hud.close_panel()

	# 92 金手指内测面板（仅内存临时授权，绝不写盘）
	var orig_cheat: bool = MetaProgress.cheat_active()
	MetaProgress.profile["cheat_used"] = true
	hud.open_panel("sovereign")
	await _settle(8)
	await _capture("92_sovereign_goldfinger")
	hud.close_panel()
	MetaProgress.profile["cheat_used"] = orig_cheat

	# 93 联机大厅面板
	hud.open_panel("net")
	await _settle(6)
	await _capture("93_coop_hall_panel")
	hud.close_panel()

	# 94 股票 48 点走势图
	hud.open_panel("stock")
	await _settle(6)
	await _capture("94_stock_line_chart")
	hud.close_panel()

	# 95 主界面常态 HUD（无面板遮挡）布局检查
	hud.close_panel()
	await _settle(10)
	await _capture("95_main_hud_layout")

	print("[shots-jf] done")
	get_tree().quit()


func _new_shot_mode() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/screens"))
	_show_title()
	await _settle(4)
	_start_game("灰雾旅人", "loen")
	GameState.set_sequence("pathway_fool", 8)
	world.player.sync_from_state()
	world.player.refresh_abilities()
	await _settle(10)
	await _run_new_shots()
	print("[shots-new] done")
	get_tree().quit()


func _run_new_shots() -> void:
	hud._growth.visible = false
	hud.close_panel()
	await _settle(4)
	# ---------------- 本轮新增玩法镜头 ----------------
	GameState.money = 200000
	world.enter_fixed("tingen")
	await _settle(8)
	hud.open_panel("estate")
	await _settle(6)
	await _capture("66_estate_home_panel")
	hud.close_panel()

	# 自家宅邸室内全景
	world.enter_interior("home", {"id": "shot_home", "name": "提根区老公寓", "prop_id": "prop_tingen_flat", "preview": false})
	world.player.position = Vector2(10.2, 8.0) * 32.0
	await _settle(10)
	await _capture("67_home_interior")
	# 样板房契约界面
	world.exit_interior()
	await _settle(4)
	world.enter_interior("home", {"id": "shot_model", "name": "贝克兰德联排住宅 · 样板房", "prop_id": "prop_backlund_town", "preview": true})
	hud.open_local_service("home", {"id": "shot_model_svc", "name": "贝克兰德联排住宅 · 样板房", "prop_id": "prop_backlund_town", "preview": true})
	await _settle(6)
	await _capture("68_home_contract")
	hud.close_panel()
	world.exit_interior()
	world.enter_fixed("tingen")
	await _settle(6)
	# 回自己家下厨
	world.enter_interior("home", {"id": "shot_home2", "name": "提根区老公寓", "prop_id": "prop_tingen_flat", "preview": false})
	hud.open_panel("kitchen")
	await _settle(8)
	await _capture("69_kitchen_recipes")
	hud.close_panel()
	hud._start_cooking("rec_fish_chips", true)
	await _settle(70)
	await _capture("70_cooking_live")
	await _settle(120)

	# 餐馆入座吃热菜（吃1口后桌面4/5盘菜）
	hud._finish_cook_widget_hide()
	world.enter_interior("restaurant", {"id": "shot_diner", "name": "廷根老橡树餐馆"})
	GameState.hunger = 45.0
	world.start_seated_meal("food_cook_lamb_stew", 12, false)
	hud.show_meal_widget()
	world.take_meal_bite()
	await _settle(8)
	await _capture("71_seated_meal_bites")
	world.end_seated_meal(false)
	hud.hide_meal_widget()
	world.exit_interior()
	await _settle(6)

	# 街道上私人马车摇杆驾驶
	world.enter_fixed("tingen")
	EstateSystem.buy_carriage("car_private_hansom")
	world.mount_carriage()
	world.player.touch_vector = Vector2(0.85, 0.15)
	await _settle(12)
	await _capture("72_private_carriage_riding")
	world.player.touch_vector = Vector2.ZERO
	world.dismount_carriage(true)
	hud.hide_meal_widget()

	# 罗塞尔日记信纸阅读器
	GameState.add_item("doc_roselle_03", 1)
	GameState.flags["native_soul"] = false
	hud.open_diary("doc_roselle_03")
	await _settle(6)
	await _capture("73_roselle_diary_parchment")

	# 昆特牌桌对局中（双方已各打出牌）
	hud.close_panel()
	hud._card_stake = 50
	hud._card_start()
	await _settle(4)
	hud._card_play(0)
	hud._card_play(1)
	await _settle(6)
	await _capture("74_card_game_table")
	hud.close_panel()

	# 贝克兰德早报版面
	hud.open_local_service("news_boy", {"id": "shot_news", "name": "报童小汤姆·今日早报"})
	await _settle(5)
	await _capture("75_newsboy_street_talk")
	hud._buy_newspaper_now()
	await _settle(6)
	await _capture("76_newspaper_columns")
	hud.close_panel()

	# 封印物专属图标图鉴（教会编号 + 非凡物品分页）
	GameState.add_item("artifact_0_05", 1)
	GameState.equip("artifact_0_05")
	hud._artifact_tab = "sealed"
	hud.open_panel("artifacts")
	await _settle(6)
	await _capture("77_relic_codex_sealed")
	hud._artifact_tab = "wonder"
	hud.open_panel("artifacts")
	await _settle(6)
	await _capture("78_relic_codex_wonder")
	hud.close_panel()



func _canon_shot_mode() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/screens"))
	_show_title()
	await _settle(4)
	_start_game("灰雾旅人", "loen")
	GameState.set_sequence("pathway_fool", 8)
	GameState.money = 50000
	world.player.sync_from_state()
	world.player.refresh_abilities()
	hud._growth.visible = false
	await _settle(10)
	# 主HUD：可见摇杆、攻击/技能、锁定目标与近敌提示
	world.enter_overworld("loen", Vector2(32 * 64, 32 * 64))
	var p = world.player
	var e = world._spawn_enemy("thug", p.position + Vector2(82, 8), 0.9, true)
	p.facing = Vector2.RIGHT
	p.toggle_lock()
	p.prepare_basic_attack()
	await _settle(3)
	p.cast_at_slot(0, e.position)
	await _settle(3)
	await _capture("96_combat_touch_hud")
	world.enter_fixed("tingen")
	await _settle(5)
	# 全卷主线目录
	hud.open_panel("canon_story")
	await _settle(5)
	await _capture("97_canon_eight_volumes")
	hud.close_panel()
	CanonStorySystem.start_chapter("c01_01", world)
	hud.open_panel("canon_story")
	await _settle(5)
	await _capture("98_canon_chapter_active")
	hud.close_panel()
	# 22途径配方工坊与真实开锅步骤：只准备当前官方配方的七份材料。
	GameState.inventory.clear()
	var rec: Dictionary = Progression.potion_recipe("pathway_fool", 9)
	for ing in rec.get("ingredients", []):
		GameState.add_item(str(ing.get("id", "")), int(ing.get("count", 1)))
		GameState.mark_identified(str(ing.get("id", "")))
	GameState.add_item("tool_alchemy_set", 1)
	GameState.add_item("tool_alembic", 1)
	if not ("recipe_fool_s9" in GameState.known_recipes):
		GameState.known_recipes.append("recipe_fool_s9")
	hud.open_panel("craft_workshop")
	await _settle(5)
	await _capture("99_canon_recipe_workshop")
	hud.close_panel()
	hud.set_meta("_brew_recipe", rec)
	hud.open_panel("brew_live")
	await _settle(4)
	var bi := 0
	for ing in rec.get("ingredients", []):
		hud.get_meta("_brew_pot").add_ingredient(Art.item_icon(str(ing.get("id", ""))), bi)
		bi += 1
		if bi >= 2:
			break
	await _settle(4)
	await _capture("100_canon_brew_live")
	hud.close_panel()
	# 晋升圣所与DIY立绘预览
	hud.open_panel("canon_advance")
	await _settle(5)
	await _capture("101_canon_ascension")
	hud.close_panel()
	GameState.appearance["portrait_texture"] = "pc_m_detective"
	GameState.appearance["coat"] = 3
	GameState.appearance["hat"] = 2
	world.player.sync_from_state()
	hud.open_panel("identity")
	await _settle(5)
	await _capture("102_identity_diy_preview")
	hud.close_panel()
	# 部门排班与封印物档案校阅
	ChurchSystem.join("church_night_tingen", "nighthawk")
	hud.open_panel("department")
	await _settle(5)
	await _capture("103_church_department_roster")
	HUDDepartment._archive(hud)
	await _settle(5)
	await _capture("104_department_archive_review")
	hud.close_panel()
	# 排班现场：真正进入巡逻行动，不是按钮弹文字
	DepartmentSystem.begin_task(DepartmentSystem.today_tasks()[0], world)
	await _settle(10)
	await _capture("105_department_patrol_action")
	print("[shots-canon] done")
	get_tree().quit()
