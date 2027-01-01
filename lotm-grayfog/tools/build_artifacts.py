#!/usr/bin/env python3
# 【注意】本脚本为早期初版生成器，直接单独重跑会覆盖后续校准结果。
# 若确需重跑，之后必须依次执行：python3 tools/update_canon_relics_and_daily.py 和 python3 tools/gen_relic_daily_icons.py。
# -*- coding: utf-8 -*-
"""按《诡秘之主》原著重建封印物图鉴：每件都有独立的主动能力（kind/元素/范围/射程/威力）、
正面效果、负面代价与专属代价键。旧的自造条目与重复条目会被清除。"""
import json, collections

A = []  # 封印物条目

def art(id_, code, name, level, source, desc, effect, curse, ability=None, cooldown=60,
        cost=None, stats=None, price=None, special_active=None, tags_extra=None):
    rarity = {0: 5, 1: 4, 2: 3, 3: 2}.get(level, 4)
    if price is None:
        price = {0: 0, 1: 9000, 2: 3000, 3: 800}.get(level, 6000)
    d = {
        "id": id_, "name": name, "category": "artifact", "category_label": "封印物",
        "desc": desc, "rarity": rarity, "price": price, "max_stack": 1,
        "tags": ["sealed_artifact", "level_%d" % level] + (tags_extra or []),
        "slot": "relic",
        "stats": stats or {},
        "artifact": {
            "code": code, "level": level, "source": source,
            "effect": effect, "curse": curse, "cooldown": cooldown,
            "active": special_active or (ability or {}).get("key", id_),
            "cost": cost or {},
        },
    }
    if ability:
        ab = dict(ability)
        ab.setdefault("name", name)
        ab["id"] = "art_" + id_
        ab["type"] = "active"
        d["artifact"]["ability"] = ab
    A.append(d)

# ------------------------------------------------------------------ 0 级
art("artifact_0_01", "0-01", "0-01 神陨之旗（萨林格尔血旗）", 0, "死神教会 / 拜朗帝国",
    "一面浸透干涸神血的残破旗帜，旗面无风自动。",
    "展开血旗，范围内死者为你而战，自身攻击附带吸血；亡灵与不死生物会向你臣服。",
    "旗帜会不断抽取持有者的鲜血，持有越久越渴望血祭；展开期间每秒失去生命。",
    {"kind": "aura", "element": "death", "radius": 8.0, "duration": 20.0, "icon": "ab_bone",
     "params": {"mods": [{"stat": "atk", "mode": "pct", "value": 0.35}],
                "drain": 0.25, "effect": "undead_empire"}},
    cooldown=120, cost={"sanity": 18, "madness": 12, "hp_ratio": 0.15, "special": "bleed"},
    stats={"hp": 60, "atk": 8})

art("artifact_0_02", "0-02", "0-02 特伦索斯特黄铜书", 0, "战神教会 → 源堡",
    "由薄薄黄铜组成的书册，水银色的文字不断交替浮现。",
    "改写规则：在范围内立下律令，敌人不得移动与攻击；同时揭示区域内全部标记。",
    "每次改写都会磨损持有者的理智；书会逐渐为周围制定有偏向的律法。",
    {"kind": "control", "element": "order", "radius": 10.0, "duration": 6.0, "icon": "ab_book",
     "params": {"effect": "stun"}},
    cooldown=90, cost={"sanity": 20, "madness": 8, "special": "reveal_all"},
    stats={"spirit": 40}, special_active="truth")

art("artifact_0_05", "0-05", "0-05 许愿神灯", 0, "罗塞尔 → 贝尔纳黛",
    "金色壶口伸出灯芯的缩小水壶，灯神被封印其中。",
    "摩擦灯盏，向灯神许愿：实现持有者的愿望（十个愿望之内）。",
    "愿望要么以扭曲的形式完成，要么附带难以预知的可怕后果；绝不能许第三个愿望。",
    None, cooldown=180, cost={"sanity": 10, "madness": 15, "special": "wish"},
    stats={"luck": 10}, special_active="wish")

art("artifact_0_08", "0-08", "0-08 阿勒苏霍德之笔", 0, "黑夜教会 → 亚当",
    "一支不需要墨水的羽毛笔，书写的故事都会变成现实。",
    "改写命运：十秒内你的攻击必定命中弱点、必定暴击，致命伤被改写为轻伤。",
    "你知道它，它就知道你；每一任主人都死于奇怪的原因。使用后会被写进某个故事。",
    {"kind": "buff", "element": "fate", "radius": 0.0, "duration": 10.0, "icon": "ab_quill",
     "params": {"mods": [{"stat": "crit", "mode": "flat", "value": 1.0},
                          {"stat": "def", "mode": "pct", "value": 0.6}]}},
    cooldown=120, cost={"sanity": 25, "madness": 15, "special": "story"},
    stats={"int": 12}, special_active="rewrite")

art("artifact_0_13", "0-13", "0-13 最后的盛宴", 0, "永恒烈阳教会",
    "源自远古太阳神的奇迹造物，桌案上永远摆着不散的筵席。",
    "摆开盛宴：范围内所有友方生命与灵性回满，并可让刚倒下的人重新站起。",
    "每次设宴都会抽空持有者的灵性；吃得越多，越难分辨自己是谁。",
    {"kind": "heal", "element": "holy", "radius": 6.0, "power": 3.0, "icon": "ab_holy",
     "params": {"revive": True}},
    cooldown=180, cost={"sanity": 15, "hp_ratio": 0.0, "special": "spirit_drain"},
    stats={"spirit": 50})

