"""A classroom after the last lesson, under its fluorescent lamps: even white
light from above, shadows straight below things. One person has cleaning duty; the others have bought themselves something to eat.
The middle of the blackboard is left free for the room's own words.

Run from the repo root: python tool/widget_bg/duty.py
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(__file__))
from PIL import ImageFont
from situation_pack import Art, W, H, GALMURI, hx
from tilt_pack import smooth, blob, masked, stroke
from lunch import KEY, cut

# light, body, shade, deep
WOOD = ('f0d3a6', 'd3a470', 'a97a4c', '6e4c35')
STEEL = ('eef3f2', 'aebfc6', '758b98', '495a69')
BOARD = ('4f907a', '3a7766', '2c6156', '1f4844')
TITLE = {'ko': '오늘의 당번', 'en': "TODAY'S DUTY", 'ja': '今日の当番'}


def room(lang):
    a = Art('e6ebe2')
    tint = lambda pts, c, k: a.tint(lambda d, v: d.polygon(pts, fill=v), c, k)
    # wall, brightest under the lamps; its lower part painted green
    blob(a, [(30, -20), (330, -20), (322, 40), (280, 104), (90, 104), (44, 44)], 'f1f4ea')
    a.rect(0, 100, W, 116, 'a9c8b6'); blob(a, [(80, 98), (190, 96), (300, 98), (318, 122), (70, 122)], 'bcd8c4'); a.rect(0, 80, W, 99, 'dde4da'); a.rect(56, 80, 316, 99, 'e6ebe2'); a.rect(0, 100, W, 100, '7fa593')
    # ceiling and two lamps, seen from below
    a.rect(0, 0, W, 9, 'd3dad6'); a.rect(0, 9, W, 10, 'aebab6')
    for x0, x1, d in ((86, 164, -5), (214, 296, 6)):
        a.poly([(x0 - 7 + d, 0), (x1 + 7 + d, 0), (x1 + 3, 7), (x0 - 3, 7)], 'f2f6f2'); a.poly([(x0 - 3 + d * .6, 0), (x1 + 3 + d * .6, 0), (x1, 5), (x0, 5)], 'ffffff'); a.rect(x0 - 3, 7, x1 + 3, 8, '8d9c9c')
        a.rect(x0, 2, x1, 2, 'dff3f4')
        tint([(x0 - 6, 11), (x1 + 6, 11), (x1 + 18, 17), (x0 - 18, 17)], 'ffffff', .7)
    # floor: long boards running toward us, waxed
    a.rect(0, 116, W, H, 'c89a6a'); blob(a, [(30, 118), (120, 112), (250, 112), (336, 118), (350, 150), (300, 184), (60, 184), (14, 150)], 'd5aa79')
    van = 184
    for x in (-150, -70, -4, 52, 104, 150, 204, 262, 330, 410, 500):
        a.d.line([(van + (x - van) * .52, 116), (van + (x - van) * 1.25, H)], fill=hx('a67c52'))
    for x0, x1, y in ((58, 97, 128), (117, 160, 138), (187, 217, 124), (214, 274, 150), (276, 318, 131), (52, 76, 158), (106, 160, 163)):
        a.rect(x0, y, x1, y, 'a67c52')
    for pts in ([(112, 119), (158, 119), (150, 133), (100, 133)], [(214, 119), (264, 119), (276, 133), (220, 133)], [(100, 138), (146, 138), (142, 146), (94, 146)], [(222, 138), (276, 138), (282, 146), (226, 146)]):
        tint(pts, 'fff6e0', .27)                              # the lamps in the wax
    a.rect(0, 109, W, 115, '8b6a50'); a.rect(0, 109, W, 109, 'b8947a'); a.rect(0, 115, W, 116, '5c4334')
    # broom cupboard, its door not quite shut
    tint([(0, 122), (54, 122), (58, 127), (0, 129)], '5a3c30', .5)
    a.rect(-2, 24, 52, 124, '5f7f8c'); a.rect(-2, 24, 52, 27, 'b9d0d4'); a.rect(48, 28, 52, 124, '47646f')
    a.rect(38, 30, 47, 121, '2c3e48')                                             # the gap
    a.d.line([(43, 36), (42, 121)], fill=hx(WOOD[2]), width=3); a.d.line([(42, 36), (41, 121)], fill=hx(WOOD[0])); a.rect(41, 34, 45, 38, 'c8423f')
    a.poly([(-2, 29), (34, 29), (40, 32), (40, 122), (34, 124), (-2, 124)], '7fa0aa'); a.poly([(34, 29), (40, 32), (40, 122), (34, 124)], '4d6b77'); a.rect(33, 29, 33, 123, 'b9d0d4'); a.rect(-2, 29, 33, 30, 'a5c1c7')
    for y in (38, 43, 48):
        a.rect(6, y, 24, y + 1, '4d6b77'); a.rect(6, y + 2, 24, y + 2, 'a5c1c7')
    a.rect(27, 76, 30, 86, '4d6b77'); a.rect(27, 76, 28, 85, 'e6eff0')
    a.rect(3, 58, 21, 69, 'f7f4e6'); a.rect(3, 69, 21, 70, '4d6b77'); a.rect(6, 61, 18, 61, 'b7a98f'); a.rect(6, 64, 14, 64, 'b7a98f')
    # blackboard
    tint([(64, 98), (294, 98), (292, 108), (66, 108)], '4f6f68', .35)
    a.rect(60, 15, 292, 98, WOOD[1]); a.rect(60, 15, 292, 16, WOOD[0]); a.rect(60, 17, 60, 98, WOOD[2]); a.rect(292, 17, 292, 98, WOOD[2]); a.rect(65, 20, 287, 93, BOARD[2])
    b = Art(BOARD[2])
    blob(b, [(60, 20), (120, 8), (190, 20), (240, 14), (260, 50), (220, 84), (150, 78), (90, 92), (58, 70)], BOARD[1])
    for p, w in (([(180, 74), (214, 66), (240, 72), (268, 62)], 7), ([(186, 60), (216, 54), (246, 58)], 6), ([(84, 76), (110, 70), (132, 74)], 6)):   # wiped with a dry eraser
        stroke(b, p, '45836f', w)
    for pts in ([(92, 11), (150, 11), (146, 16), (88, 16)], [(218, 11), (276, 11), (280, 16), (222, 16)]):
        b.tint(lambda d, v, p=pts: d.polygon(p, fill=v), 'e8fff4', .28)      # the lamps, reflected
    a.im.paste(b.im.crop((65, 11, 288, 85)), (65, 20)); a.rect(65, 20, 287, 21, BOARD[3])
    # chalk
    font = ImageFont.truetype(GALMURI, 12); a.d.fontmode = '1'
    word = TITLE[lang]; n = round(a.d.textlength(word, font=font))
    a.d.text((77, 27), word, font=font, fill=hx('fff6df')); a.d.line(smooth([(76, 43), (76 + n * .4, 42), (76 + n * .7, 44), (80 + n, 42)], False), fill=hx('ffd36e'))
    # ledge with chalk and eraser
    a.rect(58, 95, 294, 101, WOOD[1]); a.rect(58, 95, 294, 96, WOOD[0]); a.rect(58, 101, 294, 102, WOOD[3])
    a.rect(212, 88, 236, 94, '4a5a80'); a.rect(212, 88, 236, 89, '7f94c0'); a.rect(212, 92, 236, 95, 'f0e6d6'); a.rect(212, 95, 236, 95, 'b9a999'); a.rect(232, 88, 236, 91, '35436a')
    for x, n, c, d in ((96, 9, 'fffaf0', 'cbbfb2'), (108, 5, 'ffb3b8', 'd07a86'), (249, 7, 'ffe28a', 'd0a24e')):
        a.rect(x, 93, x + n, 95, c); a.rect(x, 95, x + n, 95, d)
    # a desk pushed back with its chair put up
    tint([(296, 142), (306, 136), (W, 136), (W, 149), (304, 149)], '5a3c30', .5)
    def tube(x0, y0, x1, y1, w=3):
        a.d.line([(x0 + 1, y0), (x1 + 1, y1)], fill=hx(STEEL[3]), width=w + 1); a.d.line([(x0, y0), (x1, y1)], fill=hx(STEEL[1]), width=w); a.d.line([(x0 - 1, y0), (x1 - 1, y1)], fill=hx(STEEL[0]))
    tube(321, 34, 326, 68, 2); tube(357, 34, 354, 68, 2); a.d.line([(323, 48), (356, 48)], fill=hx(STEEL[2]), width=2)
    tube(311, 40, 314, 76); tube(364, 40, 362, 76)
    for x, y in ((321, 33), (357, 33), (311, 39), (364, 39)):
        a.rect(x - 2, y - 2, x + 2, y + 1, '3b3f4c')
    a.poly([(312, 72), (324, 66), (356, 66), (366, 72), (366, 78), (312, 78)], WOOD[2]); a.poly([(312, 72), (324, 66), (356, 66), (366, 72)], WOOD[1]); a.rect(312, 72, 366, 73, WOOD[0]); a.rect(312, 78, 366, 78, WOOD[3])
    for x in (306, 362):
        tube(x, 90, x, 143, 4)
    tube(322, 92, 322, 132, 2)
    a.poly([(298, 86), (310, 78), (W, 78), (W, 86)], WOOD[0]); a.poly([(330, 86), (338, 78), (W, 78), (W, 86)], 'e3c08e'); a.rect(298, 86, W, 90, WOOD[1]); a.rect(298, 90, W, 91, WOOD[3]); a.rect(306, 92, W, 102, STEEL[2]); a.rect(306, 92, W, 93, STEEL[3]); a.rect(306, 101, W, 102, STEEL[3])
    a.rect(302, 143, 312, 145, '3b3f4c'); a.rect(358, 143, W, 145, '3b3f4c')
    # bucket, a cloth hung over it to dry
    tint([(5, 155), (12, 151), (46, 151), (53, 156), (44, 161), (12, 161)], '5a3c30', .5)
    a.poly([(7, 126), (45, 126), (40, 156), (34, 159), (18, 159), (12, 156)], '2f5f92'); a.poly([(7, 126), (32, 126), (29, 159), (18, 159), (12, 156)], '4b86ba'); a.poly([(10, 128), (16, 128), (18, 156), (14, 155)], '8fc0de')
    a.d.ellipse((6, 120, 46, 131), fill=hx('2f5f92')); a.d.ellipse((6, 119, 46, 130), fill=hx('9fcbe2')); a.d.ellipse((9, 121, 43, 129), fill=hx('3a6c9c')); a.d.ellipse((12, 124, 40, 130), fill=hx('7fb8d2')); a.rect(18, 126, 27, 126, 'd9f0f2')
    blob(a, [(26, 119), (34, 118), (44, 121), (46, 128), (45, 141), (40, 145), (36, 141), (31, 146), (27, 140), (29, 130)], 'c9695e'); blob(a, [(26, 119), (34, 118), (42, 121), (42, 130), (40, 142), (36, 139), (31, 144), (27, 139), (29, 130)], 'f08c78'); stroke(a, [(35, 122), (36, 130), (34, 139)], 'c9695e'); stroke(a, [(30, 121), (32, 127), (30, 136)], 'ffb8a0')
    return a


CX, CY = 40, 46                 # the hands, on an 80x64 canvas; feet 14 below


def fist(a, x, y):
    """Fingers closed around a handle."""
    a.rect(x - 2, y - 2, x + 2, y + 2, '55302a'); a.rect(x - 3, y - 1, x + 3, y + 1, '55302a')
    a.rect(x - 2, y - 1, x + 2, y + 1, 'fff1e8'); a.rect(x - 1, y - 2, x + 1, y + 2, 'fff1e8'); a.rect(x - 1, y + 2, x + 1, y + 2, 'f3cdbd'); a.rect(x - 2, y + 1, x - 2, y + 1, 'f3cdbd'); a.rect(x + 1, y, x + 2, y, 'f3cdbd')


def head(a, x, y, lean):
    """Binding and bristles, spread where they press on the floor."""
    a.poly([(x - 3, y), (x + 3, y), (x + 4 + lean, y + 3), (x - 4 + lean, y + 3)], 'd9503f'); a.rect(x - 2, y, x + 1, y, 'ff9a7c'); a.d.line([(x - 4 + lean, y + 3), (x + 4 + lean, y + 3)], fill=hx('8f2f38'))
    b = 61
    a.poly([(x - 4 + lean, y + 4), (x + 4 + lean, y + 4), (x + 7 + 2 * lean, b), (x - 6 + 2 * lean, b)], 'eebd5e'); a.poly([(x + 2 + lean, y + 4), (x + 4 + lean, y + 4), (x + 7 + 2 * lean, b), (x + 4 + 2 * lean, b)], 'cf9540')
    for u in (-3, 0, 3):
        a.d.line([(x + u // 2 + lean, y + 6), (x + u + 2 * lean, b)], fill=hx('b98035'))
    a.d.line([(x - 3 + lean, y + 5), (x - 4 + 2 * lean, b - 2)], fill=hx('ffe09a'))


def dustpan(a):
    a.rect(27, 46, 29, 53, '24557a'); a.rect(27, 46, 28, 53, '4b8fc0')
    a.poly([(25, 53), (31, 53), (33, 60), (22, 60)], '24557a'); a.poly([(25, 53), (30, 53), (31, 58), (23, 58)], '4b8fc0'); a.d.line([(25, 54), (24, 58)], fill=hx('a8d8ee')); a.rect(22, 59, 32, 59, 'a8d8ee')
    fist(a, 28, 46)


def broom():
    """Held upright, leaning on the shoulder a little, bristles on the floor."""
    a = Art(KEY); top, low = (63, 13), (51, 53)
    a.d.line([top, low], fill=hx(WOOD[3]), width=4); a.d.line([top, low], fill=hx('e8a85e'), width=3); a.d.line([(top[0] - 1, top[1]), (low[0] - 1, low[1])], fill=hx('ffdc9a'))
    a.rect(top[0] - 1, top[1] - 2, top[0] + 1, top[1], 'c8423f')
    head(a, 51, 52, 0); fist(a, 53, 46); dustpan(a)
    return a


HAND = 12                       # a hand is this far left or right of the middle


def held(side, below, rows, tones):
    """A small thing drawn dot by dot, with the fingers of the hand on that
    [side] closed over it; [below] rows of it show under the hand."""
    a = Art(KEY); x, y = CX + side * HAND, CY
    x0, y0 = x - len(rows[0]) // 2, y + 2 + below - len(rows) + 1
    for v, row in enumerate(rows):
        for u, t in enumerate(row):
            if t != '.':
                a.rect(x0 + u, y0 + v, x0 + u, y0 + v, tones[t])
    fist(a, x, y)
    return a


def milk(side):
    """Strawberry milk."""
    return held(side, 1, ('...rr', '..r..', '.ppp.', 'ppppd', 'wwwws', 'wrrws', 'wrrws', 'wwwws', 'wwwws', 'wwwws', 'wwwws', 'ppppd', 'ppppd'),
                {'r': 'ee4560', 'p': 'ff9db2', 'd': 'dd6483', 'w': 'ffffff', 's': 'e6cdd4'})


def gimbap(side):
    """Triangle gimbap from the school shop."""
    return held(side, -2, ('....w....', '...www...', '...wws...', '..wwwws..', '..wwwws..', '.wnnnnns.', '.wnnnnns.', 'wwnnnnnss', 'wwnnnnnss', '.wnnnnns.'), {'w': 'fffdf4', 's': 'dcdcd0', 'n': '2c3d36'})


def cone(side):
    """Soft ice cream."""
    return held(side, 1, ('...l...', '..llp..', '..lpp..', '.llppp.', 'llppppp', '.pppppp', 'ccccccb', '.ccccb.', '.ccccb.', '.ccccb.', '..ccb..', '..ccb..', '..ccb..', '...c...'),
                {'l': 'ffe9ee', 'p': 'ffb0c4', 'c': 'eba75a', 'b': 'c57d3a'})


def outlined(a, c='55302a'):
    """A dark line around it, like the characters have."""
    im = a.im.convert('RGB'); src = im.copy().load(); out = a.im.load(); key = hx(KEY)
    for y in range(64):
        for x in range(80):
            if src[x, y] == key and any(0 <= x + u < 80 and 0 <= y + v < 64 and src[x + u, y + v] != key for u, v in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                out[x, y] = hx(c)
    return a


# the broom, then each snack in the left and in the right hand
ITEMS = (broom, *(lambda f=f, side=side: f(side) for f in (milk, gimbap, cone) for side in (-1, 1)))

if __name__ == '__main__':
    for lang in TITLE:
        room(lang).save(f'widget_duty_{lang}')
    for i, f in enumerate(ITEMS, 1):
        cut(outlined(f()), (0, 0, 80, 64), f'widget_duty_item{i}')
