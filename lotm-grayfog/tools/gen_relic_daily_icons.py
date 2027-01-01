#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""超采样 4x 绘制专属封印物/神奇物品/热菜/食材/手稿图标，风格统一暗黑金属宝石质感。"""
import os, json, math, random, hashlib
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "assets", "art", "icons", "items")
os.makedirs(OUT_DIR, exist_ok=True)
S = 4  # supersample
W = 160


def canvas(accent):
    # radial glow background
    img = Image.new("RGBA", (W*S, W*S), (0, 0, 0, 0))
    glow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    for r in range(76*S, 4*S, -4):
        a = int(18 + 65 * (1 - r / (76*S))**1.6)
        gd.ellipse((80*S-r, 80*S-r, 80*S+r, 80*S+r), fill=(accent[0], accent[1], accent[2], a))
    base = Image.new("RGBA", img.size, (0,0,0,0))
    bd = ImageDraw.Draw(base)
    bd.ellipse((12*S, 12*S, 148*S, 148*S), fill=(18, 18, 26, 255))
    base = Image.alpha_composite(base, glow)
    img = Image.alpha_composite(img, base)
    d = ImageDraw.Draw(img)
    # outer rings
    d.ellipse((10*S, 10*S, 150*S, 150*S), outline=(201, 164, 90, 255), width=3*S)
    d.ellipse((16*S, 16*S, 144*S, 144*S), outline=(110, 88, 48, 230), width=1*S)
    for i in range(24):
        a = math.tau * i / 24.0
        x1, y1 = 80*S + math.cos(a)*69*S, 80*S + math.sin(a)*69*S
        x2, y2 = 80*S + math.cos(a)*72*S, 80*S + math.sin(a)*72*S
        d.line((x1, y1, x2, y2), fill=(215, 184, 110, 190), width=1*S)
    return img


def el_layer():
    layer = Image.new("RGBA", (W*S, W*S), (0,0,0,0))
    sh = Image.new("RGBA", (W*S, W*S), (0,0,0,0))
    return layer, sh, ImageDraw.Draw(layer), ImageDraw.Draw(sh)


def poly(d, pts, fill, outline=None, width=2):
    p = [(x*S, y*S) for x, y in pts]
    d.polygon(p, fill=fill)
    if outline:
        d.line(p + [p[0]], fill=outline, width=max(1, int(round(width*S))), joint="curve")


def rect(d, box, fill, outline=None, width=2):
    b = [v*S for v in box]
    d.rectangle(b, fill=fill)
    if outline:
        d.rectangle(b, outline=outline, width=max(1, int(round(width*S))))


def rrect(d, box, rad, fill, outline=None, width=2):
    b = [v*S for v in box]
    d.rounded_rectangle(b, radius=rad*S, fill=fill, outline=outline, width=max(1, int(round(width*S))) if outline else 1)


def ell(d, box, fill, outline=None, width=2):
    b = [v*S for v in box]
    d.ellipse(b, fill=fill, outline=outline, width=max(1, int(round(width*S))) if outline else 1)


def line(d, pts, fill, width=3):
    d.line([(x*S, y*S) for x, y in pts], fill=fill, width=max(1, int(round(width*S))), joint="curve")


def gem(d, cx, cy, r, col):
    pts = []
    for i in range(6):
        a = math.tau*i/6 - math.pi/6
        pts.append((cx+math.cos(a)*r, cy+math.sin(a)*r))
    poly(d, pts, col, (255, 240, 200, 255), 1.5)
    poly(d, [(cx, cy-r*0.85), (cx+r*0.6, cy), (cx, cy+r*0.5)], tuple(min(255, c+60) for c in col[:3])+(230,))
    ell(d, (cx-r*0.35, cy-r*0.45, cx-r*0.05, cy-r*0.15), (255,255,255,235))


def star_spark(d, x, y, r, col=(255, 240, 180, 245)):
    poly(d, [(x,y-r),(x+r*0.22,y-r*0.22),(x+r,y),(x+r*0.22,y+r*0.22),(x,y+r),(x-r*0.22,y+r*0.22),(x-r,y),(x-r*0.22,y-r*0.22)], col)