art("artifact_0_17", "0-17", "0-17 隐秘之天使", 0, "黑夜教会",
    "一位失去灵智的黑发女子，眼眸幽暗深邃，凡靠近她的人和物都会彻底消失。",
    "隐秘降临：范围内的敌人被黑夜吞没、抹去存在，自身进入不可见的隐秘状态。",
    "影响范围会无规律地扩大和收缩；使用者自己有概率被一并隐秘，短暂失去行动能力。",
    {"kind": "damage", "element": "shadow", "power": 3.4, "radius": 7.0, "range": 0.0,
     "icon": "ab_shadow", "params": {"stealth_self": 8.0}},
    cooldown=150, cost={"sanity": 22, "madness": 12, "special": "vanish"},
    stats={"will": 12})

art("artifact_0_32", "0-32", "0-32 永不落幕的剧场", 0, "风暴之主教会",
    "四皇之战的产物，幕布永不落下，观众席上坐满没有面孔的人。",
    "强制入戏：范围内所有敌人被拉上舞台，僵立不动，任你处置。",
    "演出会消耗大量理智；散场后你会有段时间分不清戏与现实。",
    {"kind": "control", "element": "mind", "radius": 8.0, "duration": 5.0, "icon": "ab_mask",
     "params": {"effect": "stun"}},
    cooldown=120, cost={"sanity": 25, "madness": 10, "special": "blind"},
    stats={"will": 8})

art("artifact_0_36", "0-36", "0-36 荆棘冠冕", 0, "奥古斯都家族",
    "荆棘编织成的冠冕，纯净的光芒不断向内汇聚成海洋。",
    "无暗之枪：掷出炽白光枪，封锁空间让目标无法逃离，并对死灵与邪异造成毁灭打击。",
    "光芒会灼伤持有者的血肉；戴上它就再也无法在黑暗中安睡。",
    {"kind": "damage", "element": "holy", "power": 4.2, "radius": 2.4, "range": 9.0,
     "icon": "ab_holy", "params": {"effect": "root", "duration": 3.0}},
    cooldown=100, cost={"sanity": 18, "hp_ratio": 0.12},
    stats={"atk": 10})

art("artifact_0_61", "0-61", "0-61 旧日之盒", 0, "亚伯拉罕家族",
    "银黑的三层首饰盒，第三层里封着来自星空的污染。",
    "第一层：将范围内的场景玩具化并对换位置，敌人僵立如上了发条的玩具。",
    "持有者会随机性地消失、暴毙或异变；使用时可能被抛到难以预料的地方。",
    {"kind": "control", "element": "spatial", "radius": 9.0, "duration": 8.0, "icon": "ab_rift",
     "params": {"effect": "stun"}},
    cooldown=150, cost={"sanity": 24, "madness": 18, "special": "teleport_random"},
    stats={"agi": 8})

art("artifact_0_62", "0-62", "0-62 星之杖", 0, "亚伯拉罕家族 → 克莱恩",
    "一根镶嵌宝石的黑色手杖，能再现脑海中的一切。",
    "再现：复制你最近面对的敌人的非凡能力并立刻释放一次；也可直接抵达你去过的地方。",
    "持握时脑袋必须放空，否则会激发效果；再现高层次能力与原版有明显差距。",
    {"kind": "steal", "element": "arcane", "radius": 3.0, "range": 8.0, "icon": "ab_star",
     "params": {"copy": True, "release": True}},
    cooldown=110, cost={"sanity": 28, "madness": 12},
    stats={"int": 10, "spirit": 30})

art("artifact_0_painting", "0-？", "神之画卷", 0, "亚伯拉罕家族",
    "套在黄铜框架内的油画，画上的内容不定时变化，曾有神灵从里面走出来。",
    "场景降临：让画中的地点覆盖现实区域，并让画中人物对敌人各发动一次攻击。",
    "当画卷呈现幽暗地底或深邃星空时极其危险；无人注视时，画里的人物会走出来。",
    {"kind": "terrain", "element": "spatial", "radius": 7.0, "duration": 12.0, "icon": "ab_portal",
     "params": {"effect": "scenery", "summon": "painting_figure", "count": 2}},
    cooldown=150, cost={"sanity": 22, "madness": 14, "special": "hostile_summon"},
    stats={"int": 8})

art("artifact_0_dice", "0-？", "概率之骰", 0, "生命学派",
    "一枚有活着特性的骰子，掌控着每件事情的概率。",
    "掷骰：1-3 点把对目标不利的概率放大到极限，4-6 点则相反——你将获得好运。",
    "它让持有者在倒霉与幸运之间来回，稍不留神就会因意外死去；好运之后必接厄运。",
    {"kind": "luck", "element": "fate", "radius": 6.0, "duration": 15.0, "icon": "ab_dice",
     "params": {"amount": 0.6}},
    cooldown=90, cost={"sanity": 12, "madness": 10, "special": "misfortune"},
    stats={"luck": 20})

art("artifact_0_glory", "0-？", "荣耀之证", 0, "巨人王 → 白银城",
    "巨人王奥尔米尔佩戴过的冠冕，纯净浓厚的光芒从虚空里冒出。",
    "荣耀牢笼：神圣光芒化成分割内外的牢笼，提供极强的防御并反弹伤害。",
    "牢笼同样困住你自己；戴上冠冕后你将无法移动，只能站着承受。",
    {"kind": "shield", "element": "holy", "radius": 5.0, "duration": 12.0, "icon": "ab_holy",
     "params": {"value": 0.8, "reflect": 0.5}},
    cooldown=120, cost={"sanity": 14, "special": "root_self"},
    stats={"def": 20})

art("artifact_0_earth", "0-？", "大地的恩赐", 0, "白银城",
    "巨人王后欧弥贝拉死后遗骸形成，让荒芜之地长出黑面草。",
    "黑面草疯长：范围内友方生命回满，饥饿被彻底填饱，荒地变为沃土。",
    "覆盖范围内的人会背负被诅咒的命运；使用者会不断听到泥土下的低语。",
    {"kind": "heal", "element": "nature", "radius": 7.0, "power": 2.6, "icon": "ab_wind",
     "params": {"feed": True}},
    cooldown=150, cost={"sanity": 16, "madness": 20},
    stats={"hp": 80})

