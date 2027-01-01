"""途径数据的声明式 DSL：让 22×10 条序列用尽量紧凑的方式书写，同时保证字段完整。"""

TIER_NAMES = {9: "低序列", 8: "低序列", 7: "中序列", 6: "中序列", 5: "中序列",
              4: "圣者", 3: "圣者", 2: "天使", 1: "天使", 0: "真神"}

TIER_BASE = {
    9: (0, 2, 5, 1),
    8: (10, 4, 8, 2),
    7: (25, 8, 15, 5),
    6: (50, 14, 28, 10),
    5: (90, 22, 45, 18),
    4: (160, 38, 80, 32),
    3: (260, 60, 130, 55),
    2: (420, 95, 210, 90),
    1: (700, 150, 340, 150),
    0: (1200, 260, 600, 260),
}

ABILITY_KINDS = {
    "damage", "dot", "heal", "buff", "debuff", "shield", "summon", "teleport",
    "divination", "stealth", "transform", "mind", "dream", "curse", "aura",
    "control", "steal", "ritual", "passive", "resource", "terrain", "movement",
    "luck", "revive", "clone", "mark", "drain", "dispel", "puppeteer",
    "utility", "craft", "summon_minion",
}

ABILITY_TYPES = {"active", "passive", "channel", "aura", "ritual", "reaction"}


def ab(name, kind, atype="active", desc="", cd=0.0, cost=0.0, **params):
    assert kind in ABILITY_KINDS, "未知能力类型 %s (%s)" % (kind, name)
    assert atype in ABILITY_TYPES, "未知能力释放类型 %s (%s)" % (atype, name)
    return {"name": name, "kind": kind, "type": atype, "desc": desc,
            "cooldown": float(cd), "cost": float(cost), "params": params}


def q(seq, name, effects, abilities, acting, ritual, loc, main, aux,
      cond=None, conf="高", note="", acting_note=None, cap=14.0):
    """单条序列定义。

    acting: [(tag, 描述, 权重), ...]
    ritual: None 或 {"name","steps","items","condition","failure"}
    """
    return {
        "seq": seq, "name": name, "tier": TIER_NAMES[seq],
        "effects": effects,
        "abilities": abilities,
        "acting": {
            "rules": [{"tag": t, "desc": d, "weight": float(w)} for (t, d, w) in acting],
            "daily_cap": cap,
            "note": acting_note or "扮演需与序列名相符的行为，单纯的战斗或任务提交不能替代扮演。",
        },
        "ritual": ritual,
        "loss_of_control": loc,
        "recipe": {"main": main, "aux": aux, "condition": cond or "在安静、无干扰的环境中按配方顺序调配。"},
        "confidence": conf,
        "source_note": note,
    }


def ritual(name, steps, items=None, condition="", failure=""):
    return {"required": True, "name": name, "steps": steps,
            "items": items or [], "condition": condition,
            "failure": failure or "仪式失败：魔药反噬，疯狂累积，立即进行一次失控判定。"}


def path(pid, short, name, common, tarot, group, group_name, sefirah, adjacent,
         theme, style, profile, seqs, source="原著序列名 + 游戏化演绎", conf="高", god="", sefirah_conf="高"):
    return {
        "id": "pathway_" + pid,
        "short": short,
        "name": name,
        "common_name": common,
        "tarot": tarot,
        "group": group,
        "group_name": group_name,
        "sefirah": sefirah,
        "sefirah_confidence": sefirah_conf,
        "god": god,
        "adjacent": ["pathway_" + a for a in adjacent],
        "theme": theme,
        "combat_style": style,
        "profile": profile,
        "source": source,
        "confidence": conf,
        "sequences": seqs,
    }


