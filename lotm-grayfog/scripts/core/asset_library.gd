extends Node
## 美术资源库：贴图缓存、物品/技能图标映射、角色与建筑贴图。
## 全部资源为本地 PNG，缺失时回退到程序化绘制，保证任何情况下都能跑。

const ACTOR_DIR := "res://assets/art/actors/"
const ITEM_DIR := "res://assets/art/icons/items/"
const ABILITY_DIR := "res://assets/art/icons/abilities/"
const BUILDING_DIR := "res://assets/art/buildings/"
const PROP_DIR := "res://assets/art/props/"
const UI_DIR := "res://assets/art/ui/"

var _cache: Dictionary = {}

## 物品名称关键词 -> 图标（顺序敏感，先匹配更具体的）
const ITEM_RULES := [
	["左轮", "weapon_revolver"], ["手枪", "weapon_revolver"], ["步枪", "weapon_rifle"],
	["猎枪", "weapon_shotgun"], ["霰弹", "weapon_shotgun"], ["子弹", "ammo_generic"],
	["净化弹", "ammo_holy"], ["猎魔弹", "ammo_hunter"], ["银弹", "ammo_silver"],
	["手雷", "weapon_grenade"], ["炸弹", "weapon_grenade"],
	["手杖", "weapon_cane"], ["剑", "weapon_sword"], ["匕首", "weapon_dagger"],
	["短刀", "weapon_dagger"], ["猎刀", "weapon_dagger"], ["长矛", "weapon_spear"],
	["斧", "weapon_axe"], ["弩", "weapon_crossbow"], ["指虎", "weapon_knuckles"],
	["鞭", "weapon_whip"], ["锤", "weapon_hammer"], ["镰", "weapon_scythe"],
	["刺刀", "weapon_bayonet"],
	["风衣", "armor_coat"], ["大衣", "armor_coat"], ["外套", "armor_coat"],
	["礼帽", "armor_hat"], ["帽子", "armor_hat"], ["头盔", "armor_hat"],
	["靴", "armor_boots"], ["鞋", "armor_boots"], ["手套", "armor_gloves"],
	["戒指", "acc_ring"], ["项链", "acc_amulet"], ["护符", "acc_amulet"],
	["吊坠", "acc_amulet"], ["面具", "acc_mask"], ["腰带", "acc_belt"],
	["斗篷", "armor_cloak"], ["披风", "armor_cloak"], ["胸甲", "armor_chest"],
	["护甲", "armor_chest"], ["背心", "armor_chest"], ["眼镜", "acc_spectacles"],
	["单片镜", "acc_spectacles"], ["胸针", "acc_brooch"], ["手提包", "acc_satchel"],
	["背包", "acc_satchel"], ["怀表", "acc_watch"], ["提灯", "acc_lantern"],
	["马灯", "acc_lantern"], ["伞", "acc_umbrella"],
	["血", "potion_red"], ["红", "potion_red"], ["蓝", "potion_blue"],
	["绿", "potion_green"], ["紫", "potion_purple"], ["金", "potion_gold"],
	["草药", "mat_herb"], ["花", "mat_herb"], ["叶", "mat_herb"],
	["水晶", "mat_crystal"], ["结晶", "mat_crystal"], ["宝石", "mat_crystal"],
	["粉", "mat_powder"], ["灰", "mat_powder"], ["蜡", "mat_candle"],
	["蜡烛", "mat_candle"], ["镜片", "mat_shard"], ["碎片", "mat_shard"],
	["鱼", "mat_fish"], ["布", "mat_cloth"], ["织物", "mat_cloth"],
	["面包", "mat_flour"], ["干粮", "mat_flour"], ["派", "mat_flour"],
	["炖", "mat_meat"], ["烤肉", "mat_meat"], ["奶酪", "mat_meat"],
	["浓汤", "mat_meat"], ["红茶", "potion_red"], ["咖啡", "potion_blue"],
	["面粉", "mat_flour"], ["肉", "mat_meat"], ["便士", "mat_coins"],
	["书", "mat_book"], ["笔记", "mat_book"],
	["黄铜书", "artifact_book"], ["神灯", "artifact_lamp"], ["灯", "artifact_lamp"],
	["笔", "artifact_quill"], ["塔罗", "artifact_tarot"], ["牌", "artifact_tarot"],
	["镜", "artifact_mirror"], ["面具", "artifact_mask"], ["盔甲", "artifact_armor"],
	["长笛", "artifact_flute"], ["权杖", "artifact_staff"], ["十字", "artifact_cross"],
	["王冠", "artifact_crown"], ["骰", "artifact_dice"], ["盒", "artifact_box"],
	["旗", "artifact_banner"], ["钥匙", "artifact_key"], ["门", "artifact_key"],
]