art("artifact_0_sage", "0-？", "贤者额饰", 0, "贝尔纳黛",
    "核心是一只钻石镶嵌成的竖眼，闪烁纯净而冷漠的光。",
    "信息化：身体虚化分解为知识信息流，免疫物理伤害，并看穿周围一切秘密。",
    "所有偏邪异类的魔法都不能使用；戴得久了，非凡特性会一点点融入你的身体。",
    {"kind": "stealth", "element": "truth", "radius": 0.0, "duration": 10.0, "icon": "ab_eye",
     "params": {"reveal": True, "ghost": True}},
    cooldown=110, cost={"sanity": 20, "madness": 16, "special": "digestion_loss"},
    stats={"int": 18})

art("artifact_0_pale", "0-？", "苍白的死亡", 0, "罗塞尔 → 贝尔纳黛",
    "闪烁金属光泽的苍白面具，只有眼睛部位有空洞。",
    "苍白的死亡：实质化出神秘符号，封印并粉碎目标——对单一敌人造成毁灭性打击。",
    "让佩戴者一点点死去，直至变成尸体，成为它的奴隶。",
    {"kind": "damage", "element": "death", "power": 5.0, "radius": 1.6, "range": 6.0,
     "icon": "ab_bone", "params": {"seal": True}},
    cooldown=130, cost={"sanity": 25, "hp_ratio": 0.2, "special": "bleed"},
    stats={"atk": 12})

# ------------------------------------------------------------------ 1 级
art("artifact_1_29", "1-29", "1-29（无名，官方未命名）", 1, "黑夜教会",
    "黑夜教会的圣级封印物，能清除他人的记忆。",
    "清除记忆：范围内的敌人忘记你是谁，停止追击并陷入混乱。",
    "使用后你自己会退化成连怎么吃饭都要重新学习的失忆者。",
    {"kind": "debuff", "element": "mind", "radius": 7.0, "duration": 10.0, "icon": "ab_mind",
     "params": {"effect": "forget", "mods": [{"stat": "atk", "mode": "pct", "value": -0.4}]}},
    cooldown=120, cost={"sanity": 15, "special": "forget"},
    stats={"will": 8})

art("artifact_1_42", "1-42", "1-42 疯狂的盔甲", 1, "黑夜教会",
    "一副会自己走动的沉重盔甲，缝隙里不断渗出黑色的血。",
    "疯狂护甲：防御大幅提升，并让靠近的敌人被恐惧震慑。",
    "它会不断放大你的疯狂；穿戴越久，越分不清是它在保护你还是它在操纵你。",
    {"kind": "buff", "element": "chaos", "radius": 3.0, "duration": 12.0, "icon": "ab_shield",
     "params": {"mods": [{"stat": "def", "mode": "pct", "value": 0.6}],
                "aura": "fear"}},
    cooldown=90, cost={"sanity": 12, "madness": 22},
    stats={"def": 25, "hp": 40})

art("artifact_1_63", "1-63", "1-63 女神之剑", 1, "黑夜教会",
    "古朴的镀银镜子，镜中景象一层又一层叠加，没有尽头。",
    "镜中世界：把敌人送进只针对非凡者的镜中世界，短时间内无法返回。",
    "镜子里映出的东西会记住你的脸；使用后你会短暂地看见自己不想看见的画面。",
    {"kind": "control", "element": "spatial", "radius": 6.0, "duration": 7.0, "icon": "ab_mirror",
     "params": {"effect": "banish"}},
    cooldown=110, cost={"sanity": 18, "madness": 10},
    stats={"spirit": 25})

art("artifact_1_80", "1-80", "1-80（无名，官方未命名）", 1, "黑夜教会",
    "疑似出自空想家途径序列 3 织梦人的遗物，介于真实与虚幻之间。",
    "织梦：将目标封印进真实与虚幻之间的梦境，敌人陷入沉睡且无法被普通攻击唤醒。",
    "梦境会侵蚀使用者的精神；醒来后很长时间分不清哪一边是真的。",
    {"kind": "control", "element": "mind", "radius": 4.0, "range": 7.0, "duration": 9.0,
     "icon": "ab_dream", "params": {"effect": "sleep"}},
    cooldown=110, cost={"sanity": 20, "special": "blind"},
    stats={"spirit": 30})

art("artifact_1_sword", "1-？", "曦银之剑", 1, "白银城",
    "白银城长老遗留的直剑，剑柄顶端是个独眼巨口的人头雕像。",
    "光之风暴：在身周制造无形而坚固的黎明之墙，同时净化并击退邪恶与堕落。",
    "身高不满 180 厘米的人根本拿不起它；剑柄上的人头雕像喋喋不休，不回应它就会在关键时刻背刺你。",
    {"kind": "shield", "element": "holy", "radius": 5.0, "duration": 10.0, "icon": "ab_holy",
     "params": {"value": 0.6, "reflect": 0.3, "burn": 1.2}},
    cooldown=100, cost={"sanity": 14, "special": "backstab"},
    stats={"atk": 15, "def": 10})

art("artifact_1_mask", "1-？", "黄昏面具", 1, "白银城",
    "白银城前前任首席死后凝聚成的头骨面具。",
    "黄昏风暴：戴上它获得巨人般的力量与亡灵统御之权，凡与你对视的生灵直接死亡。",
    "哪怕它什么都不做，周围的人也会陆续无端死亡；戴超过五分钟就会成为它的奴隶。",
    {"kind": "damage", "element": "death", "power": 4.4, "radius": 3.0, "range": 5.0,
     "icon": "ab_mask", "params": {"eye_kill": True}},
    cooldown=120, cost={"sanity": 24, "madness": 18, "special": "scream"},
    stats={"atk": 14, "hp": 50})

