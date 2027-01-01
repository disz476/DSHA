#!/usr/bin/env python3
"""Sync potion formulas and advancement rituals from the local official handbook.
Unknown formulas remain unknown instead of being filled with invented materials.
"""
import hashlib
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TEXT = (ROOT / "data/lore/official_handbook_full.txt").read_text(encoding="utf-8")
PATHS = ["fool", "door", "error", "spectator", "sun", "tyrant", "hanged", "death", "darkness", "giant", "emperor", "justiciar", "priest", "demoness", "abyss", "chained", "hermit", "paragon", "mother", "moon", "fate", "tower"]
OFFICIAL_URL = "https://h5.if.qidian.com/h5/workSet/main?bookId=1010868264&albumId=131&catelogId=69153"


def clean_name(raw: str):
    raw = raw.strip().strip("。；;，,").replace("‘", "").replace("’", "").replace("“", "").replace("”", "")
    raw = re.split(r"，?或者|，?或", raw, maxsplit=1)[0].strip()
    amount = ""
    m = re.match(r"^(\d+(?:\.\d+)?(?:毫升|克|滴|根|片|块|个|只|条|份|枚|对|朵|截|颗|张|种))(.*)$", raw)
    if m:
        amount, raw = m.group(1), m.group(2)
    m = re.match(r"^(.*?)(\d+(?:\.\d+)?(?:毫升|克|滴|根|片|块|个|只|条|份|枚|对|朵|截|颗|张|种))(?:的)?$", raw)
    if m:
        raw, amount = m.group(1), m.group(2)
    m = re.match(r"^(.*?)([一二两三四五六七八九十百千万零]+(?:毫升|克|滴|根|片|块|个|只|条|份|枚|对|朵|截|颗|张|种))$", raw)
    if m:
        raw, amount = m.group(1), m.group(2)
    if raw.startswith("九种"):
        amount, raw = "九种", raw[2:]
    cn = re.search(r"(一|二|两|三|四|五|六|七|八|九)(份|枚|朵|条|根|块|对|颗|截|张|种|个|只)$", raw)
    count = 1
    if cn:
        nums = {"一":1,"二":2,"两":2,"三":3,"四":4,"五":5,"六":6,"七":7,"八":8,"九":9}
        count = nums[cn.group(1)]
        if not amount:
            amount = cn.group(0)
        raw = raw[:-len(cn.group(0))]
    raw = re.sub(r"^(成年的|成年|完整的|完整|一份|自身之外的剩余)", "", raw).strip(" ：:，,")
    return raw or raw, max(1, count), amount or "1 份"


def split_ingredients(line: str):
    if not line:
        return []
    # Each plus-separated component is one preparation. Alternative choices remain in canon_text.
    return [clean_name(x) for x in re.split(r"\+|，(?=自身之外的剩余)", line) if x.strip()]


def parse():
    heads = list(re.finditer(r"^##\s+\d+\s+4\.(\d+)\s+([^\n]+)$", TEXT, re.M))
    result = {}
    for hi, h in enumerate(heads):
        idx = int(h.group(1))
        if not 1 <= idx <= 22:
            continue
        section = TEXT[h.end():heads[hi + 1].start() if hi + 1 < len(heads) else len(TEXT)]
        seq_heads = list(re.finditer(r"^序列([0-9])：([^\n]+)$", section, re.M))
        seqs = {}
        for si, sh in enumerate(seq_heads):
            seq = int(sh.group(1))
            body = section[sh.end():seq_heads[si + 1].start() if si + 1 < len(seq_heads) else len(section)]
            lines = [x.strip() for x in body.splitlines()]
            main = aux = ""
            partial = False
            ritual_lines = []
            in_ritual = False
            for li, line in enumerate(lines):
                if "魔药配方（不全" in line or "魔药配方（不完全" in line:
                    partial = True
                if re.match(r"^主要?材料：", line):
                    main = re.sub(r"^主要?材料：", "", line).strip()
                elif line.startswith("辅助材料："):
                    aux = line[len("辅助材料："):].strip()
                if line == "仪式":
                    in_ritual = True
                    continue
                if in_ritual and line in ["扮演守则", "能力", "简介", "魔药配方"] or (in_ritual and re.match(r"^[0-9]+）", line)):
                    in_ritual = False
                if in_ritual and line and not line.startswith("##"):
                    ritual_lines.append(line)
            seqs[seq] = {"name":sh.group(2).strip(), "main":main, "aux":aux, "partial":partial, "ritual":"\n".join(ritual_lines).strip()}
        result[PATHS[idx - 1]] = seqs
    return result


