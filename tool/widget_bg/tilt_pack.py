"""Pastel backgrounds that come alive when the characters are turned:
a bed from above, a weightless ship, a washing line, a water slide.

Run from the repo root: python tool/widget_bg/tilt_pack.py
"""
import math, os, random, sys
sys.path.insert(0, os.path.dirname(__file__))
from PIL import Image, ImageDraw
from situation_pack import Art, SKY, W, H, hx, mix


def smooth(pts, closed=True, n=8):
    """A soft curve through hand-placed points (Catmull-Rom)."""
    out, m = [], len(pts)
    for i in range(m if closed else m - 1):
        p = [pts[(i + k) % m] if closed else pts[min(max(i + k, 0), m - 1)] for k in (-1, 0, 1, 2)]
        for s in range(n):
            t = s / n
            out.append(tuple(.5 * (2 * p[1][c] + (p[2][c] - p[0][c]) * t
                                   + (2 * p[0][c] - 5 * p[1][c] + 4 * p[2][c] - p[3][c]) * t * t
                                   + (3 * p[1][c] - p[0][c] - 3 * p[2][c] + p[3][c]) * t ** 3) for c in (0, 1)))
    if not closed:
        out.append(pts[-1])
    return [(round(x), round(y)) for x, y in out]


def blob(a, pts, f, o=None):
    a.poly(smooth(pts), f, o)


def stroke(a, pts, f, w=1):
    a.d.line(smooth(pts, False), fill=hx(f), width=w)


def masked(a, pts, paint):
    """Paint only inside a soft shape."""
    m = Image.new('L', (W, H), 0)
    ImageDraw.Draw(m).polygon(smooth(pts), fill=255)
    b = Art('ffffff')
    b.im.paste(a.im)
    paint(b)
    a.im.paste(b.im, (0, 0), m)


