"""Lunch at school: people sit behind a long table, each with a tray.

The room goes behind people, the table in front of them, and before each
person a tray (lib/data/together_lunch.dart).

Run from the repo root: python tool/widget_bg/lunch.py
"""
import os, random, sys
sys.path.insert(0, os.path.dirname(__file__))
from PIL import Image
from situation_pack import Art, DOT, OUT, W, H, hx
from tilt_pack import smooth, blob, masked

KEY = 'ff00ff'
TABLE = 115          # the far edge of the table


def room():
    """The kitchen side of the hall, seen close: things in use, one in front
    of another, lit from the upper left."""
    rnd = random.Random(12)
    a = Art('f8ecdb')
    # kitchen wall: small old tiles, no two quite the same
    for r in range(9):
        for c in range(23):
            x, y = c * 11 - 4, 4 + r * 8
            far = c * .9 + r * 1.5 + rnd.random() * 5
            tone = ('dfe9dc', 'd5e2d6', 'cbdbd0', 'c0d2c9')[min(3, int(far // 7))]
            a.rect(x, y, x + 9, y + 6, tone); a.rect(x + 10, y, x + 10, y + 7, 'b7cac1'); a.rect(x, y + 7, x + 10, y + 7, 'b7cac1')
    a.rect(0, 0, 240, 6, '9db3ac'); a.poly([(0, 7), (240, 7), (240, 13), (150, 11), (60, 9), (0, 9)], 'aec2b9')      # under the lintel
    # rail with what hangs there
    a.rect(0, 17, 236, 17, 'f0f3ef'); a.rect(0, 18, 236, 18, '7f9793')
    for x in (74, 91, 108):
        a.rect(x, 16, x + 1, 20, '7f9793')
    a.line((74, 20, 73, 40), '93a5a6', 2); a.rect(74, 21, 74, 38, 'dfe7e6')                                        # ladle
    blob(a, [(68, 40), (74, 39), (80, 41), (78, 47), (73, 49), (69, 46)], '93a5a6'); a.poly([(70, 41), (76, 40), (75, 43), (71, 45)], 'dfe7e6')
    a.line((91, 20, 92, 33), '93a5a6', 2); a.rect(92, 22, 92, 32, 'dfe7e6')                                        # skimmer
    blob(a, [(85, 36), (91, 33), (98, 35), (99, 40), (93, 43), (86, 41)], '93a5a6')
    for x, y in ((88, 36), (92, 35), (95, 37), (89, 39), (93, 40), (96, 40)):
        a.rect(x, y, x + 1, y, 'cfdcd3')
    # the soup pot, bigger than the picture
    side = [(-20, 27), (54, 27), (55, 40), (53, 58), (47, 70), (-20, 70)]
    a.poly(side, 'a9b8bf')
    a.poly([(-2, 28), (15, 28), (14, 50), (16, 70), (-2, 70)], 'd0dadd'); a.poly([(3, 31), (9, 31), (8, 46), (10, 62), (6, 69), (3, 69)], 'f1f4f1')
    a.poly([(38, 30), (54, 29), (55, 40), (53, 58), (47, 70), (38, 70), (41, 54)], '8a9ca6'); a.poly([(48, 38), (52, 36), (51, 56), (46, 67), (44, 67), (48, 54)], 'c8b9a9')
    for x0, x1, y in ((17, 30, 41), (21, 35, 52), (14, 24, 61), (28, 37, 63)):                                      # years of scrubbing
        a.rect(x0, y, x1, y, 'b9c6cb')
    blob(a, [(-20, 22), (10, 19), (38, 20), (56, 24), (57, 28), (40, 32), (12, 33), (-20, 32)], '82949d')
    blob(a, [(-20, 21), (10, 18), (38, 19), (56, 23), (56, 26), (40, 30), (12, 31), (-20, 30)], 'e6ecea')
    blob(a, [(-20, 24), (10, 21), (36, 22), (50, 25), (38, 28), (12, 28), (-20, 28)], '9c6d49'); blob(a, [(-20, 27), (4, 25), (24, 24), (42, 26), (36, 28), (12, 29), (-20, 29)], 'd39a62')
    a.rect(8, 26, 11, 27, 'f8e6c6'); a.rect(26, 26, 28, 26, 'f8e6c6'); a.rect(17, 27, 19, 27, '7fa870')
    a.poly([(56, 36), (62, 37), (63, 44), (56, 46), (56, 43), (60, 42), (60, 39), (56, 39)], '71838d')                # handle
    # rice in its tub, dug into from one side
    heap = [(94, 58), (96, 48), (103, 41), (112, 37), (119, 38), (124, 44), (131, 45), (139, 50), (144, 58), (120, 62)]
    blob(a, heap, 'fffaf0')
    masked(a, heap, lambda b: [b.poly([(119, 36), (122, 47), (130, 51), (136, 62), (148, 62), (146, 44), (126, 38)], 'e6dcdc'), b.poly([(122, 45), (131, 45), (128, 50), (123, 50)], 'cfc3cb'),
                               [b.rect(x, y, x + 1, y, 'e6dcdc') for x, y in ((101, 47), (107, 43), (113, 41), (104, 52), (111, 48), (116, 53), (99, 55), (108, 56), (117, 45))],
                               [b.rect(x, y, x + 1, y, 'fffaf0') for x, y in ((128, 53), (133, 55), (138, 54), (131, 49))]])
    a.line((127, 50, 142, 31), 'b98058', 3); a.line((126, 49, 140, 31), 'dda677', 1)
    a.poly([(90, 57), (147, 56), (143, 70), (95, 70)], 'c08a62'); a.poly([(90, 57), (108, 57), (110, 70), (95, 70)], 'dcaa7e'); a.poly([(134, 56), (147, 56), (143, 70), (132, 70)], 'a5714f')
    a.rect(89, 55, 147, 57, 'e9c096'); a.rect(120, 55, 147, 57, 'cf9c70'); a.line((93, 63, 144, 62), 'f0d9a8'); a.line((93, 64, 144, 63), '8d6146')
    for x in (103, 117, 126):
        a.rect(x, 58, x, 61, 'a5714f'); a.rect(x, 65, x, 69, 'a5714f')
    # trays, stacked by someone in a hurry
    for k, (l, r) in enumerate(((166, 226), (168, 225), (165, 224), (167, 227), (170, 226), (167, 223), (169, 226))):
        y = 66 - k * 3
        a.rect(l, y, r, y + 1, 'e9eeec'); a.rect(r - 17 - k % 3 * 2, y, r, y + 1, 'bccacd'); a.rect(l + 1, y + 2, r - 1, y + 2, '7f9298')
    a.rect(167, 45, 224, 46, 'fbfcf7'); a.rect(207, 45, 224, 46, 'd3dedd'); a.rect(168, 47, 223, 47, '7f9298')
    # steam
    for p in ([(18, 20), (13, 14), (20, 9), (16, 2)], [(33, 20), (37, 15), (32, 11)], [(110, 36), (106, 31), (112, 27), (109, 22)]):
        line = smooth(p, False)
        for k, (u, v) in enumerate(zip(line, line[1:])):
            a.tint(lambda d, c: d.line((u, v), fill=c, width=3), 'ffffff', .62 - .4 * k / len(line))
    # sill
    a.rect(0, 69, 244, 73, 'eef1ec'); a.rect(0, 69, 120, 69, 'fffdf4'); a.rect(0, 74, 244, 75, '9aaeac'); a.rect(170, 70, 244, 73, 'dbe3df')
    # the jamb, and the plain wall beside it
    a.rect(237, 0, 244, 68, 'e9d3bb'); a.rect(237, 0, 238, 68, 'b99c86'); a.rect(243, 0, 244, 68, 'fff6e6')
    a.poly([(245, 0), (296, 0), (262, 77), (245, 77)], 'fdf4e6'); a.poly([(340, 0), (W, 0), (W, 77), (318, 77)], 'f2e2cf')
    a.rect(245, 76, W, 77, 'e3c8b0')
    # below: painted boards, worn along the top
    a.rect(0, 78, W, H, 'bcd6c5'); a.rect(0, 78, W, 79, 'e0ebdc'); a.rect(0, 80, W, 80, '93b5a5')
    a.poly([(0, 76), (244, 76), (252, 84), (0, 88)], 'a5c4b4')
    a.rect(0, 105, W, H, 'a5c4b4')
    for x in (22, 71, 116, 171, 219, 268, 312, 357):
        a.rect(x, 82, x, H, '9abaa9'); a.rect(x + 1, 90, x + 1, 112, 'cfe2d3')
    # ten past twelve
    x, y = 303, 34
    a.el(x - 11, y - 8, x + 15, y + 17, 'dcc6b0'); a.el(x - 13, y - 13, x + 13, y + 13, 'a9606b'); a.el(x - 13, y - 13, x + 12, y + 12, 'dd8f97'); a.el(x - 10, y - 10, x + 10, y + 10, 'e9dccb'); a.el(x - 9, y - 9, x + 10, y + 10, 'fffbf1')
    a.d.arc((x - 12, y - 12, x + 11, y + 11), 190, 265, fill=hx('f8c3c2'))
    for dx, dy in ((0, -8), (8, 0), (0, 8), (-8, 0)):
        a.rect(x + dx, y + dy, x + dx, y + dy, '8f757b')
    a.line((x, y, x + 1, y - 4), '5f4d54', 2); a.line((x, y, x + 6, y - 3), '5f4d54'); a.rect(x, y, x, y, 'e0707c')
    return a


def table():
    """Keyed out above the far edge."""
    a = Art(KEY)
    a.rect(0, TABLE, W, 159, 'f9dfba'); a.rect(0, TABLE, W, TABLE, 'e2b98f'); a.rect(0, TABLE + 1, W, TABLE + 2, 'fdeccf')
    for x0, x1, y in ((8, 52, 125), (300, 352, 123), (44, 104, 153), (214, 292, 155), (0, 22, 141), (334, 367, 145)):
        a.rect(x0, y, x1, y, 'f2d1a6')
    a.rect(0, 160, W, 162, 'fff3dd'); a.rect(0, 163, W, H, 'e5b98c'); a.rect(0, 169, W, H, 'cc9c76')
    return a


# how much of everything: rice, soup, kimchi (1-3 each), rolled egg, sausages
TRAYS = ((3, 2, 1, 2, 1), (1, 3, 2, 1, 3), (2, 1, 3, 3, 1), (2, 3, 1, 1, 2))
UP = 5               # headroom for a heaped bowl


def tray(rice, soup, kimchi, eggs, sausages):
    """58x39 cells, the eater on the far side: soup and rice are theirs to
    reach, side dishes nearest to us."""
    a = Art(KEY)
    up = lambda pts: [(x, y + UP) for x, y in pts]
    poly = lambda pts, c: a.poly(up(pts), c)
    line = lambda pts, c, w=1: a.d.line(up(pts), fill=hx(c), width=w)
    rect = lambda x0, y0, x1, y1, c: a.rect(x0, y0 + UP, x1, y1 + UP, c)
    rect(3, 31, 49, 32, 'dfb88f')
    poly([(5, 8), (45, 8), (50, 29), (0, 29)], 'eef3f6'); rect(0, 29, 50, 30, 'a9b9c4'); line([(5, 8), (45, 8)], 'fcfeff')
    for p in ([(8, 10), (23, 10), (22, 18), (6, 18)], [(27, 10), (43, 10), (45, 18), (27, 18)], [(5, 21), (17, 21), (16, 27), (3, 27)],
              [(20, 21), (30, 21), (31, 27), (19, 27)], [(33, 21), (45, 21), (47, 27), (34, 27)]):
        poly(p, 'c3d0d9'); line([p[3], p[2]], 'fbfdfe')
    # soup: brimming, normal, or a last puddle with the bits left in it
    pool = {3: [(7, 11), (14, 9), (22, 10), (23, 15), (18, 18), (8, 18)], 2: [(8, 13), (14, 11), (21, 12), (21, 16), (17, 18), (9, 17)],
            1: [(9, 16), (13, 14), (18, 15), (19, 17), (14, 18)]}[soup]
    blob(a, up(pool), 'dba56c')
    if soup > 1:
        top = 11 if soup == 3 else 13
        line([(10, top), (14, top - 1), (20, top)], 'bd8757')
        rect(18, 13, 19, 14, 'fff3dc')
    if soup == 3:
        rect(9, 15, 10, 16, 'fff3dc')
    rect(12, 15, 14, 16, 'fff3dc'); rect(16, 16, 17, 16, '86b57c')
    # rice: heaped, normal, or two spoonfuls
    m = {3: [(27, 17), (27, 9), (29, 2), (33, -2), (38, -3), (42, 0), (45, 7), (45, 17), (36, 18)],
         2: [(28, 17), (28, 11), (31, 6), (36, 4), (41, 6), (44, 11), (44, 17), (36, 18)],
         1: [(30, 17), (31, 14), (34, 12), (38, 11), (41, 14), (42, 17), (36, 18)]}[rice]
    blob(a, up(m), 'fffdf6')
    side = {3: 40, 2: 40, 1: 38}[rice]
    masked(a, up(m), lambda b: [b.poly(up([(side, -4), (side - 1, 8), (side + 2, 19), (47, 19), (47, -4)]), 'dfd9e3'), b.rect(27, 17 + UP, 45, 19 + UP, 'ece6ea'),
                                [b.rect(x, y + UP, x + 1, y + UP, 'e6dfe6') for x, y in ((34, 1), (32, 6), (36, 4), (33, 9), (36, 12), (31, 13), (37, 15), (34, 16))]])
    # kimchi
    if kimchi == 3:
        poly([(4, 26), (4, 20), (7, 17), (12, 16), (16, 19), (17, 24), (15, 27), (6, 27)], 'd65f50')
        poly([(6, 20), (9, 17), (13, 18), (9, 21)], 'ee8067'); line([(8, 19), (12, 19), (15, 21)], 'ffe3c4')
    if kimchi >= 2:
        poly([(5, 26), (5, 22), (9, 20), (14, 21), (16, 24), (14, 27), (7, 27)], 'd65f50')
        poly([(6, 23), (9, 21), (13, 22), (9, 24)], 'ee8067'); line([(7, 25), (11, 24), (14, 25)], 'ffe3c4'); rect(12, 22, 13, 22, '8fbf86')
    else:
        poly([(6, 26), (7, 23), (11, 22), (14, 24), (13, 26)], 'd65f50'); line([(8, 24), (12, 24)], 'ffe3c4')
    # slices of rolled egg
    for x, y in {1: ((22, 21),), 2: ((19, 20), (25, 21)), 3: ((22, 16), (19, 20), (25, 21))}[eggs]:
        poly([(x + 1, y), (x + 5, y), (x + 6, y + 2), (x + 6, y + 5), (x + 4, y + 6), (x + 1, y + 6), (x, y + 4), (x, y + 1)], 'fde08a')
        line([(x + 6, y + 1), (x + 6, y + 5), (x + 4, y + 6), (x + 1, y + 6)], 'e2a64e')
        line([(x + 4, y + 4), (x + 2, y + 4), (x + 2, y + 2), (x + 4, y + 2)], 'efb95c'); rect(x + 3, y + 3, x + 3, y + 3, '8fbf86')
    # sausages cut like little octopuses
    for x, y in {1: ((37, 20),), 2: ((34, 20), (40, 21)), 3: ((37, 15), (34, 20), (40, 21))}[sausages]:
        rect(x + 1, y, x + 4, y, 'f08a78'); rect(x, y + 1, x + 5, y + 4, 'f08a78'); rect(x + 5, y + 1, x + 5, y + 4, 'cf6459')
        rect(x + 1, y + 1, x + 2, y + 1, 'ffb9a8'); rect(x + 1, y + 3, x + 1, y + 3, '6b3b3b'); rect(x + 4, y + 3, x + 4, y + 3, '6b3b3b')
        for k in (0, 2, 4):
            rect(x + k, y + 5, x + k, y + 6, 'cf6459')
    # spoon and chopsticks
    rect(53, 11, 53, 22, 'b3c1cb'); rect(52, 23, 54, 28, 'b3c1cb'); rect(52, 24, 52, 27, 'eef3f6'); rect(53, 29, 53, 29, 'b3c1cb')
    rect(56, 12, 57, 21, 'd98f86'); rect(57, 12, 57, 21, 'b96f6a'); rect(56, 22, 56, 29, 'd98f86')
    return a


def cut(a, box, name, scale=DOT):
    im = a.im.crop(box).convert('RGBA')
    im.putdata([(0, 0, 0, 0) if p[:3] == hx(KEY) else p for p in im.get_flattened_data()])
    im = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
    if box == (0, 0, W, H):
        im = im.crop((0, 1, 1100, 515))
    im.save(f'{OUT}/{name}.png')


if __name__ == '__main__':
    a, t = room(), table()
    for y in range(TABLE, H):                                    # so the picture is whole on its own, in the picker
        for x in range(W):
            a.im.putpixel((x, y), t.im.getpixel((x, y)))
    a.save('widget_lunch')
    cut(table(), (0, 0, W, H), 'widget_lunch_table')
    for k, much in enumerate(TRAYS, 1):
        cut(tray(*much), (0, 0, 58, 34 + UP), f'widget_lunch_tray{k}')
