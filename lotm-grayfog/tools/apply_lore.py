#!/usr/bin/env python3
"""把 data/lore/abilities.json 里的原著能力写入 data/pathways/*.json。
数值（冷却/灵性/威力）沿用现有数据按序列取中位数，保证平衡不被改坏；
元素取该途径现有能力的主导元素，图标取全局 kind->icon 的众数。"""
import json, os, glob, hashlib, statistics, collections

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PW = os.path.join(ROOT, "data", "pathways")

KIND_RADIUS = {"damage": 1.0, "dot": 1.0, "drain": 1.0, "control": 1.5, "mind": 2.0,
               "dream": 2.0, "curse": 2.0, "debuff": 2.0, "mark": 1.0, "steal": 1.0,
               "dispel": 3.0, "aura": 3.0, "terrain": 3.5, "summon": 1.0, "puppeteer": 1.5,
               "shield": 0.0, "buff": 0.0, "heal": 0.0, "divination": 0.0, "teleport": 0.0,
               "movement": 0.0, "stealth": 0.0, "transform": 0.0, "ritual": 0.0,
               "craft": 0.0, "utility": 0.0, "luck": 0.0, "revive": 0.0, "clone": 0.0,
               "passive": 0.0, "copy": 1.5, "resource": 0.0}
RANGED = {"damage", "dot", "drain", "control", "mind", "dream", "curse", "debuff",
          "mark", "steal", "dispel", "puppeteer", "summon", "copy"}
ELEMENT_ICON = {"fire": "ab_fire", "lightning": "ab_lightning", "ice": "ab_ice",
                "poison": "ab_poison", "blood": "ab_blood", "death": "ab_bone",
                "holy": "ab_holy", "mind": "ab_mind", "shadow": "ab_shadow",
                "chaos": "ab_curse", "order": "ab_seal", "nature": "ab_wind",
                "arcane": "ab_star", "spatial": "ab_rift", "time": "ab_clock",
                "fate": "ab_wheel", "truth": "ab_book", "silver": "ab_holy",
                "physical": "ab_fire"}


def load_all():
    out = {}
    for f in glob.glob(os.path.join(PW, "*.json")):
        d = json.load(open(f, encoding="utf-8"))
        out[d["id"]] = (f, d)
    return out


def main():
    data = load_all()
    # ---- 统计现有数值
    cd, cost, power = collections.defaultdict(list), collections.defaultdict(list), collections.defaultdict(list)
    kind_icon = collections.defaultdict(collections.Counter)
    pw_element = {}
    for pid, (_, d) in data.items():
        els = collections.Counter()
        for seq in d.get("sequences", []):
            s = int(seq.get("seq", 9))
            for a in seq.get("abilities", []):
                k = str(a.get("kind", "utility"))
                if k != "passive":
                    cd[s].append(float(a.get("cooldown", 8.0)))
                    cost[s].append(float(a.get("cost", 8.0)))
                if k in ("damage", "dot", "drain") and a.get("power") is not None:
                    power[s].append(float(a["power"]))
                if a.get("icon"):
                    kind_icon[k][str(a["icon"])] += 1
                if a.get("element"):
                    els[str(a["element"])] += 1
        pw_element[pid] = els.most_common(1)[0][0] if els else "arcane"
    med = lambda lst, dflt: statistics.median(lst) if lst else dflt

    lore = json.load(open(os.path.join(ROOT, "data", "lore", "abilities.json"), encoding="utf-8"))
    changed = 0
    for entry in lore["entries"]:
        pid, s = entry["pathway"], int(entry["seq"])
        if pid not in data:
            print("skip unknown pathway", pid)
            continue
        path, d = data[pid]
        target = None
        for seq in d.get("sequences", []):
            if int(seq.get("seq", -1)) == s:
                target = seq
                break
        if target is None:
            print("skip missing seq", pid, s)
            continue
        new = []
        for i, ab in enumerate(entry["abilities"]):
            k = ab["kind"]
            elem = ab.get("element") or pw_element.get(pid, "arcane")
            icon = kind_icon.get(k, collections.Counter()).most_common(1)
            icon = icon[0][0] if icon else "ab_star"
            if k in ("damage", "dot", "drain"):
                icon = ELEMENT_ICON.get(elem, icon)
            seqkey = "%s_s%d" % (pid.replace("pathway_", ""), s)
            aid = "%s_%02d_%s" % (seqkey, i, hashlib.md5((ab["name"] + seqkey).encode()).hexdigest()[:10])
            params = dict(ab.get("params", {}))
            radius = KIND_RADIUS.get(k, 0.0)
            if s <= 4 and radius > 0:
                radius = round(radius * (1.0 + (9 - s) * 0.08), 2)
            rng = round(6.0 + (9 - s) * 0.8, 1) if k in RANGED else 0.0
            item = {
                "name": ab["name"], "kind": k,
                "type": "passive" if k == "passive" else "active",
                "desc": ab["desc"],
                "cooldown": 0.0 if k == "passive" else round(med(cd[s], 8.0), 1),
                "cost": 0.0 if k == "passive" else round(med(cost[s], 8.0), 1),
                "params": params, "id": aid, "tags": ab.get("tags", []),
                "icon": icon, "element": elem, "radius": radius, "fx": k, "range": rng,
            }
            if k in ("damage", "dot", "drain"):
                item["power"] = round(med(power[s], 1.0), 2)
            new.append(item)
        target["abilities"] = new
        target["source_note"] = entry.get("source_note") or "能力取自《诡秘之主》起点官方设定集对应序列条目"
        changed += 1
        json.dump(d, open(path, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print("updated sequences:", changed)


if __name__ == "__main__":
    main()