art("artifact_1_flute", "1-？", "堕落长笛", 1, "白银城",
    "看起来很普通的银色长笛，源自被猎杀的魔鬼。",
    "吹响它：周围生命的情绪与欲望飞快膨胀，陷入不可避免的迷幻。",
    "它所在的地方人心会逐渐堕落；持有者会一点点冷酷，再找不回正常的情感。",
    {"kind": "control", "element": "chaos", "radius": 6.0, "duration": 7.0, "icon": "ab_mind",
     "params": {"effect": "confuse"}},
    cooldown=100, cost={"sanity": 16, "madness": 24},
    stats={"will": 6})

art("artifact_1_staff", "1-？", "生命手杖", 1, "白银城 → 克莱恩",
    "母亲途径序列 4 古代炼金师的遗物，杖头缠绕着常青藤。",
    "生命炼成：治愈范围内一切伤势，并唤起石魔像为你作战。",
    "携带者身体有不小概率异变，长出多余的器官或被植物替代。",
    {"kind": "heal", "element": "nature", "radius": 4.0, "power": 2.4, "icon": "ab_heal",
     "params": {"summon": "golem", "count": 1}},
    cooldown=120, cost={"sanity": 12, "madness": 20, "special": "mutate"},
    stats={"hp": 60})

art("artifact_1_cross", "1-？", "无暗十字", 1, "亚当 → 克莱恩 → 戴里克",
    "染满铜绿的十字架饰品，上面凸出好几根尖刺。",
    "净化：铜绿剥落、光辉十字显现，净化范围内的堕落、污秽、黑暗与邪异；具备阳炎。",
    "它排斥持有者的非凡特性：戴得越久，特性越会一点点析出，直至退回普通人。",
    {"kind": "damage", "element": "holy", "power": 3.6, "radius": 6.0, "range": 0.0,
     "icon": "ab_holy", "params": {"purify": True}},
    cooldown=110, cost={"sanity": 16, "special": "digestion_loss"},
    stats={"def": 8, "will": 10})

art("artifact_1_painting", "1-？", "恶魔油画", 1, "黑夜教会",
    "一幅描绘恶魔的油画，画中生物的眼珠会跟着人转。",
    "操偶：让画中的恶魔短暂附身于一名敌人，替你操纵它攻击同伴。",
    "每一次操纵都会在你心里留下一点它的影子。",
    {"kind": "puppeteer", "element": "chaos", "radius": 3.0, "range": 6.0, "duration": 12.0,
     "icon": "ab_puppet", "params": {}},
    cooldown=100, cost={"sanity": 18, "madness": 12},
    stats={"int": 8})

art("artifact_1_notebook", "1-？", "安提哥努斯家族笔记", 1, "黑夜教会",
    "一本用奇异符号写成的笔记，记载着愚者途径的秘密。",
    "研读：揭示周围的秘密与灵体，并大幅提升灵性上限。",
    "字里行间有东西在看着你；读得越久，越容易听见不该听见的低语。",
    {"kind": "divination", "element": "arcane", "radius": 9.0, "duration": 30.0, "icon": "ab_book",
     "params": {"reveal": True, "mods": [{"stat": "spirit", "mode": "pct", "value": 0.3}]}},
    cooldown=120, cost={"sanity": 14, "madness": 14},
    stats={"int": 12, "spirit": 20})

art("artifact_1_symphony", "1-？", "光与影的协奏曲", 1, "乔治三世 → 丘纳斯 → 阿里安娜",
    "一块怀表，表盖内侧刻着发条与天平。",
    "禁止与扭曲：禁止范围内的敌人使用非凡能力，并扭曲他们的攻击，让致命伤变成重伤。",
    "一旦携带者进入战斗，范围内所有非凡效果都会间歇性随机异变，不分敌我。",
    {"kind": "debuff", "element": "order", "radius": 7.0, "duration": 10.0, "icon": "ab_clock",
     "params": {"effect": "forbid", "mods": [{"stat": "atk", "mode": "pct", "value": -0.5}]}},
    cooldown=110, cost={"sanity": 18, "special": "chaos_field"},
    stats={"def": 12})

art("artifact_1_meteor", "1-？", "腐烂的流星", 1, "赫温·兰比斯 → 黑夜女神",
    "冰蓝色的金属圆筒，部分材料来自星空。",
    "发射墨绿弹丸：命中者瞬间中毒并开始腐烂，连灵体都无法幸免。",
    "持有者有概率被星空投下的目光注视，不知不觉遭遇污染与畸变。",
    {"kind": "dot", "element": "poison", "power": 1.6, "radius": 2.4, "range": 8.0,
     "duration": 12.0, "icon": "ab_poison", "params": {"rot": True}},
    cooldown=90, cost={"sanity": 16, "madness": 18, "special": "pollute"},
    stats={"atk": 10})

art("artifact_1_mirror", "1-？（原 2-111）", "魔镜阿罗德斯", 1, "蒸汽与机械之神教会 → 克莱恩",
    "一面会说话的古老银镜，喜欢问一些让人羞耻的问题。",
    "问答：直接获知最近的敌人的弱点与来历，并揭示周围的秘密。",
    "它会追问你最羞耻的事；不回答它，它就拒绝回答你。",
    None, cooldown=60, cost={"sanity": 10, "special": "shame"},
    stats={"int": 10, "luck": 6}, special_active="mirror")

art("artifact_1_77", "1-？", "海神权杖", 1, "卡维图瓦 → 克莱恩 → 阿尔杰",
    "镶嵌青蓝宝石的白骨短杖，象征海神权柄。",
    "雷霆之海：召来雷击、暴雨与飓风，范围内敌人被雷电反复轰击。",
    "让持有者暴躁易怒；周期性抽干周围生物的血液；信徒的祈祷会不断在脑海中回响。",
    {"kind": "damage", "element": "lightning", "power": 3.4, "radius": 7.0, "range": 0.0,
     "icon": "ab_lightning", "params": {"storm": True}},
    cooldown=110, cost={"sanity": 18, "madness": 14, "special": "berserk"},
    stats={"atk": 12, "spirit": 25})