const ABILITY_KIND_ICON := {
	"mark": "ab_mark", "dispel": "ab_dispel", "clone": "ab_clone", "revive": "ab_revive",
	"terrain": "ab_terrain", "summon_minion": "ab_summon",
	"damage": "ab_fire", "control": "ab_chains", "buff": "ab_shield", "debuff": "ab_curse",
	"heal": "ab_heal", "summon": "ab_summon", "teleport": "ab_portal", "stealth": "ab_shadow",
	"divination": "ab_eye", "curse": "ab_curse", "fate": "ab_wheel", "luck": "ab_luck",
	"time": "ab_clock", "space": "ab_rift", "mind": "ab_mind", "dream": "ab_dream",
	"blood": "ab_blood", "death": "ab_bone", "holy": "ab_holy", "fire": "ab_fire",
	"lightning": "ab_lightning", "ice": "ab_ice", "poison": "ab_poison",
	"seal": "ab_seal", "disguise": "ab_mask", "steal": "ab_steal", "ritual": "ab_ritual",
	"knowledge": "ab_book", "prophecy": "ab_tarot", "transform": "ab_transform",
	"aura": "ab_aura", "shield": "ab_shield", "drain": "ab_drain", "gravity": "ab_rift",
	"weather": "ab_lightning", "nature": "ab_wind", "craft": "ab_book", "order": "ab_seal",
}

const ABILITY_NAME_RULES := [
	["占卜", "ab_eye"], ["预言", "ab_eye"], ["窥视", "ab_eye"], ["灵视", "ab_eye"],
	["塔罗", "ab_tarot"], ["书", "ab_book"], ["知识", "ab_book"], ["阅读", "ab_book"],
	["仪式", "ab_candle"], ["祭", "ab_candle"], ["镜", "ab_mirror"], ["反射", "ab_mirror"],
	["命运", "ab_wheel"], ["概率", "ab_wheel"], ["幸运", "ab_wheel"], ["赌博", "ab_dice"],
	["时间", "ab_clock"], ["加速", "ab_clock"], ["迟缓", "ab_clock"],
	["传送", "ab_portal"], ["门", "ab_portal"], ["空间", "ab_rift"], ["灵界", "ab_rift"],
	["封印", "ab_seal"], ["禁", "ab_seal"], ["写作", "ab_quill"], ["笔", "ab_quill"],
	["伪装", "ab_mask"], ["面容", "ab_mask"], ["变身", "ab_mask"], ["无面", "ab_mask"],
	["偷", "ab_key"], ["钥匙", "ab_key"], ["开门", "ab_key"],
	["钟", "ab_bell"], ["铃", "ab_bell"], ["契约", "ab_chains"], ["锁链", "ab_chains"],
	["束缚", "ab_chains"], ["星", "ab_star"], ["火", "ab_fire"], ["炎", "ab_fire"],
	["雷", "ab_lightning"], ["电", "ab_lightning"], ["冰", "ab_ice"], ["霜", "ab_ice"],
	["风", "ab_wind"], ["影", "ab_shadow"], ["黑暗", "ab_shadow"], ["光", "ab_holy"],
	["神圣", "ab_holy"], ["净化", "ab_holy"], ["毒", "ab_poison"], ["骨", "ab_bone"],
	["死", "ab_bone"], ["血", "ab_blood"], ["精神", "ab_mind"], ["心灵", "ab_mind"],
	["梦", "ab_dream"], ["诅咒", "ab_curse"], ["护盾", "ab_shield"], ["防御", "ab_shield"],
	["治疗", "ab_heal"], ["治愈", "ab_heal"], ["傀儡", "ab_puppet"], ["人偶", "ab_puppet"],
]


func _tex(path: String) -> Texture2D:
	if path in _cache:
		return _cache[path]
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path) as Texture2D
	_cache[path] = t
	return t


func actor_texture(key: String) -> Texture2D:
	if key == "":
		return null
	return _tex(ACTOR_DIR + key + ".png")


func deity_texture(key: String) -> Texture2D:
	return _tex("res://assets/art/deities/" + key + ".png")


func building_texture(key: String) -> Texture2D:
	var tex := _tex(BUILDING_DIR + key + ".png")
	if tex == null and key == "bank":
		tex = _tex(BUILDING_DIR + "shop.png")
	return tex


func prop_texture(key: String) -> Texture2D:
	return _tex(PROP_DIR + key + ".png")


