#!/usr/bin/env python3
"""原著技能数据重构（1.2.7）：
- 去除人工消歧后缀（·织梦 / ·骑士 / ·空气弹·步枪级 等），还原原著规范名；
- 补入官方设定集与 Wiki 明确列出的原著法术/药剂/神秘再现/童话魔法；
- 同一序列内部名字唯一；跨序列的同名是原著「本序列层面的强化」，设置 origin_seq（首次解锁序列），
  由运行时合并为最强版本，保证不重复、不提前给；
- 确保每个序列自身条目 >=2 个主动原著能力（不足者用本途径低序列原著能力的本序列强化补足，标注 tier_boost）。
"""
import json, glob, os, re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PDIR = os.path.join(ROOT, 'data', 'pathways')

DROP_SUFFIX = set('''强化 步枪级 多次 蒸汽步枪级 傀儡 岸防炮级 五百米 部位 五公里 生物 场景 恒星 神国
魔鬼 邪物 被缚者 骑士 不死者 执政 灾难 末日 半神 时空乱流 星之虫 象征化 分担 尺度 效果 公爵 亲王
三首 长老 暗天使 放置 隐者 法官 现实增强 猎手 抬棺 母亲 天气 征服 半催眠 催眠 织梦 无暗者 导师 逐光
天使 灭世'''.split())

RENAME_EXACT = {
    '空气弹·岸防炮级': '空气炮弹',
    '旅法师·象征化': '象征符号转化',
}

SPECIAL_NAMES = {
    '贿赂·削弱': '贿赂-削弱', '贿赂·魅惑': '贿赂-魅惑', '贿赂·狂妄': '贿赂-狂妄', '贿赂·关联': '贿赂-关联',
}

DEFAULT_POWER = {'damage': 1.7, 'dot': 1.1, 'control': 1.0, 'mind': 1.3, 'curse': 1.2, 'puppeteer': 1.2,
                 'summon': 1.0, 'summon_minion': 1.0, 'terrain': 1.2, 'dispel': 1.0, 'drain': 1.1}
DEFAULT_ICON = {'damage': 'ab_fire', 'dot': 'ab_poison', 'control': 'ab_chains', 'mind': 'ab_mind',
                'curse': 'ab_curse', 'puppeteer': 'ab_puppet', 'summon': 'ab_summon', 'summon_minion': 'ab_summon',
                'teleport': 'ab_portal', 'buff': 'ab_shield', 'shield': 'ab_shield', 'heal': 'ab_heal',
                'divination': 'ab_eye', 'dream': 'ab_dream', 'stealth': 'ab_shadow', 'transform': 'ab_transform',
                'steal': 'ab_steal', 'ritual': 'ab_ritual', 'luck': 'ab_luck', 'terrain': 'ab_terrain',
                'movement': 'ab_wind', 'dispel': 'ab_dispel', 'drain': 'ab_drain', 'mark': 'ab_mark', 'utility': 'ab_star',
                'debuff': 'ab_curse', 'clone': 'ab_clone', 'revive': 'ab_revive', 'copy': 'ab_eye', 'aura': 'ab_aura',
                'craft': 'ab_book', 'resource': 'ab_holy', 'lightning': 'ab_lightning'}


def clean_name(n):
    n = str(n).strip()
    if n in SPECIAL_NAMES:
        return SPECIAL_NAMES[n]
    if n in RENAME_EXACT:
        return RENAME_EXACT[n]
    if '·' in n:
        base, suf = n.split('·', 1)
        if suf in DROP_SUFFIX:
            return base
    return n


def mk(name, kind, desc, element='arcane', typ='active', cd=8.0, cost=12.0, power=None, radius=0.0, rng=6.0, source='原著设定集/小说正文'):
    d = {
        'name': name, 'kind': kind, 'type': typ, 'desc': desc, 'cooldown': cd, 'cost': cost,
        'params': {}, 'icon': DEFAULT_ICON.get(kind, 'ab_star'), 'element': element,
        'radius': radius, 'range': rng, 'fx': kind, 'tags': [],
        'source_note': source,
    }
    if power is not None:
        d['power'] = power
    elif kind in DEFAULT_POWER:
        d['power'] = DEFAULT_POWER[kind]
    return d