# ------------------------------------------------------------------- bed
def bed():
    """Straight down on a slept-in bed; the quilt has been kicked aside."""
    a = Art('fbf3ea')
    ink = 'b59aa6'
    # creases in the sheet, pulled toward where people lie
    for p, w in (([(88, 74), (120, 88), (138, 112)], 2), ([(196, 70), (188, 96), (200, 124)], 2), ([(262, 78), (246, 92), (240, 116)], 2),
                 ([(20, 96), (54, 102), (84, 122)], 2), ([(150, 128), (176, 134), (196, 150)], 1), ([(300, 74), (322, 84), (350, 86)], 1),
                 ([(30, 128), (52, 132), (66, 146)], 1), ([(128, 72), (134, 84), (130, 96)], 1)):
        stroke(a, p, 'eee0d8', w)
        stroke(a, [(x + 1, y + w) for x, y in p], 'fffcf7')
    # headboard, only its lower rail in sight
    a.rect(0, 0, W, 9, 'e3c3a8')
    a.line((0, 3, W, 3), 'efd6bf')
    a.line((0, 10, W, 10), 'b98f78')
    a.rect(0, 11, W, 13, 'ecdcd4')
    # pillows
    p1 = [(40, 20), (70, 17), (104, 19), (134, 16), (141, 24), (137, 42), (142, 60), (132, 66), (100, 63), (66, 67), (42, 64), (35, 55), (39, 40), (33, 28)]
    blob(a, [(x + 2, y + 4) for x, y in p1], 'e8d8d0')
    blob(a, p1, 'f9cdd8', ink)
    masked(a, p1, lambda b: [stroke(b, q, c, w) for q, c, w in (
        ([(30, 58), (66, 60), (100, 57), (142, 60)], 'efb6c6', 5), ([(50, 28), (64, 32), (72, 40)], 'efb6c6', 1), ([(128, 26), (118, 32), (114, 40)], 'efb6c6', 1),
        ([(44, 23), (72, 20), (100, 22)], 'ffe4ea', 2))])
    stroke(a, [(80, 36), (88, 43), (99, 40)], 'efb6c6', 2)
    p2 = [(190, 25), (222, 17), (256, 14), (284, 9), (291, 18), (291, 36), (299, 54), (290, 62), (258, 62), (226, 69), (201, 73), (193, 64), (195, 46), (186, 34)]
    blob(a, [(x + 2, y + 4) for x, y in p2], 'e8d8d0')
    blob(a, p2, 'd3e6f6', ink)
    masked(a, p2, lambda b: [b.line((x, 0, x + 13, 84), 'b9d5ee', 3) for x in range(170, 310, 13)]
           + [stroke(b, [(190, 70), (226, 66), (258, 58), (300, 58)], 'a9c7e4', 3)])
    a.d.line(smooth(p2) + smooth(p2)[:1], fill=hx(ink))
    # quilt, pushed down to the corner: patches with one fold turned over
    q = [(150, 176), (164, 160), (190, 154), (214, 158), (238, 148), (262, 134), (284, 128), (306, 112), (330, 98), (352, 94), (372, 84), (380, 180)]
    blob(a, [(x - 3, y - 2) for x, y in q], 'e9dad2')

    def patches(b):
        cols = ('cdbcec', 'fbe3a8', 'bfe3cf', 'f9cdd8', 'cfe2f5')
        for i in range(-2, 15):
            for j in range(-3, 9):
                x, y = 140 + i * 19 + j * 7, 92 + j * 17 - i * 6
                c = cols[(i * 2 + j * 3) % 5]
                b.poly([(x, y), (x + 19, y - 6), (x + 26, y + 11), (x + 7, y + 17)], c, mix(c, 'a58fb8', .28))
    masked(a, q, patches)
    fold = [(150, 176), (164, 160), (190, 154), (214, 158), (238, 148), (262, 134), (284, 128), (306, 112), (330, 98), (352, 94), (372, 84),
            (374, 98), (352, 107), (334, 112), (312, 127), (288, 141), (266, 147), (242, 162), (214, 170), (190, 168), (172, 178)]
    blob(a, fold, 'fff1ec', ink)
    for p in ([(190, 160), (210, 163), (228, 159)], [(264, 141), (282, 134), (296, 126)], [(326, 105), (342, 101), (356, 98)]):
        stroke(a, p, 'f0d6d2')
    # a plush bunny flat on its back, one ear folded
    f, sh, pk = 'fff6ee', 'ecd9d3', 'f7bccb'
    a.el(14, 161, 52, 170, 'eadcd5')
    blob(a, [(26, 114), (21, 101), (22, 90), (28, 87), (33, 93), (35, 104), (35, 116)], f, ink)
    stroke(a, [(27, 93), (28, 101), (30, 111)], pk, 3)
    blob(a, [(41, 115), (44, 103), (51, 95), (58, 97), (64, 106), (62, 113), (56, 110), (52, 107), (49, 117)], f, ink)
    stroke(a, [(57, 101), (60, 106), (60, 110)], pk, 2)
    blob(a, [(27, 140), (41, 139), (49, 148), (50, 160), (42, 167), (26, 167), (17, 160), (19, 148)], f, ink)
    a.el(26, 148, 42, 164, 'ffe9e6')
    blob(a, [(19, 143), (24, 147), (18, 156), (11, 157), (10, 151)], f, ink)
    blob(a, [(47, 142), (57, 146), (59, 152), (53, 155), (46, 151)], f, ink)
    for x in (15, 41):
        a.el(x, 157, x + 12, 169, f, ink); a.el(x + 4, 162, x + 8, 166, pk)
        a.rect(x + 3, 160, x + 3, 160, pk); a.rect(x + 6, 159, x + 6, 159, pk); a.rect(x + 9, 160, x + 9, 160, pk)
    blob(a, [(16, 126), (21, 115), (35, 111), (49, 114), (55, 126), (50, 138), (35, 142), (21, 138)], f, ink)
    a.d.line([(21, 135), (28, 139), (42, 139), (50, 134)], fill=hx(sh))
    for x in (26, 43):
        a.rect(x, 124, x + 1, 127, '6d5763'); a.rect(x, 124, x, 124, 'fffaf4')
    a.rect(20, 129, 23, 130, 'fbc6cf'); a.rect(47, 129, 50, 130, 'fbc6cf')
    a.rect(34, 127, 36, 128, 'ee92a8')
    for x, y in ((35, 129), (34, 130), (33, 131), (32, 130), (36, 130), (37, 131), (38, 130)):
        a.rect(x, y, x, y, '8d6f7c')
    a.poly([(29, 141), (35, 144), (29, 147)], 'bfe3cf', '8fb8a4'); a.poly([(41, 141), (35, 144), (41, 147)], 'bfe3cf', '8fb8a4')
    # sleeping mask and an open book by the other pillow
    a.poly([(316, 34), (331, 29), (335, 49), (320, 54)], 'fffdf6', ink)
    a.poly([(331, 29), (347, 31), (351, 50), (335, 49)], 'fffdf6', ink)
    for k in range(4):
        a.line((319 + k, 38 + k * 4, 330 + k, 34 + k * 4), 'd9cbd0')
        if k != 2:
            a.line((335 + k, 34 + k * 4, 346 + k, 35 + k * 4), 'd9cbd0')
    a.poly([(336, 42), (345, 42), (346, 47), (337, 46)], 'bfe3cf')
    a.save('widget_bed')