func ui_texture(key: String) -> Texture2D:
	var t := _tex(UI_DIR + key + ".png")
	if t != null:
		return t
	return _tex(UI_DIR + key + ".jpg")


func item_icon(item_id: String) -> Texture2D:
	var it: Dictionary = GameData.item(item_id) if GameData != null else {}
	if it.is_empty():
		return _tex(ITEM_DIR + "mat_book.png")
	var nm := str(it.get("name", ""))
	var explicit := str(it.get("icon", ""))
	if explicit != "":
		var te := _tex(ITEM_DIR + explicit + ".png")
		if te != null:
			return te
	if str(it.get("category", "")) in ["artifact", "relic"]:
		for rule in ITEM_RULES:
			if str(rule[1]).begins_with("artifact_") and nm.find(str(rule[0])) >= 0:
				return _tex(ITEM_DIR + str(rule[1]) + ".png")
	for rule in ITEM_RULES:
		if nm.find(str(rule[0])) >= 0:
			var t := _tex(ITEM_DIR + str(rule[1]) + ".png")
			if t != null:
				return t
	if str(it.get("category", "")) == "artifact" or str(it.get("category", "")) == "relic":
		return _tex(ITEM_DIR + "artifact_book.png")
	if str(it.get("category", "")) == "potion":
		var seq := int(it.get("potion", {}).get("seq", 9))
		var key := "potion_purple" if seq <= 4 else ("potion_gold" if seq <= 6 else "potion_blue")
		return _tex(ITEM_DIR + key + ".png")
	if str(it.get("category", "")) in ["material", "mystic_material"]:
		return _tex(ITEM_DIR + "mat_crystal.png")
	if str(it.get("category", "")) == "document":
		return _tex(ITEM_DIR + "mat_book.png")
	if str(it.get("category", "")) == "consumable":
		return _tex(ITEM_DIR + "mat_candle.png")
	return _tex(ITEM_DIR + "mat_book.png")


func ability_icon(ability: Dictionary) -> Texture2D:
	if str(ability.get("icon", "")) != "":
		var direct := _tex(ABILITY_DIR + str(ability.get("icon")) + ".png")
		if direct != null:
			return direct
	var nm := str(ability.get("name", ""))
	for rule in ABILITY_NAME_RULES:
		if nm.find(str(rule[0])) >= 0:
			return _tex(ABILITY_DIR + str(rule[1]) + ".png")
	var kind := str(ability.get("kind", ""))
	var el := str(ability.get("element", ""))
	if ABILITY_KIND_ICON.has(el):
		return _tex(ABILITY_DIR + str(ABILITY_KIND_ICON[el]) + ".png")
	if ABILITY_KIND_ICON.has(kind):
		return _tex(ABILITY_DIR + str(ABILITY_KIND_ICON[kind]) + ".png")
	return _tex(ABILITY_DIR + "ab_star.png")


var _variant_cache: Dictionary = {}


func ability_icon_variant(ability: Dictionary) -> Texture2D:
	"""在通用底图上叠加途径色环与序列刻度，使 660 个能力各自拥有可辨识的图案。"""
	var aid := str(ability.get("id", ""))
	if aid != "" and _variant_cache.has(aid):
		return _variant_cache[aid]
	var base := ability_icon(ability)
	if base == null:
		return null
	var img: Image = base.get_image()
	if img == null:
		return base
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(56, 56, Image.INTERPOLATE_BILINEAR)
	var canvas := Image.create(72, 72, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0, 0, 0, 0))
	canvas.blend_rect(img, Rect2i(0, 0, 56, 56), Vector2i(8, 6))
	var meta: Dictionary = GameData.ability_index.get(aid, {}) if GameData != null else {}
	var pid := str(meta.get("pathway", ""))
	var seq := int(meta.get("seq", 9))
	var hue := float(abs(pid.hash()) % 360) / 360.0
	var col := Color.from_hsv(hue, 0.65, 0.95, 0.92)
	var inner := Color.from_hsv(fmod(hue + 0.5, 1.0), 0.35, 1.0, 0.75)
	_ring(canvas, Vector2(36, 36), 31.0, 2, col)
	_ring(canvas, Vector2(36, 36), 27.0, 1, inner)
	# 序列刻度：低序列 1~3 点，中序列 4~6 点，高序列 7~9 点，沿底部弧线排布
	var pips: int = clampi(10 - seq, 1, 9)
	for i in range(pips):
		var t := (float(i) + 0.5) / float(pips)
		var ang := lerpf(PI * 0.15, PI * 0.85, t)
		var px := int(36.0 + cos(ang) * 33.0)
		var py := int(36.0 + sin(ang) * 33.0)
		canvas.set_pixel(px, py, col)
		canvas.set_pixel(px + 1, py, col)
	var tex := ImageTexture.create_from_image(canvas)
	if aid != "":
		_variant_cache[aid] = tex
	return tex