art("artifact_1_white", "1-？", "纯白之视", 1, "白银城",
    "一枚纯白的水晶球，据说映照着一切真实。",
    "纯白视界：看穿范围内一切伪装、隐身与秘密，并大幅提升暴击。",
    "看得太清楚的人往往活不长；每次使用都会灼伤你的理智。",
    {"kind": "divination", "element": "truth", "radius": 10.0, "duration": 20.0, "icon": "ab_eye",
     "params": {"reveal": True, "mods": [{"stat": "crit", "mode": "flat", "value": 0.35}]}},
    cooldown=100, cost={"sanity": 18},
    stats={"int": 10})

art("artifact_1_general", "1-？", "无瞳的将军", 1, "黑夜教会",
    "一尊没有眼珠的将军雕像，披风下藏着整支亡灵军团。",
    "亡灵军团：唤醒雕像中沉睡的士兵，为你冲锋陷阵。",
    "它们服从的是将军，不是你；每次召唤都会带走你的一点体温。",
    {"kind": "summon", "element": "death", "radius": 3.0, "duration": 30.0, "icon": "ab_summon",
     "params": {"template": "skeleton_soldier", "count": 3}},
    cooldown=140, cost={"sanity": 16, "madness": 12},
    stats={"def": 10})

art("artifact_1_gate", "1-？", "蔚蓝之门", 1, "风暴之主教会",
    "一扇悬浮的蔚蓝拱门，门后是流动的灵界。",
    "传送：打开通往另一座城市的大门，跨区域转移。",
    "门的另一边不总是你想去的地方；每次穿越都会留下一段时间的眩晕。",
    {"kind": "teleport", "element": "spatial", "radius": 0.0, "range": 8.0, "icon": "ab_portal",
     "params": {"travel": True}},
    cooldown=150, cost={"sanity": 12, "special": "stun_self"},
    stats={"agi": 10})

art("artifact_1_glove", "1-？", "蠕动的饥饿", 1, "极光会 → 克莱恩",
    "一只永远在蠕动的漆黑手套，掌心有一张饥饿的嘴。",
    "放牧：吞下一个灵魂，获得它生前的一到三种能力，并立刻使用其中一种。",
    "必须不断吞食活人的灵魂，否则它会吃掉你；还会让你赞颂真实造物主、畏惧蘑菇。",
    {"kind": "steal", "element": "blood", "radius": 2.5, "range": 6.0, "icon": "ab_blood",
     "params": {"copy": True, "release": True}},
    cooldown=90, cost={"sanity": 14, "madness": 16, "special": "starve"},
    stats={"atk": 10, "agi": 6})

art("artifact_1_bell", "1-？", "丧钟", 1, "黑夜教会",
    "一把老旧的左轮，枪身上刻着丧钟的铭文。",
    "致命攻击：无论打在何处都等同于命中弱点，对擅长防御的目标三枪之内解决。",
    "每次使用后你会获得一个原本不存在的弱点，并维持六个小时。",
    {"kind": "damage", "element": "bullet", "power": 4.6, "radius": 1.2, "range": 9.0,
     "icon": "ab_star", "params": {"weak_point": True}},
    cooldown=80, cost={"sanity": 12, "special": "weak_point"},
    stats={"atk": 14})

# ------------------------------------------------------------------ 2 级
art("artifact_2_030", "2-030", "2-030 永不枯竭的毒药", 2, "黑夜教会",
    "一只普通银杯，里面的液体晶莹润泽，分外诱人。",
    "涂毒与泼洒：范围内的敌人中毒并持续失去生命，中毒者死后毒液会重新聚拢。",
    "它会不断诱惑周围的生物喝下它，使用者必须全神贯注地抗衡这种力量。",
    {"kind": "dot", "element": "poison", "power": 1.2, "radius": 3.0, "range": 5.0,
     "duration": 14.0, "icon": "ab_poison", "params": {}},
    cooldown=80, cost={"sanity": 12, "special": "tempt"},
    stats={"int": 6})

art("artifact_2_037", "2-037", "2-037 永恒之梦", 2, "风暴之主教会",
    "如同一颗深黑的心脏，布满空洞，时常发出风笛般的声音。",
    "同梦：让范围内活着的生物进入同一场梦境，可排除同伴。",
    "使用者事后会分不清现实与梦境，必须离开所在城市才有希望康复。",
    {"kind": "control", "element": "mind", "radius": 8.0, "duration": 8.0, "icon": "ab_dream",
     "params": {"effect": "sleep", "exclude_allies": True}},
    cooldown=110, cost={"sanity": 18, "special": "blind"},
    stats={"spirit": 20})

art("artifact_2_049", "2-049", "2-049 安提哥努斯木偶", 2, "黑夜教会",
    "巴掌大小的木偶，缠满油渍布条，脸上涂着小丑油彩。",
    "操偶：一次控制一个人，让他的动作与思维滞涩，替你而战。",
    "它有活着的属性；遇见安提哥努斯家族的后裔会变得非常激动，能力也随之提升。",
    {"kind": "puppeteer", "element": "arcane", "radius": 2.5, "range": 6.0, "duration": 14.0,
     "icon": "ab_puppet", "params": {}},
    cooldown=90, cost={"sanity": 12, "madness": 8},
    stats={"int": 6, "agi": 6})

art("artifact_2_078", "2-078", "2-078 死亡之门", 2, "黑夜教会",
    "一扇正常的木门，凡是通过它的生物都会直接死亡。",
    "死亡之门：在目标处立起门扉，范围内的敌人被拖向死亡，持续失去生命。",
    "它具备活着的特性，会一直试图逃跑并伪装成别的门；失控时你不能靠近任何一扇门。",
    {"kind": "dot", "element": "death", "power": 1.8, "radius": 3.5, "range": 6.0,
     "duration": 10.0, "icon": "ab_bone", "params": {}},
    cooldown=100, cost={"sanity": 14, "madness": 10},
    stats={"will": 6})

