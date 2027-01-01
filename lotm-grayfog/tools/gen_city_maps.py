#!/usr/bin/env python3
"""生成 v1.0 的两张大型城区固定地图（64×40），并给旧地图补装饰建筑。

设计：固定大模板（街区、主干道、教堂、警局、市场、墓地）由脚本手工拼装；
固定图之外的郊外仍由 TerrainGen 程序化生成（World.enter_overworld）。
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "data/fixed_maps"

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
}
W, H = 64, 40


def blank(ch="."):
    return [[ch for _ in range(W)] for _ in range(H)]


def rect(g, x, y, w, h, ch):
    for yy in range(max(0, y), min(H, y + h)):
        for xx in range(max(0, x), min(W, x + w)):
            g[yy][xx] = ch


def rows(g):
    return ["".join(r) for r in g]


def block(g, x, y, w=6, h=4):
    """一整块建筑：外圈墙、内部地板，底边留门。"""
    rect(g, x, y, w, h, "#")
    rect(g, x + 1, y + 1, w - 2, h - 2, "B")
    g[y + h - 1][x + w // 2] = "D"


def tingen_north():
    g = blank()
    rect(g, 0, 0, W, 2, "T")
    # 主干道与环路
    rect(g, 0, 19, W, 4, ",")
    rect(g, 8, 2, 4, H - 2, ",")
    rect(g, 50, 2, 4, H - 2, ",")
    rect(g, 0, 34, W, 3, ",")
    # 街区
    block(g, 14, 4, 10, 6)       # 北区公寓
    block(g, 27, 4, 8, 6)
    block(g, 38, 4, 9, 6)
    block(g, 14, 12, 12, 5)
    block(g, 31, 12, 6, 5)
    block(g, 41, 12, 6, 5)
    block(g, 14, 25, 9, 6)
    block(g, 27, 25, 8, 6)
    block(g, 39, 25, 10, 6)
    block(g, 54, 24, 7, 6)
    # 圣赛琳娜教堂（西北）
    rect(g, 3, 5, 4, 11, "#")
    rect(g, 4, 6, 2, 9, "B")
    g[15][4] = "D"
    g[10][4] = "A"
    # 墓园（东北）
    rect(g, 54, 4, 9, 10, "+")
    rect(g, 55, 5, 7, 8, "T")
    g[8][58] = "S"
    # 公园与池塘
    rect(g, 24, 30, 12, 8, "T")
    rect(g, 30, 32, 4, 3, "~")
    # 门前的路
    rect(g, 4, 16, 4, 3, ",")
    return g


def backlund_west():
    g = blank()
    rect(g, 0, 0, W, 2, "+")
    # 宽阔的林荫大道 + 环形广场
    rect(g, 0, 18, W, 5, ",")
    rect(g, 28, 0, 5, H, ",")
    rect(g, 44, 0, 4, H, ",")
    rect(g, 9, 4, 3, 30, ",")
    g[20][8] = "M"
    # 西区联排宅邸
    for x in (13, 20, 27):
        block(g, x, 4, 6, 7)
        block(g, x, 24, 6, 7)
    # 大教堂
    rect(g, 34, 4, 9, 10, "#")
    rect(g, 36, 6, 5, 6, "B")
    g[13][38] = "D"
    g[9][38] = "A"
    # 剧院
    rect(g, 48, 4, 8, 8, "#")
    rect(g, 49, 5, 6, 6, "B")
    g[11][52] = "D"
    # 公寓与市场
    block(g, 34, 25, 8, 5)
    block(g, 47, 24, 9, 6)
    block(g, 13, 33, 10, 5)
    # 河岸
    rect(g, 0, 36, W, 4, "~")
    rect(g, 20, 33, 8, 3, ",")
    return g


def main():
    maps = []

    g = tingen_north()
    maps.append({
        "id": "tingen_north", "name": "廷根·北区", "region": "loen", "tile_size": 32,
        "width": W, "height": H, "rows": rows(g), "legend": LEGEND, "spawn": [3, 18],
        "districts": [
            {"name": "圣赛琳娜教堂", "rect": [2, 3, 12, 14]},
            {"name": "北区公寓", "rect": [13, 3, 34, 8]},
            {"name": "金梧桐墓园", "rect": [53, 3, 10, 12]},
            {"name": "北区公园", "rect": [23, 29, 14, 9]},
            {"name": "警察厅", "rect": [38, 24, 12, 8]},
        ],
        "pois": [
            {"id": "tingen_north_church", "name": "圣赛琳娜教堂", "pos": [4, 17], "kind": "church", "desc": "黑夜女神在廷根的主教堂，值夜者的据点。"},
            {"id": "tingen_north_police", "name": "北区警察厅", "pos": [42, 24], "kind": "service", "desc": "门口总停着两辆黑色马车。"},
            {"id": "tingen_cemetery", "name": "金梧桐墓园", "pos": [58, 9], "kind": "quest", "desc": "墓碑上刻着许多熟悉的姓氏。"},
            {"id": "tingen_north_market", "name": "北区集市", "pos": [25, 27], "kind": "shop", "desc": "卖鱼、面包、蜡烛和来路不明的护符。"},
            {"id": "tingen_north_park", "name": "北区公园", "pos": [28, 31], "kind": "poi", "desc": "雾里有人坐在长椅上，一动不动。"},
        ],
        "npcs": ["npc_tingen_priest", "npc_tingen_constable", "npc_tingen_shopkeeper"],
        "exits": [{"to": "tingen", "pos": [8, 36], "name": "回廷根市区"},
                  {"to": "overworld", "pos": [1, 36], "name": "出城（郊外）"}],
        "buildings": [
            {"kind": "church", "pos": [4, 9], "width": 190},
            {"kind": "tenement", "pos": [18, 7], "width": 170},
            {"kind": "tenement", "pos": [31, 7], "width": 150},
            {"kind": "shop", "pos": [42, 7], "width": 150},
            {"kind": "police", "pos": [43, 27], "width": 170},
            {"kind": "tavern", "pos": [18, 27], "width": 150},
            {"kind": "manor", "pos": [31, 27], "width": 160},
            {"kind": "cemetery", "pos": [58, 9], "width": 150},
            {"kind": "tenement", "pos": [57, 27], "width": 150},
        ],
    })

    g = backlund_west()
    maps.append({
        "id": "backlund_west", "name": "贝克兰德·西区", "region": "loen", "tile_size": 32,
        "width": W, "height": H, "rows": rows(g), "legend": LEGEND, "spawn": [8, 20],
        "districts": [
            {"name": "西区宅邸", "rect": [12, 3, 22, 29]},
            {"name": "圣风大教堂", "rect": [33, 3, 11, 12]},
            {"name": "皇家剧院", "rect": [47, 3, 10, 10]},
            {"name": "西区市场", "rect": [46, 23, 11, 8]},
            {"name": "塔索克河岸", "rect": [0, 35, 64, 5]},
        ],
        "pois": [
            {"id": "backlund_west_church", "name": "圣风大教堂", "pos": [38, 14], "kind": "church", "desc": "风暴之主在西区的座堂，钟声能传过整条河。"},
            {"id": "backlund_west_theatre", "name": "皇家剧院", "pos": [52, 12], "kind": "tavern", "desc": "今夜上演一出没有结局的戏。"},
            {"id": "backlund_west_market", "name": "西区市场", "pos": [50, 22], "kind": "shop", "desc": "昂贵的香料、进口的枪油和保密的消息。"},
            {"id": "backlund_west_manor", "name": "霍尔家宅邸", "pos": [16, 20], "kind": "quest", "desc": "铁门后的花园修剪得一丝不苟。"},
            {"id": "backlund_west_river", "name": "塔索克河岸", "pos": [22, 34], "kind": "poi", "desc": "河水带着煤灰与雾的味道。"},
        ],
        "npcs": ["npc_backlund_butler", "npc_backlund_priest", "npc_backlund_shopkeeper"],
        "exits": [{"to": "backlund_bridge", "pos": [9, 1], "name": "去桥区"},
                  {"to": "overworld", "pos": [1, 38], "name": "出城（郊外）"}],
        "buildings": [
            {"kind": "church", "pos": [38, 8], "width": 210},
            {"kind": "theatre", "pos": [52, 7], "width": 180},
            {"kind": "manor", "pos": [16, 7], "width": 175},
            {"kind": "manor", "pos": [23, 7], "width": 175},
            {"kind": "manor", "pos": [30, 7], "width": 175},
            {"kind": "tenement", "pos": [16, 27], "width": 160},
            {"kind": "tenement", "pos": [23, 27], "width": 160},
            {"kind": "bookshop", "pos": [50, 27], "width": 150},
            {"kind": "tavern", "pos": [30, 20], "width": 140},
        ],
    })

    for m in maps:
        (OUT / f"{m['id']}.json").write_text(json.dumps(m, ensure_ascii=False, indent=2))
        print("wrote", m["id"], m["width"], m["height"])

    # 给旧地图补装饰建筑（不改变碰撞）
    decor = {
        "tingen": [("church", [4, 6], 150), ("tenement", [30, 8], 140), ("shop", [42, 24], 120),
                    ("police", [22, 18], 120), ("tavern", [36, 22], 110), ("manor", [14, 20], 150)],
        "backlund_bridge": [("church", [30, 8], 170), ("warehouse", [16, 8], 150),
                             ("tenement", [16, 20], 140), ("factory", [30, 20], 150),
                             ("clocktower", [4, 12], 90)],
        "backlund_east": [("factory", [16, 8], 160), ("tenement", [30, 8], 150),
                           ("shop", [16, 20], 130), ("ruin", [32, 20], 130)],
        "bayam_port": [("warehouse", [24, 8], 170), ("church", [40, 8], 160),
                        ("tavern", [22, 22], 140), ("lighthouse", [10, 20], 90)],
    }
    for mid, arr in decor.items():
        path = OUT / f"{mid}.json"
        m = json.loads(path.read_text())
        m["buildings"] = [{"kind": k, "pos": p, "width": w} for k, p, w in arr]
        path.write_text(json.dumps(m, ensure_ascii=False, indent=2))
        print("decorated", mid)


if __name__ == "__main__":
    main()
