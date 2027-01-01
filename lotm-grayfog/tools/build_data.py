"""诡秘之主 RPG 数据构建脚本。

把 tools/path_data_*.py 中人工撰写的途径数据，编译成游戏内 JSON 数据：
  data/pathways/*.json      22 条途径 × 10 序列
  data/items/items.json     物品库（材料 / 魔药 / 装备 / 文献 / 家具 / 收藏品…）
  data/items/recipes.json   魔药配方 + 生活制作配方
  data/items/loot_tables.json
  data/lore/lore.json       设定库（含资料来源与可信度）
  data/world/regions.json   固定区域与生成规则
  data/world/factions.json  势力
  data/world/npcs.json NPC
  data/world/quests.json    任务
  data/events/world_events.json 世界事件
  data/fixed_maps/*.json    手工固定地图

运行：python3 tools/build_data.py
"""

import hashlib
import json
import os

from schema import ab, q, ritual, path, TIER_NAMES, TIER_BASE, ABILITY_KINDS

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

def slug(text):
    return hashlib.sha1(text.encode("utf-8")).hexdigest()[:10]


def build_pathways(modules):
    out = []
    for m in modules:
        out.extend(m.PATHWAYS)
    # 补全衍生字段
    for p in out:
        assert len(p["sequences"]) == 10, "%s 序列数不是 10" % p["id"]
        p["sequences"].sort(key=lambda s: -s["seq"])
        for s in p["sequences"]:
            for key in ("main", "aux"):
                val = s["recipe"][key]
                if isinstance(val, str):
                    s["recipe"][key] = [x.strip() for x in val.split(",") if x.strip()]
            base = TIER_BASE[s["seq"]]
            prof = p["profile"]
            s["combat_profile"] = {
                "hp": round(base[0] * prof.get("hp", 1.0)),
                "atk": round(base[1] * prof.get("atk", 1.0)),
                "spirit": round(base[2] * prof.get("spirit", 1.0)),
                "def": round(base[3] * prof.get("def", 1.0)),
            }
            s["potion"] = {
                "name": "%s魔药" % s["name"],
                "main": s["recipe"]["main"],
                "aux": s["recipe"]["aux"],
                "condition": s["recipe"]["condition"],
                "brew_difficulty": max(8, 22 - s["seq"] * 2 + 6),
            }
            for i, a in enumerate(s["abilities"]):
                a["id"] = "%s_s%d_%02d_%s" % (p["short"], s["seq"], i, slug(a["name"]))
                a.setdefault("tags", [])
            s["id"] = "%s_s%d" % (p["short"], s["seq"])
            s["pathway"] = p["id"]
    return out


# ------------------------------------------------------------------ 物品

CATEGORY_LABEL = {
    "material": "普通材料", "mystic_material": "神秘学材料", "potion": "魔药",
    "equipment": "装备", "consumable": "消耗品", "document": "文献",
    "relic": "古代遗物", "collectible": "收藏品", "quest": "任务物品",
    "furniture": "家具", "crafting": "制作材料", "food": "食物",
}


