"""Hand-coded reference outfit for photos/white_dress.jpg, drawn straight
onto the base character's 160x160 grid (no image model). It is the quality
target the model results are compared with.

  python handmade.py   -> out/final/white_dress__handmade.png (+ lineup)
"""
import math
from pathlib import Path

from PIL import Image

import lab

HERE = Path(__file__).resolve().parent
G = lab.GRID


def hexc(h):
    h = h.lstrip('#')
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), 255)


def lum(c):
    return 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]


def main():
    if not (lab.WORK / 'base_grid.png').exists():
        lab.prepare()
    base = Image.open(lab.WORK / 'base_grid.png').convert('RGBA')
    keep = Image.open(lab.WORK / 'keep_grid.png').convert('L')
    bp, kp = base.load(), keep.load()
    OUT = lab.base_outline(base)

    # Skin from the face, so arms and feet match it.
    face = sorted((bp[x, y] for y in range(70, 86) for x in range(66, 92)
                   if bp[x, y][3] and bp[x, y][0] > 235 and bp[x, y][1] > 205 and bp[x, y][0] - bp[x, y][2] < 40),
                  key=lum)
    SKIN = face[len(face) // 2]
    SKIN_LIGHT = face[int(len(face) * 0.9)]
    SKIN_DARK = tuple(int(v * 0.92) for v in SKIN[:3]) + (255,)
    SKIN_DEEP = tuple(int(v * 0.84) for v in SKIN[:3]) + (255,)

    # Ivory linen.
    IV_LIGHT, IV, IV_SH, IV_DEEP = hexc('fdfaf2'), hexc('f3ecdc'), hexc('e2d7c0'), hexc('cbbd9f')
    VEIL, VEIL_EDGE = hexc('fffdf8'), hexc('bfae8c')
    BLACK, BLACK_HI = hexc('2a2422'), hexc('4a413d')
    SILVER, SILVER_SH = hexc('dfe2e8'), hexc('9aa1ac')

    grid = base.copy()
    gp = grid.load()
    # Everything below the chin that is not locked is redrawn from scratch.
    for y in range(94, G):
        for x in range(G):
            if not kp[x, y]:
                gp[x, y] = (0, 0, 0, 0)

    # Between the arms: the base torso runs x 66..89.
    cx = 77.5

    def put(x, y, c):
        if 0 <= x < G and 0 <= y < G and not kp[x, y]:
            gp[x, y] = c

    # Overall straps peeking out under the hair: bare shoulders now.
    for y in range(86, 94):
        for x in range(60, 98):
            c = gp[x, y]
            if c[3] and not kp[x, y] and c[2] > c[0] + 8:
                gp[x, y] = SKIN_DARK

    # ---------------------------------------------------------- inner dress
    def inner_hw(y):
        if y <= 99:
            return 9 + (y - 96) * 0.8
        if y <= 115:
            return 11.4
        return 11.4 + (y - 115) * 0.42

    hem = lambda x: 133 + (1 if (x // 3) % 2 else 0)
    dress = set()
    for y in range(96, 135):
        hw = inner_hw(y)
        for x in range(int(cx - hw), int(math.ceil(cx + hw)) + 1):
            if y <= hem(x):
                dress.add((x, y))

    def shade_fill(cells, light, mid, dark, deep, folds=()):
        for (x, y) in cells:
            edge = any((x + dx, y + dy) not in cells for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            if edge:
                c = OUT
            elif (x + 1, y) not in cells or (x + 2, y) not in cells:
                c = dark
            elif (x - 1, y) not in cells or (x - 2, y) not in cells:
                c = light
            else:
                c = mid
            put(x, y, c)
        for f in folds:
            for (x, y) in f:
                if (x, y) in cells and gp[x, y] != OUT:
                    put(x, y, deep if (x + y) % 5 else dark)

    def fold(x0, y0, y1, drift):
        return [(int(round(x0 + drift * (y - y0) / max(1, y1 - y0))), y) for y in range(y0, y1)]

    inner_folds = [fold(70, 118, 133, -2), fold(76, 121, 134, -1), fold(82, 120, 134, 1), fold(88, 118, 133, 2)]
    shade_fill(dress, IV_LIGHT, IV, IV_SH, IV_DEEP, inner_folds)

    # ------------------------------------------- sheer overlay with points
    def veil_hw(y):
        if y <= 115:
            return inner_hw(y) + 0.6
        return inner_hw(y) + 1.6 + (y - 115) * 0.12

    def veil_hem(x):
        # Handkerchief points: two long tips near the sides, shorter between.
        d = x - cx
        tips = (-9.5, 10.5)
        drop = max(0.0, max(9 - abs(d - t) * 1.6 for t in tips))
        return 118 + int(round(drop))

    veil = set()
    for y in range(97, 130):
        hw = veil_hw(y)
        for x in range(int(cx - hw), int(math.ceil(cx + hw)) + 1):
            if y <= veil_hem(x):
                veil.add((x, y))
    for (x, y) in veil:
        edge_out = any((x + dx, y + dy) not in veil and (x + dx, y + dy) not in dress
                       for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        edge_in = any((x + dx, y + dy) not in veil for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        if edge_out:
            c = OUT
        elif edge_in:
            c = VEIL_EDGE
        elif (x + 1, y) not in veil or (x + 2, y) not in veil:
            c = IV_SH
        elif (x - 2, y) not in veil:
            c = IV_LIGHT
        else:
            c = VEIL
        put(x, y, c)
    # Soft drapes in the overlay.
    for f in (fold(71, 103, 118, -3), fold(79, 106, 120, 0), fold(86, 103, 119, 3)):
        for (x, y) in f:
            if (x, y) in veil and gp[x, y] not in (OUT, VEIL_EDGE):
                put(x, y, IV_SH)

    # ----------------------------------------------------- bare arms + bracelet
    # The base arms (old sleeves and hands), recolored as bare skin. Only
    # cells outside the dress, so the arms hang beside it.
    taken = dress | veil
    for y in range(97, 118):
        for x in list(range(50, 67)) + list(range(88, 108)):
            c = bp[x, y]
            if not c[3] or kp[x, y] or (x, y) in taken:
                continue
            if c[2] > c[0] + 8:  # denim: not an arm
                continue
            l = lum(c)
            if l < 90:
                put(x, y, OUT)
            else:
                # Flat skin; only the side away from the light is shaded,
                # so no sleeve folds remain.
                right_side = x >= 88
                inner = (x + 1, y) if right_side else (x - 1, y)
                shade = bp[inner][3] and lum(bp[inner]) < 90
                put(x, y, SKIN_DARK if shade else SKIN)
    # Bracelet on the right-hand arm (her left wrist in the photo).
    for y in (110, 111):
        for x in range(90, 104):
            if gp[x, y][3] and gp[x, y] != OUT and (x, y) not in taken:
                put(x, y, SILVER if y == 110 else SILVER_SH)

    # ---------------------------------------------------------- neck scarf
    # A slim wrap around the neck, rounded ends.
    for y in range(94, 97):
        for x in range(72, 85):
            if (x in (72, 84)) and y in (94, 96):
                continue
            edge = y in (94, 96) or x in (72, 84)
            put(x, y, OUT if edge else IV_LIGHT)
    # Knot and a short tail on the viewer's left.
    for (x, y) in ((71, 96), (72, 97), (73, 97), (71, 97), (72, 98), (71, 98), (72, 99), (71, 99), (72, 100)):
        put(x, y, OUT)
    for (x, y) in ((72, 97), (72, 98), (72, 99)):
        put(x, y, IV_SH)

    # ----------------------------------------------------- feet and sandals
    # Rounded feet in chunky black thong sandals.
    for (x0, x1) in ((67, 75), (81, 89)):
        for y in range(134, 140):
            for x in range(x0, x1 + 1):
                side = x in (x0, x1)
                corner = (x in (x0, x1)) and y in (134, 139)
                if corner:
                    continue
                if y == 139:
                    c = OUT
                elif y == 138:
                    c = OUT if side else BLACK            # thick sole
                elif y == 137:
                    c = OUT if side else BLACK_HI
                elif y == 135:
                    c = OUT if side else BLACK            # wide strap
                else:
                    c = OUT if side else (SKIN_DARK if y == 134 else SKIN)
                put(x, y, c)
        # The thong between the toes and a toe split.
        mid = (x0 + x1) // 2
        put(mid, 136, BLACK)
        put(mid + 2, 136, SKIN_DARK)

    # The head, face, ears and hair stay the original pixels.
    for y in range(G):
        for x in range(G):
            if kp[x, y]:
                gp[x, y] = bp[x, y]

    (lab.OUT / 'final').mkdir(parents=True, exist_ok=True)
    (lab.OUT / 'lineup').mkdir(parents=True, exist_ok=True)
    lab.grid_to_640(grid).save(lab.OUT / 'final' / 'white_dress__handmade.png')
    lab.lineup(grid).save(lab.OUT / 'lineup' / 'white_dress__handmade.png')
    print('saved', lab.OUT / 'final' / 'white_dress__handmade.png')


if __name__ == '__main__':
    main()
