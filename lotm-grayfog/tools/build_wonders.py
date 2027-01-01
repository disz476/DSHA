#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""按《诡秘之主》原著（起点「神奇物品」手册）重建：非凡物品 / 非凡武器 / 灵性符咒 / 特殊子弹。
原著规则：
- 非凡物品：非凡特性与物品结合，负面效果不大。
- 非凡武器：把非凡能力固化在物品上，不含非凡特性，因此**有一定使用期限**（到期失效）。
- 灵性符咒：必须借助仪式铭刻；制作者自设开启咒文；念完咒文灌注灵性，**三秒内丢向目标**；
  低品级符咒灵性会衰退，**每两周必须重新制作**；阳炎符咒等较高级的可以维持一年。
所有条目的效果与负面效果均取自官方手册原文要点。"""
import json, os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
ITEMS = os.path.join(ROOT, "data", "items", "items.json")

W = []          # 非凡物品 / 非凡武器
T = []          # 灵性符咒


def wonder(id_, name, slot, rarity, price, desc, effect, curse, holder, stats,
           ability=None, expire_days=None, weapon=False, power=None, dmg_type=None, tags=None):
    d = {
        "id": id_, "name": name, "category": "equipment",
        "category_label": "非凡武器" if weapon else "非凡物品",
        "desc": desc, "rarity": rarity, "price": price, "max_stack": 1,
        "tags": (tags or []) + (["wonder_weapon"] if weapon else ["wonder_item"]),
        "slot": slot, "stats": stats or {},
        "wonder": {
            "kind": "weapon" if weapon else "item",
            "holder": holder, "effect": effect, "curse": curse,
            "expire_days": expire_days,
            "source": "《诡秘之主》起点官方「神奇物品」手册",
        },
    }
    if dmg_type:
        d["damage_type"] = dmg_type
    if power is not None:
        d["power"] = power
    if ability:
        ab = dict(ability)
        ab.setdefault("name", name)
        ab["id"] = "wnd_" + id_
        ab["type"] = "active"
        d["wonder"]["ability"] = ab
    W.append(d)


def talisman(id_, name, tier, effect, ability, incantation, life_days=14, dust=20, spirit=15,
             seq_need=None, element=None):
    d = {
        "id": id_, "name": name, "category": "talisman", "category_label": "灵性符咒",
        "desc": effect, "rarity": {"low": 2, "mid": 3, "high": 4}[tier],
        "price": {"low": 60, "mid": 180, "high": 900}[tier], "max_stack": 9,
        "tags": ["talisman", "tier_" + tier],
        "talisman": {
            "tier": tier, "life_days": life_days, "incantation": incantation,
            "dust": dust, "spirit": spirit, "seq_need": seq_need, "element": element,
            "source": "《诡秘之主》起点官方「神奇物品」手册 · 灵性符咒",
        },
    }
    ab = dict(ability)
    ab.setdefault("name", name)
    ab["id"] = "tal_" + id_
    ab["type"] = "active"
    d["talisman"]["ability"] = ab
    T.append(d)


# ================================================================ 非凡物品
wonder("wnd_notebook", "莱曼诺的旅行笔记", "hands", 4, 2600,
       "巴掌大小的铜绿色笔记，封皮上写着「我来到，我看见，我记录」。",
       "见识某种非凡能力的同时将它记录在某一页上，需要时可随时释放，用一次那一页就重新空白。序列越高越难记录、效果越差。",
       "每次使用后会让使用者迷路并遇到各种危险，必须尽快抽取自身血液均匀涂抹于封皮才能消除。",
       "亚伯拉罕家族→佛尔思", {"spirit": 25},
       ability={"kind": "damage", "element": "arcane", "radius": 3.0, "range": 9.0, "power": 1.6,
                "icon": "ab_book", "params": {"effect": "record_cast"}})

wonder("wnd_whistle", "阿兹克铜哨", "accessory", 4, 3200,
       "精致的、古旧的铜哨，上面有许多充满神秘韵味的奇特花纹。",
       "可以召唤属于阿兹克的信使；对死灵类有极强吸引力，能使尸体发生异变，克制死神途径对灵的掌控，可干扰低序列非凡者的灵性直觉和占卜。",
       "吹响后附近死灵与尸体都会向你涌来。",
       "阿兹克·艾格斯→克莱恩", {"spirit": 20, "will": 2},
       ability={"kind": "summon", "element": "death", "radius": 2.0, "range": 6.0, "icon": "ab_bone",
                "params": {"count": 2, "kind": "ghoul"}})

wonder("wnd_groselle", "格罗塞尔游记", "hands", 4, 4000,
       "羊皮纸订成的书册，深棕色封皮上是古弗萨克语《格罗塞尔游记》。",
       "本身极其坚固，能充当护盾使用；将自身血液滴于封皮，身体将连同灵魂一起进入书中世界，书中世界的底层规则可以与外界不同。",
       "开启时会干扰周围环境、抹掉相应线索；书中世界封着上帝的污染。",
       "空想之龙→格罗塞尔→……→克莱恩→亚当", {"def": 18, "hp": 40},
       ability={"kind": "shield", "element": "mind", "icon": "ab_book",
                "params": {"value": 0.5, "duration": 8.0}})

wonder("wnd_lie", "谎言", "accessory", 3, 1500,
       "红宝石项链，能自由改变外形，可以是面具也可以是其它首饰。",
       "能让持有者真实地变化样子，并掌握操纵火焰、伤害转移和危险直觉三种非凡能力，提升平衡和敏捷。",
       "佩戴它的时候情绪会被放大，必须懂得控制自己。",
       "阿尔杰→奥黛丽·霍尔", {"agi": 3},
       ability={"kind": "transform", "element": "fire", "icon": "ab_transform",
                "params": {"duration": 30.0}})

wonder("wnd_candle", "心魇蜡烛", "hands", 4, 2800,
       "外层像是裹着一圈人皮，烛蕊通体漆黑，分出细密的鳞片状花纹。",
       "能让持有者进入目标心灵最深处并把场景实质化，直接看见目标的负面人格，通过战斗将其消灭——那种状态下他一旦真正死亡就不会再出现。",
       "超过五分钟会使持有者彻底迷失、精神再也回不到身体；在梦境最底层被杀死等同于真正死亡。",
       "乌特拉夫斯基主教", {"int": 3, "spirit": 20},
       ability={"kind": "mind", "element": "mind", "radius": 2.0, "range": 7.0, "icon": "ab_dream",
                "params": {"effect": "nightmare", "duration": 5.0}})

wonder("wnd_key", "万能钥匙", "accessory", 3, 1200,
       "黄铜色泽、形制古朴的钥匙，灵性完全内敛。",
       "能打开所有不含神秘力量的锁以及小部分附加了超凡效果的锁；在没有锁或门的地方也能打开一条不属于现实的通道。",
       "使持有者随机地迷路，并会受到「门」先生的诅咒。",
       "埃姆林→乌特拉夫斯基→克莱恩", {"luck": 2},
       ability={"kind": "teleport", "element": "spatial", "icon": "ab_rift",
                "params": {"distance": 6.0}})

wonder("wnd_bloodkit", "采血器", "hands", 3, 900,
       "类似针头、软管、容器相结合的器具。",
       "抽出使用者血液，关键时候回输，能消除疲惫与疾病、减轻伤势，并让力量、速度、平衡等素质得到短暂却很大的提升。",
       "抽血后将虚弱约十二小时，此期限内回输无效；一周最好不超过一次；随身携带超过半小时会让人变得神经质。",
       "乌特拉夫斯基", {"hp": 25},
       ability={"kind": "heal", "element": "blood", "icon": "ab_blood",
                "params": {"ratio": 0.35}})

wonder("wnd_stones", "灵界穿梭石手链", "accessory", 3, 1400,
       "串着暗青色石头的手链，石头凹凸不平，表面充满烧灼痕迹。",
       "用古赫密斯语喊出「门」之后，石头绽放虚幻浅蓝光芒，借助灵界穿行做到类似传送的事；用一次消耗一颗。",
       "使用后无论是否持有它，满月或血月之夜都会听见「门先生」让人疯狂的呓语，且一次比一次严重，直至失控。",
       "安丽萨太太→佛尔思", {"agi": 2},
       ability={"kind": "teleport", "element": "spatial", "icon": "ab_rift",
                "params": {"distance": 12.0}})

wonder("wnd_notary", "公证书", "hands", 3, 1100,
       "橘黄色的纸，上面用太阳的象征符号与魔法标识圈出一个空白长方形，握在手中温暖安稳。",
       "公证有效：非凡能力短暂提升；公证无效：非凡能力被强行驱散。",
       "对同一目标反复公证会削弱自身灵性。",
       "罗萨戈→莎伦", {"int": 2, "spirit": 15},
       ability={"kind": "dispel", "element": "holy", "radius": 3.0, "range": 8.0, "icon": "ab_seal"})

wonder("wnd_fish", "鱼人袖钉", "accessory", 2, 500,
       "蔚蓝色的袖钉。",
       "提供隐藏于皮肤下的幻鳞，让持有者像鱼一样难以被抓住并承受一定伤害；可无保护下潜至少十五米、水下自由活动十分钟。",
       "持有者在炎热或干燥的地方比正常更容易疲惫。",
       "克莱恩·莫雷蒂", {"def": 8, "hp": 15},
       ability={"kind": "buff", "element": "nature", "icon": "ab_wind",
                "params": {"mods": [{"stat": "def", "mode": "pct", "value": 0.25}], "duration": 15.0}})

wonder("wnd_kaldi", "卡尔迪的戒指", "accessory", 3, 1300,
       "古朴、通体铁黑，铭刻着晦暗繁复的花纹。",
       "能震慑目标让对方出现停滞，也能使正常人类短暂失去理智，或唤醒疯狂怪物潜藏的温情与记忆，让它们短时间内不再攻击。",
       "使持有者产生另一个自我。",
       "白银城", {"will": 2},
       ability={"kind": "control", "element": "mind", "radius": 2.5, "range": 7.0, "icon": "ab_eye",
                "params": {"effect": "stun", "duration": 3.0}})

wonder("wnd_rose", "玫瑰之誓", "accessory", 3, 1000,
       "镶嵌幽蓝宝石的戒指。",
       "可以让远处的人共享持有者的视觉、听觉和嗅觉。",
       "会时不时让佩戴者的想法出现在共享者脑海中；连续佩戴一周未取下，双方很有可能相爱，无关性别与种族。",
       "欧内斯", {"spirit": 10},
       ability={"kind": "divination", "element": "mind", "radius": 12.0, "icon": "ab_eye",
                "params": {"effect": "share_sense"}})

wonder("wnd_paper", "月亮纸人", "accessory", 3, 1600,
       "一叠绯红月光凝成的纸人。",
       "能代替持有者承受一次致命伤害或直接针对精神体的攻击。",
       "一次性物品，几乎没有负面影响，仅会让人身体微微发冷。",
       "欧内斯", {"hp": 10},
       ability={"kind": "revive", "element": "moon", "icon": "ab_revive",
                "params": {"hp_ratio": 0.5}})

wonder("wnd_sober", "酒类克星", "accessory", 2, 700,
       "钻石领针。",
       "帮助持有者保持精力充沛与思绪清醒，提高对心智体领域法术的抵御能力。",
       "持续损伤肝脏与大脑，佩戴过久可能丧失部分思考与逻辑能力；每佩戴半小时必须取下一刻钟。",
       "欧内斯", {"will": 3},
       ability={"kind": "buff", "element": "mind", "icon": "ab_mind",
                "params": {"mods": [{"stat": "will", "mode": "flat", "value": 4}], "duration": 20.0}})

wonder("wnd_ribbon", "月光缎带", "accessory", 2, 800,
       "一条泛着月光的皮带。",
       "可以有效降低「太阳」和「闪电」的伤害。",
       "各种感官会更加敏锐，容易看到不该看到的事物、听见不该听见的声音，并间歇性浑身瘙痒。",
       "欧内斯", {"def": 6},
       ability={"kind": "shield", "element": "moon", "icon": "ab_shield",
                "params": {"value": 0.35, "duration": 10.0}})

wonder("wnd_fateidol", "命运人偶", "accessory", 3, 1500,
       "小型人形雕像，整体呈黄铜色，脸部一片空白，有血迹从内里缓缓渗出。",
       "能防止持有者被诅咒。",
       "无明显负面效果，但会不断渗出新的血迹。",
       "夏尔夫", {"luck": 2},
       ability={"kind": "dispel", "element": "fate", "radius": 2.0, "icon": "ab_wheel",
                "params": {"effect": "cleanse"}})

wonder("wnd_clover", "幸运草", "accessory", 3, 1400,
       "做成护符的四叶草，看起来非常简陋。",
       "让佩戴者在每一次失败后，都为下一次成功积累一定的概率。",
       "放大佩戴者的人性缺陷。",
       "丘纳斯·科尔格→克莱恩", {"luck": 3},
       ability={"kind": "luck", "element": "fate", "icon": "ab_dice",
                "params": {"value": 0.25, "duration": 20.0}})

wonder("wnd_finger", "断指", "hands", 2, 600,
       "镊子状的物品，灰白色，仿佛由两根指骨打磨镶嵌而成。",
       "提升使用者手腕和指头的稳定性与灵活度，可以轻松窃取走目标口袋内的物品而不被发现。",
       "携带时会出现「偷窃癖」。",
       "克莱恩", {"agi": 2},
       ability={"kind": "steal", "element": "shadow", "range": 3.0, "icon": "ab_steal"})

wonder("wnd_door", "神秘之门", "hands", 4, 3000,
       "布满神秘花纹、充斥无法描述味道的青铜色大门。",
       "可以将目标拖进门内。",
       "门内的东西会把被拖入者一点点消化。",
       "莎伦", {"spirit": 20},
       ability={"kind": "control", "element": "death", "radius": 2.0, "range": 7.0, "icon": "ab_rift",
                "params": {"effect": "banish", "duration": 4.0}})

wonder("wnd_horn", "安眠号角", "hands", 3, 1200,
       "人类头骨，眼窝深邃幽暗，其余地方有一个又一个形状不一的孔洞，洁白如同玉石。",
       "吹响后能让目标受到黑夜的侵蚀。",
       "吹响时自身也会被黑夜注视。",
       "贝尔纳黛", {"spirit": 15},
       ability={"kind": "dot", "element": "shadow", "radius": 3.0, "range": 8.0, "power": 1.4,
                "icon": "ab_bone", "params": {"duration": 8.0}})

wonder("wnd_cloak", "阴影斗篷", "cloak", 3, 1100,
       "一件黑色斗篷。",
       "藏身于阴影中。",
       "在强光下会失去效果。",
       "达尼兹", {"agi": 2},
       ability={"kind": "stealth", "element": "shadow", "icon": "ab_shadow",
                "params": {"duration": 12.0}})

wonder("wnd_fearhand", "恐惧之手", "hands", 4, 2600,
       "至肘部的黑色薄纱长手套，仿佛出于皇室。",
       "提升威严与体质；获得「扭曲」目标语言、行动和意图的能力；通过象征意义上的「贿赂」让目标产生好感甚至反向攻击同伴；使目标或区域出现「混乱」，让攻击难以落到自己身上。",
       "使携带者心理逐渐阴暗、总是想走捷径；佩戴超过三分钟后自身也会陷入混乱。",
       "奥黛丽", {"will": 3, "spirit": 15},
       ability={"kind": "debuff", "element": "order", "radius": 3.0, "range": 8.0, "icon": "ab_curse",
                "params": {"effect": "confuse", "duration": 6.0}})

wonder("wnd_bottle", "奴役之瓶", "hands", 4, 2400,
       "染上偏暗色彩的透明玻璃瓶，瓶口蒙着一层浮动光芒的雾气。",
       "会传出「投入一百枚金币，就可以实现一个愿望」的声音；一旦真的投入，就等于自行打开心智体之门，会被瓶子操纵成为奴隶。",
       "它一直在等你投币。",
       "克莱恩", {"spirit": 20},
       ability={"kind": "mind", "element": "mind", "radius": 2.0, "range": 7.0, "icon": "ab_chains",
                "params": {"effect": "enslave", "duration": 6.0}})

wonder("wnd_carpet", "精灵飞毯", "hands", 3, 1800,
       "孔雀蓝色的地毯，其上有诸多神秘奇异的图案。",
       "默念精灵语「飞行」后猛然绷紧，可载多人悬浮和飞行。",
       "面积大不便携带、速度慢容易成为靶子。",
       "亨特利→达尼兹", {"agi": 2},
       ability={"kind": "movement", "element": "nature", "icon": "ab_wind",
                "params": {"duration": 8.0, "speed": 1.6}})

wonder("wnd_whip", "精神之鞭", "accessory", 3, 1500,
       "黑铁色戒指，顶端有一个尖刺般的凸起，沾着陈旧血迹。",
       "能对敌人造成极大的难以遏制的精神伤害，并加强对各类武器的掌握。",
       "佩戴时始终处于头痛状态，恨不得用脑袋去撞墙。",
       "夏尔夫→阿尔杰", {"atk": 6},
       ability={"kind": "damage", "element": "mind", "radius": 1.5, "range": 7.0, "power": 1.8,
                "icon": "ab_mind", "params": {"effect": "pierce_spirit"}})

wonder("wnd_green", "绿华", "accessory", 2, 700,
       "镶嵌绿宝石的铂金戒指。",
       "开启后能治愈不算严重的疾病和伤势。",
       "招惹蚊虫。",
       "恩佐→克莱恩→阿尔杰", {"hp": 20},
       ability={"kind": "heal", "element": "nature", "icon": "ab_heal",
                "params": {"ratio": 0.25}})

wonder("wnd_bag", "旅行者的行囊", "hands", 3, 2000,
       "黑色的口袋，表面看只能插入一只成年男子的手掌。",
       "内部有莫雷蒂家最早在廷根租住的两居室大小，可存放物品；本质是灵界中被扭曲隐藏的一片区域的出入口。",
       "内部的封印物、神奇物品的负面效果同样会影响携带者；必须每隔一段时间加固「空间隐藏」，否则会逐渐失效。",
       "布提斯→休", {"spirit": 10},
       ability={"kind": "utility", "element": "spatial", "icon": "ab_rift",
                "params": {"effect": "store"}})

wonder("wnd_brooch", "正值胸针", "accessory", 2, 800,
       "黄金铸就的胸针。",
       "可以制造神圣的阳光或是点燃材料。",
       "戴太久会让人出现狂热状态；只要戴上，就会在战斗中失去一些不道德的想法。",
       "奥萝尔·李", {"int": 2},
       ability={"kind": "damage", "element": "holy", "radius": 2.0, "range": 7.0, "power": 1.4,
                "icon": "ab_holy", "params": {"effect": "sunlight"}})

wonder("wnd_punish", "惩戒之戒", "accessory", 3, 1700,
       "一枚暗金色的戒指，戒面刻着审判之剑。",
       "在五米内刺穿目标的精神体，带来巨大痛苦并让他暂时失去反抗意识——在中低序列，能无视防御直接攻击灵体的能力很少。",
       "长期佩戴会变得暴躁、嗜血、残忍和冲动；一小时内使用超过三次会导致人格异化；不佩戴时进入它五米范围会遭受无差别精神刺穿。封印方式：放入金属制成的、有使用价值的钱币堆里。",
       "芙兰卡", {"atk": 5, "will": 2},
       ability={"kind": "damage", "element": "order", "radius": 1.5, "range": 5.0, "power": 1.7,
                "icon": "ab_seal", "params": {"effect": "pierce_spirit"}})

# ================================================================ 非凡武器（有使用期限）
wonder("wpn_axe", "飓风之斧", "weapon", 3, 2200,
       "通体铁黑、厚实坚固，斧面嵌着象征符号与魔法标识，化成闪电与飓风般的花纹。",
       "提高使用者的动作频率和奔跑速度，有 15% 几率使敌人麻痹，有 5% 几率制造出一道闪电；雷暴雨中闪电概率最高提升至 50%。",
       "武器的效果还能维持不超过一年。",
       "戴里克", {"atk": 24}, weapon=True, dmg_type="lightning", power=1.4, expire_days=365,
       ability={"kind": "damage", "element": "lightning", "radius": 2.5, "range": 4.0, "power": 1.9,
                "icon": "ab_lightning", "params": {"effect": "stun"}})

wonder("wpn_toxin", "剧毒之刃", "weapon", 3, 1500,
       "一把短刀，刃口泛着不祥的暗绿。",
       "为每一次伤害附加随机的剧毒。",
       "会导致医疗失效，并累积醉酒的感觉。",
       "夏尔夫→阿尔杰", {"atk": 18}, weapon=True, dmg_type="poison", power=1.2, expire_days=365,
       ability={"kind": "dot", "element": "poison", "radius": 1.5, "range": 3.0, "power": 1.3,
                "icon": "ab_poison", "params": {"duration": 8.0}})

wonder("wpn_gargoyle", "石像鬼眼镜", "accessory", 3, 1600,
       "一副镜片呈灰白色的眼镜。",
       "只要出现目光交触，就能让目标浑身麻痹，像被石化一样。",
       "戴着照镜子会让自己也麻痹；身体将变得沉重、行动不够敏捷。",
       "阿尔杰", {"def": 4}, expire_days=540,
       ability={"kind": "control", "element": "physical", "radius": 1.5, "range": 9.0, "icon": "ab_eye",
                "params": {"effect": "petrify", "duration": 4.0}})

wonder("wpn_harris", "哈里斯刺剑", "weapon", 4, 3600,
       "通体铁黑，尖端吸聚周围光亮，化为了黑沉一点。",
       "为刺中的事物带来绝对的毁灭。",
       "它并不对应哪条途径，是相似特性无规律聚合的产物。",
       "路德维尔", {"atk": 30}, weapon=True, dmg_type="physical", power=1.6, expire_days=730,
       ability={"kind": "damage", "element": "death", "radius": 1.5, "range": 3.5, "power": 2.6,
                "icon": "ab_bone", "params": {"effect": "destroy"}})

wonder("wpn_cold", "阴冷之刃", "weapon", 3, 1800,
       "透明到近乎无形的三棱刺。",
       "凡被命中的人哪怕只是碰到，都将陷入冰冻般的僵硬，连思绪都不受控制；战斗持续下去，敌人即使未直接接触也会逐渐念头变缓、动作顿涩。",
       "让携带者身体一点点失去温度、往死灵方向转变，超过时间限制后不可逆转。",
       "休·迪尔查", {"atk": 20}, weapon=True, dmg_type="ice", power=1.3, expire_days=365,
       ability={"kind": "control", "element": "ice", "radius": 2.0, "range": 3.0, "icon": "ab_ice",
                "params": {"effect": "freeze", "duration": 3.0}})

wonder("wpn_fang", "死亡短牙", "weapon", 3, 2000,
       "一枚惨白的短牙状利刃。",
       "拥有致命攻击类的非凡能力。",
       "每次使用后短牙会变得更渴。",
       "安德森", {"atk": 22}, weapon=True, dmg_type="death", power=1.5, expire_days=365,
       ability={"kind": "damage", "element": "death", "radius": 1.5, "range": 3.0, "power": 2.4,
                "icon": "ab_bone", "params": {"effect": "weak_point"}})

wonder("wpn_rivelle", "里维尔的绝望嘶喊", "weapon", 4, 4200,
       "一把转轮手枪，枪身上刻着扭曲的嘴。",
       "无需子弹也能发射，每一枪都有很大威力；能一两秒内连续射击如同缩小的机枪；被命中的目标会承受里维尔死前绝望的嘶吼，出现痛苦、眩晕、迷糊等状态。",
       "持有者时不时听见绝望的嘶喊，对没有神性的生物来说很容易因此失控、疯狂、精神撕裂。",
       "丘纳斯·科尔格→克莱恩", {"atk": 32}, weapon=True, dmg_type="mind", power=1.7, expire_days=730,
       ability={"kind": "damage", "element": "mind", "radius": 4.0, "range": 11.0, "power": 2.2,
                "icon": "ab_mind", "params": {"effect": "scream"}})

wonder("wpn_slow", "缓慢之鞭", "weapon", 2, 1200,
       "一条看似普通的皮鞭，鞭梢缠着无形的丝。",
       "不断制造无形的束缚，一点点影响对手，让他的动作逐渐迟缓，战斗越久效果越明显。",
       "不能影响灵体类生物。",
       "（仿制）", {"atk": 14}, weapon=True, dmg_type="physical", power=1.1, expire_days=365,
       ability={"kind": "debuff", "element": "time", "radius": 2.5, "range": 5.0, "icon": "ab_clock",
                "params": {"effect": "slow", "duration": 8.0}})

wonder("wpn_rune", "符文钢剑", "weapon", 3, 500,
       "由永恒烈阳教会制造，剑身刻满太阳领域的符号。",
       "带有净化和驱邪效果，是水鬼、怨魂、活尸等不死生物的克星；除非凡能力外，锋利度也足够杀人。",
       "还能使用三年。",
       "永恒烈阳教会", {"atk": 20}, weapon=True, dmg_type="holy", power=1.3, expire_days=1095,
       ability={"kind": "damage", "element": "holy", "radius": 2.0, "range": 3.5, "power": 1.8,
                "icon": "ab_holy", "params": {"effect": "purify"}})

wonder("wpn_silver", "堕落水银（猎命刀）", "weapon", 4, 3800,
       "邪异的银黑色短刀，略有正常匕首两倍长，表面覆盖层层奇异花纹。",
       "直接用血肉触碰它的大部分生灵会逐渐变成活尸、失去自我；被它划伤流血的人会被它以交换的方式猎走少许命运。",
       "非凡能力还能维持半年；持刀人属于它的傀儡「持刀人」。",
       "卢米安·李", {"atk": 28}, weapon=True, dmg_type="blood", power=1.6, expire_days=180,
       ability={"kind": "drain", "element": "blood", "radius": 1.5, "range": 3.0, "power": 1.8,
                "icon": "ab_drain", "params": {"ratio": 0.4}})

wonder("wpn_harvest", "丰收祭", "weapon", 4, 3400,
       "漆黑、锋利、邪恶，半人高的镰刃。",
       "拥有锋利的特质，只要给目标留下伤口、染上血液，就能持续吸取对方的生命。",
       "携带时需放进木匣。",
       "罗杰→卢米安", {"atk": 26}, weapon=True, dmg_type="blood", power=1.5, expire_days=540,
       ability={"kind": "drain", "element": "blood", "radius": 2.0, "range": 3.5, "power": 1.6,
                "icon": "ab_drain", "params": {"ratio": 0.3}})

wonder("wpn_branch", "暗影之树树枝", "weapon", 4, 3000,
       "暗影之树的一截枝干，握在手里像握着一团影子。",
       "不具备神性的攻击都无法损伤它；命中目标后还可能引发他的某种欲望。",
       "不能一直携带，否则各种欲望都会逐渐失控，对服食魔药的非凡者来说很危险。",
       "卢米安", {"atk": 24}, weapon=True, dmg_type="shadow", power=1.4, expire_days=540,
       ability={"kind": "curse", "element": "shadow", "radius": 2.0, "range": 3.5, "icon": "ab_curse",
                "params": {"effect": "desire", "duration": 8.0}})

wonder("wpn_cannon", "净化之炮", "weapon", 5, 9000,
       "炮管上符号与花纹层叠，流转着微弱但纯净光芒的主炮，附有巨大化、多次化的符咒。",
       "每一发都是被巨大化、多次化的净化，射程与范围惊人。",
       "只能使用十次，之后需要六位「光之祭司」举行仪式向神灵祈求，重新填满灵性。",
       "（教会重器）", {"atk": 45}, weapon=True, dmg_type="holy", power=2.4, expire_days=3650,
       ability={"kind": "damage", "element": "holy", "radius": 5.0, "range": 12.0, "power": 3.4,
                "icon": "ab_holy", "params": {"effect": "purify"}})

# ================================================================ 灵性符咒
talisman("tal_sleep", "沉眠符咒", "low",
         "黑夜教会的常见低阶符咒，效果类似午夜诗人的吟唱，能让人宁静、让人入睡。",
         {"kind": "control", "element": "shadow", "radius": 3.0, "range": 8.0, "icon": "ab_dream",
          "params": {"effect": "sleep", "duration": 5.0}},
         "夜啊，归于静。", life_days=14, dust=20, spirit=15)

talisman("tal_soul", "安魂符咒", "low",
         "黑夜教会的常见低阶符咒，能够安抚鬼魂、幽影、僵尸和水鬼，一定程度上对付怨魂和恶灵。",
         {"kind": "dispel", "element": "death", "radius": 4.0, "range": 8.0, "icon": "ab_bone",
          "params": {"effect": "calm_undead"}},
         "归于安眠吧。", life_days=14, dust=20, spirit=15)

talisman("tal_dream", "梦境符咒", "low",
         "黑夜教会的常见低阶符咒，效果类似梦魇，帮助施术者进入目标的梦境。",
         {"kind": "dream", "element": "mind", "radius": 2.0, "range": 8.0, "icon": "ab_dream",
          "params": {"duration": 6.0}},
         "梦啊，敞开你的门。", life_days=14, dust=20, spirit=15)

talisman("tal_sunfire", "阳炎符咒", "mid",
         "相对比较高级的太阳领域符咒，爆发出强烈的阳炎；效果能维持一年才衰减。",
         {"kind": "damage", "element": "fire", "radius": 4.0, "range": 9.0, "power": 2.6,
          "icon": "ab_fire", "params": {"effect": "sunfire"}},
         "太阳！", life_days=365, dust=80, spirit=30)

talisman("tal_purify", "净化符咒", "low",
         "铭刻有太阳领域的标识和符号，能有效净化鬼魂类怪物，伤害到较为强力的怨魂和幽影。",
         {"kind": "damage", "element": "holy", "radius": 3.0, "range": 8.0, "power": 1.6,
          "icon": "ab_holy", "params": {"effect": "purify"}},
         "光！", life_days=14, dust=25, spirit=18)

talisman("tal_hunt", "猎魔符咒", "low",
         "铭刻有太阳领域的标识和符号，针对污秽堕落类生物。",
         {"kind": "damage", "element": "holy", "radius": 2.0, "range": 8.0, "power": 1.8,
          "icon": "ab_holy", "params": {"effect": "hunt"}},
         "以光为刃。", life_days=14, dust=25, spirit=18)

talisman("tal_exorcise", "驱邪符咒", "low",
         "铭刻有太阳领域的标识和符号，较为克制邪异类怪物。",
         {"kind": "damage", "element": "holy", "radius": 2.5, "range": 8.0, "power": 1.6,
          "icon": "ab_holy", "params": {"effect": "exorcise"}},
         "邪祟退散。", life_days=14, dust=25, spirit=18)

talisman("tal_filth", "污秽之语符咒", "mid",
         "铁黑色符咒。让对手倾听到可怕的嘶吼、感染上疯狂；抵御力强的人或许会得到好处，代价是成为真实造物主的虔诚信徒，弱的则当场崩溃惨死。",
         {"kind": "curse", "element": "chaos", "radius": 3.0, "range": 8.0, "icon": "ab_curse",
          "params": {"effect": "madness", "duration": 10.0}},
         "……（污秽的嘶吼）", life_days=30, dust=60, spirit=25)

talisman("tal_scream", "尖啸符咒", "low",
         "黑铁色符咒。能形成海啸般的无形音浪，让范围内的目标轻则震撼、流鼻血，重则直接抽搐倒下。",
         {"kind": "mind", "element": "mind", "radius": 4.5, "range": 6.0, "icon": "ab_mind",
          "params": {"effect": "stun", "duration": 3.0}},
         "啊——！", life_days=14, dust=25, spirit=18)

talisman("tal_ninth", "第九律符咒", "high",
         "审判者途径的暗金色符咒，上面有「审判之剑」等象征符号与密密麻麻的魔法标识。给予少量灵性即可呈现威严，能为目标指定必要的限制，让他不得不承受极端不利的状况。",
         {"kind": "control", "element": "order", "radius": 4.0, "range": 9.0, "icon": "ab_seal",
          "params": {"effect": "restrict", "duration": 6.0}},
         "律！", life_days=90, dust=300, spirit=45, seq_need=4)

talisman("tal_shock", "电击符咒", "low",
         "水手途径的符咒，迸发一道刺目的闪电。",
         {"kind": "damage", "element": "lightning", "radius": 2.0, "range": 9.0, "power": 1.7,
          "icon": "ab_lightning", "params": {"effect": "shock"}},
         "雷！", life_days=14, dust=25, spirit=18)

talisman("tal_float", "浮空符咒", "low",
         "水手途径的白锡制符咒，瞬间产生狂风托着自己飞到四五米高的地方。",
         {"kind": "movement", "element": "nature", "icon": "ab_wind",
          "params": {"duration": 8.0, "speed": 1.5}},
         "起。", life_days=14, dust=20, spirit=15)

talisman("tal_water", "造水符咒", "low",
         "水手途径的符咒，可以制造清水。",
         {"kind": "utility", "element": "nature", "icon": "ab_wind",
          "params": {"effect": "water"}},
         "水。", life_days=14, dust=15, spirit=10)

talisman("tal_sea", "海底生物亲近符咒", "low",
         "水手途径的白锡制符咒，一定时间内得到海底生物的亲近，与对方进行粗浅的精神交流。",
         {"kind": "divination", "element": "nature", "radius": 8.0, "icon": "ab_eye",
          "params": {"effect": "sea_friend"}},
         "海之友。", life_days=14, dust=20, spirit=15)

talisman("tal_breath", "水下呼吸符咒", "low",
         "水手途径的符咒，使用者可以在水里呼吸。",
         {"kind": "buff", "element": "nature", "icon": "ab_wind",
          "params": {"mods": [{"stat": "agi", "mode": "flat", "value": 2}], "duration": 60.0}},
         "息。", life_days=14, dust=20, spirit=15)

talisman("tal_fate", "窃运者符咒", "high",
         "用「时之虫」制成的偷盗者途径半神级高级符咒，黑水晶卡般，嫁接命运：把目标之后一段时间的命运嫁接到自己身上——敌人快杀死你时使用，死的就是他自己。",
         {"kind": "revive", "element": "time", "icon": "ab_clock",
          "params": {"hp_ratio": 0.6}},
         "此命归我。", life_days=30, dust=400, spirit=50, seq_need=4)

talisman("tal_deceive", "欺瞒符咒", "high",
         "可以误导敌人，让他出现判断上的错误，甚至能欺诈规则。",
         {"kind": "debuff", "element": "chaos", "radius": 4.0, "range": 9.0, "icon": "ab_curse",
          "params": {"effect": "deceive", "duration": 8.0}},
         "你所见皆非真。", life_days=30, dust=350, spirit=45, seq_need=4)

talisman("tal_parasite", "寄生符咒", "high",
         "用「时之虫」制成的偷盗者途径序列4符咒。可以制造存活周期不长的「时之虫」，悄然寄生于目标体内，由使用符咒者操纵。",
         {"kind": "puppeteer", "element": "time", "radius": 1.5, "range": 8.0, "icon": "ab_chains",
          "params": {"duration": 6.0}},
         "寄。", life_days=30, dust=350, spirit=45, seq_need=4)

talisman("tal_strip", "剥夺符咒", "high",
         "能窃取目标之前使用过的三种非凡能力，从最近那次开始依次回溯。",
         {"kind": "dispel", "element": "time", "radius": 3.0, "range": 8.0, "icon": "ab_dispel",
          "params": {"effect": "strip"}},
         "还来。", life_days=30, dust=350, spirit=45, seq_need=4)

talisman("tal_age", "衰老符咒", "high",
         "若是能确切影响到敌人，能让他流逝大量生命，进入衰老状态。",
         {"kind": "dot", "element": "time", "radius": 2.0, "range": 8.0, "power": 2.2,
          "icon": "ab_clock", "params": {"duration": 10.0}},
         "岁月。", life_days=30, dust=350, spirit=45, seq_need=4)

talisman("tal_yesterday", "昨日重现符咒", "high",
         "用「灵之虫」制成的占卜家途径序列3符咒，长方形钻石，能从历史中的自己借力量。",
         {"kind": "buff", "element": "time", "icon": "ab_clock",
          "params": {"mods": [{"stat": "atk", "mode": "pct", "value": 0.4},
                              {"stat": "def", "mode": "pct", "value": 0.3}], "duration": 15.0}},
         "昨日之我。", life_days=30, dust=400, spirit=50, seq_need=3)

talisman("tal_spirit", "控灵符咒", "high",
         "用「灵之虫」制成的占卜家途径序列4符咒。被击中的目标立刻陷入麻痹，依灵体强度维持不同时间，哪怕序列3的圣者也会有一两秒僵硬。",
         {"kind": "control", "element": "death", "radius": 2.5, "range": 8.0, "icon": "ab_chains",
          "params": {"effect": "stun", "duration": 4.0}},
         "灵，止。", life_days=30, dust=350, spirit=45, seq_need=4)

talisman("tal_tongue", "通晓语言符咒", "low",
         "阅读者途径的黄铜符咒，具备自动翻译的功能。",
         {"kind": "divination", "element": "truth", "radius": 6.0, "icon": "ab_book",
          "params": {"effect": "translate"}},
         "言。", life_days=14, dust=20, spirit=15)

talisman("tal_teleport", "传送符咒", "mid",
         "根据花纹、标识和符号制作的学徒途径序列5旅行家符咒，能进行传送。",
         {"kind": "teleport", "element": "spatial", "icon": "ab_rift",
          "params": {"distance": 14.0}},
         "门。", life_days=30, dust=120, spirit=35, seq_need=6)

# ================================================================ 特殊子弹（铭刻完整符咒）
AMMO = [
    {"id": "ammo_exorcism", "name": "驱邪子弹", "category": "ammo", "category_label": "弹药",
     "desc": "铭刻有太阳领域的标识和符号，形成了完整的符咒，较为克制邪异类怪物。",
     "rarity": 2, "price": 26, "max_stack": 60, "tags": ["ammo", "exorcism"],
     "ammo_kind": "exorcism", "element": "holy"},
]

# ================================================================ 写盘
items = json.load(open(ITEMS, encoding="utf-8"))
if isinstance(items, dict):
    items = items.get("items", items)
by_id = {str(i.get("id")): i for i in items}
added = 0
for d in W + T + AMMO:
    if str(d["id"]) in by_id:
        by_id[str(d["id"])].update(d)
    else:
        items.append(d)
        by_id[str(d["id"])] = d
        added += 1
json.dump(items, open(ITEMS, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("非凡物品/武器 %d，符咒 %d，特殊子弹 %d，新增 %d，总物品 %d" % (len(W), len(T), len(AMMO), added, len(items)))
