#!/usr/bin/env python3
"""固定地图精修（1.2.7）：
1) 非战斗竞技场固定地图一律清空常驻 enemies，改为玩家主动交互的 threat_packs / threat_bosses（线索巢穴），
   标记 no_ambient=true，保证教堂与城市街道不会出生被秒。
2) 每个非竞技场地图补齐四象限建筑与各区特色建筑类型、区域色调 style_tint/style_name，并给关键建筑配可走进的 POI。
所有随机使用固定种子，可重复构建。
"""
import json, glob, os, random, hashlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MDIR = os.path.join(ROOT, 'data', 'fixed_maps')
ARENAS = {'cult_ritual', 'dream_arena', 'rift_arena', 'god_realm'}

BOSS_TABLE = {
    "pridemoor": [("deep_high_priest", 30, 30)],
    "constantin": [("mist_butcher", 20, 24)],
    "trier": [("blood_earl", 46, 12)],
    "backlund_east": [("faceless_bishop", 26, 12)],
    "backlund_west": [("sharon_lady", 12, 20)],
    "tingen": [("ins_zangwill", 8, 30)],
    "tingen_east": [("river_cardinal", 30, 34), ("ins_zangwill", 76, 46)],
    "bayam_port": [("divine_child", 40, 26)],
    "st_selena_cathedral": [("cathedral_watcher", 27, 14)],
}
# 同一 Boss 避免在同城与主线重复卡关：tingen 的因斯由 task/巢穴线索负责
BOSS_TABLE['tingen_east'] = [("river_cardinal", 30, 34)]

CHURCH_LIB = {
    'tingen': ['黑夜女神教堂', '蒸汽与机械之神教堂'],
    'tingen_north': ['黑夜女神教堂', '风暴之主教堂'],
    'tingen_east': ['风暴之主教堂', '蒸汽与机械之神教堂'],
    'backlund_west': ['黑夜女神教堂', '蒸汽与机械之神教堂', '永恒烈阳教堂'],
    'backlund_east': ['风暴之主教堂', '知识与智慧之神教堂'],
    'backlund_bridge': ['蒸汽与机械之神教堂', '风暴之主教堂'],
    'backlund_north': ['黑夜女神教堂', '永恒烈阳教堂'],
    'backlund_south': ['风暴之主教堂', '蒸汽与机械之神教堂'],
    'trier': ['永恒烈阳教堂', '蒸汽与机械之神教堂'],
    'constantin': ['蒸汽与机械之神教堂', '风暴之主教堂'],
    'st_millom': ['黑夜女神教堂', '蒸汽与机械之神教堂'],
    'feynapotter_city': ['大地母神教堂', '黑夜女神教堂'],
    'lenburg_city': ['知识与智慧之神教堂', '永恒烈阳教堂'],
    'masi_city': ['知识与智慧之神教堂', '风暴之主教堂'],
    'segall_city': ['知识与智慧之神教堂', '黑夜女神教堂'],
    'bayam_port': ['风暴之主教堂', '大地母神教堂'],
    'pridemoor': ['风暴之主教堂', '黑夜女神教堂'],
}

