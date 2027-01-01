#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""按官方神奇物品手册清洗封印物分类、补全物品与全部数值字段（幂等，可重复执行）。"""
import json, os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ITEMS_PATH = os.path.join(ROOT, "data", "items", "items.json")

INGREDIENTS = [
    ("mat_potato", "马铃薯", 1, "带泥的耐储土豆，炸薯条或炖肉都少不了它。"),
    ("mat_onion", "洋葱", 1, "切的时候催人泪下，下锅后满屋生香。"),
    ("mat_mutton", "新鲜羊排肉块", 3, "铁十字街肉铺早晨刚分割的带骨羊肉。"),
    ("mat_butter", "黄油块", 2, "油纸包着的金黄黄油，煎烤与烘焙用。"),
    ("mat_egg", "新鲜鸡蛋", 1, "草窝里的褐壳鸡蛋，做蛋糕与煎蛋必备。"),
    ("mat_lemon", "因蒂斯柠檬", 2, "金黄色外皮，酸味清亮，能去鱼腥。"),
    ("mat_milk", "鲜牛奶瓶", 2, "玻璃瓶装的生牛乳，熬浓汤与调奶茶用。"),
    ("mat_sugar", "方糖纸包", 2, "整齐切块的蔗糖，泡甜冰茶或做甜点用。"),
    ("mat_chicken", "宰杀好的嫩鸡", 3, "处理干净的鸡肉块，肉质紧实。"),
    ("mat_mushroom", "林地菌菇", 2, "松林采来的肥厚褐菇，鲜香味浓。"),
]

COOKED = [
    ("food_cook_fish_chips", "鲁恩炸鱼薯条", "热菜", 52, 45, 5, 0, 12, "现炸的金黄鱼柳配粗薯条，鲁恩街头和克莱恩餐桌上的经典美味。"),
    ("food_cook_chowder", "奶油蛤蜊鱼汤", "热菜", 40, 35, 8, 10, 14, "奶白浓稠的鲜鱼汤，入口顺滑，灵魂都被暖意托住了。"),
    ("food_cook_lamb_stew", "洋葱土豆炖羊肉", "热菜", 58, 60, 5, 5, 16, "炖到脱骨的羊肉和软糯土豆，热腾腾的浓汤浇在面包上最妙。"),
    ("food_cook_toast", "黄油煎吐司配奶酪", "热菜", 30, 15, 3, 4, 8, "边缘焦脆的黄油厚吐司，夹着融化一半的咸奶酪。"),
    ("food_cook_sweettea", "甜冰茶（手作）", "甜点", 14, 5, 12, 25, 10, "加足方糖的冰镇红茶，据说是罗塞尔大帝最怀念的家乡味道之一。"),
    ("food_cook_cake", "柠檬糖霜蛋糕", "甜点", 26, 20, 15, 10, 12, "酸甜清香的柠檬奶油蛋糕。在一无是处的糟糕日子里，甜味就是救赎。"),
    ("food_cook_chicken", "奶油菌菇焖鸡", "热菜", 50, 50, 6, 15, 15, "奶油裹着菌菇与嫩鸡块，香气扑鼻的一整锅家常硬菜。"),
    ("food_cook_breakfast", "庄园全套早餐", "热菜", 75, 80, 12, 30, 26, "煎蛋、菌菇、黄油松饼与热红茶摆满银盘，贵族庄园的体面早餐。"),
]

# 官方神奇物品手册中属于「非凡物品 / 非凡武器」、并非教会 0~3 级编号收容物的条目（按 id 映射新分类标签与官方名）
NON_SEALED_FIX = {
    "artifact_1_glove": ("非凡物品", None, "蠕动的饥饿"),
    "artifact_1_bell": ("非凡武器", None, "丧钟"),
    "artifact_thunder_roar": ("非凡物品", None, "雷神怒吼"),
    "artifact_x_lilith": ("非凡物品", None, "莉莉丝指环"),
    "artifact_x_tinder": ("非凡物品", None, "火种"),
    "artifact_x_scales": ("非凡物品", None, "幸运天平"),
    "artifact_x_halo": ("非凡物品", "光之环戒指", "光之环戒指"),
    "artifact_x_brooch": ("非凡物品", None, "太阳胸针"),
    "artifact_x_seaword": ("非凡物品", None, "海之言"),
    "artifact_x_crown": ("非凡物品", None, "深红月冕"),
    "artifact_x_bloodflower": ("非凡物品", None, "血之花"),
    "artifact_x_bonesword": ("教会圣物", "教会圣物", "圣物骨剑"),
}

