#!/usr/bin/env python3
"""一次性（可重复从备份还原重跑）执行：
1. 扩大公开固定城市地图，向外扩展街区网格、风格建筑与功能性POI（全部BFS连通验证）。
2. 修正官方设定集明确指出的地理/教会错误：康斯顿·风城归属鲁恩（原误写康斯坦丁且在因蒂斯）、
   特里尔战神教堂改为因蒂斯主流教会、贝克兰德知识教堂改为合法传教信仰、伦堡知识圣殿总部。
3. 清理圣赛琳娜大教堂、极光会圣所、心理炼金大厅、玫瑰祭坛、黑皇帝号上违和的银行/房产中介/马车行等 POI，
   换成真实功能室内（enter_kind 进入对应室内场景）。
4. 新增固定地图 winter_sanctuary：凛冬郡·宁静教堂（圣堂，黑夜女神教会总部）。
5. 修正 churches.json 各教会非凡队伍与祈祷手势字段，追加圣堂、风暴之渊总部教会数据。
"""
import json, glob, os, shutil, copy, hashlib, random
from collections import deque

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BK = "/tmp/canon_open_backup"
os.makedirs(BK, exist_ok=True)

def backup(rel):
    src = os.path.join(ROOT, rel)
    dst = os.path.join(BK, rel)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    if not os.path.exists(dst):
        if os.path.isdir(src):
            shutil.copytree(src, dst)
        else:
            shutil.copy2(src, dst)

for rel in ["data/fixed_maps", "data/world/churches.json", "data/world/factions.json",
            "data/world/npcs.json", "data/world/companions.json", "data/world/regions.json", "data/world/quests.json"]:
    backup(rel)

def restore():
    for rel in ["data/fixed_maps", "data/world/churches.json", "data/world/factions.json",
                "data/world/npcs.json", "data/world/companions.json", "data/world/regions.json", "data/world/quests.json"]:
        dst = os.path.join(BK, rel)
        out = os.path.join(ROOT, rel)
        if os.path.isdir(dst):
            if os.path.exists(out):
                shutil.rmtree(out)
            shutil.copytree(dst, out)
        else:
            shutil.copy2(dst, out)

# 幂等：若之前跑过，先还原干净备份
tingen_chk = json.load(open(os.path.join(ROOT, "data/fixed_maps/tingen.json"), encoding="utf-8"))
if tingen_chk.get("open_expanded"):
    restore()

def loadj(rel):
    return json.load(open(os.path.join(ROOT, rel), encoding="utf-8"))

def savej(rel, d):
    with open(os.path.join(ROOT, rel), "w", encoding="utf-8") as f:
        json.dump(d, f, ensure_ascii=False, indent=1)

quests = loadj("data/world/quests.json")
protected_pois = set()
for q in quests:
    for st in q.get("stages", []):
        o = st.get("objective", {})
        if o.get("type") == "interact":
            protected_pois.add(str(o.get("target", "")))

# ---------------------------------------------------------------- 1. 地理名称与归属修正
m_const = loadj("data/fixed_maps/constantin.json")
m_const["name"] = "康斯顿（风城）"
m_const["region"] = "loen"
m_const["city_group"] = "康斯顿"
m_const["lore_desc"] = "鲁恩王国间海郡首府，又称「风城」，是鲁恩第二大城市，煤钢产业极度发达。工业城市多信仰蒸汽与机械之神，间海沿岸多信仰风暴之主。"
for p in m_const.get("pois", []):
    if p["id"] == "constantin_church" and p.get("name") == "永恒烈阳教堂":
        p["name"] = "蒸汽与机械之神大教堂（风城）"
savej("data/fixed_maps/constantin.json", m_const)

m_len = loadj("data/fixed_maps/lenburg_city.json")
m_len["name"] = "伦堡首都·艾萨拉"
savej("data/fixed_maps/lenburg_city.json", m_len)

m_trier = loadj("data/fixed_maps/trier.json")
for p in m_trier.get("pois", []):
    if "战神" in str(p.get("name", "")):
        p["name"] = str(p["name"]).replace("战神教堂", "蒸汽与机械之神圣堂").replace("战神", "永恒烈阳")
savej("data/fixed_maps/trier.json", m_trier)

m_bw = loadj("data/fixed_maps/backlund_west.json")
for p in m_bw.get("pois", []):
    if "知识与智慧之神" in str(p.get("name", "")):
        p["name"] = str(p["name"]).replace("知识与智慧之神教堂", "圣风大教堂（风暴之主教区）").replace("知识与智慧之神", "风暴之主")
savej("data/fixed_maps/backlund_west.json", m_bw)

# ---------------------------------------------------------------- 2. 特殊地图世俗污染 POI 清理
SECULAR_BAD = {"bank", "estate", "carriage", "stock", "auction", "tavern"}

def nearest_free(rows, legend, tx, ty, w, h, min_sep_pts, sep=5):
    def ok(x, y):
        if not (1 <= x < w - 1 and 1 <= y < h - 1):
            return False
        ch = rows[y][x]
        if bool(legend.get(ch, {}).get("solid", True)):
            return False
        for (px, py) in min_sep_pts:
            if abs(px - x) + abs(py - y) < sep:
                return False
        return True
    if ok(tx, ty):
        return (tx, ty)
    for r in range(1, 28):
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                if abs(dx) + abs(dy) != r:
                    continue
                if ok(tx + dx, ty + dy):
                    return (tx + dx, ty + dy)
    return (max(2, min(w - 3, tx)), max(2, min(h - 3, ty)))

