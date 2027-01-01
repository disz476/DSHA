#!/usr/bin/env python3
"""把 data/lore/abilities_more.txt（原著能力，管道分隔）合并进 data/lore/abilities.json。
格式：pathway|seq|name|kind|desc[|el=元素]
校验：kind 合法、同途径不重名、每序列至少一个主动能力。"""
import json, os, collections

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SRC = os.path.join(ROOT, "data", "lore", "abilities_more.txt")
DST = os.path.join(ROOT, "data", "lore", "abilities.json")

KINDS = {"damage", "dot", "drain", "control", "mind", "dream", "curse", "debuff", "mark",
         "steal", "dispel", "aura", "terrain", "summon", "puppeteer", "shield", "buff",
         "heal", "divination", "teleport", "movement", "stealth", "transform", "ritual",
         "craft", "utility", "luck", "revive", "clone", "passive", "copy", "resource"}

# 起点官方设定集未单列「能力」条目的序列：按原著正文 + 设定集「序列N层次的XX能力」惯例补全
NO_TEXT = {
    ("pathway_spectator", 1), ("pathway_sun", 3), ("pathway_sun", 2), ("pathway_sun", 1),
    ("pathway_tyrant", 2), ("pathway_tyrant", 1), ("pathway_tyrant", 0),
    ("pathway_hanged", 2), ("pathway_death", 2), ("pathway_death", 0),
    ("pathway_darkness", 1), ("pathway_darkness", 0),
    ("pathway_giant", 2), ("pathway_giant", 1),
    ("pathway_emperor", 3), ("pathway_emperor", 2), ("pathway_emperor", 1),
    ("pathway_priest", 2), ("pathway_priest", 1),
    ("pathway_demoness", 1), ("pathway_chained", 0), ("pathway_hermit", 7),
    ("pathway_paragon", 3), ("pathway_paragon", 1), ("pathway_paragon", 0),
    ("pathway_mother", 3), ("pathway_mother", 2), ("pathway_mother", 1),
    ("pathway_moon", 1), ("pathway_moon", 0),
    ("pathway_fate", 3), ("pathway_fate", 2), ("pathway_fate", 0),
    ("pathway_tower", 2), ("pathway_tower", 1), ("pathway_tower", 0),
}

NOTE_SET = "能力取自《诡秘之主》起点官方设定集对应序列条目"
NOTE_TEXT = "设定集该序列未单列能力条目，能力依《诡秘之主》原著正文与设定集「序列N层次的XX能力」惯例补全"

groups = collections.OrderedDict()
for raw in open(SRC, encoding="utf-8"):
    line = raw.strip()
    if not line or line.startswith("#"):
        continue
    parts = [p.strip() for p in line.split("|")]
    if len(parts) < 5:
        raise SystemExit("bad line: " + line)
    pid, seq, name, kind, desc = parts[0], int(parts[1]), parts[2], parts[3], parts[4]
    el = None
    for extra in parts[5:]:
        if extra.startswith("el="):
            el = extra[3:]
    if kind not in KINDS:
        raise SystemExit("bad kind %s in %s" % (kind, line))
    ab = {"name": name, "kind": kind, "desc": desc}
    if el:
        ab["element"] = el
    groups.setdefault((pid, seq), []).append(ab)

# 校验
names = collections.defaultdict(set)
for (pid, seq), abs_ in groups.items():
    for a in abs_:
        if a["name"] in names[pid]:
            raise SystemExit("重名: %s %s %s" % (pid, seq, a["name"]))
        names[pid].add(a["name"])
    if not any(a["kind"] != "passive" for a in abs_):
        raise SystemExit("无主动能力: %s %s" % (pid, seq))

lore = json.load(open(DST, encoding="utf-8"))
entries = {(e["pathway"], int(e["seq"])): e for e in lore["entries"]}
for (pid, seq), abs_ in groups.items():
    e = entries.get((pid, seq)) or {"pathway": pid, "seq": seq}
    e["abilities"] = abs_
    e["source_note"] = NOTE_TEXT if (pid, seq) in NO_TEXT else NOTE_SET
    entries[(pid, seq)] = e

lore["entries"] = [entries[k] for k in sorted(entries, key=lambda k: (k[0], -k[1]))]
json.dump(lore, open(DST, "w", encoding="utf-8"), ensure_ascii=False, indent=1)

covered = {(e["pathway"], int(e["seq"])) for e in lore["entries"]}
allpw = sorted({p for p, _ in covered})
print("途径数:", len(allpw), " 覆盖序列:", len(covered), "/220")
missing = []
for pid in allpw:
    for s in range(0, 10):
        if (pid, s) not in covered:
            missing.append((pid, s))
if missing:
    print("未覆盖:", missing)