# ----------------------------------------------------------------- space
def space():
    """Inside a little ship with the gravity off."""
    rnd = random.Random(8)
    ink = '8f86b8'
    a = Art('e6e0f6')
    # wall panels, uneven like a real cabin
    a.rect(0, 0, W, 17, 'd3caee'); a.line((0, 18, W, 18), 'b5a9dc')
    a.rect(0, 151, W, H, 'c9d9f0'); a.line((0, 150, W, 150), 'a3b4dc')
    for x in (62, 214, 318):
        a.line((x, 19, x, 149), 'cfc5ec'); a.line((x + 1, 19, x + 1, 149), 'f3effc')
    for x0, x1 in ((8, 44), (78, 128), (232, 300)):
        a.rr(x0, 5, x1, 12, 3, 'fff6dc', 'b5a9dc')
    for x in range(-10, W, 27):
        a.line((x, 151, x - 12, H), 'b3c5e6')
    # window
    a.el(92, 25, 206, 139, 'f6f2fd', ink)
    a.el(98, 31, 200, 133, 'c3b7e6', ink)
    m = Image.new('L', (W, H), 0); ImageDraw.Draw(m).ellipse((102, 35, 196, 129), fill=255)
    b = Art('6f6fae')
    b.grad(0, 30, W, 132, '5f619f', '9a8fcb', 9)
    for _ in range(46):
        x, y = rnd.randrange(100, 198), rnd.randrange(34, 130)
        b.rect(x, y, x, y, rnd.choice(('fff6dc', 'd9d3f5', 'ffffff')))
    for x, y in ((122, 56), (180, 62), (150, 44)):
        b.line((x - 2, y, x + 2, y), 'fff6dc'); b.line((x, y - 2, x, y + 2), 'fff6dc')
    b.el(96, 92, 176, 172, 'a9d8e4'); b.el(100, 96, 184, 180, 'bfe6e6')     # home, half in sight
    blob(b, [(112, 108), (124, 102), (136, 105), (134, 114), (143, 120), (132, 128), (117, 122)], 'bfe3b8')
    blob(b, [(152, 108), (161, 112), (167, 124), (156, 126)], 'bfe3b8')
    for x0, x1, y in ((104, 122, 118), (138, 158, 104), (146, 172, 119)):
        b.rect(x0, y, x1, y + 1, 'fbfdff')
    b.el(170, 74, 184, 88, 'fbd9c0'); b.el(173, 78, 176, 81, 'eebfa8'); b.el(178, 82, 180, 84, 'eebfa8')
    a.im.paste(b.im, (0, 0), m)
    a.d.arc((102, 35, 196, 129), 0, 360, fill=hx(ink))
    a.line((118, 52, 128, 44), 'cfc9f0', 2)
    for ang in (20, 75, 128, 190, 236, 300, 345):
        x, y = 149 + 54 * math.cos(math.radians(ang)), 82 + 54 * math.sin(math.radians(ang))
        a.rect(round(x), round(y), round(x) + 1, round(y) + 1, ink)
    # control board on the right
    a.rr(262, 34, 352, 92, 6, 'f6f2fd', ink)
    a.rr(268, 40, 308, 68, 3, 'bfe6e6', ink)
    stroke(a, [(271, 58), (277, 54), (281, 60), (286, 46), (291, 62), (296, 55), (305, 56)], '6f9fae')
    for x, y, c in ((316, 43, 'f9b8c6'), (328, 43, 'fbe3a8'), (340, 43, 'bfe3cf'), (316, 55, 'cfe2f5'), (328, 55, 'f9b8c6')):
        a.rr(x, y, x + 7, y + 6, 2, c, ink)
    a.el(337, 53, 348, 64, 'fffaf2', ink); a.line((342, 58, 345, 55), 'e58c9c')
    for x, k in ((272, 5), (283, 2), (294, 8)):
        a.line((x, 74, x, 86), 'b5a9dc', 2); a.rect(x - 2, 74 + k, x + 3, 76 + k, 'f9b8c6', ink)
    a.rr(306, 73, 345, 85, 4, 'fbe3a8', ink)
    a.line((311, 79, 326, 79), 'c9a26a'); a.line((330, 79, 338, 79), 'c9a26a')
    # a locker and a pipe on the left
    a.rr(10, 40, 50, 104, 5, 'd5ebe6', ink); a.line((14, 45, 14, 98), 'eefaf6')
    a.rr(40, 66, 44, 78, 2, 'fffaf2', ink)
    a.rect(18, 50, 33, 58, 'fffaf2', ink); a.line((21, 53, 30, 53), 'c9b8dc'); a.line((21, 55, 27, 55), 'c9b8dc')
    stroke(a, [(0, 126), (24, 126), (36, 132), (38, 150)], ink, 7)
    stroke(a, [(0, 126), (24, 126), (36, 132), (38, 150)], 'fbd9c0', 5)
    # things that drifted off
    a.poly([(236, 108), (250, 103), (256, 118), (242, 124)], 'f9cdd8', ink)                 # mug, tipped
    a.d.arc((227, 110, 241, 123), 90, 290, fill=hx(ink), width=2)
    a.poly([(238, 108), (249, 104), (251, 107), (240, 111)], 'a9786c', ink)
    for x, y, r in ((233, 97, 3), (242, 91, 2), (228, 88, 1), (250, 95, 1)):
        a.el(x - r, y - r, x + r, y + r, 'b98a7a', '96695f')
    blob(a, [(64, 30), (67, 36), (73, 40), (80, 39), (87, 34), (89, 36), (84, 43), (76, 47), (68, 45), (62, 38), (61, 31)], 'fbe3a8', 'c9a26a')  # banana
    stroke(a, [(64, 35), (70, 42), (78, 43), (85, 38)], 'fff3cf')
    a.rect(61, 28, 63, 31, 'b98a5e'); a.rect(88, 34, 89, 35, 'b98a5e')
    blob(a, [(222, 132), (231, 128), (238, 133), (235, 141), (225, 142)], 'f6b9a6', 'c98876')  # peach
    a.poly([(231, 129), (236, 124), (238, 128)], 'bfe3b8', '86b08a')
    a.poly([(68, 124), (84, 119), (89, 134), (73, 139)], 'fffaf2', ink)                       # a page
    for k in range(3):
        a.line((72 + k, 126 + k * 4, 82 + k, 123 + k * 4), 'c9b8dc')
    a.poly([(308, 118), (326, 112), (330, 116), (311, 123)], 'cfe2f5', ink); a.poly([(326, 112), (334, 111), (330, 116)], 'fffaf2', ink)  # pencil
    for x, y in ((340, 134), (286, 104), (54, 27), (204, 30)):
        a.rect(x, y, x + 2, y + 2, 'fbe3a8', 'c9a26a')
    a.save('widget_space')