def draw_special_shape(d, shape, main, accent, rng):
    gold = (212, 176, 92, 255)
    gold_hi = (255, 230, 150, 255)
    dark_gold = (122, 88, 34, 255)
    silver = (208, 216, 228, 255)
    silver_dark = (105, 118, 138, 255)
    dark = (28, 26, 34, 255)
    if shape == "angel":
        # wings
        for side in (-1, 1):
            for i in range(4):
                x0 = 80 + side*(14 + i*9)
                poly(d, [(x0, 46+i*4), (x0 + side*24, 26+i*8), (x0 + side*20, 54+i*6), (x0, 66)], (232, 236, 248, 255), silver_dark, 1)
        ell(d, (66, 32, 94, 62), (236, 224, 210, 255), silver_dark, 2)
        ell(d, (64, 24, 96, 34), None, gold, 3)
        rrect(d, (64, 62, 96, 118), 8, (30, 34, 50, 255), gold, 2)
        ell(d, (73, 43, 78, 48), dark)
        ell(d, (82, 43, 87, 48), dark)

    elif shape == "masks":
        # comedy & tragedy masks on ribbons
        line(d, [(40, 26), (120, 26)], gold, 4)
        poly(d, [(42, 38), (82, 38), (78, 84), (62, 94), (46, 84)], (238, 224, 190, 255), dark_gold, 2)
        ell(d, (50, 54, 58, 62), dark)
        ell(d, (66, 54, 74, 62), dark)
        d.arc((52*S, 64*S, 72*S, 84*S), 0, 180, fill=dark, width=2*S)
        poly(d, [(78, 56), (118, 56), (112, 104), (98, 112), (84, 102)], (210, 192, 170, 255), dark_gold, 2)
        ell(d, (86, 70, 94, 78), dark)
        ell(d, (102, 70, 110, 78), dark)
        d.arc((88*S, 88*S, 108*S, 104*S), 180, 360, fill=dark, width=2*S)

    elif shape == "feast":
        ell(d, (24, 76, 136, 118), silver, silver_dark, 2)
        ell(d, (36, 62, 124, 108), (196, 88, 44, 255), (100, 40, 16, 255), 2)
        poly(d, [(64, 72), (80, 40), (96, 72)], (222, 180, 70, 255), dark_gold, 2)
        for x, y in [(50, 84), (112, 84), (62, 94), (100, 94)]:
            ell(d, (x-7, y-6, x+7, y+6), (170, 40, 60, 255), gold_hi, 1)



