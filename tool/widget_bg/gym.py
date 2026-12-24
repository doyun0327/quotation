"""A quiet corner of a gym in the afternoon: one loaded bar close by, a few
dumbbells, sun on the wall. Few things, solid shapes, one light from the
upper left. Everyone lifts something different.

Run from the repo root: python tool/widget_bg/gym.py
"""
import os, sys
sys.path.insert(0, os.path.dirname(__file__))
from situation_pack import Art, W, H, hx
from tilt_pack import smooth, blob
from lunch import KEY, cut

# light, body, shade, deep
STEEL = ('eef0ea', 'b4bfc2', '7d8b94', '55616c')
RED, BLUE = ('f0826a', 'd2503f', 'a03538', '6f2733'), ('7ba6d6', '4678b3', '31568a', '233c63')
YELLOW, GREEN = ('ffdc86', 'ebb045', 'bd7f33', '85532a'), ('93c98c', '559c63', '37744f', '24513d')
PINK, IRON = ('ffc4cf', 'f08ea6', 'c65f7e', '8c3f5b'), ('8a919c', '565c69', '3d424e', '292c37')


def el(a, cx, cy, rx, ry, c):
    a.d.ellipse((cx - rx, cy - ry, cx + rx, cy + ry), fill=hx(c))


def disc(a, cx, cy, rx, ry, thick, tone, hub=True, side=1):
    """A round weight at an angle, its face toward us; [side] -1 faces left."""
    for k in range(thick, 0, -1):
        el(a, cx - k * side, cy, rx, ry, tone[3] if k > 1 else tone[2])
    el(a, cx, cy, rx, ry, tone[2])                               # the lip: lit above, in shade below
    el(a, cx, cy - 1, rx - 1, ry - 1, tone[0]); el(a, cx + (rx > 5), cy + 1, rx - 1, ry - 2, tone[1])
    if ry > 10:                                                  # dished middle
        el(a, cx, cy, rx * .66, ry * .7, tone[2]); el(a, cx + (rx > 5), cy + 2, rx * .66 - 1, ry * .7 - 2, tone[1])
    if hub and rx > 4:
        el(a, cx, cy, max(2, rx * .24), max(3, ry * .2), STEEL[3]); el(a, cx, cy, max(1, rx * .24 - 1), max(2, ry * .2 - 1), STEEL[1])


def dumbbell(a, x, y, r, tone):
    """Racked: one end toward us, the other behind it up to the right."""
    dx, dy = round(r * 1.5), -round(r * .55)
    el(a, x + dx + 2, y + dy, r * .8, r - 1, IRON[3]); el(a, x + dx, y + dy, r * .8, r - 1, IRON[2])
    a.d.line([(x, y - 1), (x + dx, y + dy - 1)], fill=hx(STEEL[2]), width=4); a.d.line([(x, y - 2), (x + dx, y + dy - 2)], fill=hx(STEEL[0]))
    for k in (3, 2, 1):
        el(a, x + k, y - (k > 1), r * .82, r, IRON[3])
    el(a, x, y, r * .82, r, IRON[2]); el(a, x, y - 1, r * .82 - 1, r - 1, IRON[0]); el(a, x + 1, y + 1, r * .82 - 1, r - 2, IRON[1])
    el(a, x, y, r * .42, r * .48, tone[2]); el(a, x, y, r * .42 - 1, r * .48 - 1, tone[1])


def kettlebell(a, x, y, r, tone):
    top = y - 2 * r
    a.d.ellipse((x - r + 1, top - r + 1, x + r - 1, top + r), outline=hx(IRON[3]), width=3)
    a.d.arc((x - r + 1, top - r + 1, x + r - 2, top + r), 185, 300, fill=hx(IRON[0]))
    el(a, x, y - r, r + 1, r, tone[3]); el(a, x, y - r, r, r - .5, tone[2]); el(a, x - 1, y - r - 1, r - 1.5, r - 2, tone[1])
    el(a, x - r * .35, y - r * 1.45, r * .32, r * .24, tone[0]); a.rect(x - r + 4, y - 1, x + r - 4, y, tone[3])


def beam(a, x, y0, y1, tone, w=8):
    """Square steel tube: front, and the side away from the light."""
    a.rect(x, y0, x + w, y1, tone[1]); a.rect(x, y0, x + 1, y1, tone[0]); a.rect(x + w - 2, y0, x + w, y1, tone[2])