# ----------------------------------------------------------- washing line
def rope_y(x):
    """The washing line, on the drawing grid."""
    return round(23 + 13 * (1 - ((x - 190) / 200) ** 2) + (x - 190) * .008)


def peg(a, x, y, lean=0, tone=('e3bd94', 'bd8f6c', '8d6a55')):
    """One peg gripping the line at (x, y); wood unless told otherwise."""
    for k in range(-4, 5):
        dx = lean if k < -1 else 0
        a.rect(x + dx, y + k, x + dx, y + k, tone[0])
        a.rect(x + 1 + dx, y + k, x + 1 + dx, y + k, tone[1])
    a.rect(x, y, x + 1, y, tone[2])


def meadow():
    a = Art(SKY[2])
    a.rect(0, 0, W, 22, SKY[0]); a.rect(0, 23, W, 70, SKY[1])
    for x0, x1, y, c in ((0, 38, 24, 0), (61, 84, 23, 0), (120, 171, 25, 0), (205, 222, 23, 0), (262, 318, 24, 0), (96, 131, 20, 1), (228, 270, 19, 1), (330, 367, 21, 1),
                         (104, 140, 72, 1), (166, 181, 71, 1), (240, 301, 73, 1), (118, 153, 67, 2), (200, 236, 68, 2), (310, 367, 66, 2), (133, 158, 50, 2), (238, 276, 55, 2)):
        a.rect(x0, y, x1, y + 1, SKY[c])
    # one long cloud coming apart downwind
    lit, dim = 'fffdf8', 'dfe8f5'
    a.poly([(110, 124), (118, 118), (127, 118), (131, 110), (140, 108), (145, 100), (155, 96), (165, 98), (170, 90), (180, 85),
            (192, 87), (197, 93), (208, 92), (216, 98), (218, 104), (231, 104), (239, 111), (256, 113), (264, 118), (292, 121),
            (266, 125), (246, 126), (214, 129), (178, 128), (150, 129), (128, 126)], lit)
    a.poly([(132, 126), (142, 120), (157, 122), (166, 116), (181, 119), (194, 113), (206, 119), (223, 117), (237, 121), (258, 121),
            (246, 126), (214, 129), (178, 128), (150, 129)], dim)
    a.d.line([(166, 103), (172, 107), (181, 108), (189, 105)], fill=hx(dim), width=2)
    a.d.line([(212, 107), (219, 109), (227, 108)], fill=hx(dim), width=2)
    # hedge: two big uneven masses
    far, near, grass, dark, tip = 'c9ead2', 'a6d8c0', 'b9e4b0', '9dd3a0', 'd9f2cf'
    a.poly([(0, 139), (9, 134), (22, 133), (31, 137), (44, 135), (56, 139), (73, 140), (84, 136), (98, 135), (108, 139), (127, 141), (146, 138),
            (158, 140), (176, 137), (190, 134), (207, 136), (217, 140), (236, 141), (249, 137), (261, 138), (274, 142), (292, 140), (304, 134),
            (320, 131), (337, 133), (348, 137), (367, 135), (367, 160), (0, 160)], far)
    a.poly([(0, 146), (14, 143), (27, 146), (45, 144), (58, 148), (80, 147), (97, 143), (113, 145), (126, 149), (150, 147), (171, 149), (188, 145),
            (204, 144), (221, 148), (244, 149), (262, 146), (281, 149), (301, 146), (313, 141), (331, 141), (345, 145), (367, 143), (367, 160), (0, 160)], near)
    # grass
    for x in range(W):
        y = 151 + round(2 * math.sin(x / 47 + 1) + 1.2 * math.sin(x / 19)) - (1 if x % 11 < 2 else 0) - (2 if x % 29 == 4 else 0)
        a.line((x, y, x, H), grass)
    a.poly([(0, 157), (24, 155), (50, 157), (72, 160), (88, 163), (99, 167), (80, 169), (72, 172), (0, 172)], dark)   # the sheet's shadow
    for x, y, c in ((148, 160, dark), (171, 167, tip), (196, 158, tip), (214, 168, dark), (243, 162, dark), (259, 157, tip), (281, 168, tip), (302, 160, dark),
                    (324, 166, dark), (347, 158, tip), (358, 168, dark), (20, 163, grass), (54, 167, grass), (92, 158, tip)):
        a.rect(x, y - 2, x, y, c); a.rect(x + 2, y - 4, x + 2, y, c); a.rect(x + 4, y - 3, x + 4, y, c); a.rect(x + 5, y - 4, x + 5, y - 4, c)
    return a


