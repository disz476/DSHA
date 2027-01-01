#!/usr/bin/env python3
"""v1.0 数据扩充：枪械/弹药、纸娃娃装备、封印物、教会，以及给 660 个技能补图标键。

幂等：重复运行只更新同名条目，不会重复插入。
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "data"


def load_items():
    raw = json.loads((DATA / "items/items.json").read_text())
    return raw["items"] if isinstance(raw, dict) else raw


def save_items(items):
    (DATA / "items/items.json").write_text(json.dumps(items, ensure_ascii=False, indent=2))


def upsert(items, entry):
    for i, x in enumerate(items):
        if x["id"] == entry["id"]:
            items[i] = {**x, **entry}
            return
    items.append(entry)


def gear(iid, name, slot, stats, desc, rarity=2, price=80, damage_type="physical",
         weapon_class="", ammo="", power=1.0, tags=None):
    d = {
        "id": iid, "name": name, "category": "equipment", "category_label": "装备",
        "desc": desc, "rarity": rarity, "price": price, "max_stack": 1,
        "tags": tags or [], "slot": slot, "stats": stats, "damage_type": damage_type,
    }
    if weapon_class:
        d["weapon_class"] = weapon_class
        d["power"] = power
        if ammo:
            d["ammo_type"] = ammo
    return d


def ammo(iid, name, kind, element, desc, price=6, rarity=1):
    return {
        "id": iid, "name": name, "category": "ammo", "category_label": "弹药",
        "desc": desc, "rarity": rarity, "price": price, "max_stack": 60,
        "tags": ["ammo", kind], "ammo_kind": kind, "element": element,
    }


GEAR = [
    gear("gear_rifle_lee", "李恩菲尔德步枪", "weapon", {"atk": 30},
         "军情九处流出的栓动步枪，配净化弹时是值夜者的主力武器。", 3, 320,
         "physical", "gun", "ammo_normal", 1.35),
    gear("gear_shotgun_double", "双管猎枪", "weapon", {"atk": 38},
         "近距离威力惊人，但装填慢。猎魔人偏爱它。", 3, 280,
         "physical", "gun", "ammo_normal", 1.6),
    gear("gear_cane_sword", "手杖剑", "weapon", {"atk": 18},
         "绅士的手杖，抽出内刃便是细剑。", 2, 120, "physical", "melee", "", 1.1),
    gear("gear_silver_rapier", "银纹细剑", "weapon", {"atk": 32},
         "剑身镀银并刻有太阳纹，对怨魂与死尸格外有效。", 3, 420, "silver", "melee", "", 1.15),
    gear("gear_hunter_axe", "猎魔战斧", "weapon", {"atk": 34},
         "厚背战斧，斧刃涂着圣油。", 3, 300, "holy", "melee", "", 1.25),
    gear("gear_warhammer", "铸铁战锤", "weapon", {"atk": 40},
         "沉重、缓慢，但能把食尸鬼的颅骨一次砸碎。", 3, 260, "physical", "melee", "", 1.3),
    gear("gear_boots", "防水皮靴", "feet", {"def": 3}, "走过积水与血污都不会渗进来。", 2, 60),
    gear("gear_gloves", "小羊皮手套", "hands", {"def": 2, "atk": 2}, "握枪更稳。", 2, 45),
    gear("gear_cloak", "灰呢斗篷", "cloak", {"def": 5}, "在雾里很难被看清。", 2, 90),
    gear("gear_chest", "防刺内衬", "armor", {"def": 12}, "缝在衬衫里的钢丝内衬。", 2, 160),
    gear("gear_ring_focus", "灵性集中戒", "accessory", {"spirit": 15}, "帮助集中灵性的银戒。", 3, 210),
    gear("gear_watch", "银怀表", "accessory", {"spirit": 8, "def": 2}, "表盖内侧刻着一段祷文。", 2, 130),
    gear("gear_lantern", "防风马灯", "accessory", {"def": 1}, "夜里出门的必需品，也能照出一些不该存在的东西。", 1, 40),
    gear("gear_spectacles", "单片眼镜", "accessory", {"spirit": 6}, "镜片上有极细的符文。", 2, 70),
    gear("gear_satchel", "皮革挎包", "accessory", {"def": 2}, "装着弹药、绷带和几张塔罗牌。", 1, 35),
]

AMMO = [
    ammo("ammo_normal", "普通子弹", "normal", "physical",
         "黄铜弹壳的普通子弹。对幽魂与死尸几乎无效——它们没有可以被击穿的肉体。", 4),
    ammo("ammo_silver", "银弹", "silver", "silver",
         "整颗弹头由银铸成，刻有太阳纹。对不死生物与邪祟有额外伤害。", 18, 2),
    ammo("ammo_holy", "净化弹", "holy", "holy",
         "弹头浸过圣水与盐，击发时迸出白光。专门用来驱散怨魂与亡灵。", 24, 3),
    ammo("ammo_hunter", "猎魔弹", "hunter", "hunter",
         "刻着猎魔符文的暗红弹头，对一切非人存在都有效。", 30, 3),
]

ARTIFACTS = [
    ("artifact_0_02", "0-02 特伦索斯特黄铜书", 0,
     "一册永远翻不到最后一页的黄铜书。读它的人会看见自己尚未做出的选择。",
     "阅读时揭示当前区域全部标记，并在 30 秒内提升 20% 灵性上限。", "truth", 60,
     {"spirit": 40}, "每次使用损失 12 点理智；长时间阅读会听见书页里有人替你作答。"),
    ("artifact_0_05", "0-05 许愿神灯", 0,
     "擦亮灯身，会有一个声音问你想要什么。它从不提醒你代价。",
     "许愿：随机获得强力增益，或触发同等强度的灾祸。", "wish", 90,
     {"spirit": 30}, "每次许愿增加 10 点疯狂；连续许愿三次会直接失控。"),
    ("artifact_0_08", "0-08 阿勒苏霍德之笔", 0,
     "羽毛笔自己会动。它写下的句子，会在现实里慢慢变成事实。",
     "改写命运：10 秒内暴击率提升至 100%，攻击附带真实伤害。", "rewrite", 120,
     {"atk": 15}, "每次使用损失 15 点理智，并累积 8 点疯狂。"),
    ("artifact_0_32", "0-32 永不落幕的剧场", 0,
     "一座只在雾夜出现的剧院。观众席上坐满了没有脸的人。",
     "开幕：以自身为中心 8 格内所有敌人陷入「观剧」状态，无法行动 4 秒。", "theatre", 150,
     {"spirit": 50}, "使用后 60 秒内每秒损失 0.5 点理智。"),
    ("artifact_0_62", "0-62 星之杖", 0,
     "杖头嵌着一颗微型星辰。举起它时，夜空会短暂地倾斜。",
     "星陨：在目标区域召唤星辉轰炸，造成大范围神圣伤害。", "starfall", 140,
     {"atk": 30, "spirit": 30}, "每次使用承受 20 点真实伤害，星辉同样灼烧持有者。"),
    ("artifact_1_42", "1-42 疯狂的盔甲", 1,
     "一套会自动穿戴主人的板甲。内衬上全是抓痕。",
     "被动：防御 +30。主动：10 秒内嘲讽周围敌人并免疫控制。", "mad_armor", 90,
     {"def": 30}, "装备期间每秒累积 0.05 点疯狂，脱下后缓慢消退。"),
    ("artifact_1_63", "1-63 无暗十字", 1,
     "一枚不会投下阴影的银十字。握住它时，耳边的低语会安静下来。",
     "净化：驱散自身所有诅咒与恐惧，并对周围亡灵造成神圣伤害。", "purge", 60,
     {"def": 8, "spirit": 10}, "每次使用损失 5 点理智；对光明过于自信的人容易被它灼伤。"),
    ("artifact_1_80", "1-80 生命手杖", 1,
     "一截看似枯死的树枝，触碰时能听见极轻的心跳。",
     "复苏：恢复 35% 最大生命，并在 10 秒内持续回复。", "revive", 90,
     {"hp": 20}, "治疗来自别的生命，使用后短暂降低 10% 最大生命。"),
    ("artifact_1_90", "1-90 苍白的死亡", 1,
     "一柄没有重量的苍白长刀。被它划过的伤口不会流血，只会变冷。",
     "死亡斩：造成高额死亡伤害，对亡灵无效。", "pale_death", 80,
     {"atk": 24}, "每次挥砍损失 8 点生命上限，直到休息。"),
    ("artifact_1_77", "1-77 海神权杖", 1,
     "深蓝的三叉杖，握柄上缠着湿漉漉的海藻。",
     "雷霆之海：召唤连锁闪电，最多命中 4 个目标。", "sea_lightning", 100,
     {"spirit": 25}, "使用后陷入 3 秒潮湿与迟缓。"),
    ("artifact_1_58", "1-58 黄昏面具", 1,
     "戴上它，别人会看见他们最想见的那张脸。",
     "伪装：10 秒内敌人不会主动攻击你，逃离战斗时必成功。", "disguise", 75,
     {"spirit": 12}, "摘下面具时，你会短暂忘记自己原本的脸，损失 6 点理智。"),
    ("artifact_1_66", "1-66 堕落长笛", 1,
     "骨制的长笛，吹响时没有声音，但所有人的心跳会跟着节拍。",
     "蛊惑：使周围敌人陷入混乱，互相攻击 6 秒。", "flute", 110,
     {"spirit": 18}, "每次吹奏累积 6 点疯狂；对心智坚定者效果减半。"),
    ("artifact_2_030", "2-030 永不枯竭的毒药", 2,
     "一只永远倒不空的玻璃瓶，瓶底沉着一层墨绿色的东西。",
     "涂毒：为武器附加 60 秒剧毒，命中附加持续伤害。", "poison", 45,
     {"atk": 6}, "每次使用有 15% 概率让自己中毒。"),
    ("artifact_2_037", "2-037 永恒之梦", 2,
     "一枚永远不会融化的雪花。盯着它看，会想起一个不属于自己的童年。",
     "入梦：使目标陷入沉睡 5 秒，受到伤害则醒来。", "dream", 70,
     {"spirit": 20}, "使用后自身也会恍惚 2 秒。"),
    ("artifact_2_049", "2-049 安提哥努斯木偶", 2,
     "一个关节会自己转动的木偶。它总在你看它的时候停下。",
     "操偶：召唤一个木偶替身为你作战 30 秒。", "puppet", 90,
     {"spirit": 15}, "木偶被摧毁时，你会受到等同于它剩余生命的伤害。"),
    ("artifact_2_078", "2-078 死亡之门", 2,
     "一扇只有巴掌大的黑铁门。把耳朵贴上去，能听见另一边有人在敲门。",
     "开门：在目标位置开启死亡之门，持续吸取范围内生命。", "death_gate", 100,
     {"spirit": 20}, "每使用一次，最大生命永久 -2（可通过仪式恢复）。"),
    ("artifact_2_105", "2-105 血管小偷", 2,
     "一小截干燥的血管，像活物一样缠在手腕上。",
     "窃血：偷取目标 20% 当前生命，并短暂提升自身攻击。", "steal_blood", 60,
     {"atk": 10}, "每次使用增加 3 点疯狂；对亡灵与构造体无效。"),
    ("artifact_2_111", "2-111 阿罗德斯", 2,
     "一面会说话的金边镜子。它知道很多事，也很乐意告诉你——只要你付出它想要的。",
     "全知问答：揭示一名敌人的弱点与当前区域的一处秘密。", "mirror", 50,
     {"spirit": 18}, "每次提问损失 8 点理智；它偶尔会反问。"),
]

CHURCHES = [
    {
        "id": "church_night_tingen", "name": "廷根圣赛琳娜教堂", "deity": "黑夜女神",
        "pathway": "pathway_darkness", "city": "廷根", "map_id": "tingen",
        "address": "廷根市北区，圣赛琳娜教堂",
        "dogma": ["隐秘归于黑夜", "安眠者不应被打扰", "值夜者守护生者与死者的边界"],
        "departments": [
            {"id": "nighthawk", "name": "值夜者", "desc": "处理超凡事件、猎杀失控者与邪祟。红手套是其中的精锐。", "ranks": ["队员", "小队长", "执事", "高级执事"]},
            {"id": "clergy", "name": "神职人员", "desc": "主持弥撒、安魂与告解，安抚信徒。", "ranks": ["助祭", "司祭", "主教"]},
            {"id": "archive", "name": "档案室", "desc": "保存封印物清单、案件卷宗与途径资料。", "ranks": ["抄录员", "档案员", "守档人"]},
            {"id": "charity", "name": "济贫会", "desc": "救济贫民、收容孤儿，也替教会收集情报。", "ranks": ["义工", "干事", "理事"]},
        ],
        "commissions": [
            {"name": "墓园的脚步声", "desc": "北区墓园连续三夜有人听见掘土声。去看看。", "type": "kill", "target": "undead", "count": 3, "money": 90, "rep": 8},
            {"name": "失踪的巡夜人", "desc": "一名巡夜人在码头附近失踪，只找回一盏熄灭的灯。", "type": "collect_tag", "target": "mystic", "count": 2, "money": 70, "rep": 6},
            {"name": "不眠的钟楼", "desc": "钟楼在午夜自行敲响十三下。教会需要一份现场记录。", "type": "interact", "target": "tingen_manor", "count": 1, "money": 60, "rep": 5},
        ],
    },
    {
        "id": "church_storm_backlund", "name": "贝克兰德风暴之主教座堂", "deity": "风暴之主",
        "pathway": "pathway_sailor", "city": "贝克兰德", "map_id": "backlund_bridge",
        "address": "贝克兰德桥区，风暴之主教座堂",
        "dogma": ["风暴涤荡一切污秽", "以雷霆裁决背叛", "海上的人不分贵贱，都要敬畏风暴"],
        "departments": [
            {"id": "punisher", "name": "代罚者", "desc": "风暴教会的武装力量，负责追捕渎神者与海上邪祟。", "ranks": ["代罚者", "队长", "执事", "枢机"]},
            {"id": "navy", "name": "海军事务处", "desc": "与海军联络，处理港口与航路中的超凡事件。", "ranks": ["联络员", "参事", "大臣"]},
            {"id": "inquisition", "name": "异端审判庭", "desc": "审查教义与信徒，内部清洗从不手软。", "ranks": ["审判官", "大审判官"]},
        ],
        "commissions": [
            {"name": "码头上的黑影", "desc": "桥区码头连续有搬运工失踪，水面上漂着不属于人的鳞片。", "type": "kill", "target": "cultist", "count": 2, "money": 120, "rep": 10},
            {"name": "被亵渎的圣像", "desc": "一座风暴圣像被人涂上了逆行的符文。找出是谁干的。", "type": "interact", "target": "backlund_bridge_church", "count": 1, "money": 80, "rep": 7},
        ],
    },
    {
        "id": "church_steam_backlund", "name": "贝克兰德机械之心", "deity": "蒸汽与机械之神",
        "pathway": "pathway_paragon", "city": "贝克兰德", "map_id": "backlund_east",
        "address": "贝克兰德东区，蒸汽教会修道院",
        "dogma": ["知识应当被记录", "机械是神的手足", "进步不可阻挡，但必须被约束"],
        "departments": [
            {"id": "machine_heart", "name": "机械之心", "desc": "处理失控的机械造物与蒸汽动力相关的超凡事故。", "ranks": ["学徒", "技师", "执事", "主教"]},
            {"id": "research", "name": "研究部", "desc": "研究封印物与新型蒸汽装置，偶尔制造新的麻烦。", "ranks": ["研究员", "高级研究员", "首席"]},
            {"id": "inspector", "name": "工厂巡查司", "desc": "巡查工厂安全，也替教会盯着工人运动。", "ranks": ["巡查员", "巡查长"]},
        ],
        "commissions": [
            {"name": "失控的锅炉", "desc": "东区一家工厂的锅炉在无人操作时自行运转，已经烧死了三个人。", "type": "kill", "target": "construct", "count": 2, "money": 110, "rep": 9},
            {"name": "失踪的图纸", "desc": "一份涉及封印物的设计图从档案室消失。", "type": "collect_tag", "target": "document", "count": 1, "money": 90, "rep": 6},
        ],
    },
    {
        "id": "church_storm_bayam", "name": "拜亚姆风暴教堂", "deity": "风暴之主",
        "pathway": "pathway_sailor", "city": "拜亚姆", "map_id": "bayam_port",
        "address": "拜亚姆港，海员公墓旁",
        "dogma": ["海上没有无辜者", "风暴面前人人平等", "死者应当归海"],
        "departments": [
            {"id": "punisher", "name": "代罚者", "desc": "港口的武装执法者，兼任海上猎手。", "ranks": ["代罚者", "队长", "执事"]},
            {"id": "harbor", "name": "港口祭司", "desc": "为出海者祈福，也为归来者收尸。", "ranks": ["祭司", "大祭司"]},
        ],
        "commissions": [
            {"name": "海上的呼唤", "desc": "夜里有人在海边听见死去的亲人在叫自己的名字。", "type": "kill", "target": "spirit", "count": 2, "money": 100, "rep": 8},
            {"name": "走私的圣物", "desc": "一箱来路不明的圣物正在黑市流通。", "type": "collect_tag", "target": "relic", "count": 1, "money": 130, "rep": 7},
        ],
    },
]


ABILITY_NAME_RULES = [
    ("占卜", "ab_eye"), ("预言", "ab_eye"), ("窥视", "ab_eye"), ("灵视", "ab_eye"),
    ("塔罗", "ab_tarot"), ("书", "ab_book"), ("知识", "ab_book"), ("阅读", "ab_book"),
    ("仪式", "ab_candle"), ("祭", "ab_candle"), ("镜", "ab_mirror"), ("反射", "ab_mirror"),
    ("命运", "ab_wheel"), ("概率", "ab_wheel"), ("幸运", "ab_wheel"), ("赌博", "ab_dice"),
    ("时间", "ab_clock"), ("加速", "ab_clock"), ("迟缓", "ab_clock"),
    ("传送", "ab_portal"), ("门", "ab_portal"), ("空间", "ab_rift"), ("灵界", "ab_rift"),
    ("封印", "ab_seal"), ("禁", "ab_seal"), ("写作", "ab_quill"), ("笔", "ab_quill"),
    ("伪装", "ab_mask"), ("面容", "ab_mask"), ("变身", "ab_mask"), ("无面", "ab_mask"),
    ("偷", "ab_key"), ("钥匙", "ab_key"), ("开门", "ab_key"),
    ("钟", "ab_bell"), ("铃", "ab_bell"), ("契约", "ab_chains"), ("锁链", "ab_chains"),
    ("束缚", "ab_chains"), ("星", "ab_star"), ("火", "ab_fire"), ("炎", "ab_fire"),
    ("雷", "ab_lightning"), ("电", "ab_lightning"), ("冰", "ab_ice"), ("霜", "ab_ice"),
    ("风", "ab_wind"), ("影", "ab_shadow"), ("黑暗", "ab_shadow"), ("光", "ab_holy"),
    ("神圣", "ab_holy"), ("净化", "ab_holy"), ("毒", "ab_poison"), ("骨", "ab_bone"),
    ("死", "ab_bone"), ("血", "ab_blood"), ("精神", "ab_mind"), ("心灵", "ab_mind"),
    ("梦", "ab_dream"), ("诅咒", "ab_curse"), ("护盾", "ab_shield"), ("防御", "ab_shield"),
    ("治疗", "ab_heal"), ("治愈", "ab_heal"), ("傀儡", "ab_puppet"), ("人偶", "ab_puppet"),
]

KIND_ICON = {
    "damage": "ab_fire", "control": "ab_chains", "buff": "ab_shield", "debuff": "ab_curse",
    "heal": "ab_heal", "summon": "ab_puppet", "teleport": "ab_portal", "stealth": "ab_shadow",
    "divination": "ab_eye", "curse": "ab_curse", "fate": "ab_wheel", "luck": "ab_wheel",
    "time": "ab_clock", "space": "ab_rift", "mind": "ab_mind", "dream": "ab_dream",
    "blood": "ab_blood", "death": "ab_bone", "holy": "ab_holy", "fire": "ab_fire",
    "lightning": "ab_lightning", "ice": "ab_ice", "poison": "ab_poison",
    "seal": "ab_seal", "disguise": "ab_mask", "steal": "ab_key", "ritual": "ab_candle",
    "knowledge": "ab_book", "prophecy": "ab_tarot", "transform": "ab_mask",
    "aura": "ab_star", "shield": "ab_shield", "drain": "ab_blood", "gravity": "ab_rift",
    "weather": "ab_lightning", "nature": "ab_wind", "craft": "ab_book", "order": "ab_seal",
}


def icon_for_ability(a):
    name = a.get("name", "")
    for kw, icon in ABILITY_NAME_RULES:
        if kw in name:
            return icon
    kind = a.get("kind", "")
    if kind in KIND_ICON:
        return KIND_ICON[kind]
    el = a.get("element", "")
    return KIND_ICON.get(el, "ab_star")


def main():
    items = load_items()
    for g in GEAR + AMMO:
        upsert(items, g)
    for aid, name, level, desc, effect, active, cd, stats, curse in ARTIFACTS:
        upsert(items, {
            "id": aid, "name": name, "category": "artifact", "category_label": "封印物",
            "desc": desc, "rarity": 5, "price": 0, "max_stack": 1,
            "tags": ["sealed_artifact", "level_%d" % level], "slot": "relic",
            "stats": stats,
            "artifact": {"code": name.split(" ")[0], "level": level, "effect": effect,
                          "active": active, "cooldown": cd, "curse": curse},
        })
    save_items(items)

    # 技能图标键
    count = 0
    for path in sorted((DATA / "pathways").glob("*.json")):
        d = json.loads(path.read_text())
        for seq in d.get("sequences", []):
            for a in seq.get("abilities", []):
                a["icon"] = icon_for_ability(a)
                count += 1
        path.write_text(json.dumps(d, ensure_ascii=False, indent=2))

    (DATA / "world/churches.json").write_text(json.dumps(CHURCHES, ensure_ascii=False, indent=2))
    print("items", len(items), "abilities", count, "churches", len(CHURCHES))


if __name__ == "__main__":
    main()