def main():
    parsed = parse()
    items_path = ROOT / "data/items/items.json"
    recipes_path = ROOT / "data/items/recipes.json"
    items = json.loads(items_path.read_text(encoding="utf-8"))
    recipes = json.loads(recipes_path.read_text(encoding="utf-8"))
    by_name = {str(x.get("name", "")):x for x in items}
    by_id = {str(x.get("id", "")):x for x in items}
    recipe_map = {(r.get("pathway", "").replace("pathway_", ""), int(r.get("seq", -1))):r for r in recipes if r.get("type") == "potion"}

    def item_for(name, seq):
        if name in by_name:
            return by_name[name]["id"]
        iid = "mat_canon_" + hashlib.sha1(name.encode("utf-8")).hexdigest()[:10]
        if iid in by_id:
            return iid
        it = {"id":iid,"name":name,"category":"material" if seq >= 5 else "mystic_material","category_label":"官方魔药材料","desc":"《诡秘之主》官方设定集所列的魔药材料；具体用量以对应配方原文为准。","rarity":max(1, 10-seq),"price":max(12, (10-seq)*36),"max_stack":99,"tags":["potion_material"],"grade":max(1,10-seq),"identifiable":seq <= 4,"sub_group":"potion_material"}
        items.append(it)
        by_name[name] = it
        by_id[iid] = it
        return iid

    # Rituals: remove invented entries, then restore only official text.
    for path in PATHS:
        fp = ROOT / f"data/pathways/pathway_{path}.json"
        data = json.loads(fp.read_text(encoding="utf-8"))
        for seq_data in data.get("sequences", []):
            seq = int(seq_data.get("seq", -1))
            official = parsed.get(path, {}).get(seq, {})
            text = official.get("ritual", "")
            if text:
                seq_data["ritual"] = {"required":seq == 0,"recommended":seq <= 5,"name":f"{official.get('name', seq_data.get('name', ''))}晋升仪式","steps":[text],"items":[],"condition":"序列1至5的仪式用于稳定状态，存在替代方法；序列0必须完成成神仪式。","failure":"仪式不足会增加魔药失控风险。","source":OFFICIAL_URL}
            else:
                seq_data["ritual"] = None
        fp.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    stats = {"official":0,"partial":0,"unknown":0}
    for (path, seq), recipe in recipe_map.items():
        official = parsed.get(path, {}).get(seq, {})
        main_text, aux_text = official.get("main", ""), official.get("aux", "")
        status = "official" if main_text else "unknown"
        if official.get("partial") and status == "official":
            status = "partial"
        stats[status] += 1
        recipe["canon_status"] = status
        recipe["source"] = OFFICIAL_URL
        recipe["canon_text"] = (("主材料：" + main_text + "\n") if main_text else "") + (("辅助材料：" + aux_text) if aux_text else "")
        recipe["ingredients"] = []
        for name, count, amount in split_ingredients(main_text) + split_ingredients(aux_text):
            recipe["ingredients"].append({"id":item_for(name, seq),"count":count,"canon_amount":amount})
        if status == "official":
            recipe["condition"] = "按官方设定集配方处理主材料与辅助材料；序列仪式另按原著要求完成。"
            recipe["description"] = recipe["canon_text"]
        elif status == "partial":
            recipe["condition"] = "原著仅公开了不完整配方，需先通过亵渎之牌/高位存在补全，不能直接开锅。"
            recipe["description"] = "原著公开残方：\n" + recipe["canon_text"]
        else:
            recipe["condition"] = "原著未公开完整配方；不可使用通用材料虚构调配。可寻找亵渎之牌、组织情报或成品魔药。"
            recipe["description"] = "原著未公开完整魔药配方。"
    used = {i["id"] for r in recipes for i in r.get("ingredients", [])}
    items = [it for it in items if not str(it.get("id", "")).startswith("mat_canon_") or it.get("id") in used]
    items_path.write_text(json.dumps(items, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    recipes_path.write_text(json.dumps(recipes, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"recipes":stats,"items":len(items)}, ensure_ascii=False))


if __name__ == "__main__":
    main()