def rooftop():
    """A flat roof at sundown: low town behind the wall, green roof paint."""
    sky = ('dcd2f1', 'ead3ea', 'f6d6e0', 'fcdfd6', 'feead6')
    a = Art(sky[0])
    edge = (0, 26, 56, 86, 110)
    for k, y in enumerate(edge):
        a.rect(0, y, W, H, sky[k])
    for x0, x1, y, k in ((22, 61, 27, 0), (118, 180, 28, 0), (251, 290, 27, 0), (75, 102, 23, 1), (196, 243, 24, 1), (318, 367, 23, 1),
                         (88, 132, 57, 1), (215, 262, 58, 1), (140, 201, 53, 2), (290, 329, 52, 2), (104, 121, 88, 2), (178, 246, 87, 2), (300, 367, 88, 2),
                         (126, 170, 83, 3), (262, 288, 82, 3), (94, 150, 112, 3), (228, 296, 111, 3), (170, 204, 107, 4), (310, 345, 106, 4)):
        a.rect(x0, y, x1, y + 1, sky[k])
    # evening clouds: long, thin, lit from below
    a.poly([(121, 71), (138, 68), (156, 69), (171, 65), (193, 66), (208, 69), (237, 69), (262, 72), (229, 74), (196, 73), (170, 75), (146, 73)], 'f1c6d6')
    a.poly([(140, 73), (158, 71), (178, 72), (205, 71), (231, 73), (196, 75), (170, 77)], 'fff0e4')
    a.poly([(256, 95), (272, 92), (291, 93), (306, 90), (333, 92), (352, 95), (318, 98), (284, 97)], 'f1c6d6')
    a.poly([(274, 97), (292, 95), (320, 96), (308, 99), (290, 99)], 'fff0e4')
    # hill and far town, one tone each
    a.poly([(0, 126), (26, 121), (49, 123), (81, 117), (112, 120), (139, 125), (171, 128), (206, 126), (238, 129), (274, 124), (303, 119), (331, 121), (367, 116), (367, 150), (0, 150)], 'ecc9d8')
    far = 'dfb4c9'
    for x0, x1, y in ((58, 71, 131), (71, 80, 127), (92, 107, 133), (115, 124, 130), (124, 141, 134), (168, 177, 132), (188, 205, 134), (228, 241, 131), (241, 249, 135), (264, 279, 132), (300, 309, 129)):
        a.rect(x0, y, x1, 150, far)
    a.poly([(145, 136), (155, 129), (165, 136)], far); a.rect(147, 136, 163, 150, far)
    a.poly([(207, 137), (217, 131), (227, 137)], far); a.rect(209, 137, 225, 150, far)
    # nearer roofs, a tank on one of them, a few windows already on
    near, lid = 'c79bb8', 'd9b1c8'
    for x0, x1, y in ((74, 101, 138), (152, 186, 140), (250, 287, 138), (316, 352, 134)):
        a.rect(x0, y, x1, 150, near); a.rect(x0 - 1, y - 1, x1 + 1, y, lid)
    a.rect(258, 131, 268, 136, 'f3cf9a'); a.rect(266, 131, 268, 136, 'dcae83'); a.rect(260, 129, 266, 130, 'f9dfb4')
    a.rect(259, 137, 260, 137, near); a.rect(266, 137, 267, 137, near)
    a.line((335, 121, 335, 133), near); a.line((331, 123, 340, 123), near); a.line((332, 126, 338, 126), near)
    for x, y in ((80, 142), (90, 142), (161, 144), (276, 142), (323, 139), (340, 139), (331, 144), (120, 138), (196, 139)):
        a.rect(x, y, x + 2, y + 2, 'ffe9b0')
    # the wall round this roof
    a.rect(0, 146, W, 155, 'ecc7b6'); a.rect(0, 144, W, 146, 'fbe3d0'); a.rect(0, 147, W, 147, 'd9ab9f')
    for x, y, w in ((41, 151, 9), (109, 150, 13), (164, 152, 7), (238, 151, 11), (291, 149, 6), (308, 152, 14)):
        a.rect(x, y, x + w, y, 'e0b7a8')
    # floor: green waterproof paint, worn in places
    a.rect(0, 156, W, H, 'b3d6bd'); a.rect(0, 156, W, 157, '93bca6')
    for x0, x1, y in ((118, 149, 162), (152, 163, 164), (213, 251, 168), (268, 280, 161), (301, 338, 166), (172, 190, 169)):
        a.rect(x0, y, x1, y + 1, 'c6e3c9')
    a.poly([(0, 158), (34, 158), (58, 161), (77, 165), (90, 169), (70, 172), (0, 172)], '98c0aa')
    # one pot somebody waters
    a.poly([(345, 152), (359, 152), (357, 163), (347, 163)], 'dd9280'); a.rect(344, 150, 360, 153, 'eba994'); a.poly([(354, 154), (359, 154), (357, 163), (353, 163)], 'c47a6f')
    for p, c in (([(351, 150), (343, 143), (341, 136), (348, 141)], '7fb598'), ([(353, 150), (352, 139), (356, 131), (358, 140)], '94c8a5'), ([(354, 150), (360, 143), (367, 141), (362, 148)], '7fb598'), ([(350, 150), (346, 147), (339, 147), (345, 151)], '94c8a5')):
        a.poly(p, c)
    a.rect(339, 163, 361, 164, '98c0aa')
    return a