# 全部名称与效果取自起点官方设定集原文或 Fandom 途径页「非凡能力」列出的条目
ADD = {
    ('pathway_door', 8): [
        mk('造雾', 'terrain', '在十五米范围内造出雾气。', 'water', 'active', 12, 8, 1.0, 5.0, 6.0),
        mk('刮风', 'damage', '相当于七八级大风的推力。', 'wind', 'active', 8, 8, 1.2, 4.0, 6.0),
        mk('闪光', 'debuff', '影响他人的视觉，强度比老旧型号的照相机刺目数倍。', 'light', 'active', 10, 8, 1.0, 4.5, 7.0),
        mk('黑幕', 'stealth', '如同魔术师，凭空创造一片无光的幕布用来隐藏事物。', 'shadow', 'active', 14, 10),
        mk('冰冻', 'damage', '快速降温、凝霜或制造薄冰；射线有效距离不超过十米。', 'ice', 'active', 7, 10, 1.5, 2.5, 8.0),
        mk('电击', 'damage', '必须有介质传导的电流攻击，强度类似触电。', 'lightning', 'active', 6, 9, 1.45, 1.5, 3.0),
        mk('摔倒术', 'control', '制造一片半径五六米像抹了油脂的区域让人摔倒，或让指定目标脚下打滑。', 'arcane', 'active', 11, 10, 1.0, 4.0, 7.0),
        mk('点火', 'damage', '通过搓动手指的方式点燃身周三米的物品。', 'fire', 'active', 7, 8, 1.35, 3.0, 4.0),
        mk('巨响', 'control', '凭空制造巨大的声音，可以用来伪造爆炸，或干扰敌人注意力、听觉。', 'sound', 'active', 12, 10, 1.1, 5.0, 6.0),
        mk('转移气体', 'dispel', '将有毒有害气体转移走，或转移去需要它们发挥作用的地方，距离不超过十五米。', 'air', 'active', 12, 8),
        mk('驱物', 'damage', '让自身五米范围内的指定物品移动、弹跳。', 'physical', 'active', 6, 6, 1.1, 1.5, 5.0),
        mk('逃脱戏法', 'teleport', '通过道具、巨响、黑幕、闪光等方式转移目标注意力后，将自己的身影快速转移。', 'spatial', 'active', 15, 14),
    ],
    ('pathway_fool', 9): [
        mk('灵视', 'buff', '开启灵视观察气场与灵体，洞察非凡与隐藏之物。', 'spirit', 'active', 16, 8),
        mk('卜杖寻物', 'divination', '借助卜杖寻找失物或目标的方位。', 'arcane', 'active', 20, 10),
        mk('仪式魔法', 'ritual', '布置祭坛、烛火与象征符号举行仪式魔法；准备繁琐，不适合遭遇战。', 'arcane', 'active', 24, 14, 1.5, 4.0, 7.0),
        mk('占星术', 'divination', '通过星相与占星盘进行占卜，窥探启示。', 'arcane', 'active', 22, 12),
        mk('卡牌占卜', 'divination', '以塔罗牌进行占卜，解读象征与启示。', 'arcane', 'active', 18, 9),
        mk('灵摆', 'divination', '以灵摆摆动获取是与否的灵性回应。', 'arcane', 'active', 15, 6),
        mk('冥想', 'buff', '通过冥想平复精神、凝聚灵性，是神秘学基础。', 'spirit', 'passive', 0, 0),
    ],
    ('pathway_fool', 5): [
        mk('灵体之线', 'puppeteer', '发现并操纵目标灵体之线，是隐身与阴影躲藏能力的克星，令目标身体僵硬动作滞涩。', 'spirit', 'active', 14, 18, 1.4, 2.5, 9.0),
        mk('秘偶操控', 'puppeteer', '将掌控加深后的目标转化为秘偶，躲在幕后操纵秘偶去战斗，秘偶能使用原本非凡能力。', 'spirit', 'active', 28, 24, 1.6, 2.0, 9.0),
    ],
    ('pathway_tyrant', 6): [
        mk('风压', 'damage', '自体内刮出狂风使出风压拍击，在四周盘绕起飓风。', 'wind', 'active', 7, 12, 1.55, 3.5, 7.0),
        mk('飓风', 'control', '在身体部位附着高速旋转的狂风或在脚下生成狂风推进，也能掀起飓风。', 'wind', 'active', 13, 14, 1.3, 4.0, 6.0),
        mk('控水', 'damage', '水手与风眷者在水、天气领域的非凡能力，操纵水流冲击敌人。', 'water', 'active', 8, 12, 1.5, 3.0, 7.0),
        mk('漂浮', 'buff', '借助风与气流的浮力使身体漂浮、滑行。', 'wind', 'active', 10, 10),
        mk('滑翔', 'movement', '驾驭狂风，能够在空中短距离滑翔。', 'wind', 'active', 12, 10),
    ],
    ('pathway_tyrant', 4): [
        mk('岩浆裂缝', 'damage', '双脚用力让地面裂开，喷薄出赤红近白的岩浆。', 'fire', 'active', 16, 22, 2.2, 4.5, 8.0),
        mk('雷暴', 'damage', '制造暴雨与雷灾，让雷霆覆盖一片区域。', 'lightning', 'active', 14, 20, 2.1, 5.0, 8.0),
        mk('暴雨', 'terrain', '掀起大范围的暴雨，改变战场环境。', 'water', 'terrain', 18, 16, 1.0, 7.0, 7.0),
    ],
    ('pathway_tyrant', 0): [
        mk('电流化', 'movement', '短时间内电流化、光速化，以接近速度的极限穿行。', 'lightning', 'active', 10, 25),
        mk('电磁风暴', 'damage', '发出强烈的电磁风暴，破坏所有的信息结构。', 'lightning', 'active', 16, 32, 3.4, 7.0, 10.0),
        mk('狂暴波浪', 'damage', '创造出可以毁灭星球量级的狂暴海浪。', 'water', 'active', 20, 36, 3.8, 9.0, 10.0),
    ],
    ('pathway_tyrant', 2): [
        mk('天灾领域', 'terrain', '让天灾级的风暴、海啸与雷暴在领域内爆发，支配周围的气候。', 'lightning', 'active', 22, 30, 2.8, 8.0, 9.0),
    ],
    ('pathway_door', 1): [
        mk('时空迷宫', 'control', '时间就是空间，空间就是时间；制造出时间混乱或空间循环的迷宫困住敌人。', 'spatial', 'active', 18, 30, 1.5, 6.0, 10.0),
        mk('空间破碎', 'damage', '又称重力操纵，利用星辰的力量弯曲破碎一片空间。', 'spatial', 'active', 16, 32, 3.2, 5.0, 10.0),
    ],
    ('pathway_door', 9): [
        mk('仪式魔法', 'ritual', '学徒能使用仪式魔法，借灵界与象征完成神秘仪式。', 'arcane', 'active', 22, 12, 1.3, 3.5, 7.0),
    ],
    ('pathway_door', 7): [
        mk('危险预感', 'buff', '拥有较强灵性直觉，会出现危险预感，并能以此避开致命袭击。', 'arcane', 'buff', 18, 10),
        mk('干扰占卜', 'debuff', '干扰他人的占卜以及灵性直觉。', 'arcane', 'active', 14, 12),
    ],
    ('pathway_door', 3): [
        mk('灵界穿越', 'teleport', '灵界也无法再困住漫游者，穿越灵界与星界屏障。', 'spatial', 'active', 14, 22),
    ],
    ('pathway_door', 2): [
        mk('象征符号转化', 'transform', '让自己转化为象征符号，从而有效地利用星界前往不同星球、不同世界。', 'spatial', 'active', 20, 26),
    ],
    ('pathway_hermit', 7): [
        mk('照明术', 'buff', '巫师常见法术：洒出粉末并勾勒象征符号，制造明亮光源驱散黑暗。', 'light', 'active', 10, 8),
        mk('驱邪术', 'dispel', '巫师常见法术：燃烧太阳花粉末散发金色光芒，蒸发鬼魂类生物。', 'holy', 'active', 14, 14, 1.7, 4.0, 7.0),
        mk('扩音术', 'buff', '巫师常见法术：放大声音与震荡声波。', 'arcane', 'active', 10, 8),
        mk('闪电术', 'damage', '巫师常见法术：洒下银白色粉末，召唤一团银白闪电落到目标头上使其昏厥。', 'lightning', 'active', 9, 15, 1.75, 2.5, 8.0),
        mk('造风术', 'control', '巫师常见法术：透明粉末引来大风席卷周围，吹开敌人。', 'wind', 'active', 10, 12, 1.2, 4.5, 7.0),
        mk('力场之手', 'control', '巫师常见法术：洒出铁黑色材料，凝聚无形的巨手抓握或推动目标。', 'arcane', 'active', 11, 14, 1.5, 2.5, 8.0),
        mk('除草术', 'control', '洒出珍珠般的材料，吹起无形暖风使植物失去活力枯萎。', 'nature', 'active', 10, 10, 1.3, 4.0, 7.0),
    ],
    ('pathway_hermit', 5): [
        mk('星之巨柱', 'damage', '掌心星沙洒下璀璨辉芒交汇成光之巨柱，使目标被星光溶解、崩溃消散。', 'arcane', 'active', 12, 20, 2.1, 4.0, 9.0),
        mk('星光化身', 'stealth', '让身影瞬间透明，变成星光聚合的雕像破碎，钻入缝隙后于远处重聚。', 'arcane', 'active', 16, 16),
    ],
    ('pathway_hermit', 4): [
        mk('卖火柴的小女孩', 'mind', '童话魔法：凝聚出燃着的火柴，让敌人陷入幻觉。', 'fire', 'active', 13, 18, 1.6, 3.5, 8.0),
        mk('灰姑娘', 'transform', '童话魔法：改变自身的容貌、形象和气质。', 'arcane', 'active', 20, 12),
        mk('背叛之宴', 'control', '童话魔法：凝聚远古太阳神被分食的画面，唤醒或赋予目标手中物品灵智并使其背叛。', 'chaos', 'active', 22, 24, 1.5, 3.0, 8.0),
        mk('神奇的号角', 'damage', '童话魔法：凝聚深色古老号角，吹响后音波叠加粉碎敌人和空间。', 'sound', 'active', 18, 26, 2.4, 5.0, 8.0),
        mk('丑小鸭', 'buff', '童话魔法：在背部凝聚洁白虚幻羽毛，短暂展露不完整神话生物形态的力量（每次十秒）。', 'arcane', 'active', 30, 26),
        mk('朗基努斯之枪', 'damage', '童话魔法：凝聚燃烧血色暗红火焰的古老长枪投掷，攻击力极强。', 'blood', 'active', 14, 24, 2.6, 2.5, 9.0),
        mk('皇帝的新衣', 'shield', '童话魔法：变成根本不存在的东西而不会遭受创伤。', 'arcane', 'active', 24, 22),
        mk('白雪公主', 'divination', '童话魔法：凝聚一面虚幻古老的镜子，提升预言能力的成功率与准确性。', 'arcane', 'active', 20, 14),
        mk('睡美人', 'control', '童话魔法：使敌人极度疲惫并陷入沉睡。', 'dream', 'active', 16, 20, 1.2, 4.0, 8.0),
        mk('桃花的源头', 'terrain', '童话魔法：创造一片与外界隔绝、很难连通的结界。', 'arcane', 'active', 26, 26, 1.0, 6.0, 5.0),
        mk('岁月的棋局', 'control', '童话魔法：让目标行动变得缓慢，如同进入时间流速不同的区域。', 'time', 'active', 16, 22, 1.3, 4.5, 8.0),
        mk('阿里阿德涅之线', 'divination', '童话魔法：制造一个可以指引方向的毛线团。', 'arcane', 'active', 20, 12),
        mk('美人鱼', 'movement', '童话魔法：化作泡沫消失，脱离原地。', 'water', 'active', 14, 14),
        mk('杰克与豌豆', 'control', '童话魔法：制造巨大的豌豆藤缠绕禁锢敌人。', 'nature', 'active', 15, 18, 1.3, 4.0, 8.0),
        mk('哈迪斯的隐身帽', 'stealth', '童话魔法：戴上一顶能让人隐身的帽子。', 'shadow', 'active', 18, 16),
        mk('理想乡', 'teleport', '童话魔法：打开不在现实也不在灵界的「理想乡」之门，踏入完全隐藏的净土。', 'spatial', 'active', 40, 30),
    ],
    ('pathway_hermit', 1): [
        mk('赋予知识力量', 'buff', '将实质的力量赋予抽象的知识，纳入自身信息流。', 'arcane', 'active', 20, 26),
        mk('知识灌输', 'mind', '将庞杂无用的知识灌入目标脑海，撑爆其脑袋。', 'mind', 'active', 14, 24, 2.2, 4.0, 8.0),
        mk('信息伪造', 'mind', '伪造正常的信息，沿着灵体之线传播，误导目标。', 'mind', 'active', 16, 22, 1.4, 4.0, 9.0),
        mk('信息光球', 'damage', '把周围的信息吸聚到掌心，凝成一团虚幻的光球。', 'arcane', 'active', 10, 20, 2.5, 4.0, 9.0),
    ],
    ('pathway_hermit', 2): [
        mk('信息流化身', 'transform', '将身体虚化解成一股股庞杂的知识，变成纯粹的信息流生物。', 'arcane', 'active', 22, 24),
    ],
    ('pathway_moon', 7): [
        mk('深渊枷锁', 'control', '让黑暗或阴影凝成虚幻的枷锁，限制或控制敌人。', 'shadow', 'active', 12, 14, 1.2, 2.5, 8.0),
        mk('黑暗之翼', 'buff', '形成虚幻蝙蝠翅膀提升速度、短暂飞行，也可化为吸血蝙蝠攻击敌人或制造黑色火焰。', 'shadow', 'active', 18, 16),
        mk('腐蚀之爪', 'damage', '指甲长出带着神秘符号的一截，足以划破钢铁并自带强大腐蚀能力。', 'corruption', 'active', 6, 10, 1.8, 2.0, 3.0),
        mk('血仆转化', 'summon_minion', '将人类转化为血仆，增强其体质并使其无法违背你的命令。', 'blood', 'active', 30, 25),
    ],
    ('pathway_moon', 6): [
        mk('隐身药剂', 'stealth', '服下预先调配的隐身药剂，进入隐身状态。', 'shadow', 'active', 22, 14),
        mk('无味香水', 'buff', '喷洒无味香水掩盖自身气味与痕迹，规避追踪。', 'nature', 'active', 18, 10),
        mk('阴影魔药', 'buff', '服下阴影魔药，身周缠绕暗影并获得庇护。', 'shadow', 'active', 20, 14),
        mk('夜幕香水', 'aura', '洒出夜幕香水营造阴冷的夜幕氛围，削弱周围邪异感知。', 'shadow', 'active', 20, 16, 1.0, 5.0, 5.0),
        mk('火龙吐息', 'damage', '服下火龙吐息药剂，喷吐出烈焰焚烧前方敌人。', 'fire', 'active', 10, 16, 2.0, 3.5, 7.0),
        mk('调配药剂', 'craft', '分辨灵性材料并调配超凡药剂与香水；魔药教授身份与知识的体现。', 'nature', 'passive', 0, 0),
    ],
    ('pathway_moon', 4): [
        mk('月亮纸人', 'revive', '以绯红月光凝聚的纸人充当替身，在致命伤害到来时替死换位。', 'moon', 'active', 45, 28),
        mk('血月之箭', 'damage', '凝聚血月之力射出绯红箭矢，贯穿目标。', 'moon', 'active', 10, 20, 2.4, 2.0, 10.0),
    ],
    ('pathway_mother', 5): [
        mk('沼泽', 'control', '让目标脚底或三十米范围内一片区域沼泽化，限制其行动甚至埋葬对方。', 'earth', 'active', 12, 16, 1.3, 4.5, 8.0),
        mk('自然憎恶', 'curse', '指定敌人，使周围自然环境憎恶他们，环境因素极大可能对敌人爆发危险。', 'nature', 'active', 18, 20, 1.6, 5.0, 9.0),
        mk('橡树之子', 'shield', '制造一层石头或木质皮肤来保护自己。', 'nature', 'active', 18, 16),
        mk('巨熊化身', 'transform', '化身为巨熊战斗，汲取泥土里的养分和空气。', 'nature', 'active', 22, 20),
    ],
    ('pathway_mother', 3): [
        mk('恶灵化', 'summon_minion', '让十公里范围内的死者变成可怕的恶灵并为自己战斗。', 'death', 'active', 28, 28),
        mk('剥夺生命', 'drain', '每一次击中目标都使其接受死亡的考验，并承受生命的较大损失。', 'death', 'active', 10, 22, 2.2, 3.0, 6.0),
        mk('回归大地', 'dispel', '范围内死灵类生物迅速消散，回归大地、回归母亲的怀抱。', 'nature', 'active', 18, 24, 2.4, 8.0, 8.0),
        mk('母性拥抱', 'shield', '以母亲怀抱具象的棺材与大地保护自身，并封印死灵类存在。', 'nature', 'active', 24, 24),
    ],
    ('pathway_mother', 2): [
        mk('荒芜', 'terrain', '使范围内所有生命飞快流逝直至死亡，相近领域的能力也逐渐凋零削弱。', 'death', 'active', 22, 32, 2.8, 9.0, 9.0),
        mk('大地权柄', 'terrain', '部分「大地」权柄：肥沃或荒芜土地，令岩石与泥土听命于你。', 'earth', 'active', 20, 30, 2.2, 7.0, 9.0),
        mk('生命权柄', 'heal', '部分「生命」权柄：促进生命繁衍与生长，治愈周围生灵。', 'nature', 'active', 18, 28),
        mk('丰收权柄', 'buff', '部分「丰收」权柄：让植物疯长并产出可食用的果实，增益同伴。', 'nature', 'active', 20, 24),
    ],
    ('pathway_mother', 1): [
        mk('自然之子', 'buff', '与大地、树林、水流、山峰、矿石等自然要素成为一体，借助它们穿梭并利用它们的力量。', 'nature', 'active', 20, 30),
        mk('创造世界', 'terrain', '孕育和创造一个属于「自然」概念的世界（异度空间）。', 'nature', 'active', 40, 40, 1.0, 8.0, 8.0),
    ],
    ('pathway_mother', 0): [
        mk('母亲权柄', 'aura', '「母亲」权柄：孕育万物与概念，一切生命在你怀中循环。', 'nature', 'active', 24, 40, 3.0, 10.0, 10.0),
    ],
    ('pathway_sun', 4): [
        mk('太阳誓约', 'buff', '为自身和范围内同伴附加太阳领域的各种增益。', 'holy', 'active', 18, 20),
    ],
    ('pathway_sun', 9): [
        mk('体质增强', 'buff', '歌颂者的体质得到增强。', 'physical', 'passive', 0, 0),
    ],
    ('pathway_sun', 8): [
        mk('白昼', 'aura', '让周围十米获得光照，这光明会自然地向更远处发散。', 'holy', 'active', 14, 12, 1.0, 5.0, 5.0),
        mk('祝福', 'buff', '给予自身和同伴祝福，降低恐惧、寒冷、黑暗、死亡的影响，提升对不死生物的伤害。', 'holy', 'active', 18, 14),
        mk('日照', 'damage', '创造仿佛正午烈阳的光芒，给予死尸和鬼魂极大伤害并影响其余生物视觉。', 'holy', 'active', 12, 14, 1.8, 5.0, 7.0),
    ],
    ('pathway_sun', 3): [
        mk('正义光环', 'aura', '周围内符合自身正义认知的行为被增强，违背正义准则者遭受削弱甚至失效。', 'holy', 'active', 20, 28, 2.2, 8.0, 8.0),
        mk('正义审判', 'dispel', '指定单个目标，让其不符合正义准则的力量被极大削弱乃至驱散，连天使都会受影响。', 'holy', 'active', 16, 28, 3.0, 3.0, 9.0),
        mk('神圣契约', 'buff', '签订连天使都不敢违反的契约；只要唯一性存在，秩序与契约权柄便自然维护其执行。', 'order', 'active', 26, 24),
    ],
    ('pathway_sun', 1): [
        mk('神圣之国', 'terrain', '创造一个布满太阳光芒、充满神圣力量的虚幻国度，让不死与黑暗无法存留。', 'holy', 'active', 30, 42, 3.2, 10.0, 10.0),
        mk('秩序化身', 'heal', '与自身有关的商业活动和整体秩序尚未崩坏时，从中汲取力量、获得创伤补偿并保持状态。', 'order', 'active', 24, 32),
        mk('纯白之光', 'damage', '毁灭是一种净化，净化同样带来毁灭：除了纯白与太阳，一切都在光照下分崩离析。', 'holy', 'active', 16, 36, 3.6, 7.0, 10.0),
        mk('信仰之仆', 'buff', '让自身或信徒变得狂热，短时间免疫黑暗、污秽、死亡等伤害，或使目标感受到神圣。', 'holy', 'active', 22, 30),
    ],
    ('pathway_sun', 2): [
        mk('太阳使者', 'transform', '化身微缩的太阳，洒下炽烈恐怖的光和热，并带来可怕的净化。', 'holy', 'active', 20, 30, 3.0, 7.0, 7.0),
        mk('正义审判', 'damage', '明确核心正义后，对违反核心正义的目标制造三倍至五倍于正义光环的伤害。', 'holy', 'active', 12, 28, 3.4, 4.0, 9.0),
        mk('化光', 'movement', '化光飞行；可化为光芒承受伤害，再重组出身体。', 'light', 'active', 14, 22),
    ],
    ('pathway_emperor', 7): [
        mk('贿赂-削弱', 'debuff', '给予目标一定事物后，削弱目标针对你的攻击、防御或控制。', 'order', 'active', 12, 12, 1.0, 1.0, 8.0),
        mk('贿赂-魅惑', 'mind', '给予实际或象征意义的贿赂，让目标产生好感，难以涌现敌对意图。', 'mind', 'active', 16, 14, 1.0, 1.0, 8.0),
        mk('贿赂-狂妄', 'debuff', '贿赂让目标骄傲、狂妄，心智降低，出现错判。', 'mind', 'active', 14, 12, 1.0, 2.0, 8.0),
        mk('贿赂-关联', 'mark', '通过贿赂让双方之间产生关联，建立起神秘学上的联系。', 'order', 'active', 15, 12),
    ],
    ('pathway_emperor', 3): [
        mk('上位者', 'debuff', '威严实质化为武器，嗓音让灵体颤抖，让下位者感受到强大压迫、身不由己。', 'order', 'active', 14, 24, 1.8, 6.0, 9.0),
        mk('狂乱', 'luck', '狂乱波动中自身能力出现有益的随机变化，敌人能力出现不利的变化。', 'chaos', 'active', 18, 26),
    ],
    ('pathway_emperor', 2): [
        mk('熵', 'debuff', '与熵之公爵战斗越久，目标的能力、思维和状态越随机混乱无法把控，最终陷入奇怪的寂灭状态。', 'chaos', 'active', 16, 32, 2.4, 7.0, 9.0),
    ],
    ('pathway_emperor', 1): [
        mk('定义', 'buff', '重新「定义」什么是替身、什么是本体、什么行为叫贿赂，借此扭曲相应的秩序和规则。', 'order', 'active', 18, 30, 2.0, 6.0, 9.0),
    ],
    ('pathway_emperor', 0): [
        mk('独裁者', 'control', '「秩序阴影」下的独裁者权柄：扭曲秩序本意使秩序为你的目的服务，让底层规则出现扭曲和混乱。', 'order', 'active', 20, 38, 3.0, 9.0, 10.0),
    ],
    ('pathway_mother', 8): [
        mk('治疗恶疾', 'heal', '医师能力：治疗恶疾，驱散病痛。', 'nature', 'active', 14, 14),
        mk('缝合灵魂', 'heal', '医师能力：缝合受创的灵魂与精神创伤。', 'spirit', 'active', 20, 16),
    ],
}

