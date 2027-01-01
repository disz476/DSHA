#!/usr/bin/env python3
"""生成两张手工固定地图（拜亚姆港 / 贝克兰德·东区）。布局由脚本拼装，POI 与 NPC 手工指定。"""
import json, os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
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
W, H = 49, 28


def blank(ch="."):
    return [[ch for _ in range(W)] for _ in range(H)]


def rect(g, x, y, w, h, ch):
    for yy in range(y, y + h):
        for xx in range(x, x + w):
            if 0 <= yy < H and 0 <= xx < W:
                g[yy][xx] = ch


def building(g, x, y, w, h, door_x=None):
    rect(g, x, y, w, h, "#")
    rect(g, x + 1, y + 1, w - 2, h - 2, "B")
    dx = door_x if door_x is not None else x + w // 2
    g[y + h - 1][dx] = "D"


def bayam():
    g = blank()
    rect(g, 0, 0, W, 3, "T")            # 北侧丛林
    rect(g, 0, 3, 11, H - 3, "~")       # 西侧海
    rect(g, 11, 5, 3, 20, ",")          # 码头主路
    rect(g, 14, 12, 33, 3, ",")         # 横向大道
    rect(g, 11, 12, 36, 1, ",")
    for yy in (6, 10, 16, 20):
        rect(g, 8, yy, 3, 1, ",")       # 栈桥
    building(g, 16, 5, 10, 6)           # 仓库
    building(g, 30, 5, 12, 6)           # 风暴教堂
    building(g, 16, 17, 9, 7)           # 酒馆
    building(g, 28, 17, 14, 7)          # 市场
    rect(g, 20, 10, 6, 2, "M")          # 露天集市
    g[8][35] = "A"                      # 教堂祭坛
    rect(g, 41, 14, 6, 4, "T")
    g[24][13] = "S"                     # 通往地下
    return g


def backlund_east():
    g = blank()
    rect(g, 0, 0, W, 2, "T")
    for x in range(4, 45, 9):           # 街区
        building(g, x, 4, 7, 5)
        building(g, x, 15, 7, 6)
    rect(g, 2, 11, 45, 2, ",")          # 东西主街
    rect(g, 2, 23, 45, 2, ",")          # 南街
    for x in range(4, 46, 9):
        rect(g, x + 2, 9, 2, 6, ",")
    rect(g, 12, 9, 2, 6, ",")
    rect(g, 30, 9, 2, 14, ",")
    building(g, 20, 3, 12, 7)           # 教堂
    g[6][26] = "A"
    rect(g, 36, 12, 9, 4, "M")          # 东区市场
    rect(g, 4, 25, 10, 2, "~")          # 运河
    g[24][9] = "S"
    return g


def to_rows(g):
    return ["".join(r) for r in g]


MAPS = [
    {
        "id": "bayam_port", "name": "拜亚姆港", "region": "bayam", "tile_size": 32,
        "width": W, "height": H, "legend": LEGEND, "spawn": [13, 22],
        "pois": [
            {"id": "bayam_docks", "name": "码头", "pos": [11, 22], "kind": "service", "desc": "咸腥的风、湿透的绳缆、以及不肯说出目的地的船。"},
            {"id": "bayam_temple", "name": "风暴教堂", "pos": [36, 8], "kind": "church", "desc": "海浪声盖过祷词，牧师在给一尊湿漉漉的雕像擦水。"},
            {"id": "bayam_market", "name": "露天集市", "pos": [23, 11], "kind": "shop", "desc": "香料、鱼干、来路不明的护符。"},
            {"id": "bayam_tavern", "name": "盐与锚酒馆", "pos": [20, 20], "kind": "tavern", "desc": "水手们用假名喝酒，用真名打架。"},
            {"id": "bayam_warehouse", "name": "旧仓库", "pos": [21, 8], "kind": "quest", "desc": "门口的木箱上写着「勿开」，但锁是新的。"},
        ],
        "npcs": ["npc_alger", "npc_shopkeeper", "npc_priest"],
        "exits": [{"to": "overworld", "pos": [13, 26], "name": "离开港口"}],
    },
    {
        "id": "backlund_east", "name": "贝克兰德·东区", "region": "backlund", "tile_size": 32,
        "width": W, "height": H, "legend": LEGEND, "spawn": [6, 12],
        "pois": [
            {"id": "backlund_east_church", "name": "东区教堂", "pos": [26, 9], "kind": "church", "desc": "彩窗被煤灰糊住了，光透进来是灰的。"},
            {"id": "backlund_east_market", "name": "东区市场", "pos": [40, 14], "kind": "shop", "desc": "什么都卖，包括不该卖的。"},
            {"id": "backlund_east_precinct", "name": "东区警局", "pos": [8, 12], "kind": "service", "desc": "门口的告示牌上贴满了寻人启事，最旧的一张已经泛黄。"},
            {"id": "backlund_fog_alley", "name": "雾巷", "pos": [33, 12], "kind": "quest", "desc": "巷子深处的雾比别处浓，进来的人说听见了自己的名字。"},
            {"id": "backlund_east_canal", "name": "运河码头", "pos": [9, 25], "kind": "service", "desc": "水面浮着一层油光，驳船无声地滑过。"},
        ],
        "npcs": ["npc_tris", "npc_audrey", "npc_frye"],
        "exits": [{"to": "overworld", "pos": [2, 12], "name": "离开东区"}],
    },
]

def main():
    out = {
        "bayam_port": ("bayam", bayam()),
        "backlund_east": ("backlund", backlund_east()),
    }
    for m in MAPS:
        g = out[m["id"]][1]
        m["rows"] = to_rows(g)
        assert all(len(r) == W for r in m["rows"]), m["id"]
        # 出生点必须是可走地形
        sx, sy = m["spawn"]
        assert g[sy][sx] not in "#HWT~", (m["id"], g[sy][sx])
        path = os.path.join(ROOT, "data", "fixed_maps", m["id"] + ".json")
        with open(path, "w", encoding="utf-8") as f:
            json.dump(m, f, ensure_ascii=False, indent=1)
        print("wrote", path)


if __name__ == "__main__":
    main()