def rooftop_day():
    """The same kind of roof at noon: open sky, bare concrete."""
    sky = ('bfe0f7', 'cfe8fa', 'e0f1fb', 'eef7fb')
    a = Art(sky[0])
    for k, y in enumerate((0, 30, 72, 104)):
        a.rect(0, y, W, H, sky[k])
    for x0, x1, y, k in ((30, 66, 31, 0), (128, 190, 32, 0), (260, 300, 31, 0), (90, 121, 27, 1), (212, 251, 28, 1), (330, 367, 27, 1),
                         (100, 141, 73, 1), (252, 306, 74, 1), (150, 214, 69, 2), (316, 360, 70, 2), (112, 160, 105, 2), (214, 262, 101, 3)):
        a.rect(x0, y, x1, y + 1, sky[k])
    # a small high cloud, torn at both ends
    a.poly([(214, 88), (224, 85), (231, 86), (236, 80), (244, 77), (252, 79), (257, 83), (266, 82), (273, 86), (285, 87), (299, 90), (278, 92), (262, 91), (246, 94), (230, 92)], 'fffef9')
    a.poly([(230, 91), (242, 88), (254, 89), (266, 87), (279, 90), (262, 91), (246, 94)], 'dbe8f6')
    a.poly([(100, 100), (112, 97), (121, 98), (133, 95), (146, 99), (163, 101), (140, 103), (117, 103)], 'fffef9')
    # wall and floor: warm cream, swept clean
    a.rect(0, 146, W, 155, 'f1d9c2'); a.rect(0, 144, W, 146, 'fffaf0'); a.rect(0, 147, W, 147, 'dfc0a8')
    a.rect(0, 156, W, H, 'fbf0df'); a.rect(0, 156, W, 157, 'ead4bf')
    a.poly([(0, 160), (22, 160), (39, 162), (52, 165), (59, 168), (44, 171), (30, 172), (0, 172)], 'efdfcf')   # the sheet's shade
    for x0, x1, y in ((350, 362, 161), (348, 365, 162), (347, 366, 163), (347, 364, 164), (349, 360, 165)):  # shade, touching the pot
        a.rect(x0, y, x1, y, 'ecd8c5')
    a.poly([(345, 152), (359, 152), (357, 163), (347, 163)], 'e59c86'); a.rect(344, 150, 360, 153, 'f2b49d'); a.poly([(354, 154), (359, 154), (357, 163), (353, 163)], 'cb8172')
    for p, c in (([(351, 150), (343, 143), (341, 136), (348, 141)], '86c09a'), ([(353, 150), (352, 139), (356, 131), (358, 140)], 'a0d3a8'), ([(354, 150), (360, 143), (367, 141), (362, 148)], '86c09a'), ([(350, 150), (346, 147), (339, 147), (345, 151)], 'a0d3a8')):
        a.poly(p, c)
    return a


# a person's two pegs; lib/data/together_pegs.dart picks the color
PEGS = {'pink': ('f79db3', 'd9738f', 'a94f6b'), 'mint': ('8fd0b4', '62ab8e', '417f68'),
        'yellow': ('f7cf73', 'd9a746', 'a47a2b'), 'blue': ('93b8ec', '6a90cd', '486a9f')}


def pegs():
    """13x9 cells: a peg at each end, the line through the middle row."""
    for name, (light, dark, grip) in PEGS.items():
        im = Image.new('RGBA', (13, 9), (0, 0, 0, 0))
        for x in (0, 11):
            for y in range(9):
                im.putpixel((x, y), hx(grip if y == 4 else light) + (255,))
                im.putpixel((x + 1, y), hx(grip if y == 4 else dark) + (255,))
        im.resize((78, 54), 0).save(os.path.join(os.path.dirname(__file__), 'out', f'widget_peg_{name}.png'))