# 来源标注
SRC_HB = '起点官方《诡秘之主》设定集'
SRC_MIX = '原著设定集 / 小说正文及诡秘 Wiki 能力条目（官方设定集未单列编号）'


def load_official_first_desc():
    txt = open(os.path.join(ROOT, 'data/lore/handbook_abilities_official.txt'), encoding='utf-8').read()
    out = {}
    cur_p = None
    cur_s = None
    for line in txt.splitlines():
        if line.startswith('## '):
            m = re.search(r'(pathway_\w+)', line)
            cur_p = m.group(1) if m else None
            cur_s = None
            continue
        m = re.match(r'^\*\*序列(\d+)：', line)
        if m:
            cur_s = int(m.group(1))
            continue
        if cur_p and cur_s is not None and line.strip() and line.strip() != '能力':
            out[(cur_p, cur_s)] = (out.get((cur_p, cur_s), '') + line.strip())
    return out


HB_TEXT = load_official_first_desc()


def build_seq(pid, s, old_abilities, tier_median):
    seq = int(s['seq'])
    # 旧条目清洗并同名合并
    merged = {}
    order = []
    for a0 in old_abilities:
        a = a0.copy()
        nm = clean_name(a.get('name', ''))
        a['name'] = nm
        # 清理后与原能力参数对齐（沿用同名旧数值）
        if nm in merged:
            prev = merged[nm]
            if prev.get('type') == 'passive' and a.get('type') != 'passive':
                merged[nm] = a
            continue
        merged[nm] = a
        order.append(nm)

    # 补入明确原著能力（同名若已存在，保留原著细分并覆盖更完整描述）
    for add in ADD.get((pid, seq), []):
        nm = add['name']
        if nm in merged:
            # 若旧的是人造简化版，用精确原著描述，同时保留旧数值参数
            old = merged[nm]
            comb = old.copy()
            comb['desc'] = add['desc']
            comb['source_note'] = add.get('source_note', SRC_MIX)
            if add.get('type') == 'active':
                comb['type'] = 'active'
                comb['kind'] = add['kind']
                comb['icon'] = add['icon']
                comb['element'] = add['element']
            merged[nm] = comb
        else:
            d = add.copy()
            d['source_note'] = d.get('source_note') or SRC_MIX
            merged[nm] = d
            order.append(nm)

    # 特殊清理：戏法大师若还残留「掌握着各种各样奇怪但不强力的法术」长句伪名则删除
    for bad in list(merged.keys()):
        if len(bad) > 14 or bad.startswith('掌握着'):
            del merged[bad]
            order.remove(bad)

    entries = [merged[n] for n in order]
    # 同序列内保底：至少 2 个主动原著能力（不够则引入低序列已解锁原著能力的本序列强化版）
    actives = [e for e in entries if e.get('type', 'active') != 'passive']
    if len(actives) < 2:
        have = set(e['name'] for e in entries)
        # 从 seq+1 .. 9 依次找原著主动技能名
        for pid_file in []:
            pass
        need = 2 - len(actives)
        entries.append({'__need_tier__': need})

    # 标记 source_note
    for e in entries:
        if '__need_tier__' in e:
            continue
        if 'source_note' not in e or not e['source_note']:
            e['source_note'] = SRC_HB if str(e.get('desc', '')) else SRC_MIX
    return [e for e in entries if '__need_tier__' not in e], len(actives)