def draw_item_shape(d, shape, main, accent, rng):
    gold = (212, 176, 92, 255)
    gold_hi = (255, 230, 150, 255)
    dark_gold = (122, 88, 34, 255)
    silver = (208, 216, 228, 255)
    silver_dark = (105, 118, 138, 255)
    dark = (28, 26, 34, 255)
    steel_dark = (55, 60, 72, 255)


    if shape == "lamp":
        # handle & spout
        d.arc((88*S, 58*S, 132*S, 104*S), -60, 110, fill=gold, width=7*S)
        poly(d, [(42,84),(22,62),(16,64),(32,92)], gold, dark_gold)
        ell(d, (36, 64, 106, 118), gold, dark_gold, 3)
        ell(d, (44, 70, 88, 108), (236, 196, 108, 255))
        ell(d, (54, 28, 92, 48), gold, dark_gold, 2)
        ell(d, (68, 20, 78, 30), gold_hi, dark_gold)
        rect(d, (46, 116, 98, 124), gold, dark_gold)
        # genie wisp
        for i in range(5):
            t = i/4.0
            ell(d, (14-t*6, 42-t*22, 26-t*6, 54-t*22), (accent[0], accent[1], accent[2], 90+i*30))

    elif shape == "book":
        rrect(d, (36, 32, 118, 126), 6, main, dark, 3)
        rrect(d, (44, 36, 122, 122), 4, (232, 222, 192, 255), silver_dark, 2)
        rrect(d, (32, 30, 114, 126), 6, main, gold, 2.5)
        rect(d, (32, 30, 44, 126), tuple(max(0, c-35) for c in main[:3])+(255,), gold, 1)
        rect(d, (70, 54, 98, 98), dark, gold, 2)
        ell(d, (77, 65, 91, 79), accent+(255,) if len(accent)==3 else accent, gold_hi, 1)
        line(d, [(48, 42), (48, 114)], gold_hi, 2)
        for yy in (38, 116):
            line(d, [(32, yy), (44, yy)], gold_hi, 4)

    elif shape == "quill":
        poly(d, [(118, 20), (84, 28), (54, 66), (44, 104), (72, 82), (106, 52), (124, 26)], (238, 234, 220, 255), silver_dark, 1.5)
        poly(d, [(118, 20), (84, 28), (54, 66), (62, 68), (104, 40)], main, None)
        line(d, [(122, 20), (36, 122)], (90, 62, 38, 255), 3)
        line(d, [(110, 34), (86, 32)], (120, 110, 100, 200), 1)
        line(d, [(98, 48), (72, 48)], (120, 110, 100, 200), 1)
        ell(d, (28, 116, 42, 130), accent, gold_hi)

    elif shape in ("crown", "thorns"):
        if shape == "thorns":
            for i in range(7):
                a = math.pi + i*math.pi/6
                x, y = 80+math.cos(a)*38, 92+math.sin(a)*22
                poly(d, [(x-6,y+4),(x+math.cos(a)*16,y+math.sin(a)*16),(x+6,y+6)], (82, 58, 40, 255), dark)
        poly(d, [(34, 104), (30, 58), (52, 82), (62, 46), (80, 76), (98, 46), (108, 82), (130, 58), (126, 104)], gold, dark_gold, 3)
        rrect(d, (32, 98, 128, 116), 4, (184, 140, 60, 255), gold_hi, 2)
        gem(d, 80, 106, 8, accent)
        gem(d, 62, 106, 5, (200, 50, 70, 255))
        gem(d, 98, 106, 5, (50, 130, 230, 255))
        star_spark(d, 130, 40, 7)

    elif shape == "box":
        poly(d, [(40, 62), (80, 42), (122, 62), (80, 84)], silver_dark, silver, 2)
        poly(d, [(40, 62), (40, 104), (80, 126), (80, 84)], main, silver, 2)
        poly(d, [(80, 84), (122, 62), (122, 104), (80, 126)], tuple(max(0, c-25) for c in main[:3])+(255,), silver, 2)
        # open lid
        poly(d, [(36, 52), (78, 22), (118, 38), (78, 66)], silver_dark, gold, 2)
        poly(d, [(46, 50), (78, 32), (108, 40), (78, 60)], (accent[0], accent[1], accent[2], 210))
        gem(d, 80, 98, 7, accent)

    elif shape == "staff":
        line(d, [(48, 132), (104, 30)], main, 8)
        line(d, [(46, 130), (102, 28)], (200, 180, 150, 180), 2)
        for x, y in [(60, 104), (76, 74)]:
            ell(d, (x-6, y-5, x+6, y+7), gold, dark_gold)
        ell(d, (88, 16, 120, 48), gold, dark_gold, 2)
        ell(d, (95, 23, 113, 41), accent, gold_hi, 2)
        star_spark(d, 118, 18, 8)
        star_spark(d, 88, 40, 5)

    elif shape == "painting":
        rrect(d, (26, 30, 134, 128), 4, dark_gold, gold_hi, 3)
        rrect(d, (34, 38, 126, 120), 2, (24, 22, 38, 255), gold, 2)
        # inner abstract scene
        for i in range(9):
            x = rng.uniform(44, 114); y = rng.uniform(48, 108); r = rng.uniform(5, 20)
            ell(d, (x-r, y-r, x+r, y+r), (accent[0], accent[1], accent[2], rng.randint(40, 120)))
        for i in range(3):
            cx, cy = 58+i*22, 74 + rng.randint(-14, 14)
            ell(d, (cx-6, cy-6, cx+6, cy+6), gold_hi)
        rect(d, (70, 22, 90, 30), gold, dark_gold)

    elif shape == "dice":
        poly(d, [(48, 56), (80, 36), (114, 56), (80, 78)], (244, 238, 222, 255), (110, 96, 80, 255), 2)
        poly(d, [(48, 56), (48, 100), (80, 122), (80, 78)], (222, 214, 196, 255), (110, 96, 80, 255), 2)
        poly(d, [(80, 78), (114, 56), (114, 100), (80, 122)], (196, 186, 166, 255), (110, 96, 80, 255), 2)
        # pips
        ell(d, (76, 51, 85, 60), (190, 32, 44, 255))
        for dx, dy in [(0,0)]:
            pass
        for cx, cy in [(61, 76), (70, 92)]:
            ell(d, (cx-4, cy-4, cx+4, cy+4), dark)
        for cx, cy in [(98, 76), (92, 88), (106, 88)]:
            ell(d, (cx-4, cy-4, cx+4, cy+4), dark)

    elif shape == "chalice":
        ell(d, (44, 36, 116, 60), silver_dark, silver, 2)
        ell(d, (48, 40, 112, 56), accent)
        poly(d, [(44, 48), (116, 48), (102, 88), (58, 88)], silver, silver_dark, 2)
        poly(d, [(54, 52), (72, 52), (66, 84), (58, 84)], (242, 248, 255, 220))
        rect(d, (74, 88, 86, 114), silver, silver_dark)
        poly(d, [(52, 124), (64, 110), (96, 110), (108, 124)], silver, silver_dark, 2)
        for bx, by in [(72, 34), (88, 28), (82, 20)]:
            ell(d, (bx-3, by-3, bx+3, by+3), accent)

    elif shape == "mirror":
        rrect(d, (44, 24, 116, 108), 28, gold, dark_gold, 3)
        rrect(d, (52, 32, 108, 100), 22, (154, 184, 212, 255), silver, 2)
        poly(d, [(62, 40), (80, 34), (66, 92), (56, 88)], (224, 242, 255, 200))
        line(d, [(78, 36), (88, 62), (72, 86)], (240, 250, 255, 220), 2)
        rect(d, (74, 108, 86, 124), gold, dark_gold)
        ell(d, (62, 122, 98, 132), gold, dark_gold)
        gem(d, 80, 26, 5, accent)

    elif shape == "puppet":
        # crossbar & strings
        line(d, [(44, 24), (116, 24)], (96, 66, 40, 255), 4)
        for sx, ex in [(50, 62), (68, 72), (92, 88), (110, 98)]:
            line(d, [(sx, 24), (ex, 72)], (200, 200, 190, 170), 1)
        ell(d, (62, 32, 98, 68), (196, 146, 96, 255), (80, 52, 30, 255), 2)
        ell(d, (69, 45, 76, 52), (10, 10, 12, 255))
        ell(d, (84, 45, 91, 52), (10, 10, 12, 255))
        line(d, [(74, 60), (86, 60)], (60, 30, 20, 255), 2)
        rrect(d, (62, 68, 98, 106), 5, main, dark, 2)
        line(d, [(62, 74), (48, 100)], (160, 116, 76, 255), 7)
        line(d, [(98, 74), (112, 100)], (160, 116, 76, 255), 7)
        line(d, [(70, 106), (66, 130)], (160, 116, 76, 255), 8)
        line(d, [(90, 106), (94, 130)], (160, 116, 76, 255), 8)

    elif shape == "scarecrow":
        line(d, [(80, 22), (80, 132)], (104, 76, 42, 255), 6)
        line(d, [(36, 62), (124, 62)], (104, 76, 42, 255), 5)
        poly(d, [(56, 62), (104, 62), (98, 114), (62, 114)], (110, 124, 64, 255), (50, 58, 30, 255), 2)
        ell(d, (62, 30, 98, 64), (186, 158, 96, 255), dark_gold, 2)
        poly(d, [(50, 34), (110, 34), (92, 20), (70, 22)], (88, 64, 38, 255), dark)
        rect(d, (58, 42, 102, 52), (24, 22, 28, 255))
        for x, y in [(52, 116), (108, 116), (66, 126), (94, 126)]:
            line(d, [(80 if x==80 else x, y-14), (x-4, y)], (220, 192, 110, 255), 2)

    elif shape == "hair":
        for i in range(9):
            ox = (i-4)*4.2
            pts = [(80+ox, 24), (68+ox*1.4, 56), (92+ox*1.2, 88), (74+ox*1.3, 126)]
            line(d, pts, (18+i*2, 18+i*2, 26+i*2, 255), 5)
            line(d, [(x+1, y) for x, y in pts], (70, 70, 96, 160), 1)
        rrect(d, (64, 66, 96, 78), 4, silver, silver_dark, 2)

    elif shape in ("badge", "sun"):
        for i in range(16):
            a = math.tau*i/16
            r1, r2 = 28, 46 if i%2==0 else 36
            poly(d, [(80+math.cos(a-0.08)*r1, 78+math.sin(a-0.08)*r1),
                     (80+math.cos(a)*r2, 78+math.sin(a)*r2),
                     (80+math.cos(a+0.08)*r1, 78+math.sin(a+0.08)*r1)], gold if shape=="sun" else silver)
        ell(d, (52, 50, 108, 106), main, gold_hi, 3)
        gem(d, 80, 78, 15, accent)
        if shape == "sun":
            ell(d, (68, 66, 92, 90), (255, 226, 110, 255))

    elif shape == "cross":
        poly(d, [(68, 24), (92, 24), (92, 56), (122, 56), (122, 80), (92, 80), (92, 130), (68, 130), (68, 80), (38, 80), (38, 56), (68, 56)], main, silver_dark if main[0]>120 else gold, 3)
        gem(d, 80, 68, 10, accent)

    elif shape == "sword":
        poly(d, [(80, 16), (94, 38), (90, 94), (70, 94), (66, 38)], silver, silver_dark, 2)
        poly(d, [(80, 16), (86, 38), (84, 94), (80, 94)], (255, 255, 255, 235))
        rrect(d, (54, 92, 106, 102), 3, gold, dark_gold, 2)
        rect(d, (74, 102, 86, 126), (68, 40, 30, 255), dark)
        ell(d, (72, 124, 88, 138), accent, gold, 2)

    elif shape == "gun":
        rrect(d, (28, 52, 126, 70), 3, (40, 42, 48, 255), silver_dark, 2)
        rrect(d, (56, 64, 86, 92), 4, (64, 66, 74, 255), silver_dark, 2)
        for cx in (62, 74, 82):
            ell(d, (cx-2, 72, cx+2, 76), dark)
        poly(d, [(54, 88), (76, 88), (70, 126), (50, 124)], (92, 52, 32, 255), (40, 22, 14, 255), 2)
        d.arc((64*S, 86*S, 88*S, 108*S), 0, 180, fill=silver_dark, width=3*S)

    elif shape == "bottle":
        rrect(d, (66, 22, 94, 48), 4, (140, 170, 190, 170), silver_dark, 2)
        rect(d, (70, 14, 90, 24), (120, 84, 48, 255), (60, 40, 22, 255))
        rrect(d, (44, 46, 116, 124), 22, (112, 72, 34, 210), (220, 200, 170, 200), 2)
        rrect(d, (48, 76, 112, 122), 20, accent)
        ell(d, (54, 52, 66, 112), (255, 255, 255, 75))
        for bx, by, br in [(78, 98, 5), (92, 88, 4), (68, 108, 3)]:
            ell(d, (bx-br, by-br, bx+br, by+br), (255,255,255,140))

    elif shape == "ring":
        ell(d, (36, 50, 124, 132), gold, dark_gold, 4)
        ell(d, (56, 70, 104, 112), (24, 22, 32, 255), gold_hi, 2)
        # gem top
        poly(d, [(56, 50), (68, 30), (92, 30), (104, 50), (80, 68)], accent, gold_hi, 2)
        poly(d, [(68, 30), (92, 30), (86, 44), (74, 44)], (255, 255, 255, 110))
        star_spark(d, 112, 26, 8)

    elif shape == "glove":
        poly(d, [(56, 122), (50, 76), (50, 48), (60, 46), (64, 72), (68, 36), (78, 36), (80, 70), (86, 34), (96, 36), (96, 72), (104, 42), (112, 46), (108, 96), (100, 124)], main, (20, 18, 24, 255), 2.5)
        ell(d, (66, 84, 98, 108), (120, 26, 38, 255), dark, 1)
        for tx in (71, 78, 85, 92):
            poly(d, [(tx, 86), (tx+3, 93), (tx+5, 86)], (240, 236, 220, 255))

    elif shape == "flute":
        line(d, [(36, 118), (120, 36)], silver, 13)
        line(d, [(36, 115), (118, 34)], (255, 255, 255, 220), 3)
        for i in range(6):
            t = 0.25 + i*0.11
            x, y = 36+(120-36)*t, 118-(118-36)*t
            ell(d, (x-3, y-3, x+3, y+3), dark)
        for x, y in [(124, 24), (132, 42)]:
            ell(d, (x-5, y-4, x+5, y+4), accent)
            line(d, [(x+5, y), (x+5, y-18)], accent, 2)

    elif shape == "watch":
        for i in range(4):
            ell(d, (74-i*2, 10+i*4, 86+i*2, 20+i*4), None, gold, 2)
        ell(d, (34, 28, 126, 120), gold, dark_gold, 4)
        ell(d, (44, 38, 116, 110), (238, 232, 212, 255), silver_dark, 2)
        for i in range(12):
            a = math.tau*i/12
            line(d, [(80+math.cos(a)*28, 74+math.sin(a)*28), (80+math.cos(a)*33, 74+math.sin(a)*33)], dark, 2)
        line(d, [(80, 74), (80, 50)], dark, 3)
        line(d, [(80, 74), (96, 82)], dark, 3)
        ell(d, (76, 70, 84, 78), gold)

    elif shape == "armor":
        poly(d, [(46, 44), (64, 34), (96, 34), (114, 44), (120, 74), (106, 80), (106, 122), (54, 122), (54, 80), (40, 74)], silver, steel_dark, 3)
        ell(d, (26, 38, 62, 68), silver, steel_dark, 2)
        ell(d, (98, 38, 134, 68), silver, steel_dark, 2)
        line(d, [(80, 38), (80, 120)], steel_dark, 3)
        poly(d, [(62, 42), (98, 50), (88, 104), (68, 92)], (145, 24, 36, 220))

    elif shape in ("mask", "mask_third"):
        poly(d, [(50, 30), (80, 22), (110, 30), (114, 76), (96, 118), (80, 128), (64, 118), (46, 76)], main, silver_dark if main[0]>100 else gold, 2.5)
        ell(d, (56, 52, 74, 66), dark)
        ell(d, (86, 52, 104, 66), dark)
        line(d, [(80, 58), (76, 90), (84, 90)], silver_dark, 2)
        if shape == "mask_third":
            gem(d, 80, 38, 9, accent)
        else:
            line(d, [(68, 108), (92, 108)], dark, 2)

    elif shape == "key":
        ell(d, (34, 28, 82, 76), None, gold, 10)
        ell(d, (48, 42, 68, 62), (22, 20, 28, 255))
        line(d, [(68, 62), (118, 112)], gold, 12)
        line(d, [(66, 60), (116, 110)], gold_hi, 3)
        line(d, [(100, 96), (114, 82)], gold, 8)
        line(d, [(110, 108), (124, 94)], gold, 8)

    elif shape == "door":
        poly(d, [(46, 128), (46, 56), (56, 28), (104, 28), (114, 56), (114, 128)], accent, gold, 4)
        poly(d, [(58, 128), (58, 58), (102, 58), (102, 128)], (22, 18, 40, 255), gold_hi, 2)
        for yy in (72, 90, 108):
            ell(d, (74, yy-4, 86, yy+4), accent)
        line(d, [(62, 60), (62, 124)], (accent[0], accent[1], accent[2], 255), 2)


