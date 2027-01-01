#!/usr/bin/env python3
"""按原著地理生成新的固定地图（城区 / 国家 / 大陆 / 组织据点）。
输出 data/fixed_maps/<id>.json，字段与既有地图完全一致。"""
import json, os, random

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data", "fixed_maps")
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
BLD_PX = {"church": 170, "manor": 165, "tenement": 135, "shop": 130, "tavern": 140,
          "bank": 150, "police": 150, "apothecary": 125, "bookshop": 130, "factory": 170,
          "warehouse": 165, "theatre": 175, "clocktower": 110, "lighthouse": 120,
          "cemetery": 150, "ruin": 130, "statue": 80, "fountain": 80}
CIVIC_POI = {"bank": "bank", "police": "service", "apothecary": "shop", "bookshop": "study",
             "shop": "shop", "tavern": "tavern", "theatre": "poi", "factory": "poi",
             "warehouse": "poi", "manor": "poi", "clocktower": "poi", "lighthouse": "poi",
             "cemetery": "poi", "ruin": "poi"}


def rect(g, x1, y1, x2, y2, ch):
    for y in range(max(0, y1), min(len(g), y2 + 1)):
        row = g[y]
        for x in range(max(0, x1), min(len(row), x2 + 1)):
            row[x] = ch


def free(g, x, y, w, h, base):
    """整块区域都还是底色（不压道路、不压已有建筑）才允许放置。"""
    for yy in range(y, y + h):
        if yy <= 0 or yy >= len(g) - 1:
            return False
        row = g[yy]
        for xx in range(x, x + w):
            if xx <= 0 or xx >= len(row) - 1 or row[xx] != base:
                return False
    return True