STYLE = {
    'trier': ('因蒂斯·浅石巴洛克', [1.0, 0.96, 0.88], 'intis_ivory',
              ['intis_ivory', 'theatre', 'bookshop', 'shop', 'manor', 'tavern', 'tenement']),
    'bayam_port': ('南大陆殖民海港', [0.92, 0.98, 1.0], 'port_colonial',
              ['port_colonial', 'lighthouse', 'warehouse', 'tavern', 'shop', 'carriage', 'tenement']),
    'pridemoor': ('鲁恩海港雾港', [0.92, 0.96, 1.0], 'port_colonial',
              ['port_colonial', 'lighthouse', 'warehouse', 'shop', 'tavern', 'tenement']),
    'white_river': ('神弃之地·白银城巨垒', [0.88, 0.95, 1.06], 'fortress_sun',
              ['fortress_sun', 'tenement', 'clocktower', 'manor', 'shop', 'ruin']),
    'moon_city': ('神弃之地·月城废墟', [0.76, 0.80, 0.98], 'death_obsidian',
              ['ruin', 'tenement', 'clocktower', 'ruin', 'shop', 'tavern']),
    'kaldorain': ('冥府·黑曜石圣城', [0.82, 0.98, 0.90], 'death_obsidian',
              ['death_obsidian', 'ruin', 'tenement', 'clocktower', 'bookshop', 'shop']),
    'aurora_hq': ('极光会·血与铁圣所', [1.0, 0.86, 0.86], 'cult_blood',
              ['cult_blood', 'ruin', 'tenement', 'warehouse', 'tavern']),
    'rose_school': ('玫瑰学派·月亮祭坛', [0.98, 0.84, 0.96], 'cult_blood',
              ['cult_blood', 'ruin', 'manor', 'bookshop', 'apothecary']),
    'psych_alchemy': ('心理炼金会·心灵殿堂', [0.95, 0.92, 1.0], 'intis_ivory',
              ['intis_ivory', 'manor', 'bookshop', 'apothecary', 'theatre']),
    'black_emperor': ('黑皇帝号·海盗旗舰', [1.0, 0.88, 0.76], 'warehouse',
              ['warehouse', 'tavern', 'shop', 'lighthouse', 'carriage']),
    'st_millom': ('弗萨克·北境厚石城', [0.92, 0.90, 0.88], None,
              ['manor', 'police', 'tenement', 'church', 'tavern', 'bookshop', 'factory']),
    'feynapotter_city': ('费内波特·花木暖城', [0.94, 1.0, 0.90], None,
              ['manor', 'apothecary', 'theatre', 'bookshop', 'shop', 'church', 'tenement']),
    'gold_coast': ('南大陆·黄金海岸', [1.0, 0.95, 0.82], 'port_colonial',
              ['port_colonial', 'lighthouse', 'warehouse', 'tavern', 'manor', 'ruin']),
    'star_plateau': ('高原·星星高原聚落', [0.96, 0.94, 1.0], None,
              ['ruin', 'tenement', 'clocktower', 'manor', 'shop', 'tavern']),
    'storm_abyss': ('风暴之渊·风暴祭台', [0.86, 0.92, 1.04], 'fortress_sun',
              ['ruin', 'clocktower', 'warehouse', 'church', 'tenement']),
}

def profile_for(mid, m):
    if mid in STYLE:
        return STYLE[mid]
    if mid.startswith('backlund_east'):
        return ('贝克兰德·东区工业雾', [0.88, 0.88, 0.92], 'steam_brass',
                ['factory', 'warehouse', 'tenement', 'shop', 'tavern', 'police', 'steam_brass'])
    if mid.startswith('backlund_bridge'):
        return ('贝克兰德·桥区河港', [0.92, 0.96, 0.98], None,
                ['warehouse', 'carriage', 'shop', 'tavern', 'tenement', 'lighthouse'])
    if mid.startswith('backlund_west'):
        return ('贝克兰德·西区贵族', [1.0, 0.98, 0.94], None,
                ['manor', 'church', 'theatre', 'shop', 'bookshop', 'carriage', 'police'])
    if mid.startswith('backlund'):
        return ('贝克兰德·鲁恩哥特', [0.94, 0.93, 0.92], None,
                ['tenement', 'manor', 'church', 'shop', 'tavern', 'clocktower', 'bookshop'])
    if mid.startswith('tingen'):
        return ('鲁恩·廷根煤雾工业', [0.90, 0.92, 0.96], 'steam_brass',
                ['tenement', 'factory', 'apothecary', 'shop', 'tavern', 'police', 'church'])
    return (m.get('name', mid) + '·地方街区', [0.94, 0.94, 0.94], None,
            ['tenement', 'shop', 'tavern', 'church', 'bookshop', 'apothecary', 'warehouse'])


def walkable(ch):
    return ch in '. ,BDSAM=*'.replace(' ', '')


def poi_box_ok(px, py, pois, spawn, exits, min_d=4):
    if abs(px - spawn[0]) + abs(py - spawn[1]) < 7:
        return False
    for p in pois:
        q = p.get('pos', [0, 0])
        if abs(px - q[0]) + abs(py - q[1]) < min_d:
            return False
    for e in exits:
        q = e.get('pos', [0, 0])
        if abs(px - q[0]) + abs(py - q[1]) < 6:
            return False
    return True


def add_poi(m, kind, name, x, y, extra=None):
    d = {'id': '%s_auto_%d' % (m['id'], len(m['pois']) + 1), 'name': name,
         'kind': kind, 'pos': [int(x), int(y)], 'desc': name + '。'}
    if extra:
        d.update(extra)
    m['pois'].append(d)
    return d


