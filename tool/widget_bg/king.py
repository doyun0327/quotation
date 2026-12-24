"""The throne room. One person a day is king and sits on the throne, crowned;
the others stand before it. The banner is left free for the king's name.

Run from the repo root: python tool/widget_bg/king.py
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(__file__))
from PIL import Image, ImageFont
from situation_pack import Art, W, H, GALMURI, hx
from tilt_pack import smooth, blob, masked, stroke
from lunch import KEY, cut
from duty import outlined, CX

# light, body, shade, deep
GOLD = ('fff0ae', 'f0bd52', 'c58530', '7d4a22')
RED = ('ea6a62', 'c93f49', '9c2b40', '661d35')
BLUE = ('5f83c4', '40619f', '2f4a82', '223560')
STONE = ('fff6e2', 'f0dfc0', 'd8c09c', 'a98d70')
TITLE = {'ko': '오늘의 왕', 'en': "TODAY'S KING", 'ja': '今日の王様'}


THRONE = 294                    # the middle of the seat; the king's feet at FEET
FEET = 129


def column(a, x0, x1):
    """Marble, gilded at the foot."""
    w = x1 - x0
    a.rect(x0, 0, x1, 116, 'e8d9cf'); a.rect(x0, 0, x0 + w // 5, 116, 'fff8ec'); a.rect(x1 - w // 3, 0, x1, 116, 'c4aca8'); a.rect(x1 - w // 8, 0, x1, 116, '95797f')
    for k in (.36, .56):
        a.rect(x0 + round(w * k), 0, x0 + round(w * k), 101, 'c4aca8'); a.rect(x0 + round(w * k) + 1, 0, x0 + round(w * k) + 1, 101, 'fff8ec')
    a.rect(x0 - 3, 102, x1 + 3, 108, GOLD[1]); a.rect(x0 - 3, 102, x1 + 3, 103, GOLD[0]); a.rect(x0 - 3, 108, x1 + 3, 108, GOLD[3])
    a.rect(x0 - 5, 109, x1 + 5, 119, 'd9c6bd'); a.rect(x0 - 5, 109, x1 + 5, 110, 'fff8ec'); a.rect(x0 - 5, 118, x1 + 5, 119, '95797f')


def room(lang):
    a = Art('6d2036')
    tint = lambda pts, c, k: a.tint(lambda d, v: d.polygon(pts, fill=v), c, k)
    # crimson wall, lit around the throne
    blob(a, [(200, -40), (400, -40), (400, 130), (200, 130), (180, 60)], '7e283d'); blob(a, [(40, -30), (180, -30), (190, 60), (150, 120), (50, 120), (20, 40)], '76243a')
    a.rect(0, 98, W, 114, '4f1a30'); a.rect(0, 97, W, 99, GOLD[1]); a.rect(0, 97, W, 97, GOLD[0]); a.rect(0, 100, W, 100, GOLD[3]); a.rect(0, 113, W, 114, '35122a')
    # polished floor, plain: only the wall's shadow on it
    a.rect(0, 115, W, H, 'e6d5c5'); a.rect(0, 115, W, 118, 'cdb5a8'); a.rect(0, 119, W, 121, 'dac6b8')
    # drapes behind the throne
    for side in (-1, 1):
        X = lambda v: THRONE + side * v
        cloth = [(X(30), 0), (X(66), 0), (X(66), 114), (X(50), 114), (X(51), 88), (X(46), 72), (X(49), 50), (X(38), 22)]
        a.poly(cloth, RED[2])
        a.poly([(X(56), 0), (X(63), 0), (X(62), 114), (X(57), 114), (X(56), 70)], RED[1]); a.poly([(X(42), 0), (X(50), 0), (X(54), 40), (X(50), 72), (X(49), 60), (X(52), 40)], RED[1]); a.poly([(X(45), 0), (X(47), 0), (X(53), 38), (X(52), 44)], RED[0]); a.rect(min(X(59), X(60)), 0, max(X(59), X(60)), 112, RED[0])
        a.d.line([(X(52), 0), (X(56), 36), (X(54), 72), (X(55), 113)], fill=hx(RED[3])); a.d.line([(X(38), 22), (X(49), 50), (X(46), 72), (X(51), 88), (X(50), 114)], fill=hx(GOLD[1]), width=2)
        for dy, c, w in ((2, GOLD[3], 4), (0, GOLD[1], 4), (-1, GOLD[0], 1)):
            a.d.line(smooth([(X(66), 66 + dy), (X(58), 72 + dy), (X(47), 74 + dy)], False), fill=hx(c), width=w)
        t = X(49); a.rect(t - 2, 75, t + 2, 79, GOLD[1]); a.rect(t - 2, 75, t - 1, 79, GOLD[0]); a.poly([(t - 2, 80), (t + 2, 80), (t + 4, 91), (t - 4, 91)], GOLD[2]); a.poly([(t - 2, 80), (t, 80), (t - 1, 91), (t - 4, 91)], GOLD[1])
    column(a, -14, 17); column(a, 361, 392)
    # three steps up to the throne, the carpet running down over them
    tint([(212, 160), (W, 160), (W, 166), (206, 166)], '5b3a4a', .45)
    for k, (hw, y0, y1) in enumerate(((58, 118, 137), (68, 138, 148), (79, 149, 160))):
        L, R = THRONE - hw, THRONE + hw
        t = y0 + (12 if k == 0 else 4)
        a.poly([(L + (5 if k == 0 else 2), y0), (R - (5 if k == 0 else 2), y0), (R, t), (L, t)], 'fff6ea'); a.rect(L, t, R, y1, 'd3bcb0'); a.rect(L, t, R, t + 1, GOLD[1]); a.rect(L, y1, R, y1, '8d6f74'); a.rect(R - 12, t + 2, R, y1 - 1, 'b99f9a')
    for hw0, hw1, y0, y1, c in ((25, 28, 118, 130, RED[1]), (28, 28, 130, 137, RED[2]), (28, 30, 138, 142, RED[1]), (30, 30, 142, 148, RED[2]), (30, 32, 149, 153, RED[1]), (32, 32, 153, 160, RED[2])):
        a.poly([(THRONE - hw0 - 3, y0), (THRONE + hw0 + 3, y0), (THRONE + hw1 + 3, y1), (THRONE - hw1 - 3, y1)], GOLD[1]); a.poly([(THRONE - hw0, y0), (THRONE + hw0, y0), (THRONE + hw1, y1), (THRONE - hw1, y1)], c)
    a.poly([(258, 161), (330, 161), (338, H), (250, H)], GOLD[1]); a.poly([(261, 161), (327, 161), (334, H), (254, H)], RED[1])
    throne(a)
    # banner on its pole
    M = 126
    hem = lambda x: round(86 + 3 * math.cos((x - M) * math.pi / 23))     # four even waves, the same on both sides
    for x in range(M - 88, M + 97):                           # shadow on the wall
        a.rect(x, 16, x, hem(x - 4) + 5, '551930')
    folds = [(-88, BLUE[1]), (-85, BLUE[0]), (-81, BLUE[1]), (-77, BLUE[2]), (-72, BLUE[3]), (-68, BLUE[1]), (68, BLUE[3]), (72, BLUE[2]), (77, BLUE[1]), (81, BLUE[0]), (85, BLUE[1])]
    for x in range(M - 92, M + 93):
        y = hem(x); u = x - M
        a.rect(x, 11, x, y + 2, GOLD[3]); a.rect(x, 11, x, y, GOLD[1])
        if abs(u) <= 88:
            a.rect(x, 11, x, y - 5, [c for start, c in folds if u >= start][-1]); a.rect(x, y - 4, x, y - 4, GOLD[0])
    a.rect(M - 92, 11, M - 92, hem(M - 92) - 1, GOLD[0]); a.rect(M + 92, 11, M + 92, hem(M + 92), GOLD[2])
    a.rect(M - 98, 7, M + 98, 12, GOLD[3]); a.rect(M - 98, 7, M + 98, 11, GOLD[1]); a.rect(M - 98, 7, M + 98, 8, GOLD[0])
    for x in (M - 100, M + 100):
        a.d.ellipse((x - 5, 4, x + 5, 14), fill=hx(GOLD[3])); a.d.ellipse((x - 5, 4, x + 4, 13), fill=hx(GOLD[1])); a.rect(x - 2, 6, x, 7, GOLD[0])
    font = ImageFont.truetype(GALMURI, 12); a.d.fontmode = '1'
    word = TITLE[lang]; n = round(a.d.textlength(word, font=font)); x = M - n // 2
    a.d.text((x, 18), word, font=font, fill=hx(GOLD[0]))
    for s in (-1, 1):                                         # a little crown on either side
        m = M + s * (n // 2 + 13)
        a.poly([(m - 6, 21), (m - 3, 25), (m, 19), (m + 3, 25), (m + 6, 21), (m + 5, 29), (m - 5, 29)], GOLD[1]); a.rect(m - 5, 28, m + 5, 29, GOLD[2]); a.rect(m, 19, m, 23, GOLD[0])
    return a


# old gilding: light, body, shade, deep, line
GILT = ('ffeaa6', 'e2a94c', 'b4732f', '7a4427', '4a2424')


def throne(a):
    """Carved and gilded, blue velvet, lit from the upper left."""
    X = THRONE
    tint = lambda pts, c, k: a.tint(lambda d, v: d.polygon(smooth(pts), fill=v), c, k)
    line = lambda pts, c, w=1: a.d.line(smooth([(X + x, y) for x, y in pts], False), fill=hx(c), width=w)
    at = lambda pts: [(X + x, y) for x, y in pts]
    # its shadow on the drapes
    tint(at([(-22, 24), (8, 14), (40, 26), (47, 36), (42, 60), (39, 116), (-20, 116)]), '35122a', .5)
    # back: narrow at the seat, opening upward into two rolled ears
    back = [(-25, 118), (-27, 86), (-31, 56), (-33, 41), (-39, 37), (-41, 29), (-36, 23), (-28, 23), (-21, 26), (-13, 21), (-8, 12), (0, 8), (9, 12), (14, 21), (22, 26), (29, 23), (37, 24), (41, 30), (39, 37), (33, 41), (31, 56), (27, 86), (25, 118)]
    a.poly(smooth(at([(x * 1.035, y - (1 if y < 30 else 0)) for x, y in back])), GILT[4]); a.poly(smooth(at(back)), GILT[1])
    def carve(b):
        blob(b, at([(24, 120), (27, 86), (30, 56), (31, 42), (38, 38), (42, 30), (46, 40), (40, 70), (34, 120)]), GILT[2])
        blob(b, at([(12, 26), (22, 30), (32, 28), (37, 33), (32, 39), (22, 36), (12, 32)]), GILT[2])
        for p, w in (([(-24, 112), (-25, 86), (-29, 57), (-31, 44)], 2), ([(-38, 32), (-35, 26), (-29, 25), (-21, 28), (-13, 23), (-7, 14), (0, 10)], 2), ([(21, 28), (28, 25), (34, 26)], 1)):
            b.d.line(smooth(at(p), False), fill=hx(GILT[0]), width=w)
    masked(a, smooth(at(back)), carve)
    line([(-26, 38), (-31, 39), (-36, 35), (-35, 29), (-30, 28), (-28, 32), (-31, 34)], GILT[3]); line([(27, 38), (32, 39), (37, 35), (35, 29), (30, 28), (28, 32), (31, 34)], GILT[4])
    # a shell in the middle of the top rail
    blob(a, at([(-10, 24), (-9, 16), (-4, 11), (1, 10), (6, 12), (10, 17), (10, 24), (0, 27)]), GILT[3]); blob(a, at([(-9, 23), (-8, 16), (-3, 12), (1, 11), (5, 13), (8, 17), (8, 23), (0, 25)]), GILT[1])
    for x, y in ((-6, 15), (-2, 12), (2, 12), (6, 15)):
        a.d.line([(X, 25), (X + x, y)], fill=hx(GILT[3]))
    for x, y in ((-7, 18), (-4, 14), (0, 12)):
        a.d.line([(X - 1 + x // 3, 22), (X + x, y)], fill=hx(GILT[0]))
    # velvet, sunk into the frame
    panel = [(-20, 112), (-21, 86), (-25, 58), (-26, 42), (-19, 33), (-9, 30), (0, 29), (10, 30), (20, 33), (26, 42), (25, 58), (21, 86), (20, 112)]
    a.poly(smooth(at([(x * 1.06, y - 1) for x, y in panel])), GILT[4]); a.poly(smooth(at(panel)), BLUE[1])
    def velvet(b):
        blob(b, at([(-30, 26), (28, 26), (27, 36), (8, 36), (-10, 38), (-19, 46), (-20, 62), (-16, 90), (-16, 116), (-30, 116)]), BLUE[3])      # shadow of the frame
        blob(b, at([(-24, 32), (24, 32), (22, 38), (4, 39), (-9, 42), (-16, 50), (-16, 66), (-12, 92), (-12, 116), (-22, 116)]), BLUE[2])
        blob(b, at([(2, 47), (14, 42), (22, 46), (21, 60), (17, 80), (13, 92), (10, 80), (9, 62)]), '4b6fb0'); blob(b, at([(12, 46), (18, 44), (21, 49), (19, 62), (16, 74), (15, 60)]), BLUE[0])                                       # nap catching light
    masked(a, smooth(at(panel)), velvet)
    # seat rail and legs, then the cushion bulging over it
    a.poly(smooth(at([(-31, 114), (31, 114), (32, 121), (20, 122), (9, 127), (0, 125), (-9, 127), (-20, 122), (-32, 121)])), GILT[4]); a.poly(smooth(at([(-30, 114), (30, 114), (30, 119), (19, 120), (9, 125), (0, 123), (-9, 125), (-19, 120), (-30, 119)])), GILT[2])
    line([(-29, 118), (-19, 119), (-9, 123), (0, 121)], GILT[1], 2)
    pad = [(-28, 108), (-24, 103), (-10, 101), (8, 101), (24, 103), (29, 108), (29, 114), (22, 118), (6, 119), (-10, 119), (-24, 118), (-29, 114)]
    a.poly(smooth(at([(x * 1.03, y + 1) for x, y in pad])), BLUE[3]); a.poly(smooth(at(pad)), BLUE[1])
    masked(a, smooth(at(pad)), lambda b: (blob(b, at([(-26, 105), (-10, 102), (10, 102), (22, 105), (6, 108), (-12, 109)]), BLUE[0]), blob(b, at([(-30, 114), (-8, 116), (14, 115), (32, 108), (34, 122), (-30, 122)]), BLUE[2])))
    line([(-28, 112), (-14, 114), (6, 114), (28, 111)], GILT[1])
    # arms: rolled ends over a turned-in post
    for s in (-1, 1):
        q = lambda pts, s=s: [(X + s * x, y) for x, y in pts]
        post = [(27, 98), (37, 98), (36, 106), (32, 113), (33, 121), (38, 127), (38, 132), (28, 132), (28, 126), (27, 116), (30, 108)]
        a.poly(smooth(q([(x + (1 if x > 32 else -1), y + 1) for x, y in post])), GILT[4]); a.poly(smooth(q(post)), GILT[1] if s < 0 else GILT[2])
        a.d.line(smooth([(X + s * 32 - 3, 100), (X + s * 31 - 2, 110), (X + s * 30 - 2, 119), (X + s * 33 - 3, 130)], False), fill=hx(GILT[0] if s < 0 else GILT[1]), width=2)
        roll = [(24, 90), (28, 85), (35, 84), (41, 88), (42, 95), (37, 100), (29, 100), (24, 96)]
        a.poly(smooth([(X + s * x + (1 if x > 32 else -1) * s, y + (1 if y > 92 else -1)) for x, y in roll]), GILT[4]); a.poly(smooth(q(roll)), GILT[1])
        c = X + s * 33
        a.d.line(smooth([(c + 7, 90), (c + 7, 95), (c + 3, 99), (c - 4, 98)], False), fill=hx(GILT[2]), width=2); a.d.line(smooth([(c - 8, 92), (c - 5, 87), (c + 1, 86)], False), fill=hx(GILT[0]), width=2)
        a.d.line(smooth([(c + s * -5, 96), (c + s * 2, 97), (c + s * 5, 92), (c + s * 1, 89), (c - s * 3, 91), (c - s * 1, 94)], False), fill=hx(GILT[3]))


def crown():
    """Small, between the ears; it stands on y 60, middle x 40."""
    a = Art(KEY)
    rows = ('........l........',
            '.......lgg.......',
            'l.......g.......g',
            'g...l..lgg..g...g',
            'gg..g..lgg..g..gd',
            'lgg.gg.lgg.gg.ggd',
            'lgggggglggggggggd',
            '.lgggggrrgggggdd.',
            '.lgbbggrRggbbgdd.',
            '.lggggggggggggdd.',
            '..ddddddddddddd..')
    tones = {'l': GOLD[0], 'g': GOLD[1], 'd': GOLD[2], 'r': 'ff8a9a', 'R': 'd9405a', 'b': '3f8fc0'}
    for v, row in enumerate(rows):
        for u, t in enumerate(row):
            if t != '.':
                a.rect(CX - 8 + u, 50 + v, CX - 8 + u, 50 + v, tones[t])
    return a


if __name__ == '__main__':
    for lang in TITLE:
        room(lang).save(f'widget_king_{lang}')
    cut(outlined(crown()), (31, 49, 50, 62), 'widget_king_crown')
    Image.new('RGBA', (3, 3)).save(os.path.join(os.path.dirname(__file__), 'out', 'widget_blank.png'))
