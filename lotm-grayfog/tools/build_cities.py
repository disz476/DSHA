#!/usr/bin/env python3
"""扩建固定城市：保留原核心街区，向外生长出城墙外的居民区、第二/第三教堂与商店。
所有布局用固定种子，保证每次构建一致。"""
import json, os, random

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MAPS = os.path.join(ROOT, "data", "fixed_maps")

LEGEND = {
    ".": {"kind": "grass", "solid": False, "color": "#3a4a34"},
    ",": {"kind": "road", "solid": False, "color": "#5a5348"},
    "#": {"kind": "wall", "solid": True, "color": "#2a2620"},
    "B": {"kind": "floor", "solid": False, "color": "#4a4038"},
    "~": {"kind": "water", "solid": True, "color": "#25384a"},
    "T": {"kind": "tree", "solid": True, "color": "#233626"},
    "D": {"kind": "door", "solid": False, "color": "#6a5230"},
    "S": {"kind": "stairs", "solid": False, "color": "#3a352c"},
    "A": {"kind": "altar", "solid": False, "color": "#5a4a6a"},
    "M": {"kind": "market", "solid": False, "color": "#5a4a30"},
    "H": {"kind": "house", "solid": True, "color": "#3a3028"},
    "W": {"kind": "window", "solid": True, "color": "#4a5a6a"},
    "+": {"kind": "fence", "solid": True, "color": "#4a4030"},
    "=": {"kind": "platform", "solid": False, "color": "#5a5148"},
    "*": {"kind": "snow", "solid": False, "color": "#8a929c"},
}

CHURCH_SETS = {
    "tingen": [("黑夜女神教堂", "night"), ("蒸汽与机械之神教堂", "steam")],
    "tingen_north": [("风暴之主教堂", "storm"), ("黑夜女神教堂", "night")],
    "tingen_east": [("风暴之主教堂", "storm"), ("蒸汽与机械之神教堂", "steam")],
    "backlund_west": [("黑夜女神教堂", "night"), ("蒸汽与机械之神教堂", "steam")],
    "backlund_east": [("风暴之主教堂", "storm"), ("知识与智慧之神教堂", "knowledge")],
    "backlund_bridge": [("蒸汽与机械之神教堂", "steam"), ("风暴之主教堂", "storm")],
    "constantin": [("蒸汽与机械之神教堂", "steam"), ("风暴之主教堂", "storm")],
    "trier": [("永恒烈阳教堂", "sun"), ("蒸汽与机械之神教堂", "steam")],
    "bayam_port": [("风暴之主教堂", "storm"), ("大地母神教堂", "earth")],
    "pridemoor": [("风暴之主教堂", "storm"), ("黑夜女神教堂", "night")],
}

TREE = "T"


def blank(w, h, fill="."):
    return [[fill for _ in range(w)] for _ in range(h)]


def rect(g, x0, y0, x1, y1, ch):
    h = len(g); w = len(g[0])
    for y in range(max(0, y0), min(h, y1 + 1)):
        for x in range(max(0, x0), min(w, x1 + 1)):
            g[y][x] = ch