def replace_special_pois(mid, specs, also_kinds=None):
    rel = f"data/fixed_maps/{mid}.json"
    m = loadj(rel)
    remove_kinds = set(SECULAR_BAD) | set(also_kinds or [])
    kept = []
    used_pts = []
    for p in m.get("pois", []):
        k = str(p.get("kind", ""))
        is_new_secular = (k in remove_kinds or p.get("name") in ("房产中介", "马车行")) and str(p.get("id", "")) not in protected_pois
        if is_new_secular:
            continue
        # 特别移除专门给教堂/圣所塞的编号世俗POI（id带 _bank/_estate/_carriage/_shop/_tavern 后缀且不受保护）
        pid = str(p.get("id", ""))
        if any(pid.endswith("_" + sk) for sk in ["bank", "estate", "carriage", "shop", "tavern", "stock", "auction"]) and pid not in protected_pois:
            # 如果是教堂的教堂POI则保留（kind church 不以这些结尾），带shop后缀且原本就是商铺则按设定清
            continue
        kept.append(p)
        used_pts.append((int(p["pos"][0]), int(p["pos"][1])))
    rows = [list(r) for r in m["rows"]]
    w, h = m["width"], m["height"]
    legend = m["legend"]
    for i, sp in enumerate(specs):
        pos = nearest_free(rows, legend, int(sp["at"][0]), int(sp["at"][1]), w, h, used_pts, 5)
        used_pts.append(pos)
        e = {
            "id": f"{mid}_sacred_{i}",
            "name": sp["name"], "kind": sp.get("kind", "quest"),
            "pos": [pos[0], pos[1]],
            "desc": sp.get("desc", ""),
        }
        if "enter_kind" in sp:
            e["enter_kind"] = sp["enter_kind"]
            e["kind"] = sp.get("kind", "poi")
        m_poi = e
        kept.append(m_poi)
    m["pois"] = kept
    # 外墙/祭坛建筑贴图上原有的世俗 label 不改 sprite，保留装饰感
    savej(rel, m)

replace_special_pois("st_selena_cathedral", [
    {"name": "告解与忏悔圣堂", "enter_kind": "church", "at": [14, 16], "desc": "烛光摇曳的告解室。"},
    {"name": "圣典藏书室", "enter_kind": "library", "at": [40, 14], "desc": "收藏教会典籍与黑夜圣训的书室。"},
    {"name": "圣徒灵柩与圣水泉", "kind": "deity", "at": [28, 30], "desc": "供奉圣徒遗骸的地下灵柩堂。"},
    {"name": "烛火祈祷长廊", "kind": "church", "at": [40, 28], "desc": "信徒献上蜡烛与祷告的回廊。"},
])
replace_special_pois("aurora_hq", [
    {"name": "倒吊巨神像前厅", "kind": "deity", "at": [20, 12], "desc": "倒吊的巨人圣像投下长长的影子。"},
    {"name": "神使密典室", "enter_kind": "study", "at": [52, 12], "desc": "字母先生们抄录神启的书房。"},
    {"name": "苦修静室", "enter_kind": "church", "at": [20, 40], "desc": "修持精神、发掘神性的静室。"},
    {"name": "圣物封存间", "enter_kind": "warehouse", "at": [52, 40], "desc": "尘封铁箱里存放着仪式材料与缴获物。"},
])
replace_special_pois("psych_alchemy", [
    {"name": "心灵诊疗室", "enter_kind": "clinic", "at": [20, 14], "desc": "心理炼金会医师为病人疏导疯狂与创伤的地方。"},
    {"name": "评议团议事厅", "enter_kind": "manor", "at": [52, 14], "desc": "七张人格面具在圆桌后投下审视的目光。"},
    {"name": "人格面具陈列室", "enter_kind": "museum", "at": [36, 38], "desc": "陈列着过往评议委员遗留下的面具与笔记。"},
])
replace_special_pois("rose_school", [
    {"name": "节制苦修室", "enter_kind": "church", "at": [20, 14], "desc": "以钉刺与静默磨砺意志的密室。"},
    {"name": "秘药与月光花圃", "enter_kind": "apothecary", "at": [52, 14], "desc": "在不见天日的温棚里培育仪式草药。"},
    {"name": "学派魔典室", "enter_kind": "study", "at": [36, 38], "desc": "记载定义魔法与古老仪式的书库。"},
])
replace_special_pois("black_emperor", [
    {"name": "黑皇帝号船长室", "enter_kind": "manor", "at": [36, 10], "desc": "挂着海图与老式六分仪的船长舱。"},
    {"name": "黑市货舱交易间", "enter_kind": "shop", "at": [18, 32], "desc": "积满海盐的木箱里装着来历不明的非凡材料。"},
], also_kinds={"carriage", "estate"})

# ---------------------------------------------------------------- 3. 公开城市外扩与建筑入户标注
ALL_BLD_KINDS = ["church", "tavern", "shop", "bookshop", "apothecary", "theatre", "police", "manor",
                 "tenement", "factory", "warehouse", "clocktower", "intis_ivory", "port_colonial", "steam_brass"]

