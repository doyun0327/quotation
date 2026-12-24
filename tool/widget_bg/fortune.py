"""The fortune teller's table at night (crystal), and the slips with today's
luck that everyone holds. The app uses these; the cookies (room) and the
clover (meadow) were other ideas for the same slips.

Run from the repo root: python tool/widget_bg/fortune.py
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(__file__))
from PIL import Image, ImageDraw, ImageFont
from situation_pack import Art, W, H, GALMURI, hx, mix
from tilt_pack import smooth, blob, masked, stroke
from lunch import KEY, cut

# light, body, shade, deep
CRUST = ('ffdf98', 'f3b65c', 'd68a3e', '9c5730')


def place(cx, cy, k=1, lean=0, flip=1):
    c, s = math.cos(lean), math.sin(lean)
    return lambda pts: [(cx + (x * flip * c - y * s) * k, cy + (x * flip * s + y * c) * k) for x, y in pts]


def cookie(a, at):
    """A round wafer folded over, then bent in the middle: two horns down,
    the fold running up between them."""
    whole = [(-50, 33), (-61, 14), (-57, -10), (-38, -29), (-8, -37), (24, -34), (50, -18), (61, 6), (55, 29), (43, 36), (29, 27), (14, 10), (2, 3), (-10, 11), (-22, 27), (-36, 37)]
    blob(a, at([(x * 1.03, y * 1.035 + 1) for x, y in whole]), CRUST[3])
    blob(a, at(whole), CRUST[1])
    def paint(b):
        # right lobe turns away from the lamp
        blob(b, at([(8, -40), (4, -20), (1, 4), (14, 12), (30, 30), (46, 44), (70, 30), (70, -10), (44, -36)]), CRUST[2])
        blob(b, at([(10, -42), (9, -22), (14, -6), (32, 8), (48, 18), (60, 12), (58, -8), (42, -28)]), CRUST[1])
        # underside of the left lobe, and the light on its back
        blob(b, at([(-66, 16), (-52, 23), (-36, 22), (-20, 10), (-4, -4), (4, 2), (-10, 16), (-24, 34), (-40, 44), (-58, 40)]), CRUST[2])
        blob(b, at([(-54, -2), (-46, -18), (-28, -29), (-8, -32), (-10, -26), (-26, -19), (-38, -8), (-46, 4)]), CRUST[0])
        blob(b, at([(18, -30), (32, -26), (44, -16), (40, -14), (28, -21)]), CRUST[0])
        # the fold
        b.d.line(smooth(at([(2, 3), (0, -8), (3, -20), (9, -31)]), False), fill=hx(CRUST[3]), width=2)
        b.d.line(smooth(at([(-2, -6), (-1, -14), (3, -24)]), False), fill=hx(CRUST[0]))
        for x, y in ((-36, 6), (-28, -12), (30, 4), (46, 4), (-18, -8)):              # baked spots
            (px, py), = at([(x, y)]); b.rect(round(px), round(py), round(px) + 1, round(py), CRUST[2])
    masked(a, at(whole), paint)


def half(a, at):
    """The broken one: a horn with its hollow open toward us."""
    shell = [(-34, 24), (-42, 6), (-35, -14), (-16, -26), (6, -27), (13, -18), (8, -10), (15, -2), (9, 7), (12, 14), (0, 20), (-14, 29)]
    blob(a, at([(x * 1.04, y * 1.05 + 1) for x, y in shell]), CRUST[3]); blob(a, at(shell), CRUST[1])
    def paint(b):
        blob(b, at([(-44, 10), (-26, 14), (-8, 10), (4, 12), (14, 16), (0, 26), (-20, 36), (-44, 32)]), CRUST[2])
        blob(b, at([(-34, -4), (-26, -16), (-10, -22), (2, -23), (0, -18), (-14, -14), (-24, -5), (-30, 4)]), CRUST[0])
    masked(a, at(shell), paint)
    p = at([(6, -27), (13, -18), (8, -10), (15, -2), (9, 7), (12, 14), (3, 11), (-2, -4), (0, -18)])
    a.poly([(round(x), round(y)) for x, y in p], CRUST[3]); a.d.line([(round(x), round(y)) for x, y in p[:6]], fill=hx(CRUST[0]))


def room():
    a = Art('8c3440')
    # lamp light on the red wall
    blob(a, [(-40, -60), (150, -70), (270, -30), (262, 50), (170, 104), (40, 116), (-50, 80)], '9c3f46')
    blob(a, [(-40, -60), (100, -70), (196, -30), (184, 30), (108, 72), (10, 80), (-50, 50)], 'ae4d4d')
    a.rect(0, 92, W, 104, '6d2836'); a.rect(0, 92, W, 92, 'c0605a'); a.rect(0, 93, 200, 93, '8c3440')
    # table, close: we look along its top
    a.rect(0, 105, W, H, 'd99a62'); a.rect(0, 105, W, 106, 'f4c78c')
    blob(a, [(-30, 108), (150, 107), (250, 126), (214, 158), (90, 190), (-40, 190)], 'e6ad72')
    a.rect(0, 97, W, 104, '5a2030'); a.rect(0, 105, W, 106, 'f4c78c')
    for p in ([(20, 121), (70, 120), (104, 122)], [(188, 133), (240, 132), (282, 134)], [(300, 160), (336, 159), (367, 161)], [(-2, 154), (30, 153), (58, 155)], [(120, 166), (160, 165)]):
        stroke(a, p, 'c9874f')
    shade = lambda pts, k=.42: a.tint(lambda d, v: d.polygon(smooth(pts), fill=v), '7a3a34', k)
    # a cup of tea at the back, half out of the picture
    shade([(306, 116), (350, 112), (400, 118), (400, 132), (340, 130)])
    blob(a, [(302, 50), (307, 86), (322, 114), (344, 122), (400, 124), (400, 50)], '6f9a94')
    blob(a, [(302, 50), (307, 84), (322, 111), (342, 118), (356, 100), (362, 50)], 'a9d0c2'); blob(a, [(306, 54), (311, 82), (320, 100), (326, 98), (320, 78), (318, 54)], 'dcefdf')
    a.d.ellipse((300, 39, 428, 63), fill=hx('4f7c7a')); a.d.ellipse((301, 38, 427, 61), fill=hx('dcefdf')); a.d.ellipse((306, 41, 422, 59), fill=hx('6f9a94')); a.d.ellipse((309, 45, 419, 61), fill=hx('c98a3c')); a.d.arc((301, 38, 427, 61), 20, 160, fill=hx('f6fbf0'))
    a.d.ellipse((330, 47, 364, 51), fill=hx('e6b25c'))
    blob(a, [(318, 76), (334, 80), (352, 80), (367, 78), (400, 78), (400, 84), (350, 86), (332, 86), (319, 82)], '4f7c7a')
    # cookies
    shade([(20, 118), (70, 112), (150, 112), (196, 120), (184, 130), (90, 134), (30, 130)], .5)
    cookie(a, place(83, 83, 1.18, -.1))
    # its slip, sticking out of the fold and curling onto the table
    a.poly(smooth([(80, 85), (92, 84), (99, 98), (110, 113), (128, 121), (150, 121), (146, 131), (122, 131), (102, 123), (88, 105)]), 'b98d7c')
    a.poly(smooth([(80, 84), (92, 82), (99, 96), (110, 111), (128, 119), (150, 118), (146, 128), (122, 129), (102, 121), (88, 103)]), 'fff4df')
    blob(a, [(81, 84), (92, 83), (98, 95), (102, 104), (91, 106), (85, 96)], 'e3c4a6')
    for p in ([(104, 113), (114, 120), (124, 123)], [(130, 124), (134, 124)], [(138, 124), (143, 123)]):
        a.d.line(p, fill=hx('d0605a'))
    a.d.line(smooth([(79, 84), (86, 80), (93, 82)], False), fill=hx(CRUST[3]), width=2)
    shade([(208, 122), (250, 116), (300, 120), (300, 130), (244, 134), (214, 130)], .5)
    half(a, place(258, 104, .98, .16))
    for x, y, r in ((285, 128, 3), (296, 124, 2), (277, 134, 1), (212, 135, 2)):
        blob(a, [(x - r, y), (x, y - r), (x + r + 1, y - 1), (x + r, y + r), (x - 1, y + r)], CRUST[1]); a.rect(x - r, y + r, x + r, y + r, CRUST[3]); a.rect(x - 1, y - r + 1, x, y - r + 1, CRUST[0])
    return a


VELVET = ('c06fae', '94488f', '6b3076', '46205a', '2b1642')
GILT = ('fff3bd', 'f3c65f', 'c98a35', '84501f')


def drape(a, edge, side, folds, warm=None):
    """A velvet curtain drawn aside and tied. [edge] is its inner edge down
    the picture; [folds] are where each fold starts and crests, 0 outside to
    1 at the edge, so they gather where the curtain narrows."""
    line = smooth([(x, y) for x, y in edge], False)
    at = {}
    for (x0, y0), (x1, y1) in zip(line, line[1:]):
        for y in range(y0, y1 + 1):
            at[y] = x0 + (x1 - x0) * (y - y0) / max(1, y1 - y0)
    out = -14 if side < 0 else W + 14
    for y in range(0, 116):
        inner = at[y]
        for x in range(0, W):
            u = (x - out) / (inner - out)
            if not 0 <= u <= 1:
                continue
            k = max(n for n, (start, _) in enumerate(folds) if u >= start)
            start, crest = folds[k]
            end = folds[k + 1][0] if k + 1 < len(folds) else 1.02
            t = (u - crest) / (end - crest) if u > crest else (crest - u) / (crest - start) * .8
            tone = 0 if t < .16 else 1 if t < .42 else 2 if t < .7 else 3 if t < .9 else 4
            if k == 0:                                        # away from the light
                tone = min(4, tone + 1)
            if y > 96 and tone < 4:
                tone += 1
            c = VELVET[tone]
            if warm and tone < 2 and math.hypot(x - 300, (y - 64) * .9) < (44 if tone else 50):
                c = warm[tone]
            a.rect(x, y, x, y, c)


def crystal():
    """The fortune teller has stepped out onto the balcony; the ball on the
    table is still glowing. Its light is violet, the candles' is warm."""
    a = Art('1d1a45')
    # night, lighter toward the hills
    blob(a, [(-20, 40), (90, 30), (200, 44), (300, 34), (390, 46), (390, 130), (-20, 130)], '2a2560')
    blob(a, [(-20, 70), (110, 62), (220, 72), (320, 60), (390, 70), (390, 130), (-20, 130)], '40347c'); blob(a, [(-20, 92), (120, 84), (230, 92), (330, 82), (390, 90), (390, 130), (-20, 130)], '65499a')
    # the moon, with a bank of cloud across it
    a.tint(lambda d, v: d.polygon(smooth([(196, 34), (210, 8), (242, 0), (272, 14), (278, 42), (260, 64), (226, 66), (202, 54)]), fill=v), '6d5ab4', .4)
    a.d.ellipse((217, 12, 259, 54), fill=hx('f6e3b0')); a.d.ellipse((217, 12, 256, 51), fill=hx('fff6d6'))
    for pts in ([(224, 26), (230, 22), (235, 26), (231, 31), (225, 31)], [(240, 36), (246, 34), (249, 39), (244, 43), (239, 41)], [(243, 19), (247, 18), (248, 22), (244, 23)]):
        blob(a, pts, 'f1d9a4')
    for pts, c in (([(180, 56), (204, 50), (218, 44), (232, 47), (244, 42), (262, 47), (284, 45), (300, 52), (280, 57), (240, 56), (210, 60)], '4c3f8c'), ([(186, 54), (206, 49), (219, 44), (232, 47), (244, 42), (262, 47), (282, 45), (262, 50), (232, 51), (206, 53)], '7f6cbc')):
        blob(a, pts, c)
    for x, y, r in ((176, 16, 2), (292, 24, 1), (196, 78, 1), (262, 76, 1), (68, 10, 1), (180, 36, 0), (206, 8, 0), (232, 80, 0), (268, 4, 0)):
        a.rect(x - r, y, x + r, y, 'cfc4f4'); a.rect(x, y - r, x, y + r, 'cfc4f4'); a.rect(x, y, x, y, 'ffffff')
    blob(a, [(-20, 104), (60, 96), (150, 106), (206, 98), (244, 104), (300, 92), (390, 104), (390, 130), (-20, 130)], '33285f')
    # curtains, tied back
    drape(a, [(74, 0), (64, 30), (42, 62), (30, 80), (36, 96), (52, 116)], -1, ((0, .14), (.3, .42), (.56, .66), (.83, .91)))
    drape(a, [(306, 0), (318, 26), (338, 54), (346, 70), (340, 88), (326, 116)], 1, ((0, .15), (.34, .46), (.62, .74), (.87, .93)), ('f0a08c', 'b85c86'))
    for pts, tail in (([(-4, 72), (12, 79), (28, 81), (33, 78), (33, 85), (26, 88), (10, 86), (-4, 80)], 27), ([(372, 64), (358, 70), (346, 70), (342, 68), (342, 75), (348, 78), (360, 77), (372, 72)], 349)):
        blob(a, [(x, y + 1) for x, y in pts], GILT[3]); blob(a, pts, GILT[2]); a.d.line([(x, y + 2) for x, y in smooth(pts[:4], False)], fill=hx(GILT[1]), width=2)
        y = max(p[1] for p in pts) - 2
        a.poly([(tail - 2, y), (tail + 2, y), (tail + 5, y + 17), (tail - 5, y + 17)], GILT[2]); a.poly([(tail - 2, y), (tail, y), (tail - 1, y + 17), (tail - 5, y + 17)], GILT[1])
        a.rect(tail - 3, y + 3, tail + 3, y + 5, GILT[3]); a.rect(tail - 3, y + 3, tail, y + 3, GILT[0])
    # table: dark cloth, a gold circle worked into it
    a.rect(0, 114, W, H, '3a1f5c'); a.rect(0, 114, W, 115, '8a5fb0'); a.rect(0, 116, W, 117, '532d78')
    blob(a, [(-30, 122), (60, 116), (160, 116), (262, 122), (292, 142), (230, 166), (110, 178), (-30, 170)], '4c2972'); blob(a, [(24, 126), (78, 119), (158, 119), (218, 128), (216, 146), (150, 160), (66, 156), (22, 142)], '633789')
    blob(a, [(270, 124), (310, 118), (350, 122), (366, 134), (340, 144), (296, 142)], '6b3a72')
    for box, c in (((6, 112, 230, 166), 'a8763f'), ((18, 116, 218, 160), '8a5a48')):
        a.d.arc(box, 8, 172, fill=hx(c))
    for k in range(7):
        t = math.radians((16, 41, 63, 88, 112, 140, 163)[k]); x, y = 118 + 106 * math.cos(t), 139 + 24.5 * math.sin(t)
        r = 2 if k % 2 else 1
        a.poly([(x - 2 * r, y), (x, y - r), (x + 2 * r, y), (x, y + r)], 'd9a04c')
    shade = lambda pts, k=.55: a.tint(lambda d, v: d.polygon(smooth(pts), fill=v), '1c0f38', k)
    # two cards, turned over and left
    shade([(202, 132), (220, 123), (262, 127), (262, 133), (240, 138)], .5)
    a.poly([(226, 128), (246, 122), (262, 127), (243, 134)], 'c9b4d8'); a.poly([(226, 127), (246, 121), (262, 126), (243, 133)], '8c3f7c'); a.poly([(231, 127), (246, 123), (257, 126), (243, 130)], 'd9a04c'); a.poly([(233, 127), (246, 124), (255, 126), (243, 129)], '8c3f7c')
    a.poly([(200, 127), (222, 123), (234, 131), (212, 136)], 'b99c9c'); a.poly([(200, 126), (222, 122), (234, 130), (212, 135)], 'fff1d8'); a.d.line([(204, 127), (221, 124), (230, 130), (213, 133), (204, 127)], fill=hx('d9a04c'))
    blob(a, [(212, 128), (216, 126), (221, 127), (221, 130), (216, 131)], 'e88a5c'); a.rect(215, 128, 218, 129, 'ffd98a')
    # the light it gives
    for pts, k in (([(50, 62), (62, 18), (104, -4), (152, 2), (186, 36), (188, 84), (160, 116), (76, 116)], .2), ([(58, 62), (72, 22), (108, 6), (148, 12), (176, 42), (176, 80), (152, 108), (82, 108)], .24)):
        a.tint(lambda d, v, p=pts: d.polygon(smooth(p), fill=v), 'a884ee', k)
    a.tint(lambda d, v: d.polygon(smooth([(140, 134), (164, 129), (184, 133), (176, 140), (152, 141)]), fill=v), 'd88ae0', .4)      # light thrown on the cloth
    # stand: a turned gilt foot with claws holding the glass
    shade([(68, 129), (90, 121), (150, 121), (180, 127), (166, 135), (100, 138)], .6)
    blob(a, [(80, 131), (86, 124), (102, 119), (134, 119), (150, 124), (156, 131), (138, 137), (98, 137)], GILT[3]); blob(a, [(82, 129), (88, 123), (103, 118), (130, 118), (142, 124), (146, 130), (130, 134), (98, 134)], GILT[2])
    blob(a, [(85, 128), (91, 123), (104, 120), (116, 121), (108, 126), (100, 131), (91, 131)], GILT[1]); blob(a, [(90, 126), (96, 123), (105, 122), (99, 126)], GILT[0])
    a.poly([(104, 106), (132, 106), (128, 114), (134, 121), (102, 121), (108, 114)], GILT[2]); a.poly([(104, 106), (114, 106), (113, 114), (111, 121), (102, 121), (108, 114)], GILT[1]); a.rect(106, 113, 130, 115, GILT[3]); a.rect(107, 112, 118, 112, GILT[0])
    # the glass
    cx, cy, R = 118, 60, 48
    a.d.ellipse((cx - R - 1, cy - R - 1, cx + R + 1, cy + R + 1), fill=hx('241a58'))
    a.d.ellipse((cx - R, cy - R, cx + R, cy + R), fill=hx('4a3aa0'))
    def inside(b):
        el = lambda x, y, rx, ry, c: b.d.ellipse((x - rx, y - ry, x + rx, y + ry), fill=hx(c))
        el(118, 63, 45, 44, '5c4cba'); el(120, 68, 40, 37, '7862d2'); el(122, 74, 33, 28, '9a7ee4')
        # what moves in there
        blob(b, [(72, 72), (88, 58), (104, 64), (116, 52), (134, 50), (146, 60), (164, 54), (172, 72), (160, 92), (130, 104), (96, 104), (76, 90)], 'b286e6')
        blob(b, [(78, 80), (92, 68), (106, 74), (120, 62), (136, 60), (144, 70), (160, 68), (158, 84), (136, 96), (100, 98)], 'e09ae0')
        blob(b, [(90, 84), (102, 80), (114, 82), (124, 71), (136, 71), (140, 79), (150, 79), (140, 90), (114, 95), (98, 93)], 'ffc3dc'); blob(b, [(110, 87), (122, 83), (130, 78), (136, 82), (130, 88), (118, 91)], 'fff0e6')
        blob(b, [(84, 66), (96, 62), (103, 67), (94, 70)], '7862d2'); blob(b, [(146, 88), (156, 82), (160, 84), (150, 92)], '9a7ee4')
        for x, y, r in ((130, 38, 4), (104, 46, 2), (148, 44, 1), (92, 54, 1), (118, 30, 0), (142, 32, 0), (110, 58, 0)):
            b.rect(x - r, y, x + r, y, 'ffe9a8'); b.rect(x, y - r, x, y + r, 'ffe9a8'); b.rect(x - r // 2, y, x + r // 2, y, 'ffffff')
        # light through the glass gathers on the far side
        b.d.arc((72, 14, 164, 106), 15, 100, fill=hx('ffd0e4'), width=2); b.d.arc((74, 16, 162, 104), 30, 80, fill=hx('fff3f0'))
        b.d.arc((72, 14, 164, 106), 292, 350, fill=hx('8c7ae0'))
        # window glare, broken by the frame
        blob(b, [(82, 58), (80, 44), (88, 30), (97, 24), (100, 28), (92, 36), (87, 47), (87, 57)], 'f3eeff'); blob(b, [(102, 21), (110, 17), (116, 17), (113, 21), (105, 25)], 'f3eeff')
        blob(b, [(83, 63), (86, 62), (88, 67), (86, 69)], 'cfc2ff')
        b.rect(155, 46, 156, 51, 'ffb878'); b.rect(155, 47, 155, 49, 'fff0c0')                # the candles, reflected
    masked(a, [(cx + R * math.cos(math.tau * n / 24), cy + R * math.sin(math.tau * n / 24)) for n in range(24)], inside)
    for pts in ([(80, 88), (86, 90), (96, 102), (108, 108), (104, 113), (90, 106)], [(156, 88), (150, 90), (140, 102), (128, 108), (132, 113), (146, 106)], [(114, 100), (122, 100), (123, 110), (113, 110)]):
        blob(a, [(x, y + 1) for x, y in pts], GILT[3]); blob(a, pts, GILT[1] if pts[0][0] < 100 else GILT[2])
    a.d.line([(83, 90), (92, 102), (101, 108)], fill=hx(GILT[0])); a.d.line([(116, 101), (116, 109)], fill=hx(GILT[1]))
    # candles run together on a dish
    for pts, k in (([(262, 78), (272, 44), (298, 30), (330, 44), (340, 76), (326, 108), (284, 110)], .16), ([(274, 76), (282, 52), (300, 42), (320, 54), (326, 76), (314, 98), (288, 98)], .22)):
        a.tint(lambda d, v, p=pts: d.polygon(smooth(p), fill=v), 'ffa860', k)
    shade([(268, 130), (290, 124), (340, 126), (352, 132), (326, 139), (284, 138)], .6)
    blob(a, [(268, 127), (276, 122), (326, 122), (336, 127), (324, 135), (280, 135)], GILT[3]); blob(a, [(268, 125), (276, 121), (326, 121), (335, 125), (322, 132), (280, 132)], GILT[2]); blob(a, [(271, 125), (280, 122), (304, 122), (300, 128), (282, 130)], GILT[1]); a.d.line([(273, 126), (281, 130), (292, 131)], fill=hx(GILT[0]))
    def candle(x, w, top, base, flame):
        r = w // 2
        a.poly([(x - r, top), (x + r, top), (x + r, base), (x + r - 2, base + 2), (x - r + 2, base + 2), (x - r, base)], 'd98f8c'); a.rect(x - r, top, x + r - w // 3, base + 1, 'f6cdb0'); a.rect(x - r + 1, top, x - r + w // 3, base + 1, 'ffeed6')
        a.rect(x - r, top, x + r, top + 5, 'ffe0b4')                                            # lit through at the top
        a.d.ellipse((x - r, top - 3, x + r, top + 3), fill=hx('fff7e2')); a.d.ellipse((x - r + 3, top - 1, x + r - 3, top + 2), fill=hx('ffc87a'))
        a.rect(x, top - 5, x, top, '5c2f48')
        f = lambda k: [(x + dx * k, top - 5 + dy * k * flame) for dx, dy in ((0, 0), (-4, -4), (-3.4, -10), (.6, -19), (3.4, -10), (4, -4))]
        blob(a, f(1), 'f58a3c'); blob(a, [(u, v - 1) for u, v in f(.72)], 'ffc84e'); blob(a, [(u, v - 1) for u, v in f(.42)], 'fff9dc')
    candle(313, 16, 92, 122, .9); candle(292, 20, 78, 125, 1.1)
    for pts in ([(284, 78), (289, 79), (289, 92), (287, 97), (284, 94)], [(297, 80), (301, 79), (302, 88), (299, 90)], [(306, 93), (310, 94), (310, 106), (307, 108)]):
        blob(a, pts, 'fff7e2')
    blob(a, [(280, 126), (290, 124), (302, 126), (314, 124), (321, 126), (308, 129), (290, 129)], 'f6cdb0')
    return a


LEAF = ('d3efb4', 'a5d893', '7cbf80', '57996a')


def leaflet(a, at, tone, lit=True):
    heart = [(0, 0), (-9, -11), (-21, -24), (-24, -38), (-14, -46), (-3, -42), (0, -37), (4, -42), (15, -46), (24, -37), (21, -23), (9, -11)]
    blob(a, at([(x * 1.05, y * 1.04 + 1.2) for x, y in heart]), tone[3]); blob(a, at(heart), tone[1])
    def paint(b):
        blob(b, at([(0, 4), (3, -20), (1, -38), (12, -50), (32, -44), (28, -18)]), tone[2] if not lit else tone[1])
        b.d.line([(round(x), round(y)) for x, y in smooth(at([(-22, -19), (-13, -30), (0, -24), (13, -30), (22, -19)]), False)], fill=mix(hx(tone[0]), hx(tone[1]), .45), width=2)
        blob(b, at([(-20, -34), (-13, -42), (-6, -41), (-13, -36), (-17, -29)]), tone[0])
        b.d.line(smooth(at([(0, 0), (1, -18), (0, -36)]), False), fill=hx(tone[2]))
    masked(a, at(heart), paint)


def clover(a, cx, cy, k, angles, tone=LEAF):
    for ang in angles:
        leaflet(a, place(cx, cy, k, math.radians(ang)), tone, math.cos(math.radians(ang + 45)) > -.2)
    a.rect(round(cx) - 1, round(cy) - 1, round(cx) + 1, round(cy) + 1, tone[0])


def meadow():
    """Down among the clover on a mild morning."""
    a = Art('e3f4ea')
    blob(a, [(-40, -60), (170, -70), (260, 0), (210, 78), (60, 104), (-50, 90)], 'f1f9e6'); blob(a, [(-40, -60), (100, -70), (170, -10), (130, 50), (30, 70), (-50, 50)], 'fcfbe4')
    far = ('d6eed2', 'c0e3c6', 'abd6ba', '9acbb0')
    # out of focus, far off
    for pts, c in (([(-10, 110), (30, 96), (80, 104), (140, 92), (200, 102), (260, 88), (320, 100), (380, 90), (380, 150), (-10, 150)], 'cbe8cc'),):
        blob(a, pts, c)
    stroke(a, [(206, 130), (204, 100), (212, 74)], far[2], 3); clover(a, 212, 72, .62, (-10, 108, 232), far)
    # near ground
    blob(a, [(-20, 134), (60, 126), (150, 132), (240, 124), (310, 130), (390, 122), (390, 190), (-20, 190)], '9fd394'); blob(a, [(-20, 142), (80, 134), (180, 142), (250, 136), (230, 166), (90, 176), (-20, 170)], 'b6e0a4')
    # the lucky one, and an ordinary one leaning in from the right
    for d, c, w in ((1, LEAF[3], 6), (0, LEAF[2], 5), (-1, LEAF[0], 1)):
        a.d.line(smooth([(116 + d, 138), (104 + d, 112), (96 + d, 86), (94 + d, 62)], False), fill=hx(c), width=w)
    clover(a, 94, 58, 1.16, (188, 96, 4, -84))
    deep = ('b6e0a4', '86c48a', '64a878', '47825f')
    for d, c, w in ((1, deep[3], 7), (0, deep[2], 6), (-2, deep[0], 1)):
        a.d.line(smooth([(312 + d, 140), (322 + d, 114), (338 + d, 90), (352 + d, 70)], False), fill=hx(c), width=w)
    clover(a, 350, 62, 1.3, (150, 40, -78), deep)
    # dew
    for x, y, r in ((62, 40, 4), (122, 72, 3), (326, 40, 4)):
        a.d.ellipse((x - r, y - r, x + r, y + r), fill=hx('86bfa0')); a.d.ellipse((x - r, y - r, x + r - 1, y + r - 1), fill=hx('d5f0ee')); a.rect(x - r // 2, y - r // 2, x - r // 2 + 1, y - r // 2, 'ffffff')
    # grass in front, only where it grew
    for x, y, h, b in ((14, 150, 26, -5), (22, 152, 18, 5), (30, 151, 12, 8), (196, 144, 16, 5), (189, 145, 11, -4), (270, 140, 14, 6), (108, 143, 17, -6), (114, 144, 11, -3), (121, 143, 15, 6), (306, 145, 16, -6), (316, 145, 13, 6)):
        a.poly(smooth([(x - 2, y), (x + b * .3, y - h * .6), (x + b, y - h)], False) + smooth([(x + b, y - h), (x + b * .3 + 2, y - h * .5), (x + 3, y)], False), '7cbf80'); a.d.line(smooth([(x - 1, y), (x + b * .3, y - h * .6), (x + b, y - h)], False), fill=hx('a5d893'))
    return a


CX, CY = 40, 20
WORDS = {
    'ko': ('대박', '중박', '소소', '꽝'),
    'en': ('WOW', 'NICE', 'OKAY', 'NOPE'),
    'ja': ('大吉', '中吉', '小吉', 'ハズレ'),
}
# ink, its light, the slip, the slip's shade
LOOKS = (('c9302c', 'f07a5a', 'ffe27a', 'e0a63c'), ('d2527c', 'f29ab4', 'fff1ea', 'e8c4bd'), ('3f8a6a', '8cc7a4', 'fbf6e2', 'd9cfae'), ('5d6b96', '9ca8c8', 'e9ecf4', 'b7bfd4'))


def slip(i, lang):
    """A slip of paper in both hands, its ends curling a little."""
    a = Art(KEY)
    ink, soft, paper, shade = LOOKS[i]
    word = WORDS[lang][i]
    font = ImageFont.truetype(GALMURI, 12)
    n = round(a.d.textlength(word, font=font))
    h = max(17, n // 2 + 7)
    x0, x1, y0, y1 = CX - h, CX + h, CY - 9, CY + 8
    edge = lambda y: [(x0, y - 2), (x0 + 4, y), (CX, y + 1), (x1 - 4, y), (x1, y - 2)]
    top, low = smooth(edge(y0), False), smooth(edge(y1), False)
    a.poly([(x, y + 1) for x, y in top] + [(x, y + 1) for x, y in reversed(low)], '6a3038')
    a.poly(top + low[::-1], paper)
    a.d.line(low, fill=hx(shade)); a.d.line([(x, y - 1) for x, y in low[:len(low) // 3]], fill=hx(shade))
    a.rect(x0, y0 - 1, x0 + 2, y1 - 2, soft); a.rect(x1 - 2, y0 - 1, x1, y1 - 2, soft)
    # bold, but never closing the gap to the next stroke
    m = Image.new('1', (n + 4, 16)); d = ImageDraw.Draw(m); d.fontmode = '1'; d.text((1, 1), word, font=font, fill=1)
    on = lambda x, y: x < m.width and m.getpixel((x, y))
    for y in range(m.height):
        for x in range(m.width):
            if on(x, y):
                wide = not on(x + 1, y) and not any(on(x + 2, v) for v in (max(0, y - 1), y, min(15, y + 1)))
                a.rect(CX - (n + 1) // 2 - 1 + x, CY - 7 + y, CX - (n + 1) // 2 - 1 + x + wide, CY - 7 + y, ink)
    if i == 0:                                           # it shines
        for x, y in ((x0 - 3, y0 - 3), (x1 + 4, y1)):
            a.rect(x - 2, y, x + 2, y, 'ffd34d'); a.rect(x, y - 2, x, y + 2, 'ffd34d'); a.rect(x, y, x, y, 'fffbe0')
    if i == 3:                                           # and it sweats
        x, y = x1 + 4, y0 + 6
        a.rect(x, y - 2, x, y + 2, '7fb4e6'); a.rect(x - 1, y, x + 1, y + 2, '7fb4e6'); a.rect(x - 1, y + 1, x - 1, y + 1, 'e2f3ff')
    return a


if __name__ == '__main__':
    crystal().save('widget_fortune')
    room().save('widget_fortune_cookie')                # not used in the app
    meadow().save('widget_fortune_clover')
    for lang in WORDS:
        for i in range(4):
            cut(slip(i, lang), (0, 0, 80, 42), f'widget_fortune_{lang}{i + 1}')