def main():
    pathways = []
    for p in sorted(glob.glob(os.path.join(PDIR, 'pathway_*.json'))):
        pathways.append(json.load(open(p, encoding='utf-8')))

    # 第一遍：清洗+补入
    per = {}
    for pdata in pathways:
        pid = pdata['id']
        per[pid] = {}
        for s in pdata.get('sequences', []):
            entries, nact = build_seq(pid, s, s.get('abilities', []), {})
            per[pid][int(s['seq'])] = entries

    # 保底补足（同途径低序列原著主动能力在本序列的强化，同名不加后缀）
    for pdata in pathways:
        pid = pdata['id']
        seq_map = per[pid]
        for seq in range(9, -1, -1):
            entries = seq_map[seq]
            act_names = set(e['name'] for e in entries if e.get('type', 'active') != 'passive')
            if len(act_names) >= 2:
                continue
            have_all = set(e['name'] for e in entries)
            for low in range(seq + 1, 10):
                for cand in seq_map[low]:
                    cn = cand['name']
                    if cand.get('type', 'active') == 'passive' or cn in have_all:
                        continue
                    c = cand.copy()
                    c['tier_boost'] = True
                    c['desc'] = '序列%d层面强化：%s' % (seq, str(cand.get('desc', ''))[:130])
                    if 'power' in c:
                        c['power'] = round(float(c['power']) * 1.15, 3)
                    if c.get('radius'):
                        c['radius'] = round(float(c['radius']) * 1.1, 3)
                    c['source_note'] = '原著规则：晋升后原能力随序列层面增强（本序列层面强化）'
                    entries.append(c)
                    have_all.add(cn)
                    act_names.add(cn)
                    if len(act_names) >= 2:
                        break
                if len(act_names) >= 2:
                    break
            # 序列9没有更低序列可强化时：把原著已有的身体/感知特质作为可主动激发的效果（名字仍用原著原名）
            if len(act_names) < 2 and not (pid == 'pathway_sun' and seq == 9):
                for e in entries:
                    if e.get('type', 'active') == 'passive':
                        e['type'] = 'active'
                        e['kind'] = 'buff'
                        e['icon'] = DEFAULT_ICON['buff']
                        e['cooldown'] = 18.0
                        e['cost'] = 10.0
                        e['desc'] = '主动激发：' + str(e.get('desc', ''))
                        e['source_note'] = SRC_MIX + '（原著身体/感知特质做成可主动激发）'
                        act_names.add(e['name'])
                        if len(act_names) >= 2:
                            break

        # 计算 origin_seq（该能力名称在本途径首次出现的序列号；数字越大越早习得）
        first_seen = {}
        for seq in range(9, -1, -1):
            for e in seq_map[seq]:
                nm = e['name']
                if nm not in first_seen:
                    first_seen[nm] = seq
                e['origin_seq'] = first_seen[nm]

        # 写回序列 JSON
        for s in pdata['sequences']:
            seq = int(s['seq'])
            s['abilities'] = seq_map[seq]
            # 去掉 ids 或重算稳定 id，保证 set_abilities 冷却键不冲突
            for i, e in enumerate(s['abilities']):
                e['id'] = '%s_s%d_%02d' % (pid.replace('pathway_', ''), seq, i)
        json.dump(pdata, open(os.path.join(PDIR, pid + '.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=1)

    # 汇总统计
    min_act = 99
    total = 0
    weak = []
    for pdata in pathways:
        for s in pdata['sequences']:
            ab = s['abilities']
            total += len(ab)
            na = sum(1 for e in ab if e.get('type', 'active') != 'passive')
            min_act = min(min_act, na)
            if na < 2 or len(ab) < 2:
                weak.append((pdata['id'], s['seq'], na, len(ab)))
    print('total abilities:', total, 'min active per seq:', min_act, 'weak:', weak)


if __name__ == '__main__':
    # 稳定哈希（Python hash 每次进程不同会导致 id 变化，使用 md5）
    import hashlib
    _orig_hash = hash
    def _stable_hash(x):
        return int(hashlib.md5(str(x).encode('utf-8')).hexdigest()[:8], 16)
    hash = _stable_hash
    main()
