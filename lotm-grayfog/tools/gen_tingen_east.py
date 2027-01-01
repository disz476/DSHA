#!/usr/bin/env python3
"""廷根·东区：码头、仓库与代罚者辖区。"""
import json, random
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
LEGEND = {
    ".": {"kind":"grass","solid":False,"color":"#3a4a34"}, ",":{"kind":"road","solid":False,"color":"#5a5348"},
    "#":{"kind":"wall","solid":True,"color":"#2a2620"}, "B":{"kind":"floor","solid":False,"color":"#4a4038"},
    "~":{"kind":"water","solid":True,"color":"#25384a"}, "T":{"kind":"tree","solid":True,"color":"#233626"},
    "D":{"kind":"door","solid":False,"color":"#6a5230"}, "S":{"kind":"stairs","solid":False,"color":"#3a352c"},
    "A":{"kind":"altar","solid":False,"color":"#5a4a6a"}, "M":{"kind":"market","solid":False,"color":"#5a4a30"},
    "H":{"kind":"house","solid":True,"color":"#3a3028"}, "W":{"kind":"window","solid":True,"color":"#4a5a6a"},
    "+":{"kind":"fence","solid":True,"color":"#4a4030"}, "=":{"kind":"platform","solid":False,"color":"#5a5148"},
}
W,H=64,40
def blank(): return [["." for _ in range(W)] for _ in range(H)]
def rect(g,x,y,w,h,c):
    for yy in range(max(0,y),min(H,y+h)):
        for xx in range(max(0,x),min(W,x+w)): g[yy][xx]=c
def rows(g): return ["".join(r) for r in g]
def block(g,x,y,w,h):
    rect(g,x,y,w,h,"#"); rect(g,x+1,y+1,w-2,h-2,"B"); g[y+h-1][x+w//2]="D"

rnd=random.Random(203)
g=blank()
rect(g,0,0,W,2,"T")
rect(g,0,17,W,4,","); rect(g,0,29,W,3,","); rect(g,8,2,3,H-2,","); rect(g,30,2,4,H-2,","); rect(g,52,2,3,H-2,",")
for y in [4,10,20,24,33]:
    for x in [12,21,36,45,56]:
        if x+7>W or y+5>H: continue
        if rnd.random()<0.2: continue
        block(g,x,y,rnd.randint(5,8),4)
# 河岸与码头
rect(g,0,35,W,5,"~"); rect(g,2,33,10,2,"="); rect(g,24,33,12,2,"="); rect(g,48,33,10,2,"=")
rect(g,13,21,16,8,"B"); rect(g,13,21,16,1,"#"); g[28][20]="D"
# 风暴教堂
rect(g,3,3,5,11,"#"); rect(g,4,4,3,9,"B"); g[13][4]="D"; g[7][5]="A"
# 鱼市
rect(g,23,23,12,6,"M")
# 仓库与宅院
block(g,40,3,10,7); block(g,52,10,9,6); block(g,40,24,10,6)
# 出城口
rect(g,0,37,3,2,",")
m={"id":"tingen_east","name":"廷根·东区","region":"loen","tile_size":32,"width":W,"height":H,
 "rows":rows(g),"legend":LEGEND,"spawn":[10,19],
 "districts":[{"name":"河与海教堂区","rect":[2,2,10,13]},{"name":"东区码头","rect":[2,32,60,7]},
              {"name":"鱼市与仓库街","rect":[13,20,38,12]},{"name":"仓库区","rect":[39,2,23,14]}],
 "pois":[
  {"id":"tingen_east_church","name":"河与海教堂","pos":[5,14],"kind":"church","desc":"风暴之主在廷根的教堂。代罚者从这里出海，也在这里审人。"},
  {"id":"tingen_east_dock","name":"东区码头","pos":[26,32],"kind":"quest","desc":"货船、私酒与不肯登记的名字。"},
  {"id":"tingen_east_fish","name":"鱼市","pos":[28,25],"kind":"shop","desc":"腥味压过了煤烟。摊主收现金，不问来路。"},
  {"id":"tingen_east_tavern","name":"咸水手酒馆","pos":[45,27],"kind":"tavern","desc":"代罚者、走私贩与失业水手共用同一张桌子。"},
  {"id":"tingen_east_pawn","name":"旧货当铺","pos":[44,15],"kind":"shop","desc":"柜台里偶尔会出现不该流出来的封印物。"},
  {"id":"tingen_east_warehouse","name":"七号仓库","pos":[18,24],"kind":"quest","desc":"上个月换了三次锁，没人承认自己是新主人。"},
  {"id":"tingen_east_station","name":"东区马车行","pos":[10,31],"kind":"station","desc":"去北区、码头与郊外的班车都从这里发车。"}],
 "npcs":["npc_shopkeeper","npc_priest"],
 "exits":[{"to":"overworld","pos":[1,38],"name":"出城（郊外）"}],
 "buildings":[{"kind":"church","pos":[4,5],"width":150},{"kind":"warehouse","pos":[15,22],"width":180},
              {"kind":"tavern","pos":[43,25],"width":130},{"kind":"shop","pos":[26,24],"width":110},
              {"kind":"lighthouse","pos":[58,34],"width":90}]}
(ROOT/"data/fixed_maps/tingen_east.json").write_text(json.dumps(m,ensure_ascii=False,indent=2))
print("wrote tingen_east")