def house(g, x, y, w, h):
    rect(g, x, y, x + w - 1, y + h - 1, "H")
    g[y + h - 1][x + w // 2] = "D"
    if w >= 5:
        g[y][x + 1] = "W"


def civic(g, x, y, w, h):
    rect(g, x, y, x + w - 1, y + h - 1, "#")
    rect(g, x + 1, y + 1, x + w - 2, y + h - 2, "B")
    g[y + h - 1][x + w // 2] = "D"
    g[y + h - 1][x + w // 2 + 1] = "D" if w > 6 else g[y + h - 1][x + w // 2]


def church(g, x, y, w=9, h=8):
    rect(g, x, y, x + w - 1, y + h - 1, "#")
    rect(g, x + 1, y + 1, x + w - 2, y + h - 2, "B")
    rect(g, x + 2, y + 2, x + w - 3, y + 3, "B")
    g[y + 2][x + w // 2] = "A"
    g[y + 1][x + 1] = "W"; g[y + 1][x + w - 2] = "W"
    g[y + h - 1][x + w // 2] = "D"
    g[y + h - 1][x + w // 2 - 1] = "D"


def build(spec):
    rnd = random.Random(spec["seed"])
    W, H = spec["w"], spec["h"]
    base = spec.get("base", ".")
    g = [[base] * W for _ in range(H)]
    rect(g, 0, 0, W - 1, H - 1, base)
    for x in range(W):
        g[0][x] = "#"; g[H - 1][x] = "#"
    for y in range(H):
        g[y][0] = "#"; g[y][W - 1] = "#"
    # 水域
    water = spec.get("water", "")
    if water == "bottom":
        rect(g, 1, H - 9, W - 2, H - 2, "~")
        for x in range(6, W - 6, 22):
            rect(g, x, H - 11, x + 3, H - 9, "=")
    elif water == "left":
        rect(g, 1, 1, 8, H - 2, "~")
    elif water == "all":
        rect(g, 1, 1, W - 2, H - 2, "~")
    buildings, pois = [], []
    if spec.get("deck"):
        # 幽灵船：整张图是海面，中间一块甲板
        rect(g, 1, 1, W - 2, H - 2, "~")
        dx1, dy1, dx2, dy2 = 10, 8, W - 11, H - 9
        rect(g, dx1, dy1, dx2, dy2, "=")
        for cx in range(dx1 + 4, dx2 - 4, 9):
            rect(g, cx, dy1 + 5, cx + 2, dy1 + 7, "H")
            buildings.append({"kind": "warehouse", "pos": [cx + 1, dy1 + 7], "width": 90})
        rect(g, (dx1 + dx2) // 2 - 3, dy1 + 1, (dx1 + dx2) // 2 + 3, dy1 + 4, "#")
        rect(g, (dx1 + dx2) // 2 - 2, dy1 + 2, (dx1 + dx2) // 2 + 2, dy1 + 3, "B")
        g[dy1 + 4][(dx1 + dx2) // 2] = "D"
        buildings.append({"kind": "warehouse", "pos": [(dx1 + dx2) // 2, dy1 + 4], "width": 150})
        pois.append({"id": spec["id"] + "_cabin", "name": "船长室", "kind": "quest",
                     "pos": [(dx1 + dx2) // 2, dy1 + 5], "desc": "桌上的航海日志翻到最后一页。"})
        pois.append({"id": spec["id"] + "_hold", "name": "底舱", "kind": "shop",
                     "pos": [dx1 + 6, dy2 - 4], "desc": "幽灵船的货舱，卖的都是死人的东西。"})
        pois.append({"id": spec["id"] + "_helm", "name": "舵轮", "kind": "poi",
                     "pos": [dx2 - 6, dy2 - 4], "desc": "没有人掌舵，船却一直在开。"})
        data = {"id": spec["id"], "name": spec["name"], "region": spec["region"], "tile_size": 32,
                "special": True, "width": W, "height": H, "rows": ["".join(r) for r in g], "legend": LEGEND,
                "spawn": [(dx1 + dx2) // 2, dy2 - 6], "pois": pois, "npcs": [],
                "exits": [{"to": "overworld", "pos": [(dx1 + dx2) // 2, dy2 - 2], "name": "跳海"}],
                "buildings": buildings, "districts": spec.get("districts", [])}
        with open(os.path.join(OUT, spec["id"] + ".json"), "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, indent=1)
        return len(pois), len(buildings)
    # 道路
    step = spec.get("road_step", 17)
    xs = list(range(4, W - 6, step))
    ys = list(range(4, H - 6, step))
    for x in xs:
        rect(g, x, 1, x + 1, H - 2, ",")
    for y in ys:
        rect(g, 1, y, W - 2, y + 1, ",")
    mx, my = W // 2, H // 2
    rect(g, mx, 1, mx + 2, H - 2, ",")
    rect(g, 1, my, W - 2, my + 2, ",")
    if water == "bottom":
        rect(g, 1, H - 12, W - 2, H - 11, ",")
    blocks = []
    for i in range(len(xs) - 1):
        for j in range(len(ys) - 1):
            blocks.append((xs[i] + 2, ys[j] + 2, xs[i + 1] - 2, ys[j + 1] - 2))
    plan = spec["plan"]
    used = set()

    def add_bld(kind, cx, cy):
        if (cx, cy) in used:
            return
        used.add((cx, cy))
        buildings.append({"kind": kind, "pos": [cx, cy], "width": BLD_PX.get(kind, 135)})

    def add_poi(pid, kind, name, pos, desc, **kw):
        d = {"id": spec["id"] + "_" + pid, "name": name, "pos": [pos[0], pos[1]],
             "kind": kind, "desc": desc}
        d.update(kw)
        pois.append(d)

    for bi, (x1, y1, x2, y2) in enumerate(blocks):
        tok = plan[bi % len(plan)]
        parts = tok.split("|")
        kind = parts[0]
        bw, bh = x2 - x1 + 1, y2 - y1 + 1
        if bw < 8 or bh < 8:
            continue
        if water == "bottom" and y2 >= H - 12:
            continue
        if kind == "houses":
            n = 0
            for hy in range(y1 + 1, y2 - 3, 5):
                for hx in range(x1 + 1, x2 - 4, 7):
                    w = rnd.choice([4, 5, 5, 6]); h = rnd.choice([3, 4])
                    if rnd.random() < 0.88 and n < 12 and free(g, hx, hy, w, h, base):
                        house(g, hx, hy, w, h)
                        add_bld(rnd.choice(spec.get("house_kinds", ["tenement", "tenement", "shop"])), hx + w // 2, hy + h - 1)
                        n += 1
            # 院子里点缀几棵树
            for _ in range(int(bw * bh * 0.04)):
                tx, ty = rnd.randint(x1, x2), rnd.randint(y1, y2)
                if g[ty][tx] == base:
                    g[ty][tx] = "T"
        elif kind == "park":
            for _ in range(int(bw * bh * 0.16)):
                tx, ty = rnd.randint(x1, x2), rnd.randint(y1, y2)
                if g[ty][tx] == base:
                    g[ty][tx] = "T"
            add_bld("clocktower", (x1 + x2) // 2, (y1 + y2) // 2)
        elif kind == "market":
            rect(g, x1 + 1, y1 + 1, x2 - 1, y2 - 1, "M")
            add_bld("shop", (x1 + x2) // 2, y1 + 2)
            add_poi("market", "shop", spec.get("market_name", "集市"),
                    ((x1 + x2) // 2, y1 + 4), spec.get("market_desc", "摊棚下摆着当日的货。"))
        elif kind == "church":
            deity = parts[1] if len(parts) > 1 else "night"
            nm = parts[2] if len(parts) > 2 else "教堂"
            cx, cy = x1 + max(0, (bw - 9) // 2), y1 + max(0, (bh - 8) // 2)
            if not free(g, cx, cy, 9, 8, base):
                continue
            church(g, cx, cy)
            add_bld("church", cx + 4, cy + 6)
            add_poi("church_" + deity + str(bi), "church", nm, (cx + 4, cy + 8),
                    spec.get("church_desc", "钟声整点响起。"), deity=deity)
        elif kind == "civic":
            bk = parts[1]; nm = parts[2]; pk = parts[3] if len(parts) > 3 else CIVIC_POI.get(bk, "poi")
            desc = parts[4] if len(parts) > 4 else spec.get("civic_desc", "门口有人进出。")
            w = min(9, bw - 3); h = min(6, bh - 4)
            cx, cy = x1 + 2, y1 + 2
            if not free(g, cx, cy, w, h, base):
                continue
            civic(g, cx, cy, w, h)
            add_bld(bk, cx + w // 2, cy + h - 1)
            add_poi(bk + str(bi), pk, nm, (cx + w // 2, cy + h), desc)
        elif kind == "yard":
            rect(g, x1 + 1, y1 + 1, x2 - 1, y2 - 1, "+")
            rect(g, x1 + 2, y1 + 2, x2 - 2, y2 - 2, base)
            g[y2 - 1][(x1 + x2) // 2] = ","
            bk = parts[1] if len(parts) > 1 else "warehouse"
            add_bld(bk, (x1 + x2) // 2, y1 + 3)
            if len(parts) > 2:
                add_poi(bk + str(bi), CIVIC_POI.get(bk, "poi"), parts[2], ((x1 + x2) // 2, y1 + 5),
                        parts[3] if len(parts) > 3 else "")
        elif kind == "poi":
            pk = parts[1]; nm = parts[2]; desc = parts[3] if len(parts) > 3 else ""
            add_bld(parts[4] if len(parts) > 4 else "ruin", (x1 + x2) // 2, (y1 + y2) // 2)
            add_poi("p%d" % bi, pk, nm, ((x1 + x2) // 2, (y1 + y2) // 2 + 1), desc)
        elif kind == "field":
            for _ in range(int(bw * bh * 0.08)):
                tx, ty = rnd.randint(x1, x2), rnd.randint(y1, y2)
                if g[ty][tx] == base:
                    g[ty][tx] = "T"
            add_bld("ruin", (x1 + x2) // 2, (y1 + y2) // 2)
        elif kind == "open":
            pass
    # 生活配套：有商店的地图必须能吃饭、能租房、能坐车
    if any(pp.get("kind") == "shop" for pp in pois):
        spots = [(mx - 6, my), (mx + 6, my), (mx, my - 6), (mx, my + 6), (mx - 12, my), (mx + 12, my)]
        extra = [
            ("restaurant", {"id": spec["id"] + "_restaurant", "name": spec.get("food_name", "面包房与餐馆"),
                            "kind": "shop", "shop_type": "food",
                            "desc": spec.get("food_desc", "热面包、炖肉和便宜的红茶。饿着肚子可没法调查非凡事件。")}),
            ("estate", {"id": spec["id"] + "_estate", "name": "房产中介", "kind": "estate",
                        "desc": "玻璃窗上贴着一排租售启事，经纪人在擦他的怀表。"}),
            ("carriage", {"id": spec["id"] + "_carriage", "name": "马车行", "kind": "carriage",
                          "desc": "院里停着几辆旧马车，空气里有干草和马粪的味道。"}),
        ]
        def find_spot():
            for r in range(0, 40):
                for dy in range(-r, r + 1):
                    for dx in range(-r, r + 1):
                        if max(abs(dx), abs(dy)) != r:
                            continue
                        x, y = mx + dx, my + dy
                        if x < 2 or y < 2 or x > W - 3 or y > H - 3:
                            continue
                        if (x, y) in used or g[y][x] in ("#", "H", "~", "T", "+", "W", "A", "B"):
                            continue
                        return (x, y)
            return None
        for bk, pdef in extra:
            spot = find_spot()
            if spot is None:
                break
            sx, sy = spot
            used.add((sx, sy))
            pdef = dict(pdef)
            pdef["pos"] = [sx, sy]
            pois.append(pdef)
            buildings.append({"kind": {"restaurant": "shop", "estate": "manor", "carriage": "carriage"}[bk],
                              "pos": [sx, sy], "width": 130})
    # 出生点：主干道交叉口
    spawn = [mx + 1, my + 1]
    if g[spawn[1]][spawn[0]] == "#":
        spawn = [mx, my]
    exits = [{"to": "overworld", "pos": [3, H - 6], "name": spec.get("exit_name", "离开")}]
    for e in spec.get("extra_exits", []):
        exits.append(e)
    data = {
        "id": spec["id"], "name": spec["name"], "region": spec["region"],
        "tile_size": 32, "width": W, "height": H,
        "rows": ["".join(r) for r in g], "legend": LEGEND,
        "spawn": spawn, "pois": pois, "npcs": spec.get("npcs", []),
        "exits": exits, "buildings": buildings, "districts": spec.get("districts", []),
    }
    with open(os.path.join(OUT, spec["id"] + ".json"), "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
    return len(pois), len(buildings)


SPECS = [
 {"id": "backlund_south", "name": "贝克兰德·南区", "region": "backlund", "w": 104, "h": 68, "seed": 11,
  "water": "bottom", "house_kinds": ["tenement", "warehouse", "tenement", "tavern"],
  "market_name": "码头集市", "market_desc": "鱼腥、煤灰与廉价杜松子酒的味道混在一起。",
  "plan": ["houses", "civic|warehouse|码头货栈|poi|吊臂整天响个不停。", "houses", "church|storm|风暴之主教堂",
           "yard|factory|南区工厂", "houses", "civic|tavern|船工酒馆|tavern|水手们在这里赌今天的鱼价。",
           "park", "houses", "civic|police|码头警署|service|巡警对这里的每一条巷子都熟。",
           "church|steam|蒸汽与机械之神教堂", "houses", "civic|shop|船具店|shop|缆绳、灯油和防水油布。",
           "poi|quest|雾中船坞|废弃船坞里夜里有敲击声。|ruin", "houses", "civic|bank|南区储蓄所|bank|柜员对湿手很警惕。",
           "houses", "yard|warehouse|海关仓库", "civic|shop|鱼市|shop|天亮前最热闹。"],
  "districts": [{"id": "dock", "name": "码头区", "desc": "塔索克河入海口，货船与工人昼夜不停。"},
                {"id": "worker", "name": "工人街区", "desc": "联排房挤得密不透风，窗户里透出昏黄的煤气灯。"}]},
 {"id": "backlund_north", "name": "贝克兰德·北区", "region": "backlund", "w": 104, "h": 68, "seed": 12,
  "house_kinds": ["manor", "manor", "tenement", "bookshop"],
  "market_name": "皇后区集市", "market_desc": "绸缎、鲜花与戴着白手套的管家。",
  "plan": ["houses", "park", "church|night|黑夜女神教堂", "houses", "civic|manor|霍尔伯爵府|poi|草坪修剪得没有一根杂草。",
           "park", "houses", "civic|bank|北区银行|bank| marble 柜台后面是金边眼镜。", "church|steam|蒸汽与机械之神教堂",
           "houses", "civic|bookshop|北区书店|study|橱窗里摆着最新的考古期刊。", "park",
           "civic|police|苏格兰场|service|警察厅总部，门口停着黑色马车。", "houses",
           "poi|quest|无人的庄园|夜里窗户自己亮起。|manor", "park", "houses", "civic|theatre|皇家剧院|poi|今晚上演《仲夏夜之梦》。",
           "church|storm|风暴之主教堂", "houses", "park", "civic|shop|珠宝行|shop|定制怀表与家徽戒指。", "houses"],
  "districts": [{"id": "empress", "name": "皇后区", "desc": "贵族与富豪的宅邸，夜里有私人马车来往。"},
                {"id": "park", "name": "公园带", "desc": "树篱、喷泉与骑马道。"}]},
 {"id": "masi_city", "name": "马锡", "region": "masi", "w": 96, "h": 64, "seed": 13,
  "house_kinds": ["tenement", "shop", "bookshop", "apothecary"],
  "market_name": "马锡集市", "market_desc": "奶酪、麦芽酒和刚出炉的黑面包。",
  "plan": ["houses", "church|earth|大地母神教堂", "houses", "civic|shop|药铺|shop|草药味很重。",
           "market", "houses", "civic|bank|马锡银行|bank|利息给得很稳。", "park",
           "church|knowledge|知识与智慧之神教堂", "houses", "civic|bookshop|学徒书店|study|抄本与廉价文法书。",
           "houses", "civic|police|治安所|service|墙上贴着通缉令。", "park", "houses",
           "civic|tavern|麦芽酒馆|tavern|本地人管这里叫“第二个家”。", "houses", "field",
           "civic|apothecary|炼金药房|shop|瓶瓶罐罐摆到门外。", "houses"],
  "districts": [{"id": "old", "name": "老城", "desc": "石板路被磨得发亮。"},
                {"id": "farm", "name": "牧场郊外", "desc": "风车与麦田一直铺到城墙根。"}]},
 {"id": "segall_city", "name": "塞加尔", "region": "segall", "w": 96, "h": 64, "seed": 14,
  "house_kinds": ["tenement", "shop", "warehouse", "tavern"],
  "market_name": "塞加尔集市", "market_desc": "香料、皮革与远方商队的铃声。",
  "plan": ["houses", "market", "church|sun|永恒烈阳教堂", "houses", "civic|bank|商队银行|bank|汇票比金币多。",
           "civic|shop|香料行|shop|豆蔻与肉桂的气味能飘半条街。", "houses", "park",
           "civic|police|城防所|service|长矛靠在墙边。", "houses", "church|earth|大地母神教堂",
           "civic|tavern|商队客栈|tavern|骆驼拴在后院。", "houses", "field", "houses",
           "civic|warehouse|丝织坊|poi|织机声昼夜不停。", "park", "houses", "poi|quest|被封的井|井口缠着铁链。|ruin"],
  "districts": [{"id": "caravan", "name": "商队区", "desc": "客栈、货栈与驼队。"},
                {"id": "hill", "name": "坡城区", "desc": "房子一层叠一层。"}]},
 {"id": "white_river", "name": "白银城", "region": "forsaken_land", "w": 96, "h": 64, "seed": 15, "base": "*",
  "house_kinds": ["ruin", "tenement", "clocktower"],
  "market_name": "白银城集市", "market_desc": "黑暗中唯一的集市，卖的是怪物身上的材料。",
  "plan": ["houses", "field", "houses", "poi|deity|白银城祭坛|供奉着创造一切的主。|ruin",
           "field", "houses", "poi|quest|巨人王庭的裂口|门后是凝固的黑暗。|ruin", "houses",
           "civic|shop|材料铺|shop|收非凡特性，也卖武器。", "field", "houses",
           "civic|bank|白银城库房|bank|这里没有金币，只有计数石。", "park", "houses",
           "civic|police|探索队营地|service|出城猎怪的队伍在这里集结。", "field", "houses",
           "civic|tavern|篝火酒馆|tavern|人们围着火堆唱歌。", "field", "houses", "field"],
  "districts": [{"id": "wall", "name": "城墙之内", "desc": "被神弃之地唯一还亮着灯的地方。"},
                {"id": "wild", "name": "城外荒野", "desc": "黑暗里藏着数不清的怪物。"}]},
 {"id": "moon_city", "name": "月城", "region": "forsaken_land", "w": 88, "h": 60, "seed": 16, "base": "*",
  "house_kinds": ["ruin", "tenement", "clocktower"],
  "market_name": "月城集市", "market_desc": "以物易物，没有人用钱。",
  "plan": ["houses", "field", "poi|deity|月城祭坛|残破的祭坛上还有未熄的烛火。|ruin", "houses",
           "field", "civic|shop|物物交换处|shop|一把弓换三天的口粮。", "houses", "field",
           "civic|service|守夜人|service|他们记得每一次日落。", "houses", "field",
           "poi|quest|扭曲的森林|树木像人一样站着。|ruin", "houses", "field", "houses", "field"],
  "districts": [{"id": "ruin", "name": "旧城废墟", "desc": "月城人住在旧纪元的残骸里。"},
                {"id": "dark", "name": "无光外围", "desc": "再往外就是纯粹的黑暗。"}]},
 {"id": "kaldorain", "name": "卡尔德隆城", "region": "spirit_world", "w": 88, "h": 60, "seed": 17, "base": ",",
  "house_kinds": ["ruin", "clocktower", "cemetery"],
  "market_name": "灵界集市", "market_desc": "没有摊主，货物自己摆着，价格写在虚空里。",
  "plan": ["open", "poi|quest|死亡执政官的宫殿|门半开着。|ruin", "field", "open",
           "poi|deity|不死鸟的残影|它曾经是这里的主人。|ruin", "open", "field",
           "poi|quest|徘徊的灵体|它们在重复生前最后一天。|ruin", "open", "field", "open",
           "civic|shop|灵界商铺|shop|用灵性付账。", "open", "field", "open"],
  "districts": [{"id": "gate", "name": "城门区", "desc": "无数灵体排着队进城。"},
                {"id": "palace", "name": "宫殿区", "desc": "死神的行宫，如今只剩回声。"}]},
 {"id": "aurora_hq", "name": "极光会·幽暗圣所", "region": "loen", "w": 72, "h": 52, "seed": 18, "base": ",",
  "house_kinds": ["ruin", "cemetery"],
  "plan": ["open", "field", "poi|quest|倾听者的雕像|耳语从石像嘴里流出。|ruin", "field",
           "open", "poi|quest|血肉祭坛|祭坛上还有余温。|ruin", "field", "open",
           "poi|deity|真实造物主的圣所|直视它的人都疯了。|ruin", "field", "open", "field",
           "poi|quest|关押失控者的牢房|铁栏后面有人在笑。|ruin", "open"],
  "districts": [{"id": "hall", "name": "圣所大厅", "desc": "极光会信徒集会之处。"},
                {"id": "crypt", "name": "地窖", "desc": "关押与献祭的地方。"}]},
 {"id": "psych_alchemy", "name": "心理炼金会·心灵大厅", "region": "loen", "w": 72, "h": 52, "seed": 19, "base": ",",
  "house_kinds": ["cemetery", "clocktower"],
  "plan": ["open", "poi|study|心灵图书馆|书架上的书记录着别人的梦。|bookshop", "field",
           "poi|quest|催眠之镜|照镜子的人会忘记自己是谁。|ruin", "open", "field",
           "poi|study|梦境实验室|study|躺椅与怀表。|manor", "field", "open",
           "poi|quest|被囚的梦|梦里有座城市在燃烧。|ruin", "field", "open"],
  "districts": [{"id": "hall", "name": "大厅", "desc": "白色石柱与永不熄灭的蜡烛。"},
                {"id": "lab", "name": "实验室", "desc": "心理炼金会研究集体潜意识的地方。"}]},
 {"id": "rose_school", "name": "玫瑰学派·月亮祭坛", "region": "south_continent", "w": 72, "h": 52, "seed": 20,
  "house_kinds": ["ruin", "cemetery"],
  "plan": ["field", "poi|quest|剥皮者的刑台|上面的痕迹很新。|ruin", "field",
           "poi|deity|原始月亮的祭坛|血色的月光落在这里。|ruin", "field",
           "poi|quest|放纵派的集会所|门内传出嘶吼。|ruin", "field", "open",
           "poi|quest|被囚的节制派信徒|她们在低声祈祷。|ruin", "field", "open"],
  "districts": [{"id": "altar", "name": "祭坛区", "desc": "玫瑰学派在南大陆的据点。"},
                {"id": "jungle", "name": "丛林外围", "desc": "藤蔓遮住了所有通往这里的路。"}]},
 {"id": "storm_abyss", "name": "风暴之渊", "region": "sunia_sea", "w": 88, "h": 60, "seed": 21, "base": ".",
  "water": "left", "house_kinds": ["lighthouse", "warehouse", "tenement"],
  "market_name": "帕苏岛集市", "market_desc": "渔民与水手的市场，卖咸鱼与缆绳。",
  "plan": ["houses", "church|storm|风暴之主大教堂|风暴教会的总部，教皇在此。", "houses",
           "civic|bank|海港银行|bank|水手们把工钱存到这里。", "houses", "market",
           "civic|police|海防署|service|负责清理海盗与海怪。", "houses", "park",
           "civic|tavern|老锚酒馆|tavern|墙上挂着鲸骨。", "houses", "field",
           "poi|quest|风暴之渊|海面下的巨大漩涡。|lighthouse", "houses", "field"],
  "districts": [{"id": "holy", "name": "圣域", "desc": "风暴教会的核心，寻常人不敢靠近。"},
                {"id": "port", "name": "渔港", "desc": "帕苏岛的港口小镇。"}]},
 {"id": "black_emperor", "name": "黑皇帝号", "region": "sunia_sea", "w": 72, "h": 48, "seed": 22, "base": "~",
  "water": "all", "deck": True, "house_kinds": ["crate"],
  "plan": ["open", "open", "open", "open", "open", "open", "open", "open", "open", "open", "open", "open"],
  "districts": [{"id": "deck", "name": "甲板", "desc": "幽灵船的甲板，木板永远潮湿。"}]},
 {"id": "gold_coast", "name": "黄金海岸", "region": "south_continent", "w": 96, "h": 64, "seed": 23,
  "water": "bottom", "house_kinds": ["warehouse", "tenement", "shop", "tavern"],
  "market_name": "黄金海岸集市", "market_desc": "黄金、象牙与被贩卖的命运。",
  "plan": ["houses", "market", "civic|bank|殖民银行|bank|金砖在柜台后面发光。", "houses",
           "church|earth|大地母神教堂", "civic|warehouse|货栈|poi|堆满来自北大陆的货物。",
           "houses", "civic|police|殖民警署|service|鞭子比枪更好用。", "park", "houses",
           "civic|tavern|棕榈酒馆|tavern|混着朗姆与血。", "houses", "yard|warehouse|奴隶市场",
           "poi|quest|沉船湾|夜里能看见桅杆。|ruin", "houses", "civic|shop|象牙行|shop|不问来路。",
           "houses", "field"],
  "districts": [{"id": "port", "name": "港口区", "desc": "殖民者与本地人混居。"},
                {"id": "jungle", "name": "丛林边缘", "desc": "再往里就是南大陆的腹地。"}]},
 {"id": "star_plateau", "name": "星星高原", "region": "south_continent", "w": 96, "h": 64, "seed": 24,
  "house_kinds": ["ruin", "tenement", "clocktower"],
  "market_name": "高原集市", "market_desc": "盐、羊毛与星石。",
  "plan": ["field", "houses", "poi|quest|星界祭坛|祭坛上的石头会自己移动。|ruin", "field",
           "houses", "church|night|黑夜女神教堂", "field", "civic|shop|盐商|shop|盐比黄金贵。",
           "houses", "field", "poi|quest|拜朗帝国遗迹|石柱上刻着失传的文字。|ruin", "houses",
           "field", "civic|tavern|高原客栈|tavern|酥油茶与干肉。", "houses", "field", "houses"],
  "districts": [{"id": "plateau", "name": "高原", "desc": "稀薄空气与满天星斗。"},
                {"id": "ruin", "name": "遗迹带", "desc": "拜朗帝国留下的断壁。"}]},
]

if __name__ == "__main__":
    for s in SPECS:
        p, b = build(s)
        print("%-16s pois=%d buildings=%d" % (s["id"], p, b))