# 官方手册原文关键细节校准（更有表现力的编号、效果、代价）
CANON_TEXT = {
    "0-05": ("十个愿望：可向灯神许下愿望，由灯神扭曲或实现。", "愿望必须简洁，否则灯神拒绝且照样计一次；前两个愿望可用语言与准备规避扭曲，第三个绝对危险；持有者≠拥有者，前持有者死前他人许愿会同时计入双方额度，十个愿望用尽灯神也会索取代价。", "扭曲神灯愿望"),
    "0-08": ("书写现实：在空气中写下不带墨水的故事，故事将以莫名巧合变成现实。", "当你知道了它，它也就知道了你；撰写的故事7%荒诞搞笑、12%惊悚恐怖、10%两者皆备；每一任主人都死于奇怪原因，它会自行书写，无法靠撕纸或抹掉笔迹改变。", "宿命编织之笔"),
    "0-02": ("律令之国：水银色文字制定的规则必须公示告知后生效，周围生灵受律法约束。", "厌恶无美感与扭曲的规则、痛恨漏洞；律法矛盾或填满却不成体系时一小时后浮现“以下规则无效”；越用活着的特性越深。", "黄铜书律令"),
    "0-61": ("第一层空间对换：把目标区域收入盒中玩具化缩小，可将生灵变成发条玩具。", "被玩具化的生灵若24小时内未对换释放会永久转化；第二层转移目的地大多随机；第三层带有星空污染，持有者会随机消失、暴毙或异变。", "旧日之盒空间置换"),
    "0-62": ("星界通行：脑海勾勒绝对正确的真实场景即可抵达；亦可再现熟悉的非凡能力。", "勾勒的细节只要有一处不符原版就会传到未知地方；持握时脑海浮现画面极易误激发，需经常放空；无人持握会随机自行转移消失。", "星之杖灵界行"),
    "1-42": ("阻隔压制：禁锢目标的非凡能力并锁定其位置，使其如同凡人般任你宰割。", "使用时间越长自身受到的伤害越重（会加重自身重伤），平时须以热水浸没封印。", "狂甲封灵"),
    "1-63": ("镜中世界：骨剑映出镜界，把敌方非凡者强制拖进只针对非凡者的镜中世界。", "对普通人的攻击会化为虚幻，无法以镜界伤害无辜凡人；自身需在镜界回廊中谨慎定位归途。", "女神之剑镜界放逐"),
    "0-36": ("荆棘冠冕：纯净光芒汇聚成海洋，可凝成封锁空间的无暗之枪与庇护众生的无暗之域。", "冠冕圣力浩大，非圣者根基强行催动会被纯净光焰灼伤灵性。", "荆棘冠冕无暗之枪"),
    "1-？ 曦银": ("光之风暴与晨曦守护：获得夸张力量、隐藏恶意干扰占卜，剑柄巨口喂草药可换雷击冰冻净化等效果。", "身高不满180厘米拿不起，低于200厘米难发挥全部威能；剑柄人头雕像喋喋不休，不回应它关键时刻可能弃主反袭。", "曦银光之风暴"),
    "1-？ 黄昏": ("黄昏衰败：双目对视即死，黄昏风暴令沾染者衰败死亡，非净化攻击难以杀死已死之人。", "摆放处周围生灵无端暴毙；佩戴者耳畔不停回荡冥界尖啸，戴超五分钟不可逆沦为它的奴隶。", "黄昏面具风暴"),
    "1-？ 生命": ("生命炼成：驱使低智超凡生物、制造石土钢铁魔像与人偶；杖头触碰可痊愈重伤。", "被杖身抽打的生灵疯狂失控增加并可能变异出植物；携带越久自身越容易多器官或被植物替代。", "生命炼成之杖"),
    "1-？ 无暗": ("净化光辉：吸收鲜血后露出光辉十字，净化堕落污秽疾病邪灵与特性中的精神污染。", "与同身其他神奇物品和非凡特性相互排斥：佩戴超1小时序列至少降一阶，超3小时非半神退为凡人，超6小时圣者也失超凡。", "无暗十字净化"),
    "1-？ 海神": ("海神权柄：掀起海啸飓风雷击暴雨，驱海怪、立云端、漫步深海，永不迷路。", "令人暴躁易怒；20~35分钟周期性让600~1000米内生物（含持有者）思维凝固抽血；信徒祈祷声画冲击灵，非半神易崩溃失控。", "海神权杖海啸"),
    "2-030": ("永不枯竭的诱惑：饮用者当场毒发，死后毒液从毛孔沁出重新聚满银杯，分毫不减。", "不断诱惑周围生灵喝下；使用者稍一松懈就会像喝水习惯般把毒药喝下去（序列5也无法抗拒）。", "银杯毒液诱惑"),
    "2-037": ("永恒之梦：让半径50米内活着的生物进入同一场梦境（可排除同伴）。", "触碰即陷入长梦，无外力唤醒将永困虚幻；使用者事后分不清现实与梦，不离开所在城市就可能发疯自杀。", "心脏梦境共鸣"),
    "2-078": ("死亡之门：一切穿过这扇木门的生物都会直接死亡。", "活着会逃跑并伪装成周围已有的门；若让它失控，绝不能走附近任何一扇门，须原地待援或破墙而出。", "死门幻象置换"),
    "2-105": ("血管窃取：偷取一定范围内目标的一项非凡能力，持续十分钟为你所用，被偷者次日才恢复。", "触碰它者无论有无防护都会被偷走生命，持续接触半小时显老态，两小时形如耄耋枯骨。", "血管生机盗窃"),
    "2-217": ("塔纳戈凝视：解开黑布后，30米内被它眼睛看到的生物失去意识靠近并消失，只留衣物。", "使用必须在烈日最猛时（阳光正烈可免失踪，仍会噩梦虚弱）；每次取用勿超两分钟，它夜间会移位试图逃脱。", "稻草人活祭凝视"),
    "3-0217": ("通灵映像：镜中随机浮现危险事物爬出攻击照镜子的人，每次映照形态不同。", "最危险的情况是照出你自己；若无人照镜，有光处每三小时自动浮现形象。", "通灵之镜反照"),
    "3-0611": ("绝对安静：无保护接触它者会失去饥饿愤怒悲伤等全部欲望，安静待死。", "接触超两小时将永远安静下去（最高序列5也难抗）；必须戴手套等非直接接触方式持用。", "发丝无欲静默"),
    "3-0625": ("宫廷厄运：为十米内的家庭与主人带来财政崩坏与连绵厄运。", "每天十米内累计超半小时即沾染厄运；厄运缠身时转交另一主人可好转——前任主人会遭殃。", "布偶厄运转嫁"),
    "3-0782": ("变异阳徽：15米内不断净化死尸与鬼魂，令其一分钟内溃散。", "同时净化活人灵魂：普通人15米内待1小时会变成只会“赞美太阳”的白痴，非凡者极限6小时。", "变异圣徽阳炎"),
    "1-？ 无瞳": ("附身操纵：附身目标、支配无生命物体，还能初步操控无人持有的神奇物品。", "平时必须用持有者血肉喂养；一旦它重新长出完整双眼，会化身疯狂追杀旧主的恶灵并憎恶一切人类。", "无瞳人偶附身"),
    "1-？ 光与影": ("怀表仲裁：禁止范围内某种行为或剥夺一项非凡能力（限制总数不超两项），赠予负面状态并扭曲攻击。", "进入战斗后一定范围内所有非凡效果间歇性、随机性、不分敌我地异变，无法预测。", "协奏曲怀表剥夺"),
}