def room():
    a = Art('3c777b')
    # the afternoon coming in from a window we do not see
    a.poly([(96, 0), (196, 0), (300, 120), (200, 120)], '5b9893'); a.poly([(214, 0), (300, 0), (404, 120), (318, 120)], '5b9893')
    a.poly([(108, 0), (184, 0), (288, 120), (212, 120)], '6ca69c'); a.poly([(226, 0), (288, 0), (392, 120), (330, 120)], '6ca69c')
    # skirting and floor, the light bending where they meet
    a.rect(0, 120, W, 137, '2f6067'); a.poly([(200, 120), (300, 120), (315, 137), (215, 137)], '47827f'); a.poly([(318, 120), (W, 120), (W, 137), (333, 137)], '47827f')
    a.rect(0, 119, W, 119, '5d9a97'); a.rect(0, 136, W, 137, '264d55')
    a.rect(0, 138, W, H, '534e5b'); a.poly([(215, 138), (315, 138), (382, H), (262, H)], '736a70'); a.poly([(333, 138), (W, 138), (W, H), (398, H)], '736a70')
    a.rect(0, 138, W, 139, '454150')
    # what the rack throws on the wall
    a.tint(lambda d, v: (d.ellipse((104, 22, 140, 92), fill=v), d.rectangle((86, 0, 96, 119), fill=v), d.rectangle((0, 60, 118, 65), fill=v)), '1f4a55', .34)
    # rack: back post, then the front one with its hook
    beam(a, 22, 0, 141, (RED[2], RED[2], RED[3]), 6)
    a.poly([(20, 6), (74, 0), (74, 9), (20, 14)], RED[2]); a.poly([(20, 6), (74, 0), (74, 2), (20, 8)], RED[1])
    a.tint(lambda d, v: d.polygon([(10, 146), (92, 146), (134, 154), (40, 154)], fill=v), '2b2736', .55)
    beam(a, 70, 0, 147, RED, 10)
    for y in (14, 30, 78, 94, 110):
        a.rect(74, y, 76, y + 2, RED[3]); a.rect(74, y + 2, 76, y + 2, RED[0])
    a.poly([(62, 146), (88, 146), (92, 151), (58, 151)], RED[2]); a.rect(58, 151, 92, 153, RED[3]); a.poly([(63, 146), (80, 146), (80, 147), (62, 147)], RED[0])
    a.poly([(66, 54), (90, 54), (90, 43), (94, 43), (94, 60), (66, 60)], IRON[2]); a.rect(66, 54, 89, 54, IRON[0]); a.rect(90, 43, 91, 54, IRON[0])
    a.rect(0, 47, 104, 53, STEEL[2]); a.rect(0, 47, 104, 51, STEEL[1]); a.rect(0, 48, 104, 48, STEEL[0]); a.rect(0, 53, 104, 53, STEEL[3])
    a.rect(97, 42, 101, 58, STEEL[2]); a.rect(97, 42, 98, 57, STEEL[0])
    disc(a, 109, 50, 14, 36, 6, RED, False); disc(a, 118, 50, 13, 33, 5, BLUE, False); disc(a, 125, 50, 9, 22, 4, YELLOW, False)
    el(a, 125, 50, 4, 6, STEEL[3]); a.rect(125, 47, 139, 53, STEEL[2]); a.rect(125, 47, 139, 51, STEEL[1]); a.rect(125, 48, 138, 48, STEEL[0]); el(a, 139, 50, 1, 3, STEEL[0])
    # a low rack of dumbbells running out of the picture
    a.tint(lambda d, v: d.polygon([(214, 100), (W, 100), (W, 119), (226, 119)], fill=v), '1f4a55', .4)
    a.tint(lambda d, v: d.polygon([(218, 141), (W, 141), (W, 149), (228, 149)], fill=v), '2b2736', .5)
    for x in (222, 338):
        beam(a, x, 96, 143, IRON, 7); a.rect(x - 3, 143, x + 11, 145, IRON[3])
    a.poly([(214, 88), (222, 82), (W, 82), (W, 88)], IRON[1])
    for x, r, t in ((228, 9, YELLOW), (258, 10, YELLOW), (290, 11, BLUE), (326, 12, RED), (364, 13, RED)):
        dumbbell(a, x, 87 - r, r, t)
    a.rect(212, 88, W, 95, IRON[2]); a.rect(212, 88, W, 89, IRON[0]); a.rect(212, 95, W, 96, IRON[3])
    return a


CX, CY = 40, 20


def rod(a, half, drop=0):
    for x in range(-half, half + 1):
        y = CY + round(drop * (abs(x) / half) ** 2)
        for k, c in enumerate((STEEL[0], STEEL[1], STEEL[3])):
            a.rect(CX + x, y - 1 + k, CX + x, y - 1 + k, c)


def pair(a, x, y, rx, ry, thick, tone):
    disc(a, CX - x, CY + y, rx, ry, thick, tone, False, -1); disc(a, CX + x, CY + y, rx, ry, thick, tone, False)


def heavy():
    a = Art(KEY)
    rod(a, 36, 4); pair(a, 23, 2, 5, 16, 3, RED); pair(a, 27, 2, 5, 14, 2, BLUE); pair(a, 30, 3, 3, 9, 2, YELLOW)
    for s in (-1, 1):
        a.rect(min(CX + s * 30, CX + s * 35), CY + 2, max(CX + s * 30, CX + s * 35), CY + 4, STEEL[1]); a.rect(min(CX + s * 30, CX + s * 35), CY + 2, max(CX + s * 30, CX + s * 35), CY + 2, STEEL[0])
    return a


def light():
    a = Art(KEY)
    rod(a, 29); pair(a, 23, 0, 4, 8, 3, PINK)
    for s in (-1, 1):
        a.rect(min(CX + s * 23, CX + s * 29), CY - 1, max(CX + s * 23, CX + s * 29), CY, STEEL[1])
    return a


def kettle():
    a = Art(KEY)
    kettlebell(a, CX, CY + 16, 8, GREEN)
    return a


def dumbbells():
    a = Art(KEY)
    for s in (-1, 1):
        x = CX + s * 16
        disc(a, x - s * 5, CY, 3, 6, 2, YELLOW, False, s)
        a.rect(x - 4, CY - 1, x + 4, CY + 1, STEEL[2]); a.rect(x - 4, CY - 1, x + 4, CY - 1, STEEL[0])
        disc(a, x + s * 6, CY, 3, 6, 2, YELLOW, False, s)
    return a


GEAR = (heavy, light, kettle, dumbbells)

if __name__ == '__main__':
    room().save('widget_gym')
    for i, f in enumerate(GEAR, 1):
        cut(f(), (0, 0, 80, 42), f'widget_gym_gear{i}')