CITY_NAMING = {
    "tingen": ("廷根", ["佐特兰街公寓", "阿霍瓦街裁缝铺", "铁十字街杂货店", "水仙花街宅邸", "大学区讲堂", "锡安河书报亭", "铜锣街小教堂", "老工坊蒸汽铺"]),
    "backlund": ("贝克兰德", ["伯克伦德街宅邸", "乔伍德街公寓", "塔索河仓储行", "铁桥区蒸汽工场", "皇后区歌剧院别馆", "白玫瑰街诊所", "金属街商行", "圣风街祈祷堂", "东区济贫食堂", "博宁街旧书店"]),
    "bayam": ("拜亚姆", ["蓝山街海员旅馆", "烈酒与海盐馆", "香料群岛商栈", "慷慨城教堂", "码头搬运货栈", "港口水手公寓"]),
    "pridemoor": ("普利兹港", ["深水港船坞工坊", "海关税关大楼", "南航线货栈", "灯塔街海员俱乐部", "普利兹老修道院"]),
    "constantin": ("康斯顿", ["煤钢联合高炉厂", "风城矿工食堂", "钢铁大街公寓", "蒸汽机械分堂", "间海航运货栈"]),
    "trier": ("特里尔", ["莱恩河白楼公馆", "加布里埃尔街咖啡馆", "共和国剧院分厅", "金羊毛商会", "红桥工匠铺"]),
    "st_millom": ("圣密隆", ["艾因霍恩武馆", "北境皮货行", "巨人血脉骑士舍", "黄昏巨殿偏殿", "寒铁兵工坊"]),
    "default": ("城区", ["新街坊公寓", "街角杂货铺", "家庭小餐馆", "城市书房", "街坊诊所", "手工坊", "片区小教堂"]),
}

PUBLIC_URBAN = [
    "tingen", "tingen_east", "tingen_north", "backlund_bridge", "backlund_east", "backlund_north",
    "backlund_south", "backlund_west", "bayam_port", "constantin", "pridemoor", "trier",
    "st_millom", "feynapotter_city", "lenburg_city", "masi_city", "segall_city",
    "gold_coast", "star_plateau", "storm_abyss", "st_selena_cathedral",
]