def pick_shape_and_colors(name, it):
    nm = name
    # (keywords, shape, main, accent)
    table = [
        (["最后的盛宴"], "feast", (200, 130, 60), (170, 40, 60)),
        (["隐秘之天使"], "angel", (232, 236, 248), (160, 200, 255)),
        (["永不落幕的剧场"], "masks", (232, 214, 180), (210, 60, 90)),
        (["安提哥努斯家族笔记"], "book", (22, 22, 28), (180, 40, 60)),
        (["苍白的死亡"], "mask", (228, 230, 236), (120, 190, 255)),
        (["大地的恩赐"], "staff", (130, 96, 54), (120, 210, 90)),
        (["蔚蓝之门"], "door", (40, 110, 190), (110, 210, 255)),
        (["神秘之门", "门"], "door", (150, 110, 60), (170, 120, 255)),
        (["审判", "律令"], "book", (160, 120, 50), (240, 210, 110)),
        (["堕落"], "bottle", (140, 100, 60), (220, 60, 140)),
        (["血旗", "旗"], "flag", (150, 26, 34), (220, 60, 50)),
        (["黄铜书"], "book", (168, 128, 52), (120, 230, 255)),
        (["笔记"], "book", (30, 68, 56), (190, 150, 70)),
        (["神灯"], "lamp", (218, 178, 76), (120, 210, 255)),
        (["之笔", "羽毛"], "quill", (228, 224, 210), (150, 100, 220)),
        (["厚布", "幕布"], "box", (56, 34, 78), (180, 130, 255)),
        (["旧日之盒", "方盒"], "box", (56, 62, 78), (150, 110, 255)),
        (["恶魔油画", "神之画卷", "油画"], "painting", (180, 140, 64), (200, 70, 150)),
        (["概率之骰", "骰"], "dice", (240, 235, 220), (220, 40, 60)),
        (["荆棘冠冕", "冠冕", "王冠", "荣耀之证"], "thorns" if "荆棘" in nm else "crown", (218, 180, 80), (240, 200, 80)),
        (["权杖"], "staff", (220, 224, 232), (70, 180, 255)),
        (["星之杖", "生命手杖", "手杖", "杖"], "staff", (120, 88, 54), (110, 230, 180) if "生命" in nm else (140, 170, 255)),
        (["女神之剑"], "mirror", (240, 240, 245), (170, 210, 255)),
        (["曦银之剑", "剑"], "sword", (220, 230, 240), (255, 190, 70) if "曦银" in nm else (170, 210, 255)),
        (["猎魔", "斧头", "锤"], "sword", (180, 190, 210), (120, 200, 255)),
        (["丧钟"], "gun", (56, 56, 62), (255, 150, 60)),
        (["永恒的银杯", "银杯", "毒药"], "chalice", (220, 228, 236), (230, 70, 120)),
        (["镜"], "mirror", (200, 168, 92), (120, 200, 255)),
        (["木偶"], "puppet", (150, 70, 40), (220, 60, 60)),
        (["无瞳的将军", "布偶", "人偶"], "puppet", (140, 30, 48), (220, 50, 70)),
        (["稻草人"], "scarecrow", (160, 170, 90), (250, 210, 100)),
        (["发丝"], "hair", (28, 28, 40), (140, 120, 200)),
        (["太阳圣徽", "太阳胸针"], "sun", (228, 186, 70), (255, 170, 40)),
        (["圣徽", "胸针", "纹章", "指环王", "骨哨"], "badge", (40, 44, 64), (110, 170, 255)),
        (["无暗十字", "十字"], "cross", (110, 138, 104), (255, 230, 120)),
        (["盔甲"], "armor", (200, 206, 216), (210, 40, 50)),
        (["贤者额饰"], "mask_third", (224, 228, 236), (130, 220, 255)),
        (["面具"], "mask", (232, 228, 218) if "苍白" in nm else (196, 180, 154), (210, 60, 80)),
        (["催眠", "安眠号角"], "flute", (230, 234, 240), (180, 140, 255)),
        (["长笛"], "flute", (224, 232, 240), (210, 80, 200)),
        (["协奏曲", "怀表"], "watch", (220, 184, 86), (200, 160, 70)),
        (["万能钥匙", "钥匙", "门"], "door" if "门" in nm and "钥匙" not in nm else "key", (200, 166, 88), (90, 170, 255)),
        (["莉莉丝", "光之环", "火种", "幸运", "血之花", "指环", "戒指", "深红月冕", "戒指"], "ring", (222, 186, 96),
         (230, 50, 70) if ("血" in nm or "深红" in nm or "火" in nm) else ((110, 200, 255) if "光" in nm or "海" in nm else (120, 210, 130))),
        (["蠕动的饥饿", "手套"], "glove", (26, 24, 32), (210, 40, 50)),
        (["毒", "毒素"], "bottle", (150, 110, 60), (90, 210, 90)),
        (["骨"], "staff", (228, 226, 216), (160, 220, 255)),
    ]
    for kws, shp, main, acc in table:
        for k in kws:
            if k in nm:
                return shp, main, acc
    pool = [
        ("ring", (214, 180, 92), (170, 80, 240)),
        ("chalice", (206, 214, 228), (120, 80, 220)),
        ("book", (64, 48, 86), (230, 160, 90)),
        ("bottle", (120, 90, 60), (90, 210, 180)),
        ("key", (210, 178, 90), (240, 120, 70)),
        ("mask", (218, 210, 194), (140, 90, 230)),
        ("watch", (216, 180, 86), (190, 140, 70)),
        ("crown", (218, 180, 80), (200, 70, 120)),
    ]
    import hashlib as _hl
    h = int(_hl.md5(nm.encode()).hexdigest()[:4], 16)
    return pool[h % len(pool)]