def clothesline(place='meadow'):
    """A close look at one line on a windy day. No outlines, few tones, big
    shapes; light from the upper left. The middle is for whoever hangs there:
    their pegs are the app's to draw."""
    roof = place == 'sunset'
    a = {'meadow': meadow, 'sunset': rooftop, 'day': rooftop_day}[place]()
    white, fold, deep, back = ('fff6ee', 'eedbe4', 'd8c0da', 'cdb3d2') if roof else ('fffdf8', 'e1e5f2', 'c9d2e8', 'c5cfe6')
    # sheet, mostly out of frame on the left
    r = rope_y
    a.poly([(38, r(38)), (57, r(57)), (60, 52), (67, 78), (58, 83), (48, 78)], back)            # its back half
    a.poly([(-4, r(0)), (24, r(24)), (50, r(50)), (52, 54), (56, 82), (64, 106), (54, 112), (40, 108), (27, 112), (13, 119), (-4, 116)], white)
    a.poly([(3, r(3)), (10, r(10)), (13, 54), (19, 92), (22, 114), (13, 119), (8, 90), (4, 56)], fold)
    a.poly([(26, r(26)), (33, r(33)), (34, 54), (37, 86), (40, 108), (28, 111), (27, 84), (25, 56)], fold)
    a.poly([(44, r(44)), (50, r(50)), (52, 54), (56, 82), (64, 106), (54, 112), (48, 84), (45, 58)], fold)
    a.poly([(6, 50), (10, 66), (14, 96), (17, 117), (13, 119), (9, 92)], deep)
    a.poly([(28, 60), (31, 74), (34, 100), (35, 109), (28, 111), (28, 86)], deep)
    a.poly([(48, 56), (52, 80), (60, 109), (54, 112), (49, 86)], deep)
    a.poly([(12, r(12) + 1), (18, r(18) + 5), (25, r(25) + 1), (19, r(19) + 9)], fold)              # slack between two pegs
    a.d.line([(-4, 104), (12, 106), (26, 100), (40, 96), (51, 101), (60, 99)], fill=hx('f3b3c0'), width=4)

    # one sock, its partner lost; P/p pink, w/s white, lowercase in shade
    SOCK = ('pPPPPPPPP........', 'pPPPPPPPP........', 'pPPPPPPPP........', 'pPPPPPPPP........', 'sswwwwwww........', 'sswwwwwww........',
            'ppPPPPPPP........', 'ppPPPPPPP........', 'sswwwwwww........', 'sswwwwwww........', 'ppPPPPPPP........', 'ppPPPPPPP........',
            'sswwwwwww........', 'sswwwwwww........', 'sswwwwwwww.......', 'ppswwwwwwwww.....', 'pppswwwwwwwwPPP..', 'ppppwwwwwwwwPPPP.',
            'ppppswwwwwwwPPPPP', '.pppsswwwwwwPPPPP', '..ppssssswwwPPPPp', '....ssssssssppppp', '......sssssspppp.')
    INK = {'P': 'f6a9ba', 'p': 'dc8ba0', 'w': white, 's': fold}

    def sock(x, lean):
        for k, row in enumerate(SOCK):
            dx = round(lean * (k / len(SOCK)) ** 1.4)
            for u, c in enumerate(row):
                if c != '.':
                    X = x + u + dx
                    a.rect(X, r(x + 4) + 1 + k, X, r(x + 4) + 1 + k, INK[c])
    sock(76, 3)
    # towel at the other end
    a.poly([(321, r(321)), (341, r(341)), (360, r(360)), (362, 47), (369, 66), (358, 70), (348, 66), (338, 73), (329, 75), (324, 53)], 'f9d2bd')
    a.poly([(336, r(336)), (343, r(343)), (346, 48), (353, 67), (348, 66), (340, 72), (337, 50)], 'ebb29f')
    a.poly([(355, r(355)), (360, r(360)), (362, 47), (369, 66), (362, 69), (357, 48)], 'ebb29f')
    a.d.line([(328, 65), (338, 63), (348, 57), (358, 61), (367, 57)], fill=hx('fff6ea'), width=3)
    # the line, and the laundry's own pegs
    for x in range(W):
        a.rect(x, r(x), x, r(x), '9c9196')
    for x, lean in ((1, 0), (25, 1), (47, 0), (56, 1), (80, 1), (323, 0), (357, 1)):
        peg(a, x, r(x), lean)
    a.save({'meadow': 'widget_clothesline', 'sunset': 'widget_clothesline_roof', 'day': 'widget_clothesline_day'}[place])


