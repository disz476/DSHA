#!/usr/bin/env python3
"""把自定义元素名归一到 Combat.ELEMENTS 的 21 种标准元素，并给伤害/控制类补默认射程。"""
import json, glob, collections
ALIAS = {
    "hellfire": "fire", "decay": "death", "abyss": "chaos", "bleed": "blood", "curse": "shadow",
    "pain": "mind", "cataclysm": "chaos", "star": "arcane", "entropy": "chaos", "luck": "fate",
    "moon": "blood", "acid": "poison", "earth": "nature", "reason": "truth", "wind": "nature",
    "water": "lightning", "night": "shadow", "dream": "mind", "mirror": "spatial", "steam": "fire",
    "machine": "order", "flesh": "blood", "bone": "death", "fog": "shadow", "storm": "lightning",
}
STD = {"physical","holy","silver","hunter","bullet","blade","fire","lightning","shadow","poison",
       "mind","death","arcane","spatial","time","blood","nature","chaos","order","truth","fate"}
KIND_RANGE = {"damage": 6.0, "dot": 5.0, "control": 6.0, "mind": 7.0, "curse": 6.0, "drain": 5.0,
              "steal": 5.0, "mark": 7.0, "debuff": 5.0, "dispel": 5.0, "puppeteer": 5.0,
              "dream": 6.0, "summon": 4.0, "terrain": 5.0, "aura": 0.0, "buff": 0.0, "heal": 0.0,
              "shield": 0.0, "teleport": 6.0, "movement": 0.0, "stealth": 0.0, "divination": 0.0,
              "luck": 0.0, "revive": 0.0, "clone": 0.0, "ritual": 0.0, "craft": 0.0,
              "utility": 0.0, "passive": 0.0, "transform": 0.0}
stat = collections.Counter(); fixed = collections.Counter(); rng = 0
for f in sorted(glob.glob('data/pathways/*.json')):
    d = json.load(open(f, encoding='utf-8'))
    for s in d['sequences']:
        for a in s.get('abilities', []):
            el = str(a.get('element', ''))
            if el not in STD:
                new = ALIAS.get(el, 'arcane')
                fixed["%s->%s" % (el, new)] += 1
                a['element'] = new
                el = new
            stat[el] += 1
            if 'range' not in a:
                a['range'] = KIND_RANGE.get(str(a.get('kind', 'utility')), 0.0)
                rng += 1
    json.dump(d, open(f, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
print('normalized:', dict(fixed))
print('ranges added:', rng)
print('elements:', dict(stat))
