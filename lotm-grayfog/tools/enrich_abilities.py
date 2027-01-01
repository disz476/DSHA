#!/usr/bin/env python3
"""给 22 条途径的全部能力补齐表现层字段：元素、范围、射程、威力、特效键。
元素优先取 params.element，否则按途径默认；这样音效、颜色、范围圈才能按途径分化。"""
import json, glob, collections

PATHWAY_ELEMENT = {
    "pathway_abyss": "chaos", "pathway_chained": "shadow", "pathway_darkness": "shadow",
    "pathway_death": "death", "pathway_demoness": "poison", "pathway_door": "spatial",
    "pathway_emperor": "order", "pathway_error": "chaos", "pathway_fate": "fate",
    "pathway_fool": "arcane", "pathway_giant": "physical", "pathway_hanged": "shadow",
    "pathway_hermit": "arcane", "pathway_justiciar": "order", "pathway_moon": "blood",
    "pathway_mother": "nature", "pathway_paragon": "physical", "pathway_priest": "fire",
    "pathway_spectator": "mind", "pathway_sun": "holy", "pathway_tower": "truth",
    "pathway_tyrant": "lightning",
}
# 元素 → 图标（没有专属图标的走 kind 兜底）
ELEMENT_ICON = {
    "fire": "ab_fire", "lightning": "ab_lightning", "death": "ab_bone", "mind": "ab_mind",
    "blood": "ab_blood", "spatial": "ab_portal", "holy": "ab_holy", "nature": "ab_wind",
    "order": "ab_seal", "chaos": "ab_curse", "blade": "ab_chains", "poison": "ab_poison",
    "shadow": "ab_shadow", "fate": "ab_wheel", "truth": "ab_eye", "arcane": "ab_star",
    "physical": "ab_star", "time": "ab_clock", "silver": "ab_holy", "hunter": "ab_fire",
    "bullet": "ab_star",
}
KIND_DEFAULT_RADIUS = {
    "damage": 1.6, "dot": 2.0, "control": 3.0, "mind": 3.0, "curse": 3.0, "aura": 4.0,
    "debuff": 3.0, "buff": 0.0, "heal": 0.0, "shield": 2.0, "summon": 1.5, "terrain": 4.0,
    "drain": 1.5, "steal": 2.0, "dispel": 4.0, "mark": 2.0, "dream": 4.0, "puppeteer": 3.0,
    "teleport": 0.0, "movement": 0.0, "stealth": 0.0, "divination": 0.0, "luck": 0.0,
    "revive": 0.0, "clone": 0.0, "ritual": 3.0, "craft": 0.0, "utility": 0.0, "passive": 0.0,
    "transform": 0.0,
}

stat = collections.Counter()
for f in sorted(glob.glob('data/pathways/*.json')):
    d = json.load(open(f, encoding='utf-8'))
    pid = d['id']
    default_el = PATHWAY_ELEMENT.get(pid, "arcane")
    for s in d['sequences']:
        for a in s.get('abilities', []):
            p = a.get('params') or {}
            el = str(p.get('element', '') or a.get('element', '') or default_el)
            a['element'] = el
            if 'radius' in p and 'radius' not in a:
                a['radius'] = p['radius']
            elif 'radius' not in a:
                a['radius'] = KIND_DEFAULT_RADIUS.get(str(a.get('kind', 'utility')), 0.0)
            if 'range' in p and 'range' not in a:
                a['range'] = p['range']
            if 'power' in p and 'power' not in a:
                a['power'] = p['power']
            a['fx'] = str(a.get('kind', 'utility'))
            if not str(a.get('icon', '')) or str(a.get('icon')) == 'ab_star':
                a['icon'] = ELEMENT_ICON.get(el, 'ab_star')
            stat[el] += 1
    json.dump(d, open(f, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
print('abilities enriched:', sum(stat.values()), dict(stat))