art("artifact_2_081", "2-081", "2-081（无名，官方未命名）", 2, "知识与智慧之神教会",
    "镶嵌细碎钻石的戒指，中间簇拥着一颗碧绿如眼睛的宝石。",
    "辨识与模仿：迅速看穿敌人的非凡能力，并有几率模仿其中一种。",
    "它让你的脑袋始终高速运转，超过限定时间就会变成白痴。",
    {"kind": "steal", "element": "truth", "radius": 3.0, "range": 7.0, "icon": "ab_eye",
     "params": {"copy": True, "release": True, "identify": True}},
    cooldown=90, cost={"sanity": 20, "madness": 10},
    stats={"int": 14})

art("artifact_2_105", "2-105", "2-105 血管小偷", 2, "黑夜教会",
    "一条粗大而僵化的血管，触碰它的人会被偷走生命。",
    "窃血：偷取目标的生命与一项能力，自身恢复生命。",
    "被窃取者会迅速衰老；佩戴它的人也会一点点失去生机。",
    {"kind": "drain", "element": "blood", "power": 0.35, "radius": 2.0, "range": 5.0,
     "icon": "ab_blood", "params": {}},
    cooldown=80, cost={"sanity": 10, "special": "age"},
    stats={"hp": 30})

art("artifact_2_ashes", "2-？", "圣赛琳娜骨灰", 2, "黑夜教会",
    "圣赛琳娜遗留的骨灰，握在手里能听见安静的夜。",
    "净化与安魂：净化范围内的邪异与死灵，并大幅恢复理智。",
    "每次使用都会让骨灰少去一点；它也在缓慢地消耗你的生命力。",
    {"kind": "dispel", "element": "holy", "radius": 6.0, "duration": 8.0, "icon": "ab_holy",
     "params": {"purify": True, "sanity": 20.0}},
    cooldown=120, cost={"sanity": 0, "hp_ratio": 0.1},
    stats={"will": 12})

art("artifact_2_disaster", "2-？", "天灾之书", 2, "风暴之主教会",
    "一本用风暴文字写成的书，翻开时空气里会泛起臭氧的味道。",
    "天灾：召来雷暴、地震与洪水，对大范围敌人造成毁灭性打击。",
    "书页会自己翻动；读完最后一页的人会招来真正的天灾。",
    {"kind": "damage", "element": "lightning", "power": 3.0, "radius": 8.0, "range": 0.0,
     "icon": "ab_lightning", "params": {"quake": True}},
    cooldown=120, cost={"sanity": 20, "madness": 12},
    stats={"int": 8})

# ------------------------------------------------------------------ 3 级
art("artifact_3_mirror", "3-0217", "3-0217 通灵者的镜子", 3, "黑夜教会",
    "一面边框发黑的旧镜，能映出灵体。",
    "通灵：与附近的灵体沟通，揭示隐藏的敌人与宝物。",
    "镜子里的东西会记住你的样子，并顺着镜面来找你。",
    {"kind": "divination", "element": "death", "radius": 8.0, "duration": 15.0, "icon": "ab_mirror",
     "params": {"reveal": True, "spirit_talk": True}},
    cooldown=70, cost={"sanity": 10},
    stats={"spirit": 12})

art("artifact_3_hair", "3-0611", "3-0611 安静发丝", 3, "黑夜教会",
    "一缕永远安静的黑色发丝，缠在指上时你听不见任何声音。",
    "静默：进入彻底的隐匿状态，敌人无法察觉你的存在。",
    "使用后的一段时间里你无法开口说话，不能交易、招募或交谈。",
    {"kind": "stealth", "element": "shadow", "radius": 0.0, "duration": 14.0, "icon": "ab_shadow",
     "params": {"silent": True}},
    cooldown=80, cost={"sanity": 8, "special": "mute"},
    stats={"agi": 8})

art("artifact_3_doll", "3-0625", "3-0625 厄运布偶", 3, "黑夜教会",
    "一只缝得很粗糙的布偶，针脚里塞着别人的头发。",
    "转嫁：把受到的伤害转移给附近的敌人，并让对方陷入厄运。",
    "厄运会回到你自己身上；用它的人总是比旁人更倒霉一点。",
    {"kind": "shield", "element": "shadow", "radius": 4.0, "duration": 8.0, "icon": "ab_puppet",
     "params": {"value": 0.5, "reflect": 0.6}},
    cooldown=90, cost={"sanity": 10, "special": "misfortune"},
    stats={"def": 8, "luck": -4})

art("artifact_3_sun", "3-0782", "3-0782 变异的太阳圣徽", 3, "永恒烈阳教会",
    "一枚变形的太阳圣徽，握久了手心会起泡。",
    "圣光：释放炽烈的净化之光，对死灵与邪异造成大量伤害。",
    "它同样会灼烧持有者；用它的人皮肤会一点点变得像纸一样。",
    {"kind": "damage", "element": "holy", "power": 2.4, "radius": 4.5, "range": 5.0,
     "icon": "ab_holy", "params": {"purify": True}},
    cooldown=80, cost={"sanity": 8, "hp_ratio": 0.08},
    stats={"will": 6})

art("artifact_3_eye", "3-1328", "3-1328 水晶之眼", 3, "蒸汽与机械之神教会",
    "一颗能自己转动的水晶眼球。",
    "看穿：揭示范围内敌人的弱点，提升暴击与命中。",
    "被它看过的地方会留下视线；用它的人会渐渐觉得有东西在回望。",
    {"kind": "divination", "element": "truth", "radius": 8.0, "duration": 15.0, "icon": "ab_eye",
     "params": {"reveal": True, "mods": [{"stat": "crit", "mode": "flat", "value": 0.25}]}},
    cooldown=80, cost={"sanity": 10},
    stats={"int": 6})