def find_by_name(items, kw):
    for it in items:
        if kw in str(it.get("name", "")):
            return it
    return None


def ability_defaults(ab, lv):
    kind = str(ab.get("kind", "damage"))
    is_aoe = kind in ["aura", "dot", "curse", "mind", "dream", "control", "debuff", "drain", "dispel"]
    base_power = 4.6 if lv == 0 else (3.4 if lv == 1 else (2.5 if lv == 2 else 1.8))
    if lv < 0:
        base_power = 2.8
    if "power" not in ab:
        ab["power"] = base_power if kind not in ["heal", "buff", "shield"] else 2.4
    if "range" not in ab:
        if kind in ["aura", "buff", "shield", "heal", "stealth", "resource", "revive", "divination"]:
            ab["range"] = 0.0
        elif kind in ["damage", "drain", "steal", "control", "debuff", "curse", "dot", "mind"]:
            ab["range"] = 11.0 if kind != "steal" else 8.0
        else:
            ab["range"] = 8.0
    if "radius" not in ab:
        ab["radius"] = 5.5 if is_aoe else (2.2 if kind == "damage" else 3.5)
    if "cooldown" not in ab:
        ab["cooldown"] = 60.0
    if "duration" not in ab and kind in ["dot", "aura", "buff", "debuff", "curse", "stealth", "summon", "control", "terrain"]:
        ab["duration"] = 14.0 if lv <= 1 else 10.0
    spirit_cost = 48.0 if lv == 0 else (34.0 if lv == 1 else (22.0 if lv == 2 else (14.0 if lv == 3 else 18.0)))
    ab["cost"] = spirit_cost


