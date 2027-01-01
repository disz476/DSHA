"""为固定城市补足街区：在空地上均匀生成 4x3 的实心房屋块与对应建筑图。"""
import json, os, random

CITY_IDS = [
    "tingen", "tingen_north", "tingen_east", "constantin", "trier",
    "backlund_east", "backlund_west", "backlund_bridge", "bayam_port",
    "pridemoor", "st_millom", "lenburg_city", "feynapotter_city",
]
KINDS = ["tenement", "tenement", "shop", "warehouse", "factory", "tavern", "apothecary", "bookshop"]
OPEN = set(".*")


def fill(mid):
    path = f"data/fixed_maps/{mid}.json"
    m = json.load(open(path))
    if m.get("interior"):
        return 0
    rows = [list(r) for r in m["rows"]]
    h, w = len(rows), len(rows[0])
    pois = m.get("pois", [])
    exits = m.get("exits", [])
    spawn = m.get("spawn", [w // 2, h // 2])
    existing = list(m.get("buildings", []))
    occupied = [(float(b["pos"][0]), float(b["pos"][1])) for b in existing]
    target = max(24, min(86, int(w * h / 100) - len(existing)))
    candidates = []

    def safe_block(x, y):
        if x < 2 or y < 2 or x + 4 >= w - 1 or y + 3 >= h - 1:
            return False
        for yy in range(y, y + 3):
            for xx in range(x, x + 4):
                if rows[yy][xx] not in OPEN:
                    return False
        cx, cy = x + 2, y + 1
        for (px, py) in occupied:
            if abs(px - cx) < 5 and abs(py - cy) < 4:
                return False
        for p in pois:
            q = p.get("pos", [0, 0])
            if abs(q[0] - cx) < 5 and abs(q[1] - cy) < 4:
                return False
        for e in exits:
            q = e.get("pos", [0, 0])
            if abs(q[0] - cx) < 6 and abs(q[1] - cy) < 5:
                return False
        if abs(spawn[0] - cx) < 4 and abs(spawn[1] - cy) < 4:
            return False
        return True

    for y in range(3, h - 4, 5):
        for x in range(3, w - 5, 5):
            if safe_block(x, y):
                candidates.append((x, y))
    rnd = random.Random(mid)
    rnd.shuffle(candidates)
    chosen = []
    for (x, y) in candidates:
        if len(chosen) >= target:
            break
        if any(abs(x - cx) < 5 and abs(y - cy) < 4 for (cx, cy) in chosen):
            continue
        chosen.append((x, y))
    added = []
    for i, (x, y) in enumerate(chosen):
        for yy in range(y, y + 3):
            for xx in range(x, x + 4):
                if rows[yy][xx] in OPEN:
                    rows[yy][xx] = "H"
        kind = KINDS[(x * 7 + y * 3 + i) % len(KINDS)]
        b = {"kind": kind, "pos": [x + 2, y + 1], "width": 150}
        existing.append(b)
        added.append(b)
    m["rows"] = ["".join(r) for r in rows]
    m["buildings"] = existing
    json.dump(m, open(path, "w"), ensure_ascii=False, separators=(",", ":"))
    return len(added)


if __name__ == "__main__":
    for mid in CITY_IDS:
        if os.path.exists(f"data/fixed_maps/{mid}.json"):
            print(mid, "+", fill(mid))