art("artifact_3_mummy", "3-？", "图坦西斯二世木乃伊", 3, "黑夜教会",
    "一具缠满绷带的木乃伊，绷带下仍有东西在动。",
    "诅咒：让范围内的敌人被死亡缠绕，持续失去生命并变得虚弱。",
    "它会一点点缠上使用者；接触它的人夜里都会梦见同一片沙海。",
    {"kind": "curse", "element": "death", "radius": 4.0, "range": 6.0, "duration": 12.0,
     "icon": "ab_curse", "params": {"effect": "wither"}},
    cooldown=90, cost={"sanity": 12, "madness": 10},
    stats={"will": 4, "hp": 20})

art("artifact_3_bird", "3-？", "鸟型黄金饰品", 3, "蒸汽与机械之神教会",
    "一只黄金小鸟，眼睛是两粒红宝石。",
    "占卜：让金鸟飞向你想知道的事，揭示附近的秘密与危险。",
    "它报喜也报丧；听得懂它叫声的人会慢慢失去睡眠。",
    {"kind": "divination", "element": "fate", "radius": 9.0, "duration": 12.0, "icon": "ab_eye",
     "params": {"reveal": True}},
    cooldown=70, cost={"sanity": 8},
    stats={"luck": 8})

art("artifact_3_frame", "3-？", "幽灵画框", 3, "黑夜教会",
    "一只空画框，里面偶尔会浮现一张模糊的脸。",
    "操偶：让画框里的幽灵短暂操纵一名敌人。",
    "幽灵会记住操纵它的人；画框空着的时候，它在找你。",
    {"kind": "puppeteer", "element": "shadow", "radius": 2.5, "range": 6.0, "duration": 10.0,
     "icon": "ab_puppet", "params": {}},
    cooldown=90, cost={"sanity": 10, "madness": 8},
    stats={"int": 4})

# ------------------------------------------------------------------ 其他神奇物品（封印物级）
art("artifact_x_lilith", "—", "莉莉丝的指环", 4, "未知",
    "一枚刻着月相的银戒指，指环内侧有一扇小小的门。",
    "召唤之门：打开灵界之门，召唤一位灵界生物为你效劳五分钟。",
    "会产生渴血症，每隔一小时至少要喝一瓶人血，否则自身血液会沸腾蒸发。",
    {"kind": "summon", "element": "spatial", "radius": 3.0, "duration": 60.0, "icon": "ab_summon",
     "params": {"template": "spirit_servant", "count": 1}},
    cooldown=150, cost={"sanity": 12, "special": "thirst"},
    stats={"spirit": 20}, price=12000)

art("artifact_x_tinder", "—", "火种", 4, "未知",
    "一只红色的手套，戴上它的人说话格外有说服力。",
    "窃取：在五十米范围内窃取目标的一项非凡能力并立刻使用。",
    "佩戴时你身上的东西会莫名丢失；使用之后，你自己会丢失一项能力至少十二小时。",
    {"kind": "steal", "element": "chaos", "radius": 3.0, "range": 9.0, "icon": "ab_mask",
     "params": {"copy": True, "release": True}},
    cooldown=90, cost={"sanity": 12, "special": "lose_ability"},
    stats={"agi": 8, "luck": 4}, price=9000)

art("artifact_x_scales", "—", "幸运天平", 4, "生命学派",
    "吊着古老钱币坠子的银项链。",
    "赐予厄运：让目标变得倒霉，无论生活还是战斗都容易因小问题失败；同时你获得好运。",
    "运气守恒：战斗里获得的好运，十分钟后会以同样激烈的方式反噬回来。",
    {"kind": "luck", "element": "fate", "radius": 6.0, "duration": 12.0, "icon": "ab_dice",
     "params": {"amount": 0.5, "curse_target": True}},
    cooldown=100, cost={"sanity": 10, "special": "misfortune"},
    stats={"luck": 16}, price=11000)

art("artifact_x_halo", "—", "光之环", 4, "极光会",
    "一枚发光的戒指，戴上它就成为光的使者、太阳的侍从。",
    "太阳光环：召唤耀眼光束，并净化五十米范围内的死灵。",
    "频繁使用会让你逐渐变成永恒烈阳的信徒，发自内心地遵守教义、赞美太阳。",
    {"kind": "aura", "element": "holy", "radius": 7.0, "duration": 15.0, "icon": "ab_holy",
     "params": {"mods": [{"stat": "atk", "mode": "pct", "value": 0.3}], "purify": True}},
    cooldown=100, cost={"sanity": 10, "special": "devotion"},
    stats={"will": 8, "atk": 6}, price=9000)

art("artifact_x_brooch", "—", "太阳胸针（盛夏）", 4, "永恒烈阳教会",
    "一枚刻着盛夏太阳的胸针，握在手里始终发烫。",
    "圣光领域：十米内充斥纯净温暖的力量，死灵不断受到伤害并被削弱。",
    "只要戴着它，你就永远感受不到凉爽，燥热会一点点把你推向失控。",
    {"kind": "aura", "element": "holy", "radius": 5.0, "duration": 12.0, "icon": "ab_holy",
     "params": {"burn_undead": 1.4, "mods": [{"stat": "def", "mode": "pct", "value": 0.2}]}},
    cooldown=100, cost={"sanity": 8, "special": "heat"},
    stats={"hp": 30, "will": 6}, price=8500)

art("artifact_x_seaword", "—", "海之言", 4, "克莱恩 → 伦纳德",
    "深黑色镶嵌银白金属的手杖，喜欢唱歌。",
    "雷击与风刃：对瞄准的目标释放闪电，挥舞时附加风刃，还能带你飞行。",
    "它每隔六小时必然高歌一曲，影响不分敌我；持有者还会变得容易被雷劈。",
    {"kind": "damage", "element": "lightning", "power": 3.0, "radius": 2.6, "range": 8.0,
     "icon": "ab_lightning", "params": {"fly": True}},
    cooldown=80, cost={"sanity": 10, "special": "song"},
    stats={"atk": 10, "agi": 6}, price=9500)