def finalize(img, name_stem):
    # soft drop shadow from alpha of object (approximate via glow layer only on main shape not rings is complex; downsample crisp)
    out = img.resize((W, W), Image.LANCZOS)
    out.save(os.path.join(OUT_DIR, name_stem + ".png"), "PNG")


def draw_flag_extra(d, main, accent):
    line(d, [(38, 20), (38, 138)], (120, 90, 56, 255), 5)
    poly(d, [(40, 26), (118, 32), (110, 58), (122, 78), (96, 92), (40, 88)], main, (60, 12, 18, 255), 2)
    ell(d, (64, 42, 94, 72), accent, gold := (245, 200, 100, 255), 2)
    star_spark(d, 130, 24, 7)


def make_relic_icon(it):
    nm = str(it.get("name", ""))
    rng = random.Random(int(hashlib.md5(str(it["id"]).encode()).hexdigest()[:8], 16))
    # accent by level
    lv = int(it.get("artifact", {}).get("level", -1))
    accent_lvl = {0: (255, 120, 70), 1: (120, 190, 255), 2: (170, 240, 170), 3: (220, 210, 140)}.get(lv, (190, 150, 255))
    base_img = canvas(accent_lvl)
    shp, main, acc = pick_shape_and_colors(nm, it)
    lay, sh_lay, d, sd = el_layer()
    if shp == "flag":
        draw_flag_extra(d, main, acc)
    elif shp in ("angel", "masks", "feast"):
        draw_special_shape(d, shp, main, acc, rng)
    else:
        draw_item_shape(d, shp, main, acc, rng)
    # sparkles
    for i in range(5):
        a = rng.uniform(0, math.tau)
        r = rng.uniform(48, 60)
        star_spark(d, 80+math.cos(a)*r, 80+math.sin(a)*r, rng.uniform(3, 5), (255, 236, 170, 210))
    out = Image.alpha_composite(base_img, lay)
    finalize(out, str(it["icon"]))