# ------------------------------------------------------------ water slide
def slide():
    """An open chute across the whole card, into the pool."""
    rnd = random.Random(31)
    ink = '7f9cc0'
    a = Art('cdeaf7')
    a.rect(0, 0, W, 26, 'bfe2f5')
    for _ in range(24):
        x = rnd.randrange(-10, W); a.line((x, 26 + rnd.randrange(-3, 4), x + rnd.randrange(8, 30), 26 + rnd.randrange(-3, 4)), 'cdeaf7')
    blob(a, [(196, 40), (212, 34), (222, 25), (236, 22), (250, 28), (264, 27), (276, 36), (300, 40), (270, 44), (222, 45)], 'fbfdff')
    blob(a, [(222, 41), (240, 37), (258, 38), (274, 40), (250, 43)], 'e3f0fa')
    # palms and the park fence far off
    blob(a, [(150, 96), (190, 88), (240, 92), (290, 84), (340, 88), (390, 82), (390, 130), (150, 130)], 'c3e8d2')
    for x, y, s in ((312, 50, 1), (346, 62, .8)):
        a.d.line(smooth([(x, y), (x + 3, y + 16), (x + 1, 96)], False), fill=hx('d9b79c'), width=4)
        for dx, dy in ((-20, 6), (-15, -8), (2, -14), (17, -8), (21, 5), (-8, 13)):
            blob(a, [(x, y), (x + dx * s * .5 - dy * .15, y + dy * s * .5 - 5), (x + dx * s, y + dy * s), (x + dx * s * .5, y + dy * s * .5 + 2)], '9fd3b0', '78b08e')
    # pool
    a.rect(0, 112, W, H, 'a8e0ea')
    a.rect(0, 108, W, 112, 'fffaf2', ink)
    for _ in range(64):
        x, y = rnd.randrange(W), rnd.randrange(117, 170)
        a.line((x, y, x + rnd.randrange(4, 14), y), rnd.choice(('c6eef2', '94d2e2', 'e2f8f8')))
    # legs, then the chute: far lip, water, near side
    for x, y in ((46, 60), (128, 92), (196, 118)):
        a.rect(x, y, x + 6, 166, 'f3d9e2', ink); a.line((x + 1, y, x + 1, 165), 'fff1f5')
    for x0, y0, x1, y1 in ((52, 100, 128, 150), (52, 150, 128, 116)):
        a.line((x0, y0, x1, y1), ink, 3); a.line((x0, y0, x1, y1), 'f3d9e2')
    far = smooth([(-10, 8), (40, 18), (92, 38), (146, 64), (196, 92), (236, 112), (268, 120)], False)
    near = smooth([(-10, 56), (34, 66), (82, 86), (130, 110), (176, 134), (214, 150), (252, 153)], False)
    side = smooth([(-10, 72), (32, 81), (78, 101), (124, 124), (170, 147), (208, 162), (252, 164)], False)
    a.d.polygon(far + near[::-1], fill=hx('c4ecf4'))
    for k, c, w in ((.14, 'e6f9fb', 3), (.3, 'a6dcec', 2), (.42, 'f4fdfd', 2), (.58, 'a6dcec', 2), (.68, 'e6f9fb', 4), (.86, '9bd3e6', 2)):
        ln = [(round(p[0] * (1 - k) + q[0] * k), round(p[1] * (1 - k) + q[1] * k + 1.5 * math.sin(i * .7 + k * 9))) for i, (p, q) in enumerate(zip(far, near))]
        i = 0
        while i < len(ln) - 2:                         # streams break up as they run
            n = rnd.randrange(5, 14)
            a.d.line(ln[i:i + n], fill=hx(c), width=w)
            i += n + rnd.randrange(1, 4)
    a.d.polygon(near + side[::-1], fill=hx('f7b9c9'), outline=hx('c98a9e'))
    a.d.line([(x, y + 3) for x, y in near], fill=hx('ffdbe4'), width=3)
    a.d.line([(x, y - 3) for x, y in side], fill=hx('e79fb3'), width=2)
    a.d.line(near, fill=hx('c98a9e'))
    a.d.line([(x, y - 4) for x, y in far], fill=hx('c98a9e'), width=1)
    a.d.line([(x, y - 2) for x, y in far], fill=hx('f7b9c9'), width=3)
    a.d.line(far, fill=hx('c98a9e'))
    # splash where it lands: foam in heaps, drops thrown forward
    foam = ((240, 146, 11), (249, 134, 10), (258, 124, 9), (268, 119, 7), (262, 136, 13), (276, 132, 10), (287, 138, 9), (274, 149, 11),
            (255, 154, 9), (292, 149, 7), (301, 151, 4), (283, 124, 5), (246, 122, 4))
    for x, y, q in foam:
        a.el(x - q - 1, y - q - 1, x + q + 1, y + q + 1, '9bd3e6')
    for x, y, q in foam:
        a.el(x - q, y - q, x + q, y + q, 'eaf8fa')
    for x, y, q in foam[:-3]:
        a.el(x - q + 1, y - q, x + q - 4, y + q - 5, 'ffffff')
    for x, y in ((248, 143), (263, 131), (279, 141), (268, 151), (286, 146)):
        a.d.arc((x - 5, y - 4, x + 5, y + 4), 20, 150, fill=hx('bfe6f0'))
    for x0, x1, y in ((226, 248, 164), (258, 282, 166), (288, 310, 162), (306, 316, 157)):
        a.line((x0, y, x1, y), 'f4fdfd')
    for x, y in ((268, 104), (281, 109), (294, 118), (303, 131), (253, 107), (311, 124), (289, 101)):
        a.poly([(x, y), (x + 2, y + 3), (x + 1, y + 5), (x - 1, y + 5), (x - 2, y + 3)], 'fbffff', '8ccbdc')
    # ring and ball
    a.el(318, 136, 356, 158, 'fbe3a8', 'c9a26a')
    for x0, y0, x1, y1 in ((322, 139, 329, 144), (344, 139, 351, 145), (330, 153, 340, 157)):
        a.rect(x0, y0, x1, y1, 'fffaf2')
    a.d.arc((318, 136, 356, 158), 0, 360, fill=hx('c9a26a'))
    a.el(328, 141, 346, 150, 'a8e0ea', 'c9a26a')
    a.line((322, 160, 352, 160), '8ccbdc', 2)
    a.el(12, 138, 32, 158, 'fffaf2', ink)
    a.d.pieslice((12, 138, 32, 158), 200, 260, fill=hx('f9b8c6')); a.d.pieslice((12, 138, 32, 158), 320, 20, fill=hx('fbe3a8')); a.d.pieslice((12, 138, 32, 158), 80, 140, fill=hx('bfe3cf'))
    a.d.arc((12, 138, 32, 158), 0, 360, fill=hx(ink)); a.line((14, 160, 31, 160), '8ccbdc', 2)
    a.save('widget_slide')


if __name__ == '__main__':
    for f in (bed, space, clothesline, slide):
        f()
    clothesline('sunset')
    clothesline('day')
    pegs()