def bfs_reachable(rows, legend, sx, sy, w, h):
    seen = set()
    if not (0 <= sx < w and 0 <= sy < h):
        sx, sy = w // 2, h // 2
    # 找离 spawn 最近的可走点
    start = None
    for r in range(0, 12):
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                x, y = sx + dx, sy + dy
                if 0 <= x < w and 0 <= y < h and not legend.get(rows[y][x], {}).get("solid", True):
                    start = (x, y)
                    break
            if start:
                break
        if start:
            break
    if start is None:
        return {(w // 2, h // 2)}
    q = deque([start])
    seen.add(start)
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if 0 <= nx < w and 0 <= ny < h and (nx, ny) not in seen:
                ch = rows[ny][nx]
                if not legend.get(ch, {}).get("solid", True):
                    seen.add((nx, ny))
                    q.append((nx, ny))
    return seen

def naming_for(mid):
    if mid.startswith("tingen"):
        return CITY_NAMING["tingen"]
    if mid.startswith("backlund") or mid == "st_selena_cathedral":
        return CITY_NAMING["backlund"]
    if mid.startswith("bayam"):
        return CITY_NAMING["bayam"]
    if mid.startswith("pridemoor"):
        return CITY_NAMING["pridemoor"]
    if mid.startswith("constantin"):
        return CITY_NAMING["constantin"]
    if mid.startswith("trier"):
        return CITY_NAMING["trier"]
    if mid.startswith("st_millom"):
        return CITY_NAMING["st_millom"]
    return CITY_NAMING["default"]

for mid in PUBLIC_URBAN:
    rel = f"data/fixed_maps/{mid}.json"
    m = loadj(rel)
    W, H = int(m["width"]), int(m["height"])
    NW, NH = W + 24, H + 16
    legend = m["legend"]
    non_solid = [k for k, v in legend.items() if not v.get("solid", False)]
    g_ch = "." if "." in non_solid else (non_solid[0] if non_solid else ".")
    s_ch = "," if "," in non_solid else g_ch
    rows = [list(r) + [g_ch] * 24 for r in m["rows"]]
    while len(rows) < H:
        rows.append([g_ch] * NW)
    for _ in range(16):
        rows.append([g_ch] * NW)

    # 先算原区域可达集合（在原尺寸内 BFS）
    reach_old = bfs_reachable([r[:W] for r in rows[:H]], legend, int(m["spawn"][0]), int(m["spawn"][1]), W, H)
    # 原右侧外墙与下侧外墙打通三条连接走廊（只在围墙边缘带切，不挖穿内部建筑）
    cand_ys = [y for y in range(max(3, H // 2 - 14), H - 3) if (W - 7, y) in reach_old or (W - 8, y) in reach_old]
    chosen_y = []
    for target in [H - 10, H + 4, H + 11]:
        best_y = None
        best_d = 999
        for y in range(max(4, target - 7), min(NH - 3, target + 8)):
            # 找离该行最近的可达点
            for x in range(W - 14, W - 2):
                if (x, y) in reach_old:
                    if abs(y - target) < best_d:
                        best_d = abs(y - target)
                        best_y = y
                        start_x = x
                    break
        if best_y is not None:
            chosen_y.append((best_y, start_x))
    if not chosen_y:
        chosen_y = [(H - 6, W - 8)]
    for by, sx in chosen_y:
        for x in range(sx, NW - 2):
            rows[by][x] = s_ch
            if by + 1 < NH - 1 and x >= W - 2:
                rows[by + 1][x] = s_ch

    # 扩展区街道网格：竖街与横街
    ext_xs = [x for x in range(W + 5, NW - 3, 8)]
    ext_ys = sorted(set([y for y in range(H - 4, NH - 2, 8)] + [y for y, _ in chosen_y]))
    for x in ext_xs:
        for y in range(H - 6, NH - 1):
            if 0 <= y < NH:
                rows[y][x] = s_ch
    for y in ext_ys:
        for x in range(W + 1, NW - 1):
            if 0 <= y < NH:
                rows[y][x] = s_ch

    reach_now = bfs_reachable(rows, legend, int(m["spawn"][0]), int(m["spawn"][1]), NW, NH)
    reach_set = reach_now

    # 在扩展区放建筑（避开街道，门阶必须落在可达格）
    town_name, labels = naming_for(mid)
    style_tint = m.get("style_tint", [0.95, 0.95, 0.98])
    placed = []
    new_blds = []
    bidx = 0
    for by in range(H + 2, NH - 3, 7):
        for bx in range(W + 2, NW - 4, 8):
            if len(new_blds) >= 22:
                break
            # 候选位置微调找不在街道上的空地
            found = None
            for dx, dy in [(0, 0), (2, 0), (0, 2), (2, 2), (-1, 1), (1, -2), (3, 3)]:
                cx, cy = bx + dx, by + dy
                if not (W + 1 <= cx < NW - 2 and H + 1 <= cy < NH - 2):
                    continue
                if rows[cy][cx] == s_ch or rows[cy][cx + 1] == s_ch:
                    continue
                if any(abs(cx - ox) < 6 and abs(cy - oy) < 6 for ox, oy in placed):
                    continue
                # 门阶附近必须有可达非固体点
                door_ok = False
                for ddx, ddy in [(0, 1), (1, 1), (-1, 1), (0, 2), (1, 2), (2, 1)]:
                    if (cx + ddx, cy + ddy) in reach_set:
                        door_ok = True
                        break
                if door_ok:
                    found = (cx, cy)
                    break
            if not found:
                continue
            placed.append(found)
            label = labels[bidx % len(labels)]
            bkind = ALL_BLD_KINDS[(bidx * 5 + abs(hash(mid)) % 3) % len(ALL_BLD_KINDS)]
            # 按名字匹配建筑贴图类型与 enter_kind
            enter_kind = ""
            if "教堂" in label or "圣堂" in label or "祈祷堂" in label or "修道院" in label:
                bkind, enter_kind = "church", "church"
            elif "诊所" in label or "医院" in label or "济贫" in label:
                bkind, enter_kind = "shop", "clinic"
            elif "公寓" in label or "街坊" in label:
                bkind, enter_kind = "tenement", "tenement"
            elif "宅邸" in label or "公馆" in label or "白楼" in label:
                bkind, enter_kind = "manor", "manor"
            elif "工" in label or "高炉" in label or "工坊" in label:
                bkind, enter_kind = "factory", "factory"
            elif "书店" in label or "书报" in label or "书房" in label or "讲堂" in label:
                bkind, enter_kind = "bookshop", "library" if "书报" not in label else "study"
            elif "茶" in label or "咖啡" in label or "酒馆" in label or "旅馆" in label or "食堂" in label:
                bkind, enter_kind = "tavern", "tavern" if "旅馆" not in label else "restaurant"
            elif "剧院" in label or "剧场" in label:
                bkind, enter_kind = "theatre", "theatre"
            elif "货栈" in label or "仓储" in label:
                bkind, enter_kind = "warehouse", "warehouse"
            elif "武馆" in label or "税关" in label:
                bkind, enter_kind = "police", "police"
            else:
                bkind, enter_kind = "shop", "shop"
            tint_jit = 0.92 + ((bidx * 7) % 11) * 0.015
            new_blds.append({
                "kind": bkind, "pos": [float(found[0]), float(found[1])],
                "width": 138 + (bidx % 3) * 12, "label": label, "enter_kind": enter_kind,
                "tint": [min(1.25, float(style_tint[0]) * tint_jit), min(1.25, float(style_tint[1]) * tint_jit), min(1.25, float(style_tint[2]) * tint_jit)],
            })
            bidx += 1

    # 给老建筑也补默认 enter_kind（未显式标注的走 BUILDING_ENTER_MAP，纯装饰 cemetery/ruin 标空）
    all_blds = m.get("buildings", []) + new_blds
    for b in all_blds:
        if "enter_kind" not in b:
            bk = str(b.get("kind", ""))
            if bk in ["cemetery", "ruin"]:
                b["enter_kind"] = ""
            elif bk in ["church", "tavern", "shop", "bookshop", "apothecary", "theatre", "police", "manor",
                        "tenement", "factory", "carriage", "clocktower", "intis_ivory", "port_colonial", "steam_brass"]:
                pass  # 留给 BUILDING_ENTER_MAP 默认

    # 新扩区功能 POI（全部能真实交互/进屋/乘车，绝不只弹文字）
    new_pois = []
    poi_specs = [
        {"kind": "station", "name": f"{town_name}新城蒸汽车站"},
        {"kind": "carriage", "name": f"{town_name}出租马车招呼站"},
        {"kind": "theatre", "name": f"{town_name}街心露天戏台"},
        {"kind": "shop", "shop_type": "food", "name": f"{town_name}街口热汤餐棚", "enter_kind": "restaurant"},
        {"kind": "study", "name": f"{town_name}公共阅报与旧书摊"},
        {"kind": "church", "name": f"{town_name}街头慈悲神龛"},
    ]
    used_p = [(int(p["pos"][0]), int(p["pos"][1])) for p in m.get("pois", [])] + placed
    pi = 0
    for k, spec in enumerate(poi_specs):
        pos = nearest_free(rows, legend, W + 8 + (k % 3) * 6, H + 6 + (k // 3) * 6, NW, NH, used_p, 7)
        if pos in reach_set:
            used_p.append(pos)
            e = {"id": f"{mid}_ext_poi_{k}", "name": spec["name"], "kind": spec["kind"],
                 "pos": [pos[0], pos[1]], "desc": spec["name"]}
            if "shop_type" in spec:
                e["shop_type"] = spec["shop_type"]
            if "enter_kind" in spec:
                e["enter_kind"] = spec["enter_kind"]
            new_pois.append(e)
            pi += 1

    m["rows"] = ["".join(r) for r in rows]
    m["width"] = NW
    m["height"] = NH
    m["buildings"] = all_blds
    m["pois"] = m.get("pois", []) + new_pois
    m["open_expanded"] = True
    # 普通公共城市标记公共客运可达
    if mid not in ["aurora_hq", "psych_alchemy", "rose_school"]:
        m["public_transit_off"] = False
    savej(rel, m)

# 特殊非公共地图标记 public_transit_off
for mid in ["god_realm", "dream_arena", "rift_arena", "cult_ritual", "aurora_hq", "psych_alchemy", "rose_school", "black_emperor", "white_river", "moon_city", "kaldorain"]:
    rel = f"data/fixed_maps/{mid}.json"
    if os.path.exists(os.path.join(ROOT, rel)):
        m = loadj(rel)
        m["public_transit_off"] = True
        savej(rel, m)

# ---------------------------------------------------------------- 4. 新增固定地图：凛冬郡·宁静教堂（圣堂）
def build_winter_sanctuary():
    W, H = 104, 70
    legend = {
        ".": {"kind": "snow", "solid": False, "color": "#6f7c8c"},
        ",": {"kind": "road", "solid": False, "color": "#505b68"},
        "#": {"kind": "wall", "solid": True, "color": "#232934"},
        "B": {"kind": "floor", "solid": False, "color": "#46515f"},
    }
    # TerrainGen KIND_TO_TILE 若不认 snow kind，退回 stone/grass 现有 kind 名
    # 使用安全 kind 名称 stone / road / wall / floor
    legend["."]["kind"] = "grass"
    legend[","]["kind"] = "road"
    rows = [["." for _ in range(W)] for _ in range(H)]
    # 外围墙
    for x in range(W):
        rows[0][x] = "#"
        rows[H - 1][x] = "#"
    for y in range(H):
        rows[y][0] = "#"
        rows[y][W - 1] = "#"
    # 主干石道十字与环道
    for x in range(2, W - 2):
        for y in (32, 33, 34, 60, 61):
            rows[y][x] = ","
    for y in range(2, H - 2):
        for x in (50, 51, 52, 53, 14, 15, 88, 89):
            rows[y][x] = ","
    # 大教堂前广场
    for y in range(20, 32):
        for x in range(36, 68):
            rows[y][x] = "B"
    pois = [
        {"id": "sanctuary_high_altar", "name": "宁静教堂·黑夜女神总圣徽", "kind": "deity", "pos": [52, 21], "desc": "十三位大主教与教宗祈祷之地。"},
        {"id": "sanctuary_enter", "name": "步入宁静教堂大殿", "kind": "poi", "enter_kind": "church", "pos": [46, 26], "desc": "巨大的黑曜石拱门下，烛火如星。"},
        {"id": "sanctuary_vault_office", "name": "值夜者总堂事务厅", "kind": "poi", "enter_kind": "police", "pos": [58, 26], "desc": "红手套与高级执事接令的地方。"},
        {"id": "sanctuary_archive", "name": "圣堂秘典档案室", "kind": "study", "pos": [30, 24], "desc": "保存第四纪以来教会密档的藏经楼。"},
        {"id": "sanctuary_pilgrim_inn", "name": "圣堂朝圣者旅店", "kind": "tavern", "pos": [28, 42], "desc": "长途跋涉来朝觐的信徒在此歇脚。"},
        {"id": "sanctuary_supper", "name": "修会施粥与茶房", "kind": "shop", "shop_type": "food", "enter_kind": "restaurant", "pos": [72, 42], "desc": "热汤与黑面包的香气飘在雪夜里。"},
        {"id": "sanctuary_relic_shop", "name": "教会圣物与银器店", "kind": "shop", "pos": [22, 58], "desc": "出售受祝福的银器、圣水与圣徽。"},
        {"id": "sanctuary_station", "name": "凛冬圣堂蒸汽火车站", "kind": "station", "pos": [86, 60], "desc": "北方铁路支线终点站，通往贝克兰德与康斯顿方向。"},
        {"id": "sanctuary_carriage", "name": "凛冬出租马车站", "kind": "carriage", "pos": [74, 61], "desc": "黑马喷着白气，车夫裹着厚皮裘。"},
        {"id": "sanctuary_cemetery_gate", "name": "安眠者陵园入口", "kind": "church", "pos": [18, 30], "desc": "值夜者守护的寂静墓园，墓碑覆满薄雪。"},
    ]
    buildings = [
        {"kind": "church", "pos": [52.0, 14.0], "width": 300, "label": "宁静教堂（圣堂·黑夜总部）", "enter_kind": "church", "tint": [0.82, 0.90, 1.12]},
        {"kind": "fortress_sun", "pos": [30.0, 16.0], "width": 160, "label": "教宗与大主教区修院", "enter_kind": "manor", "tint": [0.78, 0.84, 0.98]},
        {"kind": "death_obsidian", "pos": [74.0, 16.0], "width": 170, "label": "圣堂查尼斯门档案馆", "enter_kind": "study", "tint": [0.85, 0.88, 1.1]},
        {"kind": "clocktower", "pos": [38.0, 16.0], "width": 120, "label": "圣堂钟塔", "enter_kind": "study"},
        {"kind": "clocktower", "pos": [66.0, 16.0], "width": 120, "label": "北翼守望塔", "enter_kind": "study"},
        {"kind": "tavern", "pos": [28.0, 38.0], "width": 140, "label": "朝圣者旅店"},
        {"kind": "shop", "pos": [72.0, 38.0], "width": 130, "label": "修会茶房", "enter_kind": "restaurant"},
        {"kind": "shop", "pos": [22.0, 54.0], "width": 130, "label": "圣物银器铺"},
        {"kind": "church", "pos": [18.0, 24.0], "width": 150, "label": "陵园小堂"},
        {"kind": "manor", "pos": [84.0, 28.0], "width": 150, "label": "神职人员宿舍", "enter_kind": "tenement"},
        {"kind": "tenement", "pos": [24.0, 48.0], "width": 135, "label": "教区仆役院", "enter_kind": "tenement"},
        {"kind": "factory", "pos": [80.0, 52.0], "width": 145, "label": "圣堂锅炉供暖房", "enter_kind": "factory"},
    ]
    m = {
        "id": "winter_sanctuary", "name": "凛冬郡·宁静教堂（圣堂）", "region": "loen",
        "city_group": "凛冬圣堂", "style_name": "北境雪夜·哥特圣堂", "style_tint": [0.86, 0.92, 1.06],
        "width": W, "height": H, "spawn": [52, 36],
        "rows": ["".join(r) for r in rows], "legend": legend,
        "pois": pois, "buildings": buildings, "exits": [{"pos": [52, 61], "name": "离开宁静教区，走向鲁恩北境原野", "to": "overworld"}],
        "npcs": [], "enemies": [], "no_ambient": True, "open_expanded": True,
        "lore_desc": "黑夜女神教会总部，俗称「圣堂」。位于鲁恩王国最北方凛冬郡，毗邻弗萨克帝国，教宗与大主教议会驻地。",
    }
    savej("data/fixed_maps/winter_sanctuary.json", m)

build_winter_sanctuary()

# 圣密隆城外黄昏巨殿地标 POI（战神教会宗座） & 艾萨拉知识圣殿 POI
m_sm = loadj("data/fixed_maps/st_millom.json")
if not any(p["id"] == "dusk_palace_gate" for p in m_sm["pois"]):
    m_sm["pois"].append({"id": "dusk_palace_gate", "name": "城外·黄昏巨殿（战神教会宗座）", "kind": "poi",
                         "enter_kind": "church", "pos": [14, 12], "desc": "战神教会宗座圣堂，供奉战争与黄昏巨人的殿堂。"})
savej("data/fixed_maps/st_millom.json", m_sm)

# regions.json 把新地图与修正后的康斯顿归位
regs = loadj("data/world/regions.json")
if isinstance(regs, list):
    for r in regs:
        if r.get("id") == "loen":
            fm = r.get("fixed_maps", [])
            for nm in ["winter_sanctuary", "constantin", "pridemoor"]:
                if nm not in fm:
                    fm.append(nm)
            r["fixed_maps"] = fm
        if r.get("id") == "intis":
            fm = [x for x in r.get("fixed_maps", []) if x != "constantin"]
            r["fixed_maps"] = fm
    savej("data/world/regions.json", regs)

# ---------------------------------------------------------------- 5. churches.json 修正与祈祷姿势
churches = loadj("data/world/churches.json")
# 官方部门修正：值夜者只属黑夜女神教会；风暴代罚者；蒸汽机械之心；大地神恩/神眷双体系
DEPT_MAP = {
    "黑夜女神": [
        {"id": "nighthawk", "name": "值夜者", "desc": "黑夜教会非凡者队伍，处理超凡事件、猎杀失控者与邪祟；红手套是其中的精英代称。", "ranks": ["正式队员", "资深队员", "小队长", "执事", "高级执事", "红手套"]},
        {"id": "clergy", "name": "神职人员", "desc": "主持弥撒、安魂与告解，安抚信徒；教宗之下设十三位大主教与九位高级执事。", "ranks": ["助祭", "司祭", "主教", "大主教"]},
        {"id": "archive", "name": "档案与查尼斯门", "desc": "保管封印物清单、案件卷宗与圣物库钥匙。", "ranks": ["抄录员", "档案员", "守档人"]},
        {"id": "charity", "name": "济贫与墓园修会", "desc": "救济贫民、守护墓园，替教会收集民间异闻。", "ranks": ["义工", "干事", "理事"]},
    ],
    "风暴之主": [
        {"id": "punisher", "name": "代罚者", "desc": "风暴之主教会非凡者队伍。教义以风暴般的酷烈对待敌人，代主惩罚罪恶。", "ranks": ["新晋队员", "资深代罚者", "队长", "执事", "高级执事", "枢机执事"]},
        {"id": "clergy", "name": "神职人员", "desc": "宗教、枢机主教与教区大主教体系，海上水手与沿海城市的信仰支柱。", "ranks": ["助祭", "司祭", "主教", "枢机主教"]},
        {"id": "archive", "name": "风暴圣典院", "desc": "保管风暴教会典籍与海上灾祸记录。", "ranks": ["抄录员", "修士", "主事"]},
        {"id": "charity", "name": "海难济助会", "desc": "救助落水者与港口贫民，募集船难抚恤。", "ranks": ["义工", "干事", "理事"]},
    ],
    "蒸汽与机械之神": [
        {"id": "mechanical", "name": "机械之心", "desc": "蒸汽与机械之神教会非凡者队伍，研究精密机械、蒸汽与神秘术的结合。", "ranks": ["学徒技工", "正式成员", "小队长", "执事", "区域负责人", "神前会议观察员"]},
        {"id": "clergy", "name": "神前神职团", "desc": "眷者、大主教与神前会议体系；因罗塞尔大帝工业革命由工匠之神改名。", "ranks": ["助祭", "司祭", "主教", "大主教"]},
        {"id": "archive", "name": "图纸与档案库", "desc": "收藏机械图纸、专利记录与收容物数据。", "ranks": ["绘图员", "校核员", "保管员"]},
        {"id": "charity", "name": "技术工坊与夜校", "desc": "为产业工人提供技能培训与救济。", "ranks": ["教员", "负责人", "理事"]},
    ],
    "大地母神": [
        {"id": "earth_blessed", "name": "神恩者与神眷者", "desc": "因外神影响分为神恩者（掌握母亲/月亮途径）与神眷者（非母月途径）；教宗谕令须至少一位神眷者副署方有效。", "ranks": ["见习修士", "正式成员", "受祝者", "主祭", "大主教", "副署长老"]},
        {"id": "clergy", "name": "生命圣职团", "desc": "宣扬生命伟大、丰收可喜，重视女性平等与生育神圣。", "ranks": ["助祭", "司祭", "主教", "大主教"]},
        {"id": "archive", "name": "丰收典籍室", "desc": "保存农时、草药与血族圣典记录。", "ranks": ["抄录员", "修士", "主事"]},
        {"id": "charity", "name": "丰穰施济会", "desc": "向饥民分发粮食与接生救助。", "ranks": ["义工", "干事", "理事"]},
    ],
    "知识与智慧之神": [
        {"id": "tower_scholar", "name": "白塔圣职团", "desc": "修习白塔途径的教会圣职者，多才多艺、通晓历史与超凡事件，行事严谨。", "ranks": ["见习学士", "正式修士", "博学士", "执事", "教区负责人", "知识圣殿评议"]},
        {"id": "clergy", "name": "神职人员", "desc": "知识与智慧之神教会的礼仪与教务体系。", "ranks": ["助祭", "司祭", "主教", "大主教"]},
        {"id": "archive", "name": "藏书与禁书馆", "desc": "收录各国文献与超凡手稿，审阅危险知识。", "ranks": ["抄录员", "编目员", "馆丞"]},
        {"id": "charity", "name": "公共学塾", "desc": "在自由城邦开设学堂，识字与算术普及。", "ranks": ["教员", "校长", "学督"]},
    ],
    "永恒烈阳": [
        {"id": "sun_clergy", "name": "烈阳圣职团", "desc": "修习太阳途径的教会圣职者，以净化与光明驱散污秽；在鲁恩未获传教权。", "ranks": ["辅祭", "正式成员", "主祭", "执事", "教区主教", "圣座代表"]},
        {"id": "clergy", "name": "神职人员", "desc": "永恒烈阳教会礼仪体系，主导因蒂斯的信仰与黄金艺术。", "ranks": ["助祭", "司祭", "主教", "大主教"]},
        {"id": "archive", "name": "圣典与艺术档案", "desc": "保管太阳圣典、圣像与黄金艺术品图录。", "ranks": ["抄录员", "修士", "馆丞"]},
        {"id": "charity", "name": "日光慈善堂", "desc": "救济孤儿与贫民的教会慈善机构。", "ranks": ["义工", "干事", "理事"]},
    ],
    "战神": [
        {"id": "war_guard", "name": "武装修会", "desc": "战神教会高序列武装修会与神职护卫，多修习黄昏巨人途径；在弗萨克为唯一合法宗教。", "ranks": ["见习卫士", "正式护卫", "队长", "执事", "主教护卫长", "黄昏巨殿守卫长"]},
        {"id": "clergy", "name": "神职人员", "desc": "宗座「黄昏巨殿」位于圣密隆城外，掌控教会教阶。", "ranks": ["助祭", "司祭", "主教", "大主教"]},
        {"id": "archive", "name": "战史与圣徽馆", "desc": "保存军团战史、英灵名录与亵渎之战卷宗。", "ranks": ["抄录员", "修士", "主事"]},
        {"id": "charity", "name": "伤兵抚恤所", "desc": "照料伤残老兵与阵亡者家属。", "ranks": ["义工", "干事", "理事"]},
    ],
}
PRAYER_POSE = {
    "黑夜女神": ("顺时针在胸口点四下，构成绯红之月。", "night"),
    "蒸汽与机械之神": ("在胸口点三下，构成三角圣徽。", "steam"),
    "大地母神": ("双手十指交触、掌心虚含，摆在嘴鼻前。", "earth"),
}

for c in churches:
    deity = str(c.get("deity", "黑夜女神"))
    if deity in DEPT_MAP:
        c["departments"] = copy.deepcopy(DEPT_MAP[deity])
    if deity in PRAYER_POSE:
        c["prayer_pose"], c["prayer_gesture"] = PRAYER_POSE[deity]

for c in churches:
    if c.get("id") == "church_war_trier":
        c["name"] = "特里尔蒸汽与机械圣堂"
        c["deity"] = "蒸汽与机械之神"
        c["pathway"] = "pathway_perfect"
        c["address"] = "特里尔新城，莱恩河桥畔圣堂街"
        c["dogma"] = ["机械与真理同行", "劳动与创造即侍奉", "理性驱散蒙昧"]
        c["departments"] = copy.deepcopy(DEPT_MAP["蒸汽与机械之神"])
        c["prayer_pose"], c["prayer_gesture"] = PRAYER_POSE["蒸汽与机械之神"]
    if c.get("id") == "church_knowledge_backlund":
        c["name"] = "贝克兰德圣风大教堂（风暴之主教区）"
        c["deity"] = "风暴之主"
        c["pathway"] = "pathway_tyrant"
        c["address"] = "贝克兰德西区，塔索河铁桥以北"
        c["dogma"] = ["风暴面前无所遁形", "公正与怒火同样迅猛", "庇护海上与河畔之人"]
        c["departments"] = copy.deepcopy(DEPT_MAP["风暴之主"])
        c.pop("prayer_gesture", None)
        c.pop("prayer_pose", None)
    if c.get("id") == "church_lenburg_city_church_1":
        c["name"] = "艾萨拉·知识圣殿（知识教会总部）"
        c["address"] = "伦堡首都艾萨拉，白塔山脊知识圣殿"
    if c.get("deity") == "黑夜女神" and "凛冬" in str(c.get("city", "")):
        pass

# 若已存在同名总部不重复添加
def upsert_church(entry):
    for i, c in enumerate(churches):
        if c.get("id") == entry["id"] or c.get("name") == entry["name"]:
            churches[i] = entry
            return
    churches.append(entry)

upsert_church({
    "id": "church_sanctuary_winter", "name": "凛冬·宁静教堂（圣堂·黑夜女神总部）", "deity": "黑夜女神",
    "pathway": "pathway_darkness", "city": "凛冬郡", "map_id": "winter_sanctuary",
    "address": "鲁恩王国凛冬郡，宁静教堂圣域（俗称圣堂）",
    "dogma": ["隐秘归于黑夜", "安魂与守护边界", "教宗与十三位大主教共治"],
    "prayer_pose": PRAYER_POSE["黑夜女神"][0], "prayer_gesture": "night",
    "departments": copy.deepcopy(DEPT_MAP["黑夜女神"]),
    "commissions": [
        {"name": "圣堂外门的不速之客", "desc": "几名被邪神污染的不速之客在圣堂外徘徊，值夜者人手吃紧。", "type": "kill", "target": "cultist", "count": 3, "money": 140, "rep": 8},
        {"name": "凛冬雪夜安魂", "desc": "陵园里出现了不安分的死者，替圣堂清理它们。", "type": "kill", "target": "undead", "count": 4, "money": 160, "rep": 9},
    ],
})
upsert_church({
    "id": "church_storm_abyss_hq", "name": "帕苏岛·风暴之渊大教堂（风暴教会总部）", "deity": "风暴之主",
    "pathway": "pathway_tyrant", "city": "帕苏岛", "map_id": "storm_abyss",
    "address": "帕苏岛圣山，风暴之渊大教堂（风暴之主地上神国）",
    "dogma": ["风暴即审判", "愤怒当场宣泄", "大海只敬畏真正的勇者"],
    "departments": copy.deepcopy(DEPT_MAP["风暴之主"]),
    "commissions": [
        {"name": "海妖歌声与风暴狂徒", "desc": "帕苏岛外礁盘踞着一批宣扬毁灭的狂信徒。", "type": "kill", "target": "cultist", "count": 3, "money": 160, "rep": 9},
        {"name": "深渊溺亡者的歌", "desc": "码头水下有溺亡者爬上岸拖人下水。", "type": "kill", "target": "undead", "count": 4, "money": 170, "rep": 10},
    ],
})
# 确保 storm_abyss 地图上也有对应总部 POI（兼容已有 POI）
m_st = loadj("data/fixed_maps/storm_abyss.json")
if not any(p.get("name", "").startswith("风暴之渊大教堂") for p in m_st["pois"]):
    m_st["pois"].append({"id": "storm_abyss_cathedral_gate", "name": "风暴之渊大教堂总圣坛", "kind": "church", "pos": [m_st["spawn"][0] + 6, m_st["spawn"][1] - 6], "desc": "风暴之主教会总部，地上神国。"})
savej("data/fixed_maps/storm_abyss.json", m_st)

savej("data/world/churches.json", churches)

# factions.json 补齐缺少的教会势力条目，方便声望显示
factions = loadj("data/world/factions.json")
existing_fids = {f["id"] for f in factions}
extra_facs = [
    {"id": "faction_church_earth", "name": "大地母神教会", "type": "church", "desc": "总部与神眷/神恩双体系，信奉大地母神。"},
    {"id": "faction_church_knowledge", "name": "知识与智慧之神教会", "type": "church", "desc": "总部艾萨拉知识圣殿，信奉知识与智慧之神。"},
    {"id": "faction_church_sun", "name": "永恒烈阳教会", "type": "church", "desc": "因蒂斯主流教会之一，信奉永恒烈阳。"},
    {"id": "faction_church_war", "name": "战神教会", "type": "church", "desc": "宗座黄昏巨殿位于圣密隆城外，弗萨克唯一合法宗教。"},
]
for ef in extra_facs:
    if ef["id"] not in existing_fids:
        # 补齐 factions.json 常见字段
        sample = copy.deepcopy(factions[0])
        sample.update(ef)
        sample.setdefault("attitude", 0)
        factions.append(sample)
savej("data/world/factions.json", factions)

print("canon_open_world_pass completed. fixed_maps count =", len(glob.glob(os.path.join(ROOT, "data/fixed_maps/*.json"))))