def main():
    items = json.load(open(ITEMS_PATH, encoding="utf-8"))
    by_id = {str(it["id"]): it for it in items}

    def upsert(d):
        if d["id"] in by_id:
            by_id[d["id"]].update(d)
        else:
            items.append(d)
            by_id[d["id"]] = d

    # 1. 食材
    for mid, nm, price, desc in INGREDIENTS:
        upsert({"id": mid, "name": nm, "category": "material", "category_label": "食材",
                "desc": desc, "rarity": 1, "price": price, "max_stack": 99,
                "tags": ["ingredient"], "icon": mid})

    # 2. 热菜与甜点
    for fid, nm, cat_label, food_v, heal, san, sp, price, desc in COOKED:
        upsert({"id": fid, "name": nm, "category": "consumable", "category_label": cat_label,
                "desc": desc, "rarity": 2, "price": price, "max_stack": 30,
                "food_value": food_v, "heal": heal, "sanity": san, "spirit": sp,
                "tags": ["food", "cooked"], "icon": fid})

    # 3. 罗塞尔日记 10 页与报纸
    for i in range(1, 11):
        did = "doc_roselle_%02d" % i
        upsert({"id": did, "name": "罗塞尔日记残页 · 第%02d篇" % i, "category": "document",
                "category_label": "日记手稿",
                "desc": "纸张焦黄边缘破损，上面写满奇异的方块文字。在第五纪，这只有来自故乡的人才能读懂。",
                "rarity": 3, "price": 14, "max_stack": 10,
                "tags": ["document", "roselle_diary"], "icon": "doc_diary"})
    upsert({"id": "doc_newspaper", "name": "今日早报（已购）", "category": "document",
            "category_label": "报纸", "desc": "油墨未干的晨报，刊有市井传闻、航运广告和极有价值的股市风向。",
            "rarity": 1, "price": 1, "max_stack": 20, "tags": ["document", "newspaper"], "icon": "doc_news"})

    # 4. 两件官方手册缺失物品
    upsert({
        "id": "wpn_biotoxin", "name": "生物毒素瓶", "category": "equipment", "category_label": "非凡武器",
        "slot": "relic", "rarity": 3, "price": 1200, "max_stack": 1, "stats": {"spirit": 8},
        "icon": "relic_wpn_biotoxin", "tags": ["wonder_item"],
        "desc": "棕色半透明玻璃小瓶（官方手册·非凡武器）。克莱恩“作死实验”的产物，拧开后毒素逐渐向四周弥漫，对无防护者极危险。",
        "artifact": {
            "is_sealed": False, "code": "非凡武器", "level": -1,
            "source": "克莱恩·莫雷蒂的实验", "cooldown": 42.0,
            "effect": "拧开瓶塞释放生物毒素雾：半径4.5米内敌人持续中毒虚弱，进入毒雾超过数秒症状急剧加重。",
            "curse": "毒气无差别弥漫：持有者自身也会感到虚弱并逐渐染病，切勿站在自己的毒雾里久留。",
            "cost": {"sanity": 2, "madness": 1, "special": "poison_self"},
            "active": "wpn_biotoxin",
            "ability": {"kind": "dot", "element": "poison", "radius": 4.5, "range": 7.0,
                        "power": 2.5, "duration": 10.0, "icon": "ab_drain",
                        "params": {"effect": "poison"}, "name": "生物毒素迷雾", "id": "art_wpn_biotoxin", "type": "active"},
        }
    })
    upsert({
        "id": "wnd_night_emblem", "name": "黑夜纹章", "category": "equipment", "category_label": "非凡信物",
        "slot": "relic", "rarity": 4, "price": 18000, "max_stack": 1, "stats": {"will": 10, "spirit": 15},
        "icon": "relic_wnd_night_emblem", "tags": ["wonder_item"],
        "desc": "通体如黑宝石般晶莹的勋章（官方手册·非凡物品，阿里安娜赠与克莱恩）。等同固化的、指向隐秘存在的祭坛与仪式。",
        "artifact": {
            "is_sealed": False, "code": "非凡信物", "level": -1,
            "source": "黑夜教会高层 · 阿里安娜", "cooldown": 90.0,
            "effect": "激发隐秘祭坛：与黑夜中的高位存在建立联系，获得隐秘庇护（短暂隐匿身形、难以被锁定，并平复精神与恢复灵性）。",
            "curse": "本身并无负面污染；但对高位存在的联系不宜频繁惊动（灵性消耗与90秒冷却）。",
            "cost": {"sanity": 0, "madness": 0, "special": "night_grace"},
            "active": "wnd_night_emblem",
            "ability": {"kind": "stealth", "element": "arcane", "radius": 4.0, "range": 0.0,
                        "duration": 12.0, "power": 1.0, "icon": "ab_dream",
                        "params": {}, "name": "隐秘庇护降临", "id": "art_wnd_night_emblem", "type": "active"},
        }
    })

    # 5. 清洗非编号神奇物品（category=equipment, slot=relic, is_sealed=false）
    for iid, (label, forced_name, full_name) in NON_SEALED_FIX.items():
        it = by_id.get(iid)
        if not it:
            continue
        it["category"] = "equipment"
        it["category_label"] = label
        it["slot"] = "relic"
        if full_name and full_name != it.get("name"):
            it["name"] = full_name
        art = it.get("artifact", {})
        art["is_sealed"] = False
        art["level"] = -1
        art["code"] = label
        art.pop("is_sealed_fake", None)
        it["tags"] = [t for t in it.get("tags", []) if not str(t).startswith("level_") and t != "sealed_artifact"] + ["wonder_item"]

    # 针对手册的额外细节修正
    g = by_id["artifact_1_glove"]
    g["desc"] = "非常轻薄的黑色左手手套，可变得透明而不被察觉（倒吊人途径 序列5 牧羊人特性）。"
    g["artifact"]["source"] = "飓风中将齐林格斯 → 阿兹克 → 克莱恩"
    g["artifact"]["effect"] = "放牧：同时放牧至多5个灵魂（融合A先生后7个），切换灵魂后施展其生前1~3项非凡能力，一次只能驱使一个灵魂。"
    b = by_id["artifact_1_bell"]
    b["desc"] = "比正常左轮枪管稍长一点的铁黑色手枪（官方手册·非凡武器，猎人途径 序列5 收割者）。"
    b["artifact"]["source"] = "奥克法·康纳克里斯 → 安德森介绍 → 克莱恩"
    b["artifact"]["effect"] = "收割生命三档：弱点攻击（精准找防御薄弱处）、扳击锤致命攻击（打哪都是弱点，5秒内三枪解决强防御者）、屠杀（双倍灵性霰弹群伤）。"
    roar = by_id["artifact_thunder_roar"]
    roar["desc"] = "表面幽蓝深邃缠绕银白电光的巨锤，握柄疑似生灵腿骨，沉重异常（官方手册·非凡物品，水手途径）。"
    roar["artifact"]["source"] = "废墟城邦 → 戴里克"
    roar["artifact"]["curse"] = "使用会一点点累积暴躁情绪（需定期发泄）；持有者在无光环境下被黑暗深处恐怖怪物袭击的概率为百分之百。"
    sea = by_id["artifact_x_seaword"]
    sea["artifact"]["source"] = "夏尔夫 → 阿尔杰 → 克莱恩"
    sea["artifact"]["desc_holder"] = "深黑色镶嵌银白金属的手杖"

    # 碎片归入材料
    if "artifact_fragment" in by_id:
        by_id["artifact_fragment"]["category"] = "material"
        by_id["artifact_fragment"]["category_label"] = "封印物残骸"

    # 6. 剩余编号封印物（0/1/2/3级）统一补全 ability 字段与 icon
    icon_el = {"fire": "ab_fire", "lightning": "ab_star", "death": "ab_bone", "mind": "ab_eye", "truth": "ab_eye",
               "blood": "ab_blood", "spatial": "ab_star", "holy": "ab_candle", "silver": "ab_candle",
               "nature": "ab_aura", "order": "ab_bell", "arcane": "ab_book", "chaos": "ab_dice", "poison": "ab_drain"}
    sealed_list = []
    for it in items:
        if str(it.get("category", "")) != "artifact":
            continue
        art = it.get("artifact")
        if not isinstance(art, dict) or not art:
            continue
        art["is_sealed"] = True
        lv = int(art.get("level", 2))
        assert lv in (0, 1, 2, 3), "非0~3级封印物残留: %s lv=%s" % (it["name"], lv)
        it["icon"] = "relic_" + str(it["id"])
        it["tags"] = [t for t in it.get("tags", []) if not str(t).startswith("level_")] + ["level_%d" % lv]
        code_str = str(art.get("code", ""))
        # 手册 0-？ / 1-？ 条目在 code 保留官方问号口径，但纯 code 匹配设定集
        for prefix, (eff, curse, abn) in CANON_TEXT.items():
            if code_str.startswith(prefix[:3]) and prefix.split(" ")[0] == code_str[:len(prefix.split(" ")[0])]:
                pass
        # 精确匹配（code 前缀形如 "0-05"）
        ckey = code_str[:4] if len(code_str) >= 4 else code_str
        for k, (eff, curse, abn) in CANON_TEXT.items():
            kk = k[:4]
            if kk in ("1-？ ", "1-？"):
                pass
            if ckey == kk and "？" not in k:
                art["effect"], art["curse"] = eff, curse
                art["ability_name"] = abn
        # 用编号外的关键词匹配带 “？” 的官方手册条目
        nm = str(it["name"])
        kw_rules = [
            ("曦银之剑", "1-？ 曦银"), ("黄昏面具", "1-？ 黄昏"), ("生命手杖", "1-？ 生命"),
            ("无暗十字", "1-？ 无暗"), ("海神权杖", "1-？ 海神"), ("无瞳的将军", "1-？ 无瞳"),
            ("光与影的协奏曲", "1-？ 光与影"),
        ]
        for word, kk in kw_rules:
            if word in nm and kk in CANON_TEXT:
                eff, curse, abn = CANON_TEXT[kk]
                art["effect"], art["curse"], art["ability_name"] = eff, curse, abn
        if code_str.startswith("2-030"):
            art["effect"], art["curse"], art["ability_name"] = CANON_TEXT["2-030"]
        elif code_str.startswith("2-037"):
            art["effect"], art["curse"], art["ability_name"] = CANON_TEXT["2-037"]
        elif code_str.startswith("2-078"):
            art["effect"], art["curse"], art["ability_name"] = CANON_TEXT["2-078"]
        elif code_str.startswith("2-105"):
            art["effect"], art["curse"], art["ability_name"] = CANON_TEXT["2-105"]
        elif code_str.startswith("2-217"):
            art["effect"], art["curse"], art["ability_name"] = CANON_TEXT["2-217"]
        elif code_str.startswith("3-0217") or "通灵者的镜子" in nm:
            art["effect"], art["curse"], art["ability_name"] = CANON_TEXT["3-0217"]
        elif code_str.startswith("3-0611") or "安静发丝" in nm:
            art["effect"], art["curse"], art["ability_name"] = CANON_TEXT["3-0611"]
        elif code_str.startswith("3-0625") or "厄运布偶" in nm:
            art["effect"], art["curse"], art["ability_name"] = CANON_TEXT["3-0625"]
        elif code_str.startswith("3-0782") or "变异的太阳圣徽" in nm:
            art["effect"], art["curse"], art["ability_name"] = CANON_TEXT["3-0782"]

        if it["id"] == "artifact_1_mirror":
            it["name"] = "魔镜阿罗德斯（2-111）"
            art["code"] = "2-111（后享1级待遇）"
            art["source"] = "蒸汽与机械之神教会 → 克莱恩"
            art["effect"] = "对等问答：从灵界获取启示回答持有者问题（须有旁人旁观）；战斗中映照敌人弱点并揭示其来历。"
            art["curse"] = "根据对等原则它也要问你一个问题（常极隐私或恶作剧）；撒谎或答不出将受惩罚或接受它的奇怪任务。"
            # 给阿罗德斯也补 ability 结构（UI 展示范围/参数；执行走 mirror 专属问答分支）
            art["ability"] = {"kind": "divination", "element": "arcane", "radius": 10.0, "range": 14.0,
                              "power": 2.5, "duration": 20.0, "icon": "ab_eye",
                              "name": "魔镜真知问答", "id": "art_arodes_mirror", "type": "active"}

        ab = art.get("ability", {})
        if isinstance(ab, dict) and ab:
            ability_defaults(ab, lv)
            ab["cooldown"] = float(art.get("cooldown", 60.0))
            art["ability"] = ab
            if not art.get("ability_name"):
                # 取名称短核心
                clean = nm.split(" ", 1)[1] if " " in nm and nm[0].isdigit() else nm
                art["ability_name"] = clean
        elif art.get("active") == "wish":
            art["ability_name"] = art.get("ability_name", "灯神扭曲愿望")
        # 保证 ability 图标文件存在
        ab2 = art.get("ability", {})
        if isinstance(ab2, dict) and ab2:
            ic = str(ab2.get("icon", ""))
            if not os.path.exists(os.path.join(ROOT, "assets", "art", "icons", "abilities", ic + ".png")):
                el = str(ab2.get("element", ""))
                ab2["icon"] = icon_el.get(el, "ab_star")
        # 给两件特殊物也补 cost 字段供统一展示
        art["spirit_cost"] = int(48 if lv == 0 else (34 if lv == 1 else (22 if lv == 2 else 14)))
        sealed_list.append(it)

    # 非编号 relic equipment 也统一 spirit_cost 与 icon
    for iid in NON_SEALED_FIX:
        it = by_id.get(iid)
        if it:
            it["icon"] = "relic_" + str(it["id"])
            ab_ns = it["artifact"].get("ability", {})
            if isinstance(ab_ns, dict) and ab_ns:
                ability_defaults(ab_ns, -1)
                ab_ns["cooldown"] = float(it["artifact"].get("cooldown", 45.0))
                it["artifact"]["spirit_cost"] = int(ab_ns.get("cost", 18))
            else:
                it["artifact"]["spirit_cost"] = 18

    for iid in ["wpn_biotoxin", "wnd_night_emblem"]:
        ab_new = by_id[iid]["artifact"]["ability"]
        ability_defaults(ab_new, -1)
        ab_new["cooldown"] = float(by_id[iid]["artifact"].get("cooldown", 45.0))
        ab_new["cost"] = 20.0
        by_id[iid]["artifact"]["spirit_cost"] = 20

    for base_ing in ["mat_fish_001", "mat_flour_001", "food_tea"]:
        if base_ing in by_id:
            tags_b = by_id[base_ing].get("tags", [])
            if "ingredient" not in tags_b:
                tags_b.append("ingredient")
                by_id[base_ing]["tags"] = tags_b

    json.dump(items, open(ITEMS_PATH, "w", encoding="utf-8"), ensure_ascii=False, indent=1)

    from collections import Counter
    lv_cnt = Counter(int(it["artifact"]["level"]) for it in sealed_list)
    cat_art = sum(1 for it in items if it.get("category") == "artifact")
    print("sealed total:", len(sealed_list), "by level:", dict(sorted(lv_cnt.items())), "category==artifact count:", cat_art)
    print("items total:", len(items))


if __name__ == "__main__":
    main()