art("artifact_x_crown", "—", "深红月冕", 4, "原始月亮信徒",
    "一顶暗红色的月形冠冕，戴上后周围仿佛升起满月。",
    "满月：获得可怕的速度与恢复能力，并可使用黑暗类法术。",
    "它会让你的血液逐渐变冷、一点点结冰，必须及时吸食活人的鲜血。",
    {"kind": "buff", "element": "blood", "radius": 0.0, "duration": 15.0, "icon": "ab_blood",
     "params": {"mods": [{"stat": "speed", "mode": "pct", "value": 0.4},
                          {"stat": "hp", "mode": "pct", "value": 0.2}], "regen": 0.03}},
    cooldown=100, cost={"sanity": 12, "special": "thirst"},
    stats={"agi": 10, "hp": 20}, price=10000)

art("artifact_x_bloodflower", "—", "血之花", 4, "克莱恩",
    "一枚镶嵌红宝石的金戒指，红得像刚流出来的血。",
    "血肉魔法：只要不直接死亡就能蠕动复原，并可抽取敌人的鲜血治疗自己。",
    "它让你对自己的血肉上瘾；每一次复原都会让你离失控更近一步。",
    {"kind": "drain", "element": "blood", "power": 0.3, "radius": 2.4, "range": 5.0,
     "icon": "ab_blood", "params": {"regen": 0.05}},
    cooldown=80, cost={"sanity": 10, "madness": 14},
    stats={"hp": 40}, price=8000)

art("artifact_x_bonesword", "—", "圣物骨剑", 4, "白银城",
    "一柄由巨人骸骨磨成的剑，剑身刻满古老的铭文。",
    "净化之斩：斩击附带净化与死亡之力，对邪异与死灵格外有效。",
    "它会不断吸食持有者的体温；握着它睡觉的人会梦见巨人的战场。",
    {"kind": "damage", "element": "death", "power": 2.8, "radius": 1.8, "range": 3.5,
     "icon": "ab_bone", "params": {"purify": True}},
    cooldown=70, cost={"sanity": 8},
    stats={"atk": 12}, price=7500)

# ------------------------------------------------------------------ 写入
# ------------------------------------------------------------------ 补充（原著有、此前缺失）
art("artifact_2_166", "2-166", "2-166 太阳圣匣", 2, "风暴教会",
    "铭刻着诸多象征符号和魔法标识的金黄色方盒。",
    "让内部物品保持原本的温度，并一定程度上改变天气，下一场「太阳圣水」雨。",
    "不管什么物品，只要与它接触的时间足够久，都能染上活着的特性，并且虔诚地信仰「永恒烈阳」。",
    {"kind": "terrain", "element": "holy", "radius": 6.0, "duration": 12.0, "icon": "ab_holy",
     "params": {"effect": "holy_rain"}},
    cooldown=90, cost={"sanity": 6, "special": "convert"}, stats={"spirit": 20})

art("artifact_2_217", "2-217", "2-217 塔纳戈稻草人", 2, "永恒烈阳教会 · 斯顿教区",
    "稻草人，眼睛蒙着厚厚的黑色布条；手臂、胸口、大腿覆盖着看起来很真实的苍白皮肤。",
    "解开黑布后，只要进入它三十米范围内被它的眼睛看到，就将失去自我意识、不受控制地靠近，并在几秒后消失不见，只留下衣物与物品。",
    "不要被它看到，即使有阳光保护，之后也会做很长一段时间的噩梦；每次使用尽量不要超过两分钟，否则它逃离和反抗的趋势会越来越明显；必须在阳光照耀下才能取出，封印方式是用很厚的黑布从背后蒙住它的眼睛并放于狭小黑暗的空间。",
    {"kind": "control", "element": "death", "radius": 8.0, "duration": 5.0, "icon": "ab_curse",
     "params": {"effect": "vanish"}},
    cooldown=120, cost={"sanity": 14, "madness": 6, "special": "nightmare"}, stats={"hp": 30})

art("artifact_thunder_roar", "2-？", "2-？（雷神的怒吼）", 2, "白银城 · 六人议事团（现属愚者教会）",
    "相当沉重的巨锤，表面幽蓝深邃，缠绕着银白电光，握柄疑似生灵的腿骨；得自神弃之地某个变成废墟的城邦。",
    "战斗中发出让敌人惊恐混乱的声音，就像雷神降临到地面正不间断地怒吼；每一击都带有强烈的毁灭性，可怕的闪电永不缺席。",
    "会让使用者一点点累积暴躁的情绪（定期发泄则无碍）；在无光的环境下，持有者被黑暗深处恐怖怪物袭击的概率是百分之百。",
    {"kind": "damage", "element": "lightning", "radius": 4.0, "range": 4.5, "power": 2.4, "icon": "ab_lightning",
     "params": {"effect": "fear_stun"}},
    cooldown=75, cost={"sanity": 8, "spirit": 20}, stats={"atk": 26})

path = 'data/items/items.json'
raw = json.load(open(path, encoding='utf-8'))
items = raw['items'] if isinstance(raw, dict) else raw
keep = [i for i in items if 'artifact' not in i]
# 保留"封印物碎片"这类无 artifact 字段的杂物
shards = [i for i in items if 'artifact' not in i]
ids = {a['id'] for a in A}
names = collections.Counter(a['name'] for a in A)
dups = [n for n, c in names.items() if c > 1]
assert not dups, dups
out = keep + A
if isinstance(raw, dict):
    raw['items'] = out
    json.dump(raw, open(path, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
else:
    json.dump(out, open(path, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
print('artifacts:', len(A), 'items total:', len(out))
print('levels:', dict(collections.Counter(a['artifact']['level'] for a in A)))
print('with ability:', sum(1 for a in A if 'ability' in a['artifact']))