# ---------------- 食物图标 ----------------
def make_food_icon(fid):
    base = canvas((240, 180, 90))
    lay = Image.new("RGBA", (W*S, W*S), (0,0,0,0))
    d = ImageDraw.Draw(lay)
    silver = (224, 230, 238, 255)
    # table plate
    ell(d, (22, 44, 138, 130), silver, (120, 126, 140, 255), 3)
    ell(d, (32, 52, 128, 120), (236, 232, 220, 255), (170, 168, 158, 255), 2)
    if "fish" in fid:
        # fries sticks
        for i in range(9):
            x = 42 + (i % 5) * 9; y = 52 + (i // 5) * 12
            poly(d, [(x, y), (x+26, y-12), (x+29, y-6), (x+3, y+7)], (240, 194, 70, 255), (160, 110, 30, 255), 1)
        # battered fish golden brown
        poly(d, [(52, 96), (42, 84), (44, 108)], (188, 114, 36, 255), (110, 62, 20, 255), 2)
        ell(d, (50, 78, 120, 112), (206, 132, 46, 255), (110, 62, 20, 255), 2)
        ell(d, (62, 84, 106, 98), (238, 172, 76, 255))
        ell(d, (104, 64, 122, 78), (240, 222, 90, 255))  # lemon wedge
    elif "sweettea" in fid:
        rrect(d, (56, 34, 104, 118), 8, (205, 114, 34, 235), (255, 240, 210, 230), 2)
        for bx, by in [(66, 58), (82, 74), (68, 92)]:
            rrect(d, (bx-8, by-8, bx+8, by+8), 2, (235, 248, 255, 190), (255,255,255,220), 1)
        ell(d, (88, 28, 116, 52), (245, 210, 70, 255), (180, 130, 30, 255), 2)
        line(d, [(96, 16), (90, 76)], (220, 60, 70, 255), 4)
    elif "cake" in fid:
        poly(d, [(44, 106), (112, 106), (98, 62)], (236, 202, 110, 255), (150, 100, 40, 255), 2)
        poly(d, [(44, 106), (98, 62), (116, 86), (112, 106)], (248, 236, 180, 255), (170, 120, 60, 255), 2)
        line(d, [(48, 104), (110, 104)], (255, 244, 200, 255), 4)
        ell(d, (86, 52, 106, 70), (240, 200, 60, 255), (170, 110, 30, 255), 1)
    else:
        # stew / chowder / toast / chicken bowl
        col = (196, 112, 44, 255) if "chowder" not in fid else (238, 220, 176, 255)
        ell(d, (32, 62, 128, 122), (168, 82, 38, 255), (80, 40, 18, 255), 3)
        ell(d, (38, 64, 122, 102), col, (255, 240, 200, 220), 2)
        for i in range(6):
            x = 48 + (i*13)%62; y = 74 + (i*7)%18
            ell(d, (x-7, y-5, x+8, y+6), (120, 66, 34, 255) if "chowder" not in fid else (214, 150, 70, 255))
        for sx in (64, 86, 104):
            d.arc(( (sx-8)*S, 32*S, (sx+8)*S, 58*S ), 180, 360, fill=(255,255,255,120), width=3*S)
    out = Image.alpha_composite(base, lay)
    finalize(out, fid)


def make_ing_icon(iid):
    base = canvas((150, 210, 120))
    lay = Image.new("RGBA", (W*S, W*S), (0,0,0,0))
    d = ImageDraw.Draw(lay)
    if iid == "mat_potato":
        ell(d, (40, 52, 118, 110), (172, 126, 72, 255), (96, 66, 34, 255), 3)
        for x, y in [(64,74),(88,68),(96,90),(68,96)]:
            ell(d, (x-3,y-2,x+3,y+2), (108, 76, 42, 255))
    elif iid == "mat_onion":
        ell(d, (44, 46, 116, 118), (222, 184, 120, 255), (130, 92, 40, 255), 3)
        poly(d, [(72, 46), (80, 24), (90, 46)], (160, 190, 90, 255))
        line(d, [(64, 56), (60, 108)], (180, 140, 80, 180), 2)
        line(d, [(96, 56), (100, 108)], (180, 140, 80, 180), 2)
    elif iid == "mat_mutton":
        poly(d, [(42, 58), (86, 44), (118, 74), (104, 114), (56, 116), (40, 92)], (196, 62, 66, 255), (110, 28, 32, 255), 2)
        poly(d, [(50, 64), (84, 54), (108, 76)], (245, 230, 210, 220))
        ell(d, (94, 94, 118, 108), (240, 232, 214, 255))
    elif iid == "mat_butter":
        poly(d, [(40, 74), (102, 58), (122, 76), (60, 94)], (250, 232, 130, 255), (180, 140, 50, 255), 2)
        poly(d, [(60, 94), (122, 76), (122, 98), (60, 114)], (232, 206, 96, 255), (180, 140, 50, 255), 2)
    elif iid == "mat_egg":
        ell(d, (52, 40, 108, 122), (238, 210, 160, 255), (150, 110, 60, 255), 3)
        ell(d, (64, 52, 80, 68), (255, 246, 220, 200))
    elif iid == "mat_lemon":
        ell(d, (40, 56, 120, 108), (244, 214, 54, 255), (170, 130, 20, 255), 3)
        ell(d, (56, 66, 86, 82), (255, 246, 170, 200))
        poly(d, [(92, 54), (112, 40), (118, 52)], (90, 170, 60, 255))
    elif iid == "mat_milk":
        rrect(d, (56, 44, 104, 124), 10, (248, 250, 252, 255), (160, 180, 200, 255), 2)
        rect(d, (62, 28, 98, 44), (220, 236, 248, 255), (160, 180, 200, 255))
        rrect(d, (60, 76, 100, 102), 2, (90, 150, 210, 255))
    elif iid == "mat_sugar":
        rrect(d, (40, 50, 118, 112), 6, (240, 244, 250, 255), (160, 176, 200, 255), 2)
        for x in range(52, 108, 16):
            line(d, [(x, 58), (x, 104)], (190, 200, 220, 200), 2)
        line(d, [(48, 82), (112, 82)], (90, 140, 220, 230), 4)
    elif iid == "mat_chicken":
        poly(d, [(42, 96), (62, 52), (104, 50), (118, 86), (96, 114), (56, 114)], (232, 174, 120, 255), (150, 96, 56, 255), 2)
        line(d, [(64, 72), (96, 94)], (200, 140, 90, 255), 3)
    else:  # mushroom
        ell(d, (38, 34, 122, 86), (138, 92, 56, 255), (80, 50, 28, 255), 3)
        rrect(d, (64, 76, 96, 124), 8, (236, 224, 198, 255), (150, 130, 100, 255), 2)
        for x in (58, 80, 100):
            ell(d, (x-5, 50, x+5, 60), (186, 142, 98, 255))
    out = Image.alpha_composite(base, lay)
    finalize(out, iid)


def make_doc_icons():
    # diary page with wax seal & mystery strokes
    base = canvas((210, 170, 100))
    lay = Image.new("RGBA", (W*S, W*S), (0,0,0,0))
    d = ImageDraw.Draw(lay)
    poly(d, [(44, 24), (116, 24), (120, 128), (40, 132)], (226, 206, 160, 255), (150, 118, 66, 255), 2)
    poly(d, [(44, 24), (60, 36), (44, 46)], (196, 174, 128, 255))
    for y in (44, 56, 68, 80, 92):
        line(d, [(52, y), (104 if y != 80 else 88, y+2)], (62, 44, 30, 220), 3)
        for x in range(54, 100, 10):
            line(d, [(x, y-3), (x+2, y+4)], (62, 44, 30, 190), 1.5)
    ell(d, (78, 96, 112, 128), (158, 34, 38, 255), (100, 18, 22, 255), 2)
    ell(d, (86, 104, 104, 120), (184, 48, 50, 255))
    finalize(Image.alpha_composite(base, lay), "doc_diary")

    base2 = canvas((210, 200, 160))
    lay2 = Image.new("RGBA", (W*S, W*S), (0,0,0,0))
    d2 = ImageDraw.Draw(lay2)
    rrect(d2, (34, 34, 124, 126), 4, (236, 230, 210, 255), (120, 112, 96, 255), 2)
    rect(d2, (42, 44, 116, 60), (40, 36, 32, 255))
    line(d2, [(58, 52), (102, 52)], (236, 230, 210, 255), 4)
    rect(d2, (42, 68, 76, 100), (150, 146, 136, 255), (80, 76, 70, 255), 1)
    for y in (70, 76, 82, 88, 94, 106, 114):
        line(d2, [(82 if y < 100 else 42, y), (114, y)], (90, 84, 76, 220), 2)
    finalize(Image.alpha_composite(base2, lay2), "doc_news")


def main():
    items = json.load(open(os.path.join(ROOT, "data", "items", "items.json"), encoding="utf-8"))
    made = 0
    for it in items:
        ic = str(it.get("icon", ""))
        if ic.startswith("relic_"):
            make_relic_icon(it)
            made += 1
    for i in range(1, 11):
        pass
    import sys
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from update_canon_relics_and_daily import INGREDIENTS, COOKED
    for fid, *_ in COOKED:
        make_food_icon(fid)
        made += 1
    for iid, *_ in INGREDIENTS:
        make_ing_icon(iid)
        made += 1
    make_doc_icons()
    made += 2
    print("generated bespoke icons:", made)


if __name__ == "__main__":
    main()