def church_block(g, x, y, w=7, h=5):
    """画一座小教堂，门朝下；返回门口坐标。"""
    rect(g, x, y, x + w - 1, y + h - 1, "#")
    rect(g, x + 1, y + 1, x + w - 2, y + h - 2, "B")
    g[y + 2][x + w // 2] = "A"
    for xx in (x + 1, x + w - 2):
        g[y + 1][xx] = "W"
        g[y + 3][xx] = "W"
    g[y + h - 1][x + w // 2] = "D"
    return (x + w // 2, y + h)


def house_block(g, x, y, w=4, h=3):
    rect(g, x, y, x + w - 1, y + h - 1, "H")
    g[y + h - 1][x + 1] = "D"
    g[y + h - 1][x + w - 2] = "D"


def road(g, x0, y0, x1, y1):
    if x0 == x1:
        for y in range(min(y0, y1), max(y0, y1) + 1):
            for dx in (-1, 0, 1):
                if 0 <= x0 + dx < len(g[0]):
                    g[y][x0 + dx] = ","
    else:
        for x in range(min(x0, x1), max(x0, x1) + 1):
            for dy in (-1, 0, 1):
                if 0 <= y0 + dy < len(g):
                    g[y0 + dy][x] = ","


def nearest_road_target(g, x, y):
    h = len(g); w = len(g[0])
    best = (w // 2, h // 2)
    bd = 10 ** 9
    for yy in range(2, h - 2, 2):
        for xx in range(2, w - 2, 2):
            if g[yy][xx] == ",":
                d = abs(xx - x) + abs(yy - y)
                if d < bd:
                    bd = d
                    best = (xx, yy)
    return best


def ensure_road(g, x, y):
    tx, ty = nearest_road_target(g, x, y)
    road(g, x, y, tx, ty)


def build_expanded(m, rng):
    old_w = int(m["width"]); old_h = int(m["height"])
    mx, my = 20, 14
    w, h = old_w + 40, old_h + 28
    g = blank(w, h)
    rows = m["rows"]
    # 复制原核心，去掉原最外圈墙，避免城市中间出现一圈怪墙
    for y in range(1, old_h - 1):
        for x in range(1, old_w - 1):
            g[my + y][mx + x] = rows[y][x]
    # 城外草地、林带
    for y in range(h):
        for x in range(w):
            inside_core = (mx <= x < mx + old_w) and (my <= y < my + old_h)
            if g[y][x] == "." and not inside_core and rng.random() < 0.035:
                g[y][x] = TREE
    # 外环大道
    ring_l, ring_r = 9, w - 10
    ring_t, ring_b = 8, h - 9
    road(g, ring_l, ring_t, ring_r, ring_t)
    road(g, ring_l, ring_b, ring_r, ring_b)
    road(g, ring_l, ring_t, ring_l, ring_b)
    road(g, ring_r, ring_t, ring_r, ring_b)
    # 四条连接原城区的放射道路
    cy = my + old_h // 2
    cx = mx + old_w // 2
    road(g, ring_l, cy, mx + old_w - 1, cy)
    road(g, ring_r, cy, mx, cy)
    road(g, cx, ring_t, cx, my + old_h - 1)
    road(g, cx, ring_b, cx, my)
    # 外城住宅街区：避开原城与道路
    def blocked(x, y, bw, bh):
        if x < 3 or y < 3 or x + bw >= w - 3 or y + bh >= h - 3:
            return True
        if not (x + bw < mx - 1 or x > mx + old_w or y + bh < my - 1 or y > my + old_h):
            return True
        for yy in range(y - 2, y + bh + 2):
            for xx in range(x - 2, x + bw + 2):
                if 0 <= yy < h and 0 <= xx < w and g[yy][xx] in ",#H":
                    return True
        return False
    for by in range(4, h - 6, 10):
        for bx in range(4, w - 8, 13):
            if blocked(bx, by, 5, 4):
                continue
            house_block(g, bx, by, rng.randint(4, 6), 3)
    # 外城教堂：放在四个象限的空地，门连到大道
    spots = [(11, 20), (w - 19, 20), (11, h - 28), (w - 19, h - 28)]
    doors = []
    for (cx0, cy0) in spots:
        # 教堂优先于民居：先清出地块，保证每个外城象限至少一座教堂
        rect(g, cx0 - 1, cy0 - 1, cx0 + 8, cy0 + 6, ".")
        d = church_block(g, cx0, cy0)
        ensure_road(g, d[0], min(h - 3, d[1] + 2))
        doors.append(d)
    # 清掉外环道路上的树/房
    for y in range(h):
        for x in range(w):
            if g[y][x] in (TREE,) and (abs(x - ring_l) <= 1 or abs(x - ring_r) <= 1 or abs(y - ring_t) <= 1 or abs(y - ring_b) <= 1):
                g[y][x] = "."
    # 边缘围墙 + 出口豁口
    rect(g, 0, 0, w - 1, 0, "#"); rect(g, 0, h - 1, w - 1, h - 1, "#")
    rect(g, 0, 0, 0, h - 1, "#"); rect(g, w - 1, 0, w - 1, h - 1, "#")
    # 出口：底边两个、左边一个
    for ex, ey in [(cx, h - 1), (ring_r - 6, h - 1), (0, cy)]:
        rect(g, ex - 1, ey - 1, ex + 1, ey + 1, ",")
    return g, mx, my, doors


def fix_positions(m, mx, my):
    for key in ("spawn",):
        if key in m:
            m[key] = [int(m[key][0]) + mx, int(m[key][1]) + my]
    for p in m.get("pois", []):
        p["pos"] = [int(p["pos"][0]) + mx, int(p["pos"][1]) + my]
    for b in m.get("buildings", []):
        b["pos"] = [int(b["pos"][0]) + mx, int(b["pos"][1]) + my]
    for e in m.get("enemies", []):
        e["pos"] = [int(e["pos"][0]) + mx, int(e["pos"][1]) + my]


def add_outer_amenities(m, g, doors, rng):
    w = len(g[0]); h = len(g)
    mid = str(m["id"])
    # 出口重排到外环
    exits = m.get("exits", [])
    for i, ex in enumerate(exits):
        ex["pos"] = [3, h - 8 - i * 6]
        road(g, 3, h - 8 - i * 6, 9, h - 8 - i * 6)
    # 教堂 POI
    church_pois = []
    for i, d in enumerate(doors[:3]):
        names = CHURCH_SETS.get(mid, [("无名教堂", "night"), ("旧礼拜堂", "steam")])
        nm, deity = names[i % len(names)]
        pid = "%s_church_%d" % (mid, i + 2)
        poi = {"id": pid, "name": nm, "pos": [d[0], min(h - 3, d[1] + 1)],
               "kind": "church", "deity": deity,
               "desc": "外城区的教堂。长椅上有刚擦过的灰，告解室的门虚掩着。"}
        m["pois"].append(poi)
        church_pois.append(poi)
        m.setdefault("buildings", []).append({"kind": "church", "pos": [d[0], d[1] - 3], "width": 150})
    # 市场/酒馆/银行/车站
    extras = [
        ("outer_market", "外城集市", "shop", "shop", "摊棚沿着铁路排开，卖热汤、旧衣和来路不明的护符。"),
        ("outer_tavern", "铁路酒馆", "tavern", "tavern", "工人、车夫和换班的巡警在这里喝同一桶啤酒。"),
        ("outer_bank", "储蓄银行", "bank", "bank", "玻璃窗后面坐着一位打盹的柜员。"),
        ("outer_station", "马车站", "station", "carriage", "去往其他城市的马车在这里换马。"),
    ]
    # 候选点：外环附近的路边
    pts = [(12, h - 16), (w - 18, h - 16), (12, 18), (w - 18, 18)]
    for i, (suffix, name, kind, bkey, desc) in enumerate(extras):
        x, y = pts[i % len(pts)]
        if g[y][x] in "#H~":
            x += 4
        if g[y][x] != ",":
            for yy in range(max(1, y - 4), min(h - 2, y + 5)):
                for xx in range(max(1, x - 4), min(w - 2, x + 5)):
                    if g[yy][xx] == ",":
                        x, y = xx, yy
                        break
                if g[y][x] == ",":
                    break
        m["pois"].append({"id": "%s_%s" % (mid, suffix), "name": name, "pos": [x, y],
                          "kind": kind, "desc": desc})
        m.setdefault("buildings", []).append({"kind": bkey, "pos": [x, y - 2], "width": 140})
    # 外城居住区路牌
    m["pois"].append({"id": "%s_outer_residential" % mid, "name": "外城居住区",
                      "pos": [w // 2 + 4, h - 12], "kind": "service",
                      "desc": "一排排出租公寓，晾衣绳横跨街道，孩子在煤灰里追逐。"})
    ds = m.setdefault("districts", [])
    ds.append({"id": "outer", "name": "外城区", "desc": "旧城墙之外的工人与平民街区。"})
    ds.append({"id": "holy", "name": "教堂区", "desc": "几座不同教会的教堂在这里争抢钟声。"})


def build_new_city(cid, name, region, nation, palette, seed, church_names, snow=False):
    rng = random.Random(seed)
    w, h = 108, 76
    fill = "." if not snow else "."
    g = blank(w, h, fill)
    # 雪地底色
    if snow:
        for y in range(h):
            for x in range(w):
                if g[y][x] == "." and rng.random() < 0.72:
                    g[y][x] = "*"
    # 主干道
    xs = [12, 36, 60, 84]
    ys = [10, 28, 48, 66]
    for x in xs: road(g, x, 3, x, h - 4)
    for y in ys: road(g, 3, y, w - 4, y)
    # 城墙残段
    for x in range(3, w - 3):
        if 28 < x < 40 or 64 < x < 76: continue
        g[3][x] = "#"; g[h - 4][x] = "#"
    # 中央广场
    rect(g, 48, 31, 63, 45, "M")
    rect(g, 52, 35, 59, 41, "B")
    # 街区房屋
    for by in range(6, h - 8, 11):
        for bx in range(6, w - 8, 14):
            if 48 <= bx <= 64 and 30 <= by <= 46:
                continue
            if any(abs(bx + 2 - x) < 4 for x in xs) or any(abs(by + 2 - y) < 4 for y in ys):
                continue
            house_block(g, bx, by, 5, 4)
    # 教堂三座
    church_spots = [(6, 14), (92, 14), (6, 52)]
    doors = []
    for i, (cx, cy) in enumerate(church_spots):
        d = church_block(g, cx, cy, 8, 6)
        ensure_road(g, d[0], d[1] + 1)
        doors.append(d)
    # 树
    for _ in range(120):
        x, y = rng.randrange(4, w - 4), rng.randrange(4, h - 4)
        if g[y][x] == ".":
            g[y][x] = "T"
    # 边界
    rect(g, 0, 0, w - 1, 0, "#"); rect(g, 0, h - 1, w - 1, h - 1, "#")
    rect(g, 0, 0, 0, h - 1, "#"); rect(g, w - 1, 0, w - 1, h - 1, "#")
    # 城门
    cx = 54
    rect(g, cx - 1, h - 1, cx + 1, h - 2, ",")
    rect(g, 0, 38, 2, 41, ",")
    # POI
    pois = []
    for i, d in enumerate(doors):
        nm, deity = church_names[i % len(church_names)]
        pois.append({"id": f"{cid}_church_{i+1}", "name": nm, "pos": [d[0], d[1] + 1],
                     "kind": "church", "deity": deity,
                     "desc": "彩色玻璃把街上的光切碎，长椅之间浮着香灰。"})
    extras = [
        ("market", "中央集市", "shop", "shop", "菜贩、鱼贩、旧书摊和卖护符的老妇人挤在一起。"),
        ("tavern", "驿马酒馆", "tavern", "tavern", "壁炉烧得很旺，陌生人在这里交换消息。"),
        ("bank", "城市银行", "bank", "bank", "铁栅栏后面堆着账本和一枚老式金库转盘。"),
        ("station", "城际车站", "station", "carriage", "去往其他国家的马车与蒸汽列车在这里换乘。"),
        ("residential", "市民居住区", "service", "tenement", "晾衣绳、煤烟、面包炉和孩子的叫声。"),
    ]
    for i, (suffix, nm, kind, bkey, desc) in enumerate(extras):
        x = [18, 72, 42, 18, 78][i]; y = [34, 34, 58, 62, 56][i]
        if g[y][x] in "#H~": x += 3
        pois.append({"id": f"{cid}_{suffix}", "name": nm, "pos": [x, y], "kind": kind, "desc": desc})
    # buildings
    buildings = [{"kind": "church", "pos": [d[0], d[1] - 4], "width": 170} for d in doors]
    for i, (suffix, nm, kind, bkey, desc) in enumerate(extras):
        x = [18, 72, 42, 18, 78][i]; y = [34, 34, 58, 62, 56][i]
        buildings.append({"kind": bkey, "pos": [x, y - 2], "width": 180})
    # 城市入口
    spawn = [cx, h - 8]
    exits = [{"to": "overworld", "pos": [cx, h - 2], "name": "出城（郊外）"}]
    m = {
        "id": cid, "name": name, "region": region, "tile_size": 32,
        "width": w, "height": h, "rows": ["".join(r) for r in g],
        "legend": LEGEND, "spawn": spawn, "pois": pois,
        "districts": [{"id": "old", "name": "旧城", "desc": "石板路与老教堂。"},
                      {"id": "outer", "name": "外城", "desc": "新工业与新人口挤出来的街区。"}],
        "exits": exits, "buildings": buildings,
    }
    return m


def snap_pois(m):
    g = [list(r) for r in m["rows"]]
    h = len(g); w = len(g[0])
    solid = {k: bool(v.get("solid")) for k, v in m["legend"].items()}
    def walk(x, y):
        return 0 <= x < w and 0 <= y < h and not solid.get(g[y][x], False)
    for q in m.get("pois", []):
        x, y = q["pos"]
        if walk(x, y):
            continue
        found = None
        for r in range(1, 7):
            for yy in range(y - r, y + r + 1):
                for xx in range(x - r, x + r + 1):
                    if walk(xx, yy):
                        found = (xx, yy); break
                if found: break
            if found: break
        if found:
            q["pos"] = [found[0], found[1]]


def main():
    for fn in sorted(os.listdir(MAPS)):
        if not fn.endswith(".json"): continue
        p = os.path.join(MAPS, fn)
        m = json.load(open(p, encoding="utf-8"))
        if m.get("id") in ("dream_arena", "rift_arena", "st_selena_cathedral", "god_realm"):
            continue
        if not m.get("rows") or m.get("width", 0) >= 90:
            continue
        rng = random.Random(m["id"])
        g, mx, my, doors = build_expanded(m, rng)
        fix_positions(m, mx, my)
        m["width"], m["height"] = len(g[0]), len(g)
        m["rows"] = ["".join(r) for r in g]
        add_outer_amenities(m, g, doors, rng)
        # 重新写入 row（add_outer_amenities 会挖路）
        m["rows"] = ["".join(r) for r in g]
        m["legend"] = LEGEND
        snap_pois(m)
        json.dump(m, open(p, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
        print("expanded", m["id"], m["width"], m["height"], len(m["pois"]), len(m["buildings"]))

    new_cities = [
        ("st_millom", "圣密隆", "feysac", "弗萨克帝国", ["#3a4250"], 7101,
         [("战神大教堂", "war"), ("风暴之主教堂", "storm"), ("蒸汽与机械之神教堂", "steam")], True),
        ("lenburg_city", "伦堡", "lunburg", "伦堡", ["#453a30"], 7102,
         [("知识与智慧之神大教堂", "knowledge"), ("蒸汽与机械之神教堂", "steam"), ("永恒烈阳教堂", "sun")], False),
        ("feynapotter_city", "费内波特城", "feynapotter", "费内波特王国", ["#2f4030"], 7103,
         [("大地母神大教堂", "earth"), ("战神教堂", "war"), ("黑夜女神教堂", "night")], False),
    ]
    for cid, name, region, nation, palette, seed, churches, snow in new_cities:
        m = build_new_city(cid, name, region, nation, palette, seed, churches, snow)
        json.dump(m, open(os.path.join(MAPS, cid + ".json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
        print("new", cid, m["width"], m["height"], len(m["pois"]), len(m["buildings"]))

    # regions.fixed_maps + 国家首都信息
    rp = os.path.join(ROOT, "data", "world", "regions.json")
    regions = json.load(open(rp, encoding="utf-8"))
    additions = {
        "loen": ["constantin", "pridemoor"],
        "intis": ["trier"],
        "feysac": ["st_millom"],
        "feynapotter": ["feynapotter_city"],
        "lunburg": ["lenburg_city"],
        "bayam": ["bayam_port"],
    }
    for r in regions:
        rid = r.get("id")
        if rid in additions:
            cur = r.setdefault("fixed_maps", [])
            for mid in additions[rid]:
                if mid not in cur: cur.append(mid)
        if rid == "feysac": r["capital"] = "圣密隆"
        if rid == "feynapotter": r["capital"] = "费内波特城"
        if rid == "lunburg": r["capital"] = "伦堡"
        if rid == "intis": r["capital"] = "特里尔"
        if rid == "loen": r["capital"] = "贝克兰德"
    json.dump(regions, open(rp, "w", encoding="utf-8"), ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