def process_file(path):
    mid = os.path.basename(path)[:-5]
    m = json.load(open(path, encoding='utf-8'))
    m['no_ambient'] = True
    # 战斗竞技场（邪祭坛/梦境/裂隙/神国）保留战斗属性
    if mid in ARENAS:
        m['arena'] = True
        if m.get('enemies') == [] and mid != 'god_realm':
            pass
        json.dump(m, open(path, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
        return m

    w, h = int(m['width']), int(m['height'])
    rows = [list(r) for r in m['rows']]
    pois = m.get('pois', [])
    spawn = m.get('spawn', [5, 5])
    exits = m.get('exits', [])
    style_name, tint, landmark, pool = profile_for(mid, m)
    m['style_name'] = style_name
    m['style_tint'] = tint

    # 1) 敌人转巢穴线索，不常驻
    raw_en = m.get('enemies', [])
    if raw_en:
        m['threat_packs'] = raw_en[:4]
    m['enemies'] = []
    bosses = BOSS_TABLE.get(mid, [])
    if bosses:
        m['threat_bosses'] = [{'template': b, 'pos': [x, y]} for b, x, y in bosses]
    elif mid == 'tingen' and not bosses:
        pass

    blds = m.get('buildings', [])
    # 现有建筑占用格（防重叠）
    occ = [[False] * w for _ in range(h)]
    for b in blds:
        bx, by = int(round(float(b['pos'][0]))), int(round(float(b['pos'][1])))
        for yy in range(by - 2, by + 3):
            for xx in range(bx - 2, bx + 3):
                if 0 <= xx < w and 0 <= yy < h:
                    occ[yy][xx] = True

    rng = random.Random(9001 + int(hashlib.md5(mid.encode()).hexdigest()[:8], 16) % 99991)

    # 2) 补齐 POI 功能（先看已有）
    kinds = [str(p.get('kind')) for p in pois]
    stypes = [str(p.get('shop_type')) for p in pois if p.get('kind') == 'shop']
    need = []
    churches = CHURCH_LIB.get(mid, [m.get('name', '') + '主保教堂'])
    church_count = kinds.count('church')
    for i in range(church_count, (1 if mid in ('black_emperor',) else 2)):
        need.append(('church', churches[i % len(churches)], 'church', {}))
    if mid != 'black_emperor':
        if kinds.count('bank') == 0: need.append(('shop', '银行', 'bank', {}))
        if kinds.count('tavern') == 0: need.append(('tavern', '老橡树酒馆', 'tavern', {}))
        if 'food' not in stypes: need.append(('shop', '餐厅与熟食铺', 'shop', {'shop_type': 'food'}))
        if 'potion' not in stypes: need.append(('apothecary', '草药与药剂店', 'shop', {'shop_type': 'potion'}))
        if 'book' not in stypes and 'study' not in kinds:
            need.append(('bookshop', '旧书店与报亭', 'shop', {'shop_type': 'book'}))
        if 'service' not in kinds: need.append(('police', '警务所与委托处', 'service', {}))
        if 'carriage' not in kinds: need.append(('carriage', '出租马车站', 'carriage', {}))
        if 'estate' not in kinds and mid not in ('moon_city', 'kaldorain', 'aurora_hq', 'rose_school'):
            need.append(('manor', '房产与庄园经纪行', 'estate', {}))
    else:
        need.append(('tavern', '船长酒舱', 'tavern', {}))
        need.append(('shop', '船上黑市', 'shop', {'shop_type': 'gun'}))

    # 在 4 个象限找可摆建筑位置（优先贴街空地或已有 H 街区，避开道路/水/实体/POI）
    def find_spot(quad_idx, prefer_h=False):
        qx0 = 2 + (quad_idx % 2) * (w // 2)
        qx1 = (w // 2 - 1) if (quad_idx % 2 == 0) else (w - 4)
        qy0 = 2 + (quad_idx // 2) * (h // 2)
        qy1 = (h // 2 - 1) if (quad_idx // 2 == 0) else (h - 5)
        cands = []
        for by in range(max(2, qy0), min(h - 4, qy1)):
            for bx in range(max(2, qx0), min(w - 4, qx1)):
                for bw, bh in ((3, 2), (2, 2)):
                    ok = True
                    for yy in range(by, by + bh):
                        for xx in range(bx, bx + bw):
                            if xx >= w or yy >= h or occ[yy][xx] or rows[yy][xx] not in ('.', '*', 'H', ',', 'B'):
                                ok = False; break
                        if not ok: break
                    if ok:
                        cands.append((bx, by, bw, bh))
                        break
        return rng.choice(cands) if cands else None

    def nearest_street(px, py):
        from collections import deque
        q = deque([(px, py, 0)])
        seen = {(px, py)}
        while q:
            x, y, d = q.popleft()
            if d > 6:
                break
            if 1 <= x < w - 1 and 1 <= y < h - 1:
                ch = rows[y][x]
                if ch not in '#HW~T+' and not occ[y][x] and poi_box_ok(x, y, pois, spawn, exits, min_d=3):
                    return (x, y)
            for nx, ny in ((x+1,y),(x-1,y),(x,y+1),(x,y-1)):
                if (nx, ny) not in seen:
                    seen.add((nx, ny))
                    q.append((nx, ny, d + 1))
        return None

    # 先确保 4 象限都有建筑与关键设施：把 need 的 POI 放到新建筑门口
    quad_counts = [0, 0, 0, 0]
    for b in blds:
        x, y = float(b['pos'][0]), float(b['pos'][1])
        qi = (0 if x < w / 2 else 1) + (0 if y < h / 2 else 2)
        quad_counts[qi] += 1

    target_per_quad = 6 if w >= 80 else 4
    for qi in range(4):
        for rep in range(14):
            blds_in_q = sum(1 for b in blds if ((0 if float(b['pos'][0]) < w / 2 else 1) + (0 if float(b['pos'][1]) < h / 2 else 2)) == qi)
            if blds_in_q >= target_per_quad and not need:
                break
            spot = find_spot(qi)
            if spot is None:
                continue
            bx, by, bw, bh = spot
            if landmark and blds_in_q == 0:
                bk = landmark
                width_px = 166
            else:
                offset = (qi * 3 + blds_in_q + rep) % len(pool)
                bk = pool[offset]
                width_px = 120 if bw == 2 else 132
            for yy in range(by, by + bh):
                for xx in range(bx, bx + bw):
                    rows[yy][xx] = 'H'
            for oy in range(-1, bh + 1):
                for ox in range(-1, bw + 1):
                    if 0 <= by + oy < h and 0 <= bx + ox < w:
                        occ[by + oy][bx + ox] = True
            door_x = bx + bw // 2
            rows[by + bh - 1][door_x] = 'D'
            st = nearest_street(door_x, by + bh)
            if bk == 'church':
                blds.append({'kind': bk, 'pos': [door_x, by + bh * 0.5], 'width': 145, 'tint': tint})
            else:
                blds.append({'kind': bk, 'pos': [bx + (bw - 1) * 0.5, by + (bh - 1) * 0.5], 'width': width_px, 'tint': tint})
            if st is not None and need:
                sk, sname, pkind, extra = need.pop(0)
                if pkind == 'church':
                    blds[-1]['kind'] = 'church' if not landmark else landmark
                    blds[-1]['width'] = 155
                add_poi(m, pkind, sname, st[0], st[1], extra)
            if len(blds) >= 90:
                break

    # 还没放下的必需 POI：就近放在可走的空街面
    for sk, sname, pkind, extra in need:
        placed = False
        for r in range(3, max(w, h) // 2):
            for ang in range(0, 360, 30):
                import math
                px = int(w / 2 + math.cos(math.radians(ang)) * r)
                py = int(h / 2 + math.sin(math.radians(ang)) * r * 0.7)
                if 2 <= px < w - 2 and 2 <= py < h - 2 and walkable(rows[py][px]) and poi_box_ok(px, py, pois, spawn, exits):
                    add_poi(m, pkind, sname, px, py, extra)
                    placed = True
                    break
            if placed:
                break

    m['buildings'] = blds
    m['rows'] = [''.join(r) for r in rows]
    json.dump(m, open(path, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    return m


if __name__ == '__main__':
    for p in sorted(glob.glob(os.path.join(MDIR, '*.json'))):
        m = process_file(p)
        q4 = [0, 0, 0, 0]
        w, h = int(m['width']), int(m['height'])
        for b in m.get('buildings', []):
            x, y = float(b['pos'][0]), float(b['pos'][1])
            qi = (0 if x < w / 2 else 1) + (0 if y < h / 2 else 2)
            q4[qi] += 1
        print('%-24s bld=%2d quads=%s poi=%2d enemies=%d bosses_sites=%d' % (
            m['id'], len(m.get('buildings', [])), q4, len(m.get('pois', [])),
            len(m.get('enemies', [])), len(m.get('threat_bosses', []))))
