#!/usr/bin/env python3
"""生成三座新城市固定地图：普利兹港、康斯坦丁、特里尔。"""
import json, random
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
    "=": {"kind": "platform", "solid": False, "color": "#5a5148"},
}
W, H = 64, 40


def blank(): return [["." for _ in range(W)] for _ in range(H)]
def rect(g, x, y, w, h, ch):
    for yy in range(max(0, y), min(H, y + h)):
        for xx in range(max(0, x), min(W, x + w)):
            g[yy][xx] = ch
def rows(g): return ["".join(r) for r in g]
def block(g, x, y, w, h):
    rect(g, x, y, w, h, "#"); rect(g, x+1, y+1, w-2, h-2, "B"); g[y+h-1][x+w//2] = "D"

def city(kind, seed):
    rnd = random.Random(seed)
    g = blank()
    rect(g, 0, 0, W, 2, "T")
    # 主干道
    rect(g, 0, 18, W, 4, ",")
    rect(g, 0, 30, W, 3, ",")
    rect(g, 9, 2, 3, H-2, ",")
    rect(g, 31, 2, 4, H-2, ",")
    rect(g, 52, 2, 3, H-2, ",")
    # 街区
    for y in [4, 11, 23, 34]:
        for x in [13, 22, 36, 45, 56]:
            if x + 7 > W or y + 5 > H: continue
            if rnd.random() < 0.18: continue
            block(g, x, y, rnd.randint(5, 8), 4 if y in (4, 23) else 3)
    if kind == "port":
        rect(g, 0, 36, W, 4, "~")
        rect(g, 4, 34, 8, 2, "="); rect(g, 26, 34, 10, 2, "="); rect(g, 48, 34, 9, 2, "=")
        rect(g, 14, 22, 14, 7, "B")   # 码头仓库
        rect(g, 14, 22, 14, 1, "#"); g[28][20] = "D"
    # 教堂
    rect(g, 3, 4, 5, 10, "#"); rect(g, 4, 5, 3, 8, "B"); g[13][5] = "D"; g[8][5] = "A"
    # 墓园
    rect(g, 54, 4, 9, 8, "+"); rect(g, 55, 5, 7, 6, "T")
    # 广场
    rect(g, 24, 24, 10, 7, "M")
    return g

SPECS = [
    dict(id="pridemoor", name="普利兹港", region="loen", kind="port", seed=41, spawn=[10, 20],
         districts=[{"name":"港口区","rect":[2,32,60,8]},{"name":"仓库街","rect":[13,21,16,8]},
                    {"name":"老城","rect":[3,3,10,12]},{"name":"中央广场","rect":[23,23,12,9]}],
         pois=[("pridemoor_church","圣海姆教堂",[5,14],"church","海风把祷词吹得很远。"),
               ("pridemoor_gun","码头军械铺",[18,25],"shop","猎枪、鱼叉与来路不明的军用弹药。"),
               ("pridemoor_tavern","锚与缆绳酒馆",[34,26],"tavern","水手、走私贩和想上船的人都在这里。"),
               ("pridemoor_bank","普利兹港银行",[44,21],"bank","柜台后面的人从不抬头。"),
               ("pridemoor_auction","海员拍卖行",[48,25],"auction","失事船只的遗物在这里换主人。"),
               ("pridemoor_station","马车行",[12,31],"station","去内陆的班车一天两趟。"),
               ("pridemoor_quest","港务局委托板",[28,29],"quest","悬赏：失踪的领航员。")],
         exits=[("overworld",[1,38],"出城（郊外）")]),
    dict(id="constantin", name="康斯坦丁", region="intis", kind="industrial", seed=77, spawn=[10, 20],
         districts=[{"name":"工厂区","rect":[2,21,26,12]},{"name":"旧教堂区","rect":[3,3,12,13]},
                    {"name":"交易所街","rect":[33,3,20,12]},{"name":"工人住区","rect":[36,22,25,12]}],
         pois=[("constantin_church","永恒烈阳教堂",[6,14],"church","阳光透过彩窗，把灰尘照得像金粉。"),
               ("constantin_shop","工人合作社",[20,25],"shop","面包、煤油、二手工具。"),
               ("constantin_bank","康斯坦丁储蓄银行",[38,16],"bank","为工人保管微薄的积蓄。"),
               ("constantin_stock","交易所",[46,8],"stock","黑板上的数字每小时都在改写命运。"),
               ("constantin_auction","旧货拍卖行",[52,25],"auction","工厂主破产后，东西流到了这里。"),
               ("constantin_station","火车站",[10,31],"station","蒸汽与煤烟从这里通往特里尔。"),
               ("constantin_quest","工会委托板",[30,28],"quest","罢工、失踪与拖欠的工钱。")],
         exits=[("overworld",[1,38],"出城（郊外）")]),
    dict(id="trier", name="特里尔", region="intis", kind="capital", seed=113, spawn=[10, 20],
         districts=[{"name":"胜利广场","rect":[20,18,24,12]},{"name":"大教堂区","rect":[3,3,14,13]},
                    {"name":"贵族街","rect":[38,3,22,12]},{"name":"大学区","rect":[38,30,22,8]}],
         pois=[("trier_cathedral","圣维耶大教堂",[8,14],"church","因蒂斯的国教心脏，钟声压过整座城。"),
               ("trier_gun","王室特许军械行",[44,7],"shop","镀金左轮与刻着家徽的猎刀。"),
               ("trier_bank","因蒂斯国家银行",[36,16],"bank","大理石柱子比守卫更让人安心。"),
               ("trier_stock","特里尔证券交易所",[50,16],"stock","这里的人用别人的战争下注。"),
               ("trier_auction","德·萨尔拍卖行",[56,9],"auction","贵族破产时，收藏品会流到这里。"),
               ("trier_station","中央车站",[10,31],"station","开往康斯坦丁与边境的列车。"),
               ("trier_quest","大学委托处",[44,33],"quest","教授们需要有人去验证一些传闻。"),
               ("trier_tavern","金鸢尾酒馆",[27,25],"tavern","诗人、间谍和失业的军官。")],
         exits=[("overworld",[1,38],"出城（郊外）")]),
]
BUILDINGS = {"port": [("warehouse",[16,24],180),("church",[4,6],160),("tavern",[34,24],140),("shop",[18,26],120),("lighthouse",[58,33],90)],
             "industrial": [("factory",[6,24],190),("church",[4,6],160),("tenement",[38,24],150),("shop",[20,26],120),("clocktower",[58,8],100)],
             "capital": [("church",[6,6],200),("manor",[40,5],180),("theatre",[50,6],160),("shop",[44,8],130),("bank",[36,18],130)]}

for sp in SPECS:
    g = city(sp["kind"], sp["seed"])
    m = {"id": sp["id"], "name": sp["name"], "region": sp["region"], "tile_size": 32,
         "width": W, "height": H, "rows": rows(g), "legend": LEGEND, "spawn": sp["spawn"],
         "districts": sp["districts"],
         "pois": [{"id": p[0], "name": p[1], "pos": p[2], "kind": p[3], "desc": p[4]} for p in sp["pois"]],
         "exits": [{"to": e[0], "pos": e[1], "name": e[2]} for e in sp["exits"]],
         "buildings": [{"kind": b[0], "pos": b[1], "width": b[2]} for b in BUILDINGS[sp["kind"]]]}
    (OUT / f"{sp['id']}.json").write_text(json.dumps(m, ensure_ascii=False, indent=2))
    print("wrote", sp["id"])