func _ring(img: Image, center: Vector2, radius: float, thickness: int, col: Color) -> void:
	var steps := int(maxf(24.0, radius * 3.0))
	for i in range(steps):
		var a := TAU * float(i) / float(steps)
		for t in range(thickness):
			var r := radius - float(t)
			var x := int(center.x + cos(a) * r)
			var y := int(center.y + sin(a) * r)
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
				var old := img.get_pixel(x, y)
				img.set_pixel(x, y, col.blend(old))


func ability_key(ability: Dictionary) -> String:
	var t := ability_icon(ability)
	return t.resource_path.get_file().get_basename() if t != null else "ab_star"


func actor_key_for_npc(npc_id: String, role: String = "", name_hint: String = "") -> String:
	var canon_portraits := {
		"npc_fors": "pc_f_noble", "npc_xiu": "p_f_worker", "npc_katarina": "p_f_scholar",
		"npc_derrick": "p_m_worker", "npc_emlyn": "pc_m_detective", "npc_sharon": "npc_female",
	}
	if canon_portraits.has(npc_id):
		return str(canon_portraits[npc_id])
	if npc_id == "npc_daly":
		return "npc_daly"
	if npc_id == "npc_leonard":
		return "npc_leonard"
	if npc_id == "npc_roy":
		return "npc_roy"
	if npc_id == "npc_old_salt":
		return "npc_old_salt"
	if npc_id == "npc_fish_aunt":
		return "npc_fish_aunt"
	var s := npc_id + role + name_hint
	if s.find("警") >= 0 or s.find("police") >= 0 or s.find("值夜") >= 0:
		return "npc_police"
	if s.find("商") >= 0 or s.find("店") >= 0 or s.find("merchant") >= 0:
		return "merchant"
	if s.find("占卜") >= 0 or s.find("女") >= 0 or s.find("夫人") >= 0 or s.find("小姐") >= 0:
		return "npc_female"
	if s.find("猎") >= 0 or s.find("hunter") >= 0:
		return "hunter_boss"
	return "npc_police" if s.find("教会") >= 0 else "npc_female"


func actor_key_for_enemy(template_id: String, shape: String = "human") -> String:
	if template_id.begins_with("source_guardian_"):
		return "boss_ins"
	if template_id.begins_with("god_avatar_"):
		if template_id.contains("mother") or template_id.contains("desire") or template_id.contains("hunger"):
			return "boss_child"
		if template_id.contains("creator") or template_id.contains("witch") or template_id.contains("chained") or template_id.contains("demon"):
			return "boss_bishop"
		return "boss_watcher"
	match template_id:
		"thug": return "thug"
		"docker_ghoul": return "ghoul"
		"wraith": return "wraith"
		"hellhound": return "hound"
		"cultist": return "cultist"
		"sequence5_hunter": return "hunter_boss"
		"clockwork_puppet": return "clockwork_puppet"
		"grey_fog_spawn": return "grey_fog_spawn"
		"mist_wolf": return "mist_wolf"
		"moor_hound": return "moor_hound"
		"inner_demon": return "inner_demon"
		"ritual_guardian": return "ritual_guardian"
		"spar_partner": return "spar_partner"
		"river_wraith": return "river_wraith"
		"storm_zealot": return "storm_zealot"
		"flesh_crawler": return "flesh_crawler"
		"drowned_choir": return "drowned_choir"
		"cult_officiant": return "cult_officiant"
		"secret_keeper": return "secret_keeper"
		"mad_beyonder": return "mad_beyonder"
		"cult_zealot": return "cult_zealot"
		"mist_sprite": return "mist_sprite"
		"dark_wraith": return "dark_wraith"
		"spirit_king": return "spirit_king"
		"blood_servant": return "blood_servant"
		"deep_tentacle": return "deep_tentacle"
		"ruin_warden": return "ruin_warden"
		"mist_butcher": return "boss_butcher"
		"blood_earl": return "boss_earl"
		"faceless_bishop": return "boss_bishop"
		"deep_high_priest": return "boss_deep"
		"ins_zangwill": return "boss_ins"
		"divine_child": return "boss_child"
		"sharon_lady": return "sharon_lady"
		"river_cardinal": return "boss_river_cardinal"
		"cathedral_watcher": return "boss_watcher"
	if shape == "beast":
		return "hound"
	if shape == "spirit":
		return "wraith"
	return ""