def build_items(pathways):
    items = []
    material_names = {}

    def add_item(iid, name, category, desc, rarity=1, price=5, **extra):
        d = {"id": iid, "name": name, "category": category,
             "category_label": CATEGORY_LABEL.get(category, category),
             "desc": desc, "rarity": rarity, "price": price,
             "max_stack": extra.pop("max_stack", 99), "tags": extra.pop("tags", [])}
        d.update(extra)
        items.append(d)
        return d

    # 魔药材料：从配方抽取，按名称去重
    for p in pathways:
        for s in p["sequences"]:
            for m in s["recipe"]["main"]:
                material_names.setdefault(m, {"kinds": set(), "seq": s["seq"], "pathway": p["name"]})
                material_names[m]["kinds"].add("main")
                material_names[m]["seq"] = min(material_names[m]["seq"], s["seq"])
            for m in s["recipe"]["aux"]:
                material_names.setdefault(m, {"kinds": set(), "seq": s["seq"], "pathway": p["name"]})
                material_names[m]["kinds"].add("aux")
                material_names[m]["seq"] = min(material_names[m]["seq"], s["seq"])

    for name, meta in material_names.items():
        seq = meta["seq"]
        mystic = seq <= 6
        rarity = max(1, min(5, 6 - seq // 2))
        add_item("mat_" + slug(name), name,
                 "mystic_material" if mystic else "material",
                 "%s出产的%s。%s" % (meta["pathway"], "神秘学材料" if mystic else "常见材料",
                                    "可用于调配对应途径的魔药，亦被神秘学者用于仪式。" if mystic else "在市面上不难买到，但品质参差。"),
                 rarity=rarity, price=max(2, (6 - rarity) * 6), tags=["potion_material"] + (["mystic"] if mystic else []))

    # 魔药成品
    for p in pathways:
        for s in p["sequences"]:
            add_item("potion_%s_s%d" % (p["short"], s["seq"]),
                     s["potion"]["name"], "potion",
                     "一份调配完成的%s。服用后可获得「%s」的力量，但必须通过扮演消化它。" % (s["potion"]["name"], s["name"]),
                     rarity=max(1, 6 - s["seq"] // 2), price=40 + (10 - s["seq"]) * 120,
                     max_stack=5, tags=["potion"],
                     potion={"pathway": p["id"], "seq": s["seq"], "name": s["name"]})

    # 装备
    gear = [
        ("左轮手枪", "equipment", "一把常见的六发左轮，鲁恩军警与私家侦探的标配。", 1, 35, {"slot": "weapon", "stats": {"atk": 12}, "damage_type": "physical"}),
        ("精制手枪", "equipment", "枪管刻有花纹的定制手枪，后坐力更小。", 2, 120, {"slot": "weapon", "stats": {"atk": 22}, "damage_type": "physical"}),
        ("猎刀", "equipment", "厚背短刀，适合近身与剥取材料。", 1, 18, {"slot": "weapon", "stats": {"atk": 8}, "damage_type": "physical"}),
        ("银制匕首", "equipment", "刻着太阳纹的银匕首，对不死与邪祟有效。", 3, 260, {"slot": "weapon", "stats": {"atk": 26}, "damage_type": "holy"}),
        ("风衣", "equipment", "沾着雨水的深色风衣，是体面人的盔甲。", 1, 22, {"slot": "armor", "stats": {"def": 6}}),
        ("防弹背心", "equipment", "军情九处流出的小玩意，沉重但可靠。", 2, 140, {"slot": "armor", "stats": {"def": 18}}),
        ("礼帽", "equipment", "绅士必备。帽檐下可以藏很多东西。", 1, 12, {"slot": "head", "stats": {"def": 2}}),
        ("占卜师的银坠", "equipment", "一枚会自行摆动的银坠，帮助集中灵性。", 2, 90, {"slot": "accessory", "stats": {"spirit": 20}}),
        ("灵性护符", "equipment", "刻有隐秘符文的护符，能抵御低语。", 3, 210, {"slot": "accessory", "stats": {"def": 8}, "sanity": 15}),
        ("仪式匕首", "equipment", "用于绘制仪式圆环的匕首，刃上有干涸的暗色痕迹。", 2, 150, {"slot": "weapon", "stats": {"atk": 14}, "ritual_bonus": 0.1}),
    ]
    for name, cat, desc, rarity, price, extra in gear:
        add_item("gear_" + slug(name), name, cat, desc, rarity=rarity, price=price, max_stack=1, **extra)

    # 消耗品 / 食物
    consumables = [
        ("止血绷带", "粗糙但有效的绷带。", 1, 8, {"heal": 18}),
        ("治疗药剂", "教会医院配发的成药，味道像铁锈。", 2, 40, {"heal": 60}),
        ("圣水", "在太阳领域仪式中祝圣过的水，能压制阴影。", 2, 35, {"heal": 20, "cleanse": 1}),
        ("镇静剂", "让狂乱的心跳慢下来，代价是迟钝。", 2, 30, {"sanity": 20}),
        ("苦艾酒", "记者和诗人爱喝的东西，据说能看见更多。", 1, 12, {"sanity": 8, "spirit": 15}),
        ("黑面包", "廷根的日常。硬，但顶饱。", 1, 2, {"heal": 8}),
        ("煎鱼", "码头工人的午餐。", 1, 5, {"heal": 14}),
        ("甜冰茶", "贝克兰德上流社会的消遣，甜得发腻。", 2, 9, {"sanity": 6}),
        ("热红酒", "冬夜里的暖意。", 1, 10, {"heal": 6, "sanity": 5}),
        ("神秘学墨汁", "书写符文的耗材。", 2, 25, {"craft": 1}),
    ]
    for name, desc, rarity, price, extra in consumables:
        add_item("item_" + slug(name), name, "consumable", desc, rarity=rarity, price=price,
                 max_stack=20, **extra)

    # 文献
    documents = [
        ("《占卜入门》", "一本廉价的小册子，教人用铜板与银坠占卜。", 1, 40, {"lore": "lore_divination_basic"}),
        ("《鲁恩民俗考》", "民俗学者的田野笔记，记载了许多乡野仪式。", 1, 60, {"lore": "lore_loen_folklore"}),
        ("《二十二途径概述》", "来历不明的抄本，列出了全部二十二条途径的序列名。", 4, 800, {"lore": "lore_22_pathways"}),
        ("《罗塞尔日记（残页）》", "夹在旧书里的几页日记，字迹潦草。", 4, 600, {"lore": "lore_roselle_diary"}),
        ("《灵界行记》", "某位旅行家对灵界的描述，真假难辨。", 3, 300, {"lore": "lore_spirit_world"}),
        ("《魔药调配基础》", "药剂师的教科书，包含基础配方与安全守则。", 2, 120, {"recipe": "recipe_basic_potion"}),
    ]
    for name, desc, rarity, price, extra in documents:
        add_item("book_" + slug(name), name, "document", desc, rarity=rarity, price=price,
                 max_stack=1, **extra)

    # 家具 / 生活
    furniture = [
        ("单人床", "一张结实的木床，睡一觉能恢复精神。", {"comfort": 8}),
        ("橡木书桌", "写作与研究的必需品。", {"study": 6}),
        ("炼金工作台", "用于调配魔药与制作小玩意。", {"brew": 8}),
        ("占卜桌", "铺着深色绒布的小圆桌，摆着银坠与蜡烛。", {"divination": 8}),
        ("壁炉", "贝克兰德的冬天需要它。", {"warmth": 6}),
        ("书架", "用来存放文献与收藏。", {"storage": 4}),
        ("祭坛", "在家中举行的仪式需要一个不被打扰的角落。", {"ritual": 10}),
    ]
    for name, desc, eff in furniture:
        add_item("furn_" + slug(name), name, "furniture", desc, rarity=2, price=60,
                 max_stack=5, effects=eff, size=[2, 2])

    # 收藏品 / 遗物
    relics = [
        ("黄铜怀表", "停在某个不知名时刻的怀表。", 3, 150),
        ("古老的银币", "上面的人像已被磨平。", 2, 80),
        ("灰雾结晶", "在灵界边缘凝结的灰色晶体，握久了会听见低语。", 4, 400),
        ("褪色的塔罗牌", "「愚者」。牌面边缘有烧灼的痕迹。", 3, 220),
        ("深海螺壳", "贴耳能听见不属于海的潮声。", 3, 180),
    ]
    for name, desc, rarity, price in relics:
        add_item("relic_" + slug(name), name, "relic", desc, rarity=rarity, price=price, max_stack=10)

    # 任务 & 通用
    add_item("quest_letter", "匿名信", "quest", "一封没有署名的信，纸上有淡淡的灰雾气味。", rarity=2, price=0, max_stack=1)
    add_item("quest_seal", "破损的徽记", "quest", "某个已消亡家族的徽记。", rarity=3, price=0, max_stack=1)
    add_item("item_dust", "灵性粉尘", "crafting", "残留着灵性的细粉，可用于强化装备与仪式。", rarity=2, price=15, max_stack=99)

    return items


def build_recipes(pathways):
    recipes = []
    for p in pathways:
        for s in p["sequences"]:
            recipes.append({
                "id": "recipe_%s_s%d" % (p["short"], s["seq"]),
                "name": "%s配方" % s["potion"]["name"],
                "type": "potion",
                "output": "potion_%s_s%d" % (p["short"], s["seq"]),
                "output_count": 1,
                "pathway": p["id"],
                "seq": s["seq"],
                "ingredients": [{"id": "mat_" + slug(m), "count": 1} for m in s["recipe"]["main"]]
                             + [{"id": "mat_" + slug(m), "count": 1} for m in s["recipe"]["aux"]],
                "difficulty": s["potion"]["brew_difficulty"],
                "condition": s["recipe"]["condition"],
                "description": "按《魔药调配基础》的流程，将主材料与辅助材料依次处理。",
            })

    recipes += [
        {"id": "recipe_basic_potion", "name": "基础治疗药剂", "type": "craft",
         "output": "item_" + slug("治疗药剂"), "output_count": 1, "difficulty": 6,
         "ingredients": [{"id": "mat_" + slug("白蜡"), "count": 1}, {"id": "mat_" + slug("银粉"), "count": 1}],
         "description": "把银粉溶进熔化的白蜡，冷却后得到的粗制品。"},
        {"id": "recipe_fried_fish", "name": "煎鱼", "type": "cook",
         "output": "item_" + slug("煎鱼"), "output_count": 1, "difficulty": 3,
         "ingredients": [{"id": "mat_" + slug("白蜡"), "count": 1}],
         "description": "把鱼处理干净，用黄油煎到两面金黄。"},
        {"id": "recipe_bandage", "name": "止血绷带", "type": "craft",
         "output": "item_" + slug("止血绷带"), "output_count": 2, "difficulty": 2,
         "ingredients": [{"id": "mat_" + slug("白蜡"), "count": 1}],
         "description": "撕开旧衬衣，用热水煮过，晾干。"},
    ]
    return recipes


def build_loot(pathways):
    tables = [
        {"id": "loot_common", "name": "常见杂物", "rolls": [1, 2], "entries": [
            {"item": "mat_" + slug("白蜡"), "weight": 30, "count": [1, 3]},
            {"item": "item_" + slug("黑面包"), "weight": 20, "count": [1, 2]},
            {"item": "mat_" + slug("银粉"), "weight": 20, "count": [1, 2]},
            {"item": "item_" + slug("止血绷带"), "weight": 15, "count": [1, 2]},
            {"item": "relic_" + slug("古老的银币"), "weight": 10, "count": [1, 5]},
            {"item": "item_dust", "weight": 8, "count": [1, 3]},
        ]},
        {"id": "loot_mystic", "name": "神秘学材料", "rolls": [1, 3], "entries": [
            {"item": "mat_" + slug("灵界灰雾凝露"), "weight": 20, "count": [1, 2]},
            {"item": "mat_" + slug("星水晶"), "weight": 18, "count": [1, 2]},
            {"item": "relic_" + slug("灰雾结晶"), "weight": 8, "count": [1, 1]},
            {"item": "item_dust", "weight": 40, "count": [2, 6]},
            {"item": "book_" + slug("《灵界行记》"), "weight": 4, "count": [1, 1]},
        ]},
        {"id": "loot_roguelike", "name": "遗迹战利品", "rolls": [2, 4], "entries": [
            {"item": "item_dust", "weight": 45, "count": [3, 9]},
            {"item": "relic_" + slug("灰雾结晶"), "weight": 12, "count": [1, 2]},
            {"item": "gear_" + slug("灵性护符"), "weight": 6, "count": [1, 1]},
            {"item": "book_" + slug("《罗塞尔日记（残页）》"), "weight": 4, "count": [1, 1]},
            {"item": "item_" + slug("圣水"), "weight": 20, "count": [1, 3]},
        ]},
    ]
    return tables


def build_lore(pathways):
    lore = [
        {"id": "lore_22_pathways", "title": "二十二条神之途径", "pathway": "", "sequence": None,
         "content": "非凡途径又称神之途径，以魔药为核心。共 22 条，每条 10 个序列，从序列 9 到序列 0。"
                    "服食魔药可获得非凡能力，完成生命层次的晋升，最终成神。序列 4 与序列 3 之间是从人向神话生物的质变节点。",
         "source": "原著《诡秘之主》+ 社区资料库（fandom）", "reference": "非凡途径总述", "confidence": "高", "original": False},
        {"id": "lore_acting", "title": "扮演法", "pathway": "", "sequence": None,
         "content": "扮演法的核心是扮演魔药名称所指的角色，总结出扮演守则，以消化魔药。"
                    "消化彻底时能感到体内有什么东西碎裂。扮演能大幅加速消化，但低序列时也更容易受魔药中的疯狂影响。",
         "source": "原著 + 社区资料库", "reference": "魔药体系/扮演法", "confidence": "高", "original": False},
        {"id": "lore_advance", "title": "晋升与仪式", "pathway": "", "sequence": None,
         "content": "序列 5 及之后的晋升需要仪式配合，仪式用于稳定服食魔药时突然增多的非凡特性，降低失控概率。"
                    "序列 0 需要三份同途径序列 1 特性与唯一性聚合。",
         "source": "原著 + 社区资料库", "reference": "魔药体系", "confidence": "高", "original": False},
        {"id": "lore_adjacent", "title": "相邻途径", "pathway": "", "sequence": None,
         "content": "同一源质对应的途径互为相邻途径，在序列 4 或序列 3 时可以安全地转途径晋升，获得杂糅的能力；"
                    "非相邻途径的魔药会大幅提高失控风险。",
         "source": "原著 + 社区资料库", "reference": "相邻途径", "confidence": "高", "original": False},
        {"id": "lore_divination_basic", "title": "基础占卜", "pathway": "pathway_fool", "sequence": 9,
         "content": "占卜需要媒介与问题。银坠、铜板、梦境都可以作为媒介；问题越具体，答案越可靠。"
                    "占卜未知存在或高位格存在会招致注意。",
         "source": "原著情节 + 游戏化补充", "reference": "占卜家序列表现", "confidence": "中", "original": False},
        {"id": "lore_loen_folklore", "title": "鲁恩乡野仪式", "pathway": "", "sequence": None,
         "content": "鲁恩乡下仍保留着向“黑夜女神”“蒸汽与机械之神”祈祷的旧俗。许多仪式已经失真，"
                    "但失真的仪式偶尔也能奏效——这本身就是神秘学的一部分。",
         "source": "游戏原创（世界观合理推演）", "reference": "", "confidence": "中", "original": True},
        {"id": "lore_spirit_world", "title": "灵界", "pathway": "pathway_door", "sequence": None,
         "content": "灵界与物质世界重叠，是一切信息的汇聚处。门途径的非凡者可以借灵界穿行；"
                    "普通人误入灵界会迅速迷失。",
         "source": "原著 + 社区资料库", "reference": "灵界设定", "confidence": "高", "original": False},
        {"id": "lore_roselle_diary", "title": "罗塞尔日记", "pathway": "", "sequence": None,
         "content": "罗塞尔·古斯塔夫的日记以奇怪的文字写成，记载了跨越时代的见闻。部分内容涉及“穿越者”与“愚者”。",
         "source": "原著", "reference": "罗塞尔日记", "confidence": "高", "original": False},
        {"id": "lore_loss_control", "title": "失控", "pathway": "", "sequence": None,
         "content": "非凡的底色是混乱与疯狂。魔药未消化即服下一序列、服用不相邻途径魔药、精神状态不佳、外力作用，"
                    "都会导致失控：精神与肉体崩坏，成为杀伤力极强的怪物。",
         "source": "原著 + 社区资料库", "reference": "失控机制", "confidence": "高", "original": False},
    ]
    for p in pathways:
        lore.append({
            "id": "lore_pathway_%s" % p["short"], "title": p["name"] + "概述",
            "pathway": p["id"], "sequence": None,
            "content": "%s（常称%s），对应塔罗牌「%s」，隶属%s，源质为%s，相邻途径为%s。%s" % (
                p["name"], p["common_name"], p["tarot"], p["group_name"], p["sefirah"],
                "、".join(x.replace("pathway_", "") for x in p["adjacent"]), p["theme"]),
            "source": p["source"], "reference": "非凡途径总表", "confidence": p["confidence"], "original": False,
        })
    return lore


def build_regions():
    return [
        {"id": "loen", "name": "鲁恩王国", "kind": "nation", "danger": 2,
         "biomes": {"grassland": 40, "forest": 20, "hills": 15, "moor": 15, "river": 10},
         "palette": ["#3c4a34", "#2f3a2a"], "factions": ["faction_police", "faction_church_storm"],
         "rules": {"ruins_density": 0.08, "road_density": 0.5, "settlement_density": 0.15},
         "desc": "蒸汽与机械轰鸣的岛国，雾气常年盘踞在贝克兰德上空。", "fixed_maps": ["tingen", "backlund_bridge"]},
        {"id": "backlund", "name": "贝克兰德", "kind": "city", "danger": 3,
         "biomes": {"urban": 70, "park": 15, "river": 15},
         "palette": ["#4a4038", "#2a2521"], "factions": ["faction_police", "faction_church_storm", "faction_machinery"],
         "rules": {"ruins_density": 0.02, "road_density": 0.9, "settlement_density": 0.6},
         "desc": "万都之城。东区的煤烟与西区的煤气灯，隔着一条河。", "fixed_maps": ["backlund_bridge"]},
        {"id": "tingen", "name": "廷根市", "kind": "city", "danger": 1,
         "biomes": {"urban": 50, "grassland": 30, "forest": 20},
         "palette": ["#4a4438", "#33301f"], "factions": ["faction_police", "faction_church_storm"],
         "rules": {"ruins_density": 0.03, "road_density": 0.7, "settlement_density": 0.4},
         "desc": "鲁恩中部的小城，有大学、教堂和一条安静的河。", "fixed_maps": ["tingen"]},
        {"id": "intis", "name": "因蒂斯共和国", "kind": "nation", "danger": 3,
         "biomes": {"hills": 35, "vineyard": 25, "forest": 20, "urban": 20},
         "palette": ["#4a3a2c", "#2e241a"], "factions": ["faction_intis_army"],
         "rules": {"ruins_density": 0.12, "road_density": 0.6, "settlement_density": 0.25},
         "desc": "曾经的帝国，如今是共和国。阳光、葡萄酒与断头台。", "fixed_maps": []},
        {"id": "feysac", "name": "弗萨克帝国", "kind": "nation", "danger": 4,
         "biomes": {"snow": 45, "mountain": 30, "pine": 20, "ice": 5},
         "palette": ["#3a4250", "#20262f"], "factions": ["faction_feysac"],
         "rules": {"ruins_density": 0.06, "road_density": 0.3, "settlement_density": 0.1},
         "desc": "北境的雪原与永冻的港口，战士们信仰风暴。", "fixed_maps": []},
        {"id": "feynapotter", "name": "费内波特王国", "kind": "nation", "danger": 3,
         "biomes": {"jungle": 40, "river": 20, "hills": 20, "plantation": 20},
         "palette": ["#2f4030", "#1c2a1e"], "factions": ["faction_feynapotter"],
         "rules": {"ruins_density": 0.14, "road_density": 0.35, "settlement_density": 0.12},
         "desc": "雨林深处的王国，据说那里的人仍向古老的东西献祭。", "fixed_maps": []},
        {"id": "lunburg", "name": "伦堡", "kind": "city", "danger": 2,
         "biomes": {"urban": 45, "grassland": 30, "forest": 25},
         "palette": ["#453a30", "#2b241c"], "factions": ["faction_machinery"],
         "rules": {"ruins_density": 0.1, "road_density": 0.6, "settlement_density": 0.3},
         "desc": "机械与蒸汽的城市，工匠与学者的聚集地。", "fixed_maps": []},
        {"id": "bayam", "name": "拜亚姆", "kind": "city", "danger": 4,
         "biomes": {"coast": 40, "urban": 30, "jungle": 20, "sea": 10},
         "palette": ["#3a4438", "#233028"], "factions": ["faction_sea"],
         "rules": {"ruins_density": 0.15, "road_density": 0.4, "settlement_density": 0.2},
         "desc": "殖民者、海盗与土著混居的港口，法律在这里很薄。", "fixed_maps": []},
        {"id": "sunia_sea", "name": "苏尼亚海", "kind": "sea", "danger": 5,
         "biomes": {"sea": 80, "island": 20},
         "palette": ["#1c2f3a", "#152430"], "factions": ["faction_sea"],
         "rules": {"ruins_density": 0.2, "road_density": 0.0, "settlement_density": 0.05},
         "desc": "风暴与海怪的领域。航海家在这里比国王更有权威。", "fixed_maps": []},
        {"id": "forsaken_land", "name": "神弃之地", "kind": "wasteland", "danger": 9,
         "biomes": {"ash": 40, "ruin": 30, "corruption": 30},
         "palette": ["#3a2f30", "#221a1c"], "factions": [],
         "rules": {"ruins_density": 0.35, "road_density": 0.05, "settlement_density": 0.02},
         "desc": "被神遗弃的土地。在这里，黑暗本身会呼吸。", "fixed_maps": []},
        {"id": "spirit_world", "name": "灵界", "kind": "spirit", "danger": 7,
         "biomes": {"void": 50, "mist": 30, "crystal": 20},
         "palette": ["#2a2a35", "#191a22"], "factions": [],
         "rules": {"ruins_density": 0.25, "road_density": 0.1, "settlement_density": 0.0},
         "desc": "与物质世界重叠的另一面。这里的距离不按英里计算。", "fixed_maps": []},
    ]


def build_factions():
    return [
        {"id": "faction_police", "name": "鲁恩警察厅", "type": "官方", "influence": 70,
         "desc": "维持秩序的人。他们知道一部分真相，并把另一部分锁进档案柜。",
         "resources": ["情报", "人力", "枪械"], "enemy": ["faction_sea"], "color": "#4a6b8a",
         "ranks": ["见习警员", "警探", "高级警探", "督察"]},
        {"id": "faction_church_storm", "name": "风暴教会", "type": "教会", "influence": 85,
         "desc": "信仰风暴之主。教士们暴躁、直接，擅长用雷电解决问题。",
         "resources": ["圣水", "仪式知识", "武装"], "enemy": [], "color": "#3a6a8a",
         "ranks": ["信徒", "辅祭", "教士", "主教"]},
        {"id": "faction_church_night", "name": "黑夜教会", "type": "教会", "influence": 80,
         "desc": "信仰黑夜女神。守夜人沉默、克制，处理那些不能被公开的东西。",
         "resources": ["封印物", "灵界知识"], "enemy": [], "color": "#2f3350",
         "ranks": ["信徒", "守夜人", "执事", "主教"]},
        {"id": "faction_machinery", "name": "蒸汽与机械之神教会", "type": "教会", "influence": 75,
         "desc": "工匠、发明家与学者。他们相信理解世界就是赞美神。",
         "resources": ["机械", "图纸", "资金"], "enemy": [], "color": "#8a6a3a",
         "ranks": ["学徒", "技师", "工程师", "大匠"]},
        {"id": "faction_aurora", "name": "极光会", "type": "秘密结社", "influence": 45,
         "desc": "崇拜堕落造物主的密教团体。他们在暗处低语，等待世界翻转。",
         "resources": ["禁忌仪式", "污染"], "enemy": ["faction_church_storm"], "color": "#6a2f4a",
         "ranks": ["信众", "执事", "祭司", "主教"]},
        {"id": "faction_sea", "name": "海上势力", "type": "地方势力", "influence": 50,
         "desc": "海盗、走私者与航海家。海上的规矩由炮口决定。",
         "resources": ["船", "走私渠道", "海图"], "enemy": ["faction_police"], "color": "#2f5a5a",
         "ranks": ["水手", "舵手", "船长", "舰队之主"]},
        {"id": "faction_intis_army", "name": "因蒂斯军方", "type": "官方", "influence": 65,
         "desc": "共和国的刀。将军们比政客更关心边境。",
         "resources": ["军队", "火炮"], "enemy": [], "color": "#5a3a3a",
         "ranks": ["士兵", "尉官", "校官", "将军"]},
        {"id": "faction_feysac", "name": "弗萨克王庭", "type": "官方", "influence": 70,
         "desc": "雪原上的王庭。他们崇拜力量，也崇拜风暴。",
         "resources": ["战士", "寒地物资"], "enemy": [], "color": "#3a4a5a",
         "ranks": ["战士", "百夫长", "领主", "王"]},
        {"id": "faction_feynapotter", "name": "费内波特王室", "type": "官方", "influence": 55,
         "desc": "雨林中的古老王族，与某些不该被供奉的东西共处。",
         "resources": ["种植园", "古老仪式"], "enemy": [], "color": "#3a5a3a",
         "ranks": ["平民", "祭司", "贵族", "王"]},
        {"id": "faction_tarot", "name": "塔罗会", "type": "隐秘组织", "influence": 30,
         "desc": "灰雾之上的聚会。成员以塔罗牌为代号，交换情报与材料。",
         "resources": ["情报", "非凡材料", "交易"], "enemy": [], "color": "#5a4a7a",
         "ranks": ["成员", "正式成员", "核心成员", "召集人"]},
    ]


def build_npcs():
    return [
        {"id": "npc_dunn", "name": "邓恩·史密斯", "faction": "faction_police", "region": "tingen",
         "role": "值夜者小队长", "personality": "沉稳、迟钝于情感、可靠",
         "goal": "保护廷根的普通人，守住值夜者的底线",
         "schedule": [{"start": 8, "end": 12, "place": "tingen_police"}, {"start": 13, "end": 18, "place": "tingen_police"},
                      {"start": 20, "end": 23, "place": "tingen_tavern"}],
         "knowledge": ["lore_22_pathways", "lore_loss_control"], "seq": "黑暗途径·守夜人", "level": 4},
        {"id": "npc_old_neil", "name": "老尼尔", "faction": "faction_police", "region": "tingen",
         "role": "值夜者成员，仪式专家", "personality": "健忘、唠叨、善良",
         "goal": "攒钱结婚，研究仪式", "schedule": [{"start": 9, "end": 17, "place": "tingen_police"}],
         "knowledge": ["lore_acting", "lore_divination_basic"], "seq": "学徒途径·记录官", "level": 6},
        {"id": "npc_frye", "name": "弗雷", "faction": "faction_police", "region": "tingen",
         "role": "值夜者成员", "personality": "沉默、嗜睡、忠诚",
         "goal": "活下去", "schedule": [{"start": 10, "end": 18, "place": "tingen_police"}],
         "knowledge": ["lore_loss_control"], "seq": "收尸人途径·掘墓人", "level": 8},
        {"id": "npc_azik", "name": "阿兹克·艾格斯", "faction": "", "region": "tingen",
         "role": "霍伊大学历史系讲师", "personality": "温和、神秘、记忆缺失",
         "goal": "找回失去的记忆", "schedule": [{"start": 9, "end": 16, "place": "tingen_university"}],
         "knowledge": ["lore_roselle_diary"], "seq": "死神途径·不死者", "level": 4},
        {"id": "npc_tris", "name": "特莉丝", "faction": "faction_aurora", "region": "backlund",
         "role": "极光会成员", "personality": "狂热、优雅、危险",
         "goal": "迎接真实的造物主", "schedule": [{"start": 20, "end": 4, "place": "backlund_east"}],
         "knowledge": ["lore_loss_control"], "seq": "魔女途径·女巫", "level": 7},
        {"id": "npc_audrey", "name": "奥黛丽·霍尔", "faction": "", "region": "backlund",
         "role": "霍尔家族千金", "personality": "好奇、善良、聪慧",
         "goal": "理解这个世界的真相", "schedule": [{"start": 9, "end": 17, "place": "backlund_west"}],
         "knowledge": ["lore_22_pathways"], "seq": "观众途径·观众", "level": 9},
        {"id": "npc_alger", "name": "阿尔杰·威尔逊", "faction": "faction_sea", "region": "bayam",
         "role": "船长", "personality": "野心、谨慎、贪婪",
         "goal": "成为海上之王", "schedule": [{"start": 6, "end": 20, "place": "bayam_port"}],
         "knowledge": ["lore_spirit_world"], "seq": "水手途径·航海家", "level": 7},
        {"id": "npc_rosago", "name": "罗萨戈", "faction": "faction_aurora", "region": "backlund",
         "role": "秘偶大师", "personality": "阴沉、算计",
         "goal": "完成仪式，晋升序列 5", "schedule": [{"start": 21, "end": 3, "place": "backlund_east"}],
         "knowledge": ["lore_acting"], "seq": "占卜家途径·秘偶大师", "level": 5},
        {"id": "npc_shopkeeper", "name": "贝克太太", "faction": "", "region": "tingen",
         "role": "杂货店老板", "personality": "精明、八卦",
         "goal": "把店传给女儿", "schedule": [{"start": 7, "end": 19, "place": "tingen_market"}],
         "knowledge": [], "seq": "", "level": 10},
        {"id": "npc_priest", "name": "卡尔神父", "faction": "faction_church_storm", "region": "tingen",
         "role": "风暴教堂神父", "personality": "严厉、虔诚",
         "goal": "守住教区", "schedule": [{"start": 6, "end": 18, "place": "tingen_church"}],
         "knowledge": ["lore_22_pathways"], "seq": "水手途径·水手", "level": 9},
    ]


def build_quests():
    return [
        {"id": "quest_main_01", "type": "main", "name": "灰雾中的邀请", "region": "tingen",
         "desc": "一封没有署名的信把你引向廷根的旧宅。信里只有一句话：『你已被看见。』",
         "stages": [
             {"desc": "在廷根旧宅寻找线索", "objective": {"type": "interact", "target": "tingen_manor", "count": 1}},
             {"desc": "击败旧宅中的失控者", "objective": {"type": "kill", "target": "enemy_lost_control", "count": 1}},
             {"desc": "在占卜桌前进行第一次占卜", "objective": {"type": "action", "target": "divination", "count": 1}},
         ],
         "rewards": {"money": 30, "items": [{"id": "item_" + slug("神秘学墨汁"), "count": 2}],
                     "lore": ["lore_divination_basic"]},
         "next": "quest_main_02"},
        {"id": "quest_main_02", "type": "main", "name": "二十二条路", "region": "tingen",
         "desc": "老尼尔说，想活下去就得选一条途径。但他没说的是，途径也在挑选你。",
         "stages": [
             {"desc": "收集任意一种序列 9 魔药的主材料", "objective": {"type": "collect_tag", "target": "potion_material", "count": 3}},
             {"desc": "调配并服下第一份魔药", "objective": {"type": "action", "target": "drink_potion", "count": 1}},
             {"desc": "以扮演消化至少 30% 的魔药", "objective": {"type": "digestion", "target": "", "count": 30}},
         ],
         "rewards": {"money": 60, "items": [{"id": "gear_" + slug("占卜师的银坠"), "count": 1}]},
         "next": "quest_main_03"},
        {"id": "quest_main_03", "type": "main", "name": "贝克兰德的雾", "region": "backlund",
         "desc": "贝克兰德的雾里有东西在活动。警察厅需要一个人去看，而那个人最好不是警察。",
         "stages": [
             {"desc": "前往贝克兰德东区", "objective": {"type": "zone", "target": "backlund_east", "count": 1}},
             {"desc": "调查三处异常", "objective": {"type": "interact", "target": "anomaly", "count": 3}},
             {"desc": "活着离开", "objective": {"type": "return", "target": "backlund_west", "count": 1}},
         ],
         "rewards": {"money": 200, "rep": {"faction_police": 15}, "items": [{"id": "gear_" + slug("银制匕首"), "count": 1}]},
         "next": ""},
        {"id": "quest_side_dunn", "type": "side", "name": "队长的委托", "region": "tingen",
         "desc": "邓恩需要有人替他跑一趟码头，取一件不该被打开的木箱。",
         "stages": [{"desc": "在码头取回木箱", "objective": {"type": "interact", "target": "tingen_dock", "count": 1}},
                    {"desc": "把木箱交给邓恩", "objective": {"type": "talk", "target": "npc_dunn", "count": 1}}],
         "rewards": {"money": 25, "rep": {"faction_police": 8}}, "next": ""},
        {"id": "quest_side_neil", "type": "side", "name": "老尼尔的婚礼基金", "region": "tingen",
         "desc": "老尼尔又想买一套昂贵的仪式材料。帮他凑钱，或者劝他放弃。",
         "stages": [{"desc": "筹集 80 镑", "objective": {"type": "money", "target": "", "count": 80}},
                    {"desc": "把钱交给老尼尔", "objective": {"type": "talk", "target": "npc_old_neil", "count": 1}}],
         "rewards": {"rep": {"faction_police": 10}, "items": [{"id": "book_" + slug("《占卜入门》"), "count": 1}]}, "next": ""},
        {"id": "quest_side_azik", "type": "side", "name": "失落的讲义", "region": "tingen",
         "desc": "阿兹克先生忘记了自己把讲义放在哪里。他似乎经常忘记事情。",
         "stages": [{"desc": "在图书馆找到讲义", "objective": {"type": "interact", "target": "tingen_library", "count": 1}},
                    {"desc": "交还讲义", "objective": {"type": "talk", "target": "npc_azik", "count": 1}}],
         "rewards": {"money": 20, "lore": ["lore_roselle_diary"]}, "next": ""},
        {"id": "quest_side_audrey", "type": "side", "name": "心理诊所的访客", "region": "backlund",
         "desc": "奥黛丽想研究「恐惧」在普通人身上的形状。她需要一些真实的样本。",
         "stages": [{"desc": "收集 3 份恐惧样本（击败敌人掉落）", "objective": {"type": "kill", "target": "any", "count": 3}},
                    {"desc": "回到奥黛丽的诊所", "objective": {"type": "talk", "target": "npc_audrey", "count": 1}}],
         "rewards": {"money": 80, "rep": {"faction_tarot": 10}}, "next": ""},
        {"id": "quest_side_alger", "type": "side", "name": "危险的航线", "region": "bayam",
         "desc": "阿尔杰需要一张海图，而那张海图在一位死人身上。",
         "stages": [{"desc": "在拜亚姆墓园找到海图", "objective": {"type": "interact", "target": "bayam_graveyard", "count": 1}},
                    {"desc": "交给阿尔杰", "objective": {"type": "talk", "target": "npc_alger", "count": 1}}],
         "rewards": {"money": 120, "rep": {"faction_sea": 12}}, "next": ""},
        {"id": "quest_dynamic_01", "type": "dynamic", "name": "失踪的送奶工", "region": "any",
         "desc": "清晨的牛奶没有人送。邻居说他昨晚听见了水声。",
         "stages": [{"desc": "调查送奶工的路线", "objective": {"type": "interact", "target": "anomaly", "count": 2}},
                    {"desc": "找到他，或者找到他剩下的部分", "objective": {"type": "kill", "target": "any", "count": 1}}],
         "rewards": {"money": 40, "rep": {"faction_police": 5}}, "next": ""},
        {"id": "quest_dynamic_02", "type": "dynamic", "name": "夜半的钟声", "region": "any",
         "desc": "教堂的钟在凌晨三点响了七下。神父说钟绳已经断了三年。",
         "stages": [{"desc": "在夜间进入教堂", "objective": {"type": "zone", "target": "church", "count": 1}},
                    {"desc": "处理钟楼里的东西", "objective": {"type": "kill", "target": "undead", "count": 2}}],
         "rewards": {"money": 60, "items": [{"id": "item_" + slug("圣水"), "count": 2}]}, "next": ""},
    ]


def build_events():
    return [
        {"id": "event_fog", "name": "浓雾降临", "weight": 20, "regions": ["backlund", "loen"],
         "desc": "灰色的雾从河面升起，能见度下降到几步之内。", "duration_hours": 8,
         "effects": {"visibility": -0.5, "encounter_rate": 1.4, "madness_per_hour": 0.5}},
        {"id": "event_riot", "name": "东区骚乱", "weight": 10, "regions": ["backlund"],
         "desc": "面包涨价了。人群开始砸窗户。", "duration_hours": 12,
         "effects": {"price_food": 1.5, "danger": 2, "faction_police": -5}},
        {"id": "event_ritual", "name": "隐秘仪式", "weight": 8, "regions": ["backlund", "tingen", "bayam"],
         "desc": "有人在夜里画了一个圆。空气里有铁锈和蜡的味道。", "duration_hours": 4,
         "effects": {"spawn_cultist": 3, "madness_per_hour": 1.0}},
        {"id": "event_market", "name": "黑市集市", "weight": 12, "regions": ["backlund", "bayam", "lunburg"],
         "desc": "地下市场今晚开放，摊主们不欢迎提问。", "duration_hours": 10,
         "effects": {"rare_stock": 1.0, "price_mystic": 0.8}},
        {"id": "event_storm", "name": "风暴来袭", "weight": 14, "regions": ["sunia_sea", "bayam", "feysac"],
         "desc": "海面像被谁掀了起来。船不一定回得来。", "duration_hours": 6,
         "effects": {"sailing_risk": 1.6, "lightning": True}},
        {"id": "event_plague", "name": "疫病蔓延", "weight": 6, "regions": ["loen", "intis"],
         "desc": "医生说是水质问题。但死者脸上都带着笑。", "duration_hours": 72,
         "effects": {"health_drain": 1, "price_medicine": 2.0}},
        {"id": "event_aurora", "name": "极光会的布道", "weight": 7, "regions": ["backlund", "intis", "feynapotter"],
         "desc": "一个温和的声音在街角宣讲：世界本就该翻转。", "duration_hours": 5,
         "effects": {"spawn_cultist": 2, "faction_aurora": 3}},
        {"id": "event_festival", "name": "丰收节", "weight": 9, "regions": ["loen", "feynapotter", "intis"],
         "desc": "麦酒、烤猪与廉价的烟花。人们暂时忘记黑暗。", "duration_hours": 12,
         "effects": {"price_food": 0.7, "sanity_recover": 10}},
        {"id": "event_ghost_tide", "name": "灵潮", "weight": 5, "regions": ["any"],
         "desc": "灵界与现实的边界变薄了。死去的东西开始走动。", "duration_hours": 6,
         "effects": {"spawn_undead": 4, "spirit_regen": 0.5}},
        {"id": "event_black_market_mystic", "name": "神秘学拍卖", "weight": 4, "regions": ["backlund", "lunburg"],
         "desc": "一场只对非凡者开放的拍卖会。", "duration_hours": 3,
         "effects": {"auction": True}},
    ]


# ------------------------------------------------------------------ 固定地图

TILE_LEGEND = {
    ".": {"kind": "grass", "solid": False, "color": "#3a4a34"},
    ",": {"kind": "road", "solid": False, "color": "#5a5348"},
    "#": {"kind": "wall", "solid": True, "color": "#2a2620"},
    "B": {"kind": "floor", "solid": False, "color": "#4a4038"},
    "~": {"kind": "water", "solid": True, "color": "#25384a"},
    "T": {"kind": "tree", "solid": True, "color": "#233626"},
    "D": {"kind": "door", "solid": False, "color": "#6a5230"},
    "S": {"kind": "stairs", "solid": False, "color": "#3a352c"},
    "A": {"kind": "altar", "solid": False, "color": "#5a4a6a"},
    "M": {"kind": "market", "solid": False, "color": "#5a4a30"},
    "H": {"kind": "house", "solid": True, "color": "#3a3028"},
    "W": {"kind": "window", "solid": True, "color": "#4a5a6a"},
    "+": {"kind": "fence", "solid": True, "color": "#4a4030"},
}


def _grid_from_rows(rows):
    width = max(len(r) for r in rows)
    return [r.ljust(width, ".") for r in rows]


def tingen_map():
    rows = _grid_from_rows([
        "TTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTT",
        "T......................T........................T",
        "T...HHHHH.....,,,,,....T....HHHHHH.....,,,,,....T",
        "T...HBBBWH.....,,,,,........HBBBBBH....,,,,,....T",
        "T...HBBBWH.....,,,,,........HBABBBH....,,,,,....T",
        "T...HBBBBH.....,,,,,........HBBBBBH....,,,,,....T",
        "T...HHHDHH.....,,,,,........HHHDHHH....,,,,,....T",
        "T..............,,,,,...................,,,,,....T",
        "T..............,,,,,...................,,,,,....T",
        "T..TTT.........,,,,,...................,,,,,....T",
        "T..TTT.........,,,,,...................,,,,,....T",
        "T..............,,,,,,,,,,,,,,,,,,,,,,,,,,,,,....T",
        "T..............,,,,,,,,,,,,,,,,,,,,,,,,,,,,,....T",
        "T..............,,,,,...................,,,,,....T",
        "T...HHHHHHHH...,,,,,...MMMMMMMMM.......,,,,,....T",
        "T...HBBBBBBH...,,,,,...MBBBBBBBM.......,,,,,....T",
        "T...HBBBBBBH...,,,,,...MBBBBBBBM.......,,,,,....T",
        "T...HBBBBBBH...,,,,,...MMMDMMMMM.......,,,,,....T",
        "T...HHHHDHHH...,,,,,...................,,,,,....T",
        "T..............,,,,,...................,,,,,....T",
        "T..............,,,,,,,,,,,,~~~~~~~~~,,,MMMMM....T",
        "T..............,,,,,,,,,,,,~~~~~~~~~,,,MMMMM....T",
        "T...TTTTT......,,,,,,,,,,,,~~~~~~~~~,,,MMMMM....T",
        "T...TTTTT......,,,,,.......~~~~~~~~~...,,,,.....T",
        "T..............,,,,,.......~~~~~~~~~...,,,,.....T",
        "T...HHHHHHH....,,,,,.......~~~~~~~~~...,,,,.....T",
        "T...HBBBBBH....,,,,,.......~~~~~~~~~...,,,,.....T",
        "T...HBBBBBH....,,,,,.......~~~~~~~~~...,,,,.....T",
        "T...HHHDHHH....,,,,,,,,,,,,~~~~~~~~~,,,,,,,.....T",
        "T..............,,,,,,,,,,,,~~~~~~~~~,,,,,,,.....T",
        "T..............,,,,,,,,,,,,~~~~~~~~~,,,,,,,.....T",
        "TTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTT",
    ])
    return {
        "id": "tingen", "name": "廷根市", "region": "tingen", "tile_size": 32,
        "width": len(rows[0]), "height": len(rows),
        "rows": rows, "legend": TILE_LEGEND,
        "spawn": [6, 20],
        "pois": [
            {"id": "tingen_manor", "name": "旧宅", "pos": [5, 15], "kind": "quest", "desc": "门窗紧闭的旧宅，门缝里渗出灰雾。"},
            {"id": "tingen_police", "name": "警察厅", "pos": [24, 16], "kind": "service", "desc": "值夜者的据点。"},
            {"id": "tingen_market", "name": "集市", "pos": [40, 21], "kind": "shop", "desc": "鱼、面包、旧货和流言。"},
            {"id": "tingen_church", "name": "风暴教堂", "pos": [43, 15], "kind": "church", "desc": "钟声在雾里传得很远。"},
            {"id": "tingen_university", "name": "霍伊大学", "pos": [6, 26], "kind": "study", "desc": "历史系在二楼最里面。"},
            {"id": "tingen_library", "name": "市立图书馆", "pos": [4, 4], "kind": "study", "desc": "管理员讨厌潮湿的天气。"},
            {"id": "tingen_tavern", "name": "黑荆棘酒馆", "pos": [41, 4], "kind": "tavern", "desc": "水手和警探都来这里。"},
            {"id": "tingen_dock", "name": "河码头", "pos": [28, 23], "kind": "quest", "desc": "木箱堆得像小山。"},
        ],
        "npcs": ["npc_dunn", "npc_old_neil", "npc_frye", "npc_azik", "npc_shopkeeper", "npc_priest"],
        "exits": [{"to": "overworld", "pos": [1, 30], "name": "出城"}],
    }


def backlund_map():
    rows = _grid_from_rows([
        "################################################",
        "#,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,#",
        "#,HHHHH,,,,,,,,,,HHHHHHHH,,,,,,,,,,HHHHHH,,,,,,,#",
        "#,HBBBH,,,,,,,,,,HBBBBBBH,,,,,,,,,,HBBBBH,,,,,,,#",
        "#,HBBBH,,,,,,,,,,HBBBBBBH,,,,,,,,,,HBBBBH,,,,,,,#",
        "#,HHHDH,,,,,,,,,,HBBBBBBH,,,,,,,,,,HHHDHH,,,,,,,#",
        "#,,,,,,,,,,,,,,,,HHHHDHHH,,,,,,,,,,,,,,,,,,,,,,#",
        "#,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,#",
        "#,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,#",
        "#,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,#",
        "#,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,#",
        "#,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,#",
        "#,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,#",
        "#,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,#",
        "#,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,#",
        "#,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,#",
        "#,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,#",
        "#,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,#",
        "#,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,#",
        "#,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,#",
        "#,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,#",
        "#,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,#",
        "#,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,#",
        "#,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,#",
        "#,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,#",
        "#,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,#",
        "#,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,#",
        "################################################",
    ])
    return {
        "id": "backlund_bridge", "name": "贝克兰德·桥区", "region": "backlund", "tile_size": 32,
        "width": len(rows[0]), "height": len(rows),
        "rows": rows, "legend": TILE_LEGEND, "spawn": [4, 24],
        "pois": [
            {"id": "backlund_west", "name": "西区入口", "pos": [3, 3], "kind": "zone", "desc": "煤气灯明亮，巡警很多。"},
            {"id": "backlund_east", "name": "东区", "pos": [44, 24], "kind": "zone", "desc": "煤烟、污水与不愿被看见的人。"},
            {"id": "backlund_clinic", "name": "心理诊所", "pos": [26, 5], "kind": "service", "desc": "奥黛丽在这里接待访客。"},
        ],
        "npcs": ["npc_audrey", "npc_tris", "npc_rosago"],
        "exits": [{"to": "overworld", "pos": [1, 26], "name": "离开"}],
    }


def main():
    import path_data_a, path_data_b, path_data_c, path_data_d
    pathways = build_pathways([path_data_a, path_data_b, path_data_c, path_data_d])

    def dump(rel, data):
        path = os.path.join(ROOT, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, indent=1)
        print("写出 %-42s %6.1f KB" % (rel, os.path.getsize(path) / 1024))

    # 途径：一条途径一个文件
    for p in pathways:
        dump("data/pathways/pathway_%s.json" % p["short"], p)

    items = build_items(pathways)
    dump("data/items/items.json", items)
    dump("data/items/recipes.json", build_recipes(pathways))
    dump("data/items/loot_tables.json", build_loot(pathways))
    dump("data/lore/lore.json", build_lore(pathways))
    dump("data/world/regions.json", build_regions())
    dump("data/world/factions.json", build_factions())
    dump("data/world/npcs.json", build_npcs())
    dump("data/world/quests.json", build_quests())
    dump("data/events/world_events.json", build_events())
    dump("data/fixed_maps/tingen.json", tingen_map())
    dump("data/fixed_maps/backlund_bridge.json", backlund_map())

    total_seq = sum(len(p["sequences"]) for p in pathways)
    total_ab = sum(len(s["abilities"]) for p in pathways for s in p["sequences"])
    print("\n合计：%d 条途径 / %d 条序列 / %d 个能力 / %d 件物品" % (
        len(pathways), total_seq, total_ab, len(items)))


if __name__ == "__main__":
    main()
