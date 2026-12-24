"""Draws the situation-comedy widget backgrounds as pixel art.

Run from the repo root: python tool/widget_bg/situation_pack.py
Drawn on a 367x172 grid, each dot 3px, cropped to 1100x514 (the widget card
ratio, 2.14), so circles stay round when the card stretches the picture.
"""
import math, os, random
from PIL import Image, ImageDraw, ImageFont

W, H, DOT = 367, 172, 3
OUT = 'tool/widget_bg/out'
PS = 'assets/fonts/PressStart2P-Regular.ttf'
GALMURI = 'assets/fonts/Galmuri11.ttf'  # Korean and Japanese; crisp at 12, 24


def hx(c):
    return tuple(int(c[i:i + 2], 16) for i in (0, 2, 4)) if isinstance(c, str) else tuple(c)


def mix(a, b, t):
    a, b = hx(a), hx(b)
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


class Art:
    def __init__(self, fill):
        self.im = Image.new('RGB', (W, H), hx(fill))
        self.d = ImageDraw.Draw(self.im)
        self.d.fontmode = '1'

    def rect(self, x0, y0, x1, y1, f=None, o=None):
        self.d.rectangle((x0, y0, x1, y1), fill=f and hx(f), outline=o and hx(o))

    def rr(self, x0, y0, x1, y1, r, f=None, o=None, w=1):
        self.d.rounded_rectangle((x0, y0, x1, y1), r, fill=f and hx(f), outline=o and hx(o), width=w)

    def el(self, x0, y0, x1, y1, f=None, o=None):
        self.d.ellipse((x0, y0, x1, y1), fill=f and hx(f), outline=o and hx(o))

    def poly(self, p, f, o=None):
        self.d.polygon(p, fill=hx(f), outline=o and hx(o))

    def line(self, p, f, w=1):
        self.d.line(p, fill=hx(f), width=w)

    def grad(self, x0, y0, x1, y1, a, b, steps=14):
        for y in range(y0, y1 + 1):
            t = round((y - y0) / max(1, y1 - y0) * steps) / steps
            self.line((x0, y, x1, y), mix(a, b, t))

    def tint(self, shape, color, alpha):
        """Blend a see-through color; shape(draw) paints a mask."""
        m = Image.new('L', (W, H), 0)
        md = ImageDraw.Draw(m)
        shape(md, round(alpha * 255))
        self.im.paste(Image.new('RGB', (W, H), hx(color)), (0, 0), m)

    def text(self, x, y, s, f, size=8, sh=None, off=1, center=False):
        font = ImageFont.truetype(PS, size)
        if center:
            x -= round((self.d.textlength(s, font=font) - size / 8) / 2)
        if sh:
            self.d.text((x + off, y + off), s, font=font, fill=hx(sh))
        self.d.text((x, y), s, font=font, fill=hx(f))

    def title(self, cy, s, f, sh=None, bold=True):
        """Centered 2x title: Latin in Press Start, Korean/Japanese in Galmuri."""
        if s.isascii():
            self.text(184, cy - 7, s, f, 16, sh, 1, True)
            return
        font = ImageFont.truetype(GALMURI, 24)
        x0, y0, x1, y1 = self.d.textbbox((0, 0), s, font=font)
        x, y = 184 - (x0 + x1) // 2, cy - (y0 + y1) // 2
        if sh:
            self.d.text((x + 2, y + 1), s, font=font, fill=hx(sh))
        for dx in ((0, 1) if bold else (0,)):
            self.d.text((x + dx, y), s, font=font, fill=hx(f))

    def save(self, name):
        big = self.im.resize((W * DOT, H * DOT), Image.NEAREST)
        os.makedirs(OUT, exist_ok=True)
        big.crop((0, 1, 1100, 515)).save(f'{OUT}/{name}.png', optimize=True)


def seed(a, x, y):
    """Sunflower seed, 9x13."""
    a.poly([(x + 4, y), (x + 8, y + 6), (x + 7, y + 10), (x + 4, y + 12), (x + 1, y + 10), (x, y + 6)], '4a3a3c', '2f2226')
    a.line((x + 3, y + 3, x + 2, y + 9), 'f4ead6')
    a.line((x + 5, y + 3, x + 6, y + 9), 'f4ead6')


def star(a, cx, cy, r, f, o, inner=.45, n=5):
    p = []
    for i in range(n * 2):
        q = r if i % 2 == 0 else r * inner
        t = -math.pi / 2 + i * math.pi / n
        p.append((round(cx + q * math.cos(t)), round(cy + q * math.sin(t))))
    a.poly(p, f, o)


def heart(a, x, y, f, o=None):
    rows = ['.##.##.', '#######', '#######', '.#####.', '..###..', '...#...']
    for j, r in enumerate(rows):
        for i, c in enumerate(r):
            if c == '#':
                a.d.point((x + i, y + j), hx(f))
    a.d.point((x + 1, y + 1), (255, 240, 244))


# ---------------------------------------------------------------- wanted
def wanted():
    rnd = random.Random(4)
    a = Art('a8683f')
    y = 0
    for n, h in enumerate([28, 30, 27, 30, 28, 29]):
        base = ['b57549', 'ad6c42', 'ba7b4e', 'a9683f', 'b37347', 'ab6b42'][n]
        a.grad(0, y, W, y + h - 1, mix(base, 'ffd9a0', .10), mix(base, '6b3a26', .12), 6)
        a.line((0, y, W, y), mix(base, 'ffe0b0', .35))
        a.line((0, y + h - 1, W, y + h - 1), '6d3f29')
        a.line((0, y + h - 2, W, y + h - 2), mix(base, '6d3f29', .45))
        for _ in range(16):
            gx, gy, l = rnd.randrange(W), y + rnd.randrange(4, h - 4), rnd.randrange(10, 42)
            a.line((gx, gy, gx + l, gy), mix(base, '6d3f29', .28))
            if rnd.random() < .5:
                a.line((gx + l + 1, gy + 1, gx + l + 10, gy + 1), mix(base, '6d3f29', .2))
        jx = [38, 330, 24, 338, 50, 318][n]
        a.line((jx, y + 1, jx, y + h - 2), '7d4a30')
        for k in (-4, 4):
            a.rect(jx + k, y + h // 2, jx + k + 1, y + h // 2 + 1, '5b3424')
        y += h
    # paper with torn edges, shadow first
    x0, y0, x1, y1 = 20, 4, 346, 167
    edge = []
    def run(p, q, dx, dy):
        n = 34 if dx else 22
        for i in range(n):
            t = i / n
            j = rnd.choice([0, 0, 1, 2, 0, 1])
            edge.append((round(p[0] + (q[0] - p[0]) * t) + (j * dy if dy else 0), round(p[1] + (q[1] - p[1]) * t) + (j * dx if dx else 0)))
    run((x0, y0), (x1, y0), 1, 0)
    run((x1, y0), (x1, y1), 0, -1)
    run((x1, y1), (x0, y1), -1, 0)
    run((x0, y1), (x0, y0), 0, 1)
    a.tint(lambda d, v: d.polygon([(p[0] + 4, p[1] + 4) for p in edge], fill=v), '3d1f18', .45)
    a.poly(edge, 'f3dcaa', '7a4b30')
    m = Image.new('L', (W, H), 0)
    ImageDraw.Draw(m).polygon(edge, fill=255)
    for px in range(x0, x1 + 1):
        for py in range(y0, y1 + 1):
            if m.getpixel((px, py)) and a.im.getpixel((px, py)) == hx('f3dcaa'):
                e = min(px - x0, x1 - px, py - y0, y1 - py)
                if e < 3:
                    a.im.putpixel((px, py), hx('d9b47c'))
                elif e < 6:
                    a.im.putpixel((px, py), hx('e8cb94'))
    # title, with a sheriff badge on each side
    a.text(184, 10, 'WANTED', '5a2f23', 24, 'd6a768', 2, True)
    for bx in (76, 290):
        star(a, bx + 1, 23, 12, 'c89a63', 'c89a63', .55)
        star(a, bx, 21, 12, 'f2bd4b', '6b3f20', .55)
        for i in range(5):
            t = -math.pi / 2 + i * 2 * math.pi / 5
            cx, cy = round(bx + 11 * math.cos(t)), round(21 + 11 * math.sin(t))
            a.el(cx - 2, cy - 2, cx + 2, cy + 2, 'ffd977', '6b3f20')
        heart(a, bx - 3, 19, 'd9584f')
    # photo area: as large as the paper allows, the widget is small
    a.rect(32, 37, 334, 150, '7a4b30')
    a.rect(34, 39, 332, 148, 'c89a63')
    a.grad(36, 41, 330, 146, 'fff3d2', 'f6dfb0', 10)
    for k in range(7):  # height chart lines, a mugshot joke
        yy = 51 + k * 14
        a.line((36, yy, 330, yy), 'ecd2a0')
        n = 9 if k % 2 else 16
        a.line((36, yy, 36 + n, yy), 'c89a63')
        a.line((330 - n, yy, 330, yy), 'c89a63')
    # reward
    a.text(116, 155, 'REWARD', '7c3526', 8)
    seed(a, 172, 152)
    a.text(188, 155, 'x999,999', '7c3526', 8)
    # nails
    for nx, ny in [(35, 15), (331, 15), (38, 158), (328, 158)]:
        a.el(nx - 2, ny - 2, nx + 3, ny + 3, '8d96a5', '3f3a48')
        a.rect(nx - 1, ny - 1, nx, ny, 'eef2f8')
    a.save('widget_wanted')


# ---------------------------------------------------------------- claw machine
def plush(a, kind, x, y, c):
    """Round plush head about 25 wide, centered on x, top at y."""
    o = mix(c, '5b2f55', .68)
    lt = mix(c, 'ffffff', .5)
    if kind == 'bunny':
        for s in (-7, 3):
            a.rr(x + s, y - 13, x + s + 5, y + 6, 3, c, o); a.line((x + s + 2, y - 9, x + s + 2, y), 'ffc2cf', 2)
    if kind == 'bear':
        for s in (-12, 4):
            a.el(x + s, y - 4, x + s + 9, y + 5, c, o); a.el(x + s + 3, y - 1, x + s + 6, y + 2, lt)
    if kind == 'cat':
        a.poly([(x - 11, y + 7), (x - 10, y - 5), (x - 2, y + 2)], c, o)
        a.poly([(x + 11, y + 7), (x + 10, y - 5), (x + 2, y + 2)], c, o)
    a.el(x - 12, y, x + 12, y + 22, c, o)
    a.d.arc((x - 10, y + 2, x + 10, y + 20), 190, 265, fill=lt, width=2)
    if kind == 'chick':
        a.poly([(x - 3, y + 11), (x + 3, y + 11), (x, y + 14)], 'f59a3c')
        a.line((x, y, x + 2, y - 4), o)
    else:
        a.rect(x - 1, y + 11, x + 1, y + 12, '6b3b4a')
        a.im.putpixel((x - 2, y + 14), hx('6b3b4a')); a.im.putpixel((x + 2, y + 14), hx('6b3b4a')); a.im.putpixel((x, y + 13), hx('6b3b4a'))
    for s in (-6, 5):
        a.rect(x + s, y + 8, x + s + 1, y + 10, '4a2c40')
        a.im.putpixel((x + s, y + 8), (255, 255, 255))
        a.rect(x + s - 2, y + 13, x + s + 1, y + 14, 'ff9fb2')


def capsule(a, x, y, c):
    a.el(x - 8, y - 8, x + 8, y + 8, 'fff8fb', '7b4a72')
    a.d.pieslice((x - 7, y - 7, x + 7, y + 7), 0, 180, fill=hx(c))
    a.line((x - 7, y, x + 7, y), '7b4a72'); a.line((x - 4, y - 4, x - 2, y - 5), 'ffffff', 2)


def claw():
    a = Art('f79bb8')
    ol = '6e3560'
    a.grad(0, 0, W, H, 'ffb1c8', 'f084a8', 10)
    # marquee
    a.grad(0, 0, W, 19, 'ff8fb3', 'f2719c', 6)
    a.line((0, 20, W, 20), ol); a.line((0, 1, W, 1), 'ffd3e0')
    for i, x in enumerate(range(28, 345, 13)):
        if 122 < x < 245:
            continue
        c = ['fff2a8', 'ffffff'][i % 2]
        a.tint(lambda d, v: d.ellipse((x - 5, 5, x + 5, 15), fill=v), 'fff2a8', .35)
        a.el(x - 3, 7, x + 3, 13, c, 'b7446f')
    a.rr(126, 3, 241, 17, 5, 'fff7dc', ol)
    a.text(184, 6, 'LUCKY CLAW', 'e0517f', 8, None, 0, True)
    heart(a, 131, 7, 'f2719c'); heart(a, 230, 7, 'f2719c')
    # window
    a.rr(12, 23, 354, 139, 7, 'fff0f5', ol)
    a.rr(15, 26, 351, 136, 5, 'a85a90', ol)
    a.grad(17, 28, 349, 134, 'cfe9ff', 'f3dcfb', 14)
    # back wall pattern + side panes for depth
    for j, y in enumerate(range(44, 112, 17)):
        for x in range(36 + (j % 2) * 14, 336, 28):
            c = mix('ffffff', 'dfe4ff', .25)
            a.line((x - 1, y, x + 1, y), c); a.line((x, y - 1, x, y + 1), c)
    a.poly([(17, 28), (30, 36), (30, 118), (17, 134)], 'b9d6f5'); a.line((30, 36, 30, 118), '9dbfe6')
    a.poly([(349, 28), (336, 36), (336, 118), (349, 134)], 'c5c9f0'); a.line((336, 36, 336, 118), 'a9aee0')
    a.poly([(17, 28), (349, 28), (336, 36), (30, 36)], '9cc3ec')
    # rail and claw
    a.rect(24, 30, 342, 34, 'e6ebf5', '5d5a80'); a.line((26, 31, 340, 31), 'ffffff')
    cx = 262
    a.rr(cx - 15, 28, cx + 15, 40, 3, 'ffd05e', ol); a.line((cx - 12, 30, cx + 12, 30), 'fff0b5')
    a.rect(cx - 1, 41, cx + 1, 56, 'c5cbdc'); a.line((cx - 2, 41, cx - 2, 56), '5d5a80'); a.line((cx + 2, 41, cx + 2, 56), '5d5a80')
    a.rr(cx - 9, 56, cx + 9, 66, 4, 'e6ebf5', '4f4a70'); a.line((cx - 6, 58, cx + 2, 58), 'ffffff')
    a.rect(cx - 3, 61, cx + 3, 63, 'f2719c')
    for s in (-1, 1):
        p = [(cx + s * 7, 66), (cx + s * 15, 75), (cx + s * 14, 85), (cx + s * 7, 91)]
        a.line(p, '4f4a70', 5); a.line(p, 'd5dbea', 3)
        a.line([(cx + s * 8, 67), (cx + s * 15, 75)], 'ffffff')
    a.line((cx, 67, cx, 83), '4f4a70', 5); a.line((cx, 67, cx, 82), 'c5cbdc', 3)
    # plush pile, back row darker
    kinds = ['bear', 'bunny', 'cat', 'chick']
    cols = ['e9b98c', 'fff1f4', 'c9b3ee', 'ffe07a', 'ffb3c7', 'a9dcc8', 'a9cdf5']
    for i, x in enumerate(range(32, 345, 25)):
        dip = round(8 * math.sin((x - 20) / 330 * math.pi))
        plush(a, 'plain', x, 106 + dip, mix(cols[(i * 3 + 1) % 7], '9a7fc0', .3))
    for i, x in enumerate(range(33, 345, 30)):
        dip = round(6 * math.sin((x - 20) / 330 * math.pi))
        c = cols[(i * 2) % 7]
        k = 'chick' if c == 'ffe07a' else ['bear', 'bunny', 'cat'][i % 3]
        plush(a, k, x, 113 + dip, c)
    for x, c in [(48, '7ec8f0'), (108, 'ff8fae'), (168, 'ffd05e'), (228, '9ad8a8'), (318, 'ff8fae')]:
        capsule(a, x, 131, c)
    # glass shine
    for x, w in [(44, 16), (66, 5), (300, 11)]:
        a.tint(lambda d, v: d.polygon([(x + 34, 29), (x + 34 + w, 29), (x + w - 16, 104), (x - 16, 104)], fill=v), 'ffffff', .26)
    # window frame again: hides what spills under the glass
    a.rect(0, 137, W, H, 'f084a8')
    a.d.arc((12, 125, 26, 139), 90, 180, fill=hx(ol))
    a.grad(0, 140, W, H, 'ffa9c3', 'e8749c', 8)
    a.rect(17, 135, 349, 136, ol); a.rect(14, 137, 352, 138, 'fff0f5'); a.line((0, 139, W, 139), ol)
    a.line((0, 140, W, 140), 'ffd3e0')
    # joystick
    a.rr(40, 157, 84, 168, 4, 'fff0f5', ol); a.rect(60, 149, 64, 160, 'c5cbdc', '4f4a70')
    a.el(54, 141, 69, 155, 'f0486f', '7a2146'); a.rect(58, 144, 60, 146, 'ffc3d0')
    a.el(56, 157, 68, 162, '6e3560')
    # buttons
    for x, c, dk in [(104, 'ffd05e', 'c98a2c'), (128, '7ec8f0', '4585b5')]:
        a.el(x - 9, 149, x + 9, 164, dk, ol); a.el(x - 9, 146, x + 9, 160, c, ol); a.line((x - 5, 149, x, 148), 'ffffff', 2)
    # prize door
    a.rr(150, 145, 217, 168, 4, 'fff0f5', ol); a.rr(154, 149, 213, 168, 3, '7d3f74', ol)
    a.grad(156, 151, 211, 166, '5e2d5c', '94518a', 5); a.text(184, 155, 'PRIZE', 'ffd8e6', 8, None, 0, True)
    # coin slot
    a.rr(238, 146, 266, 167, 3, 'd5dbea', '4f4a70'); a.line((241, 148, 263, 148), 'ffffff')
    a.rect(250, 151, 253, 162, '4f4a70')
    a.el(276, 147, 295, 166, 'ffd05e', '8a5a24'); a.el(279, 150, 292, 163, 'ffe493', 'd99a37'); heart(a, 282, 154, 'e0863a')
    for i, x in enumerate((310, 324)):
        star(a, x, 157 - i * 4, 6, 'fff2a8', 'c14f7c')
    a.save('widget_claw')


# ---------------------------------------------------------------- news
def news():
    rnd = random.Random(12)
    a = Art('24366f')
    a.grad(0, 0, W, 130, '2b3f86', '4a69b8', 14)
    # side panels
    for s in (0, 1):
        X = (lambda v: v) if s == 0 else (lambda v: W - 1 - v)
        a.poly([(X(0), 0), (X(46), 0), (X(38), 130), (X(0), 130)], '32498f')
        for k in range(4):
            x = 6 + k * 10
            a.line((X(x), 0, X(x - 1), 130), '3f5aa6', 2)
        a.line((X(46), 0, X(38), 130), '8fd3ff', 2); a.line((X(48), 0, X(40), 130), '20306a')
    # video wall with night city
    a.rr(56, 12, 310, 107, 5, '18244f', '101838'); a.rr(59, 15, 307, 104, 3, '18244f', '6f8fd6')
    a.grad(61, 17, 305, 102, '35459a', 'f0a6b4', 16)
    for _ in range(26):
        a.im.putpixel((rnd.randrange(64, 303), rnd.randrange(19, 52)), hx('e8ecff'))
    a.el(268, 24, 284, 40, 'fff0c0'); a.el(272, 28, 275, 31, 'f2d99a'); a.el(277, 33, 279, 35, 'f2d99a')
    for lay, (c, lo, hi) in enumerate([('8a78b8', 58, 76), ('5a5594', 68, 90)]):
        x = 61
        while x < 305:
            w = rnd.randrange(11, 22); t = rnd.randrange(lo, hi); e = min(x + w, 305)
            a.rect(x, t, e, 102, c); a.line((x, t, e, t), mix(c, 'ffffff', .3))
            if rnd.random() < .3:
                a.line(((x + e) // 2, t - 6, (x + e) // 2, t), c)
            if lay:
                for yy in range(t + 4, 100, 5):
                    for xx in range(x + 3, e - 2, 4):
                        if rnd.random() < .5:
                            a.rect(xx, yy, xx + 1, yy + 1, 'ffdf8f')
            x += w + 1
    # tower
    a.rect(99, 40, 101, 72, '4a4680'); a.rr(95, 48, 105, 55, 2, 'ffd98a', '4a4680'); a.line((100, 30, 100, 40), '4a4680'); a.rect(99, 28, 101, 30, 'ff6470')
    a.tint(lambda d, v: d.polygon([(200, 17), (222, 17), (180, 102), (158, 102)], fill=v), 'ffffff', .10)
    # stage floor
    a.grad(0, 112, W, H, '6f8fd6', '3a5199', 8); a.line((0, 111, W, 111), 'bfe6ff'); a.line((0, 112, W, 112), '8fd3ff')
    for x in range(-60, 430, 44):
        a.line((183 + (x - 183) * .72, 113, x, 134), '86a4e4')
    a.tint(lambda d, v: d.ellipse((92, 112, 275, 134), fill=v), 'e6f6ff', .30)
    # spotlights
    for x in (84, 150, 216, 282):
        a.tint(lambda d, v: d.polygon([(x - 5, 12), (x + 5, 12), (x + 22, 110), (x - 22, 110)], fill=v), 'fff6d0', .09)
    a.rect(0, 2, W, 5, '2a3158', '141a3a'); a.line((0, 3, W, 3), '59649a')
    for x in (84, 150, 216, 282):
        a.rect(x - 1, 5, x + 1, 7, '141a3a'); a.rr(x - 7, 6, x + 7, 14, 2, '4a5284', '141a3a'); a.rect(x - 5, 13, x + 5, 15, 'fff3bd', '141a3a')
    # LIVE badge
    a.rr(9, 14, 53, 29, 3, 'e8374a', '6e1230'); a.line((12, 16, 50, 16), 'ff8a94')
    a.el(12, 19, 17, 24, 'ffffff'); a.text(20, 18, 'LIVE', 'ffffff', 8)
    # studio camera, right
    a.line((336, 92, 325, 125), '1b2145', 3); a.line((336, 92, 347, 125), '1b2145', 3); a.line((336, 92, 336, 122), '1b2145', 3)
    a.rr(322, 68, 354, 92, 3, '4a5284', '141a3a'); a.line((325, 70, 351, 70), '8791c9')
    a.rect(313, 73, 322, 87, '2a3158', '141a3a'); a.rect(309, 71, 313, 89, '4a5284', '141a3a'); a.rect(310, 76, 311, 80, 'bfe6ff')
    a.el(326, 57, 339, 70, '596299', '141a3a'); a.el(338, 57, 351, 70, '596299', '141a3a')
    a.el(331, 62, 334, 65, '141a3a'); a.el(343, 62, 346, 65, '141a3a'); a.rect(346, 75, 349, 78, 'ff4a5a'); a.rect(327, 76, 341, 87, '363e70')
    # microphone, left
    a.line((26, 84, 26, 122), '141a3a', 3); a.line((26, 84, 26, 121), '8791c9'); a.el(15, 119, 37, 126, '4a5284', '141a3a')
    a.rect(19, 74, 33, 84, 'e8374a', '6e1230'); a.rect(24, 77, 28, 81, 'ffffff')
    a.rr(20, 55, 32, 74, 6, '596299', '141a3a')
    for yy in range(59, 72, 3):
        for xx in range(22 + yy % 2, 31, 2):
            a.im.putpixel((xx, yy), hx('a9b3e6'))
    # lower third
    a.tint(lambda d, v: d.rectangle((0, 130, W, 134), fill=v), '101838', .35)
    a.poly([(14, 121), (145, 121), (139, 135), (14, 135)], 'ffd23f', '6e1230'); a.line((16, 122, 143, 122), 'fff0a6')
    a.text(20, 125, 'BREAKING NEWS', '7a1430', 8)
    a.grad(0, 135, W, 161, 'f04a5a', 'c4213f', 8); a.line((0, 135, W, 135), '6e1230'); a.line((0, 136, W, 136), 'ff929a')
    a.rect(0, 161, W, 171, 'fff6f2'); a.line((0, 161, W, 161), '6e1230'); a.line((0, 162, W, 162), 'e9d3d3')
    for x in range(34, 340, 12):
        a.rect(x, 166, x + (5 if x // 12 % 3 else 1), 167, 'eeb4b8')
    a.save('widget_news')


# ---------------------------------------------------------------- elevator cctv
def cctv():
    rnd = random.Random(3)
    ol = '2c3340'
    a = Art('8e97a3')
    # room seen from a high corner camera: back wall, side walls, floor
    bl, br, bt, bb = 84, 283, 16, 92
    a.poly([(0, 0), (W, 0), (br, bt), (bl, bt)], '6b7480')
    a.poly([(0, 0), (bl, bt), (bl, bb), (0, 150)], '98a1ad')
    a.poly([(W, 0), (br, bt), (br, bb), (W, 150)], '87909d')
    a.poly([(bl, bb), (br, bb), (W, 150), (W, H), (0, H), (0, 150)], 'a9b0b9')
    # ceiling lights
    a.poly([(120, 3), (247, 3), (232, 12), (135, 12)], 'eef3f6', ol)
    # floor tiles
    def fl(u, v):  # u across 0..1, v depth 0..1
        t = v ** 1.35
        y = bb + (190 - bb) * t
        k = (y - bb) / (150 - bb)
        return (round(bl - bl * k + ((br - bl) + (W - br + bl) * k) * u), round(y))
    for i in range(10):
        for j in range(6):
            p = [fl(i / 10, j / 6), fl((i + 1) / 10, j / 6), fl((i + 1) / 10, (j + 1) / 6), fl(i / 10, (j + 1) / 6)]
            a.poly(p, 'b7bec6' if (i + j) % 2 else '9aa2ad')
    # back wall: two steel doors
    a.grad(bl, bt, br, bb, 'c3cad2', 'a3acb7', 10)
    a.rect(104, 24, 263, bb, '78818e', ol)
    for x0, x1 in ((107, 182), (185, 260)):
        a.grad(x0, 27, x1, bb, 'd9dfe5', 'b0b8c2', 10)
        for x in range(x0 + 6, x1 - 2, 8):
            a.line((x, 27, x, bb), 'c6cdd5')
        a.tint(lambda d, v: d.polygon([(x0 + 36, 27), (x0 + 50, 27), (x0 + 26, bb), (x0 + 12, bb)], fill=v), 'ffffff', .35)
    a.rect(183, 27, 184, bb, ol)
    a.rect(bl, bb, br, bb + 1, '5b6470'); a.rect(104, bb - 1, 263, bb + 3, '6b7480', ol)
    # floor number display
    a.rr(168, 14, 199, 25, 2, '1f2530', ol); a.poly([(173, 21), (179, 21), (176, 17)], 'e6eef0'); a.text(185, 16, '7', 'e6eef0', 8)
    # left wall: mirror and handrail
    a.poly([(16, 35), (68, 34), (68, 72), (16, 89)], '5b6470', ol)
    a.poly([(19, 38), (65, 37), (65, 70), (19, 85)], 'cfd8df')
    a.poly([(33, 38), (45, 38), (31, 81), (19, 85), (19, 76)], 'e6edf1'); a.poly([(51, 38), (55, 38), (42, 77), (38, 78)], 'e6edf1')
    a.line((4, 113, 78, 80), ol, 5); a.line((4, 113, 78, 80), 'd3dae1', 3); a.line((4, 112, 78, 79), 'f3f6f8')
    # right wall: notice + button panel + handrail
    a.poly([(299, 31), (326, 31), (326, 79), (299, 70)], 'cdd4db', ol)
    a.poly([(302, 34), (323, 34), (323, 41), (302, 41)], '1f2530')
    a.rect(310, 37, 315, 38, 'e6eef0')
    for r in range(4):
        for c in range(2):
            x, y = 304 + c * 10, 44 + r * 7 + (r - 1) * c // 2
            a.el(x, y, x + 5, y + 5, 'fbfdfd' if (r, c) == (1, 1) else '8a94a0', ol)
    a.poly([(335, 32), (353, 32), (353, 78), (335, 74)], 'f2f5f6', ol)
    a.poly([(344, 36), (350, 48), (338, 48)], '5b6470'); a.rect(344, 40, 344, 44, 'f2f5f6'); a.rect(344, 46, 344, 46, 'f2f5f6')
    for y in (54, 59, 64):
        a.line((339, y, 349, y + (y - 51) // 8), 'a5aeb8')
    a.line((290, 80, 363, 113), ol, 5); a.line((290, 80, 363, 113), 'd3dae1', 3); a.line((290, 79, 363, 112), 'f3f6f8')
    # wall corners
    for p in ([(0, 0), (bl, bt), (bl, bb), (0, 150)], [(W, 0), (br, bt), (br, bb), (W, 150)]):
        a.line(p, '59626f')
    a.line((bl, bt, br, bt), '59626f')
    # lost sunflower seeds on the floor
    for x, y in [(74, 128), (90, 133), (286, 126)]:
        seed(a, x, y)
    # camera look: vignette, grain, scanlines
    px = a.im.load()
    for y in range(H):
        for x in range(W):
            d = math.hypot((x - W / 2) / (W / 2), (y - H / 2) / (H / 2))
            k = 1 - .42 * max(0, d - .62)
            if y % 3 == 0:
                k *= .95
            k += rnd.choice([-.018, 0, 0, .018])
            r, g, b = px[x, y]
            px[x, y] = tuple(max(0, min(255, round(v * k))) for v in (r * .97, g, b * 1.0))
    # overlay
    w, sh = 'ffffff', '2c3340'
    for x, y, sx, sy in [(13, 11, 1, 1), (353, 11, -1, 1), (13, 160, 1, -1), (353, 160, -1, -1)]:
        for off, c in ((1, sh), (0, w)):
            a.line((x + off, y + off, x + 24 * sx + off, y + off), c, 1)
            a.line((x + off, y + off, x + off, y + 20 * sy + off), c, 1)
    a.el(20, 17, 28, 25, 'ff3b46', '5a1420'); a.rect(22, 19, 23, 20, 'ffc0c4')
    a.text(33, 18, 'REC', w, 8, sh)
    a.text(296, 18, 'CAM 07', w, 8, sh)
    a.text(20, 147, 'ELEVATOR', w, 8, sh)
    a.text(280, 147, 'AM 03:07', w, 8, sh)
    a.save('widget_cctv')


# ---------------------------------------------------------------- shared
def big_heart(a, x, y, f, o, shine=True, k=1):
    """Outlined heart, 13x12 dots (times k), top-left at x, y."""
    rows = ['..ooo...ooo..', '.offfo.offfo.', 'offfffofffffo', 'offfffffffffo', 'offfffffffffo', '.offfffffffo.',
            '..offfffffo..', '...offfffo...', '....offfo....', '.....ofo.....', '......o......']
    for j, r in enumerate(rows):
        for i, c in enumerate(r):
            if c != '.':
                a.rect(x + i * k, y + j * k, x + i * k + k - 1, y + j * k + k - 1, o if c == 'o' else f)
    if shine:
        a.rect(x + 3 * k, y + 2 * k, x + 4 * k - 1 + k, y + 3 * k - 1, 'ffffff')
        a.rect(x + 2 * k, y + 3 * k, x + 3 * k - 1, y + 4 * k - 1, 'ffffff')


def stamp(a, cx, cy, lines, color, w, h, up=1, alpha=.9):
    """Rubber stamp, tilted by stepping 8-dot columns so letters stay crisp."""
    m = Image.new('L', (w + 40, h + 40), 0)
    d = ImageDraw.Draw(m)
    d.fontmode = '1'
    v = round(alpha * 255)
    d.rounded_rectangle((20, 20, 20 + w, 20 + h), 4, outline=v, width=2)
    font = ImageFont.truetype(PS, 8)
    for i, t in enumerate(lines):
        tw = d.textlength(t, font=font) - 1
        d.text((20 + round((w - tw) / 2 / 8) * 8, 21 + round((h - len(lines) * 10 + 2) / 2) + i * 10), t, font=font, fill=v)
    t = Image.new('L', m.size, 0)
    n = math.ceil(m.width / 8)
    for i in range(n):
        col = m.crop((i * 8 + 4 - 8, 0, i * 8 + 4, m.height))
        t.paste(col, (i * 8 - 4, -up * (i - n // 2)))
    m = t
    a.im.paste(Image.new('RGB', m.size, hx(color)), (cx - m.width // 2, cy - m.height // 2), m)


def petal(a, x, y, c='ffc4d6'):
    a.rect(x, y, x + 2, y + 1, c)
    a.rect(x + 1, y + 2, x + 3, y + 2, mix(c, 'e58aa8', .4))


# ---------------------------------------------------------------- dating sim
def lovesim():
    rnd = random.Random(8)
    a = Art('ffd9e2')
    a.grad(0, 0, W, 96, '9fc6f5', 'ffe3dc', 16)
    a.tint(lambda d, v: d.ellipse((150, 40, 250, 130), fill=v), 'fff4d0', .45)
    for cx, cy, s in [(120, 44, 1), (250, 38, 1.2), (196, 62, .8)]:
        sky = a.im.copy()
        for dx, dy, r in [(-14, 2, 7), (-4, -3, 10), (9, 0, 8), (18, 3, 5)]:
            a.el(cx + dx * s - r * s, cy + dy * s - r * s, cx + dx * s + r * s, cy + dy * s + r * s, 'ffffff')
        cut = (0, round(cy + 4 * s), W, H)
        a.im.paste(sky.crop(cut), cut[:2])
    # school
    a.rect(112, 74, 256, 112, 'f7e6d6', '9b7f93'); a.rect(110, 70, 258, 75, 'c98d95', '9b7f93')
    a.rect(166, 58, 202, 112, 'fff1e2', '9b7f93'); a.poly([(162, 59), (184, 46), (206, 59)], 'd99aa2', '9b7f93')
    a.el(178, 62, 190, 74, 'ffffff', '9b7f93'); a.line((184, 65, 184, 68, 187, 68), '7a6078')
    for x in list(range(118, 162, 11)) + list(range(208, 250, 11)):
        for y in (80, 95):
            a.rect(x, y, x + 6, y + 8, 'a9d3f2', '9b7f93'); a.line((x + 1, y + 1, x + 3, y + 1), 'ffffff')
    a.rect(177, 92, 191, 112, 'b77f86', '9b7f93'); a.line((184, 93, 184, 111), '9b7f93')
    # ground and path
    a.grad(0, 108, W, H, 'b5dba0', '8cc089', 6)
    a.poly([(172, 112), (196, 112), (262, W), (106, W)], 'fbe3cf'); a.line((172, 112, 106, 212), 'dcb8a6'); a.line((196, 112, 262, 212), 'dcb8a6')
    for x in range(0, W, 9):
        a.rr(x - 3, 101 + (x // 9) % 2 * 2, x + 9, 113, 4, '9acb8c') if not 104 < x < 254 else None
    # cherry trees at both sides
    for s in (0, 1):
        X = (lambda v: v) if s == 0 else (lambda v: W - 1 - v)
        a.poly([(X(18), 126), (X(24), 60), (X(34), 60), (X(38), 126)], '8a5a5c', '5d3a48')
        a.line((X(30), 72, X(58), 48), '5d3a48', 6); a.line((X(30), 72, X(58), 48), '8a5a5c', 4)
        blobs = [(10, 20, 26), (40, 26, 24), (68, 34, 19), (4, 50, 20), (30, 46, 18), (84, 22, 14), (62, 14, 20)]
        for col, dy, sh in (('e58fae', 3, 1), ('ffb3cb', 0, 0), ('ffcfdf', -5, -5)):
            for bx, by, r in blobs:
                q = r + sh
                x0, x1 = sorted((X(bx - q), X(bx + q)))
                a.el(x0, by + dy - q * .8, x1, by + dy + q * .8, col)
        for _ in range(60):
            bx, by, r = rnd.choice(blobs)
            t, q = rnd.random() * 6.28, rnd.random() * r
            x, y = round(X(bx + q * math.cos(t))), round(by + q * .75 * math.sin(t))
            if 0 <= x < W - 1 and 0 <= y < H - 1:
                a.rect(x, y, x + 1, y + 1, rnd.choice(['fff0f5', 'f59ab8', 'ffffff']))
    for _ in range(30):
        petal(a, rnd.randrange(20, 345), rnd.randrange(50, 122), rnd.choice(['ffc4d6', 'ffb0c8', 'fff0f5']))
    # affection gauge
    a.rr(16, 9, 124, 27, 6, 'fff7fa', '9a4a72'); a.line((21, 11, 119, 11), 'ffffff')
    for i in range(5):
        big_heart(a, 23 + i * 19, 13, 'ff6f97' if i < 4 else 'ffe3ec', '9a4a72', i < 4)
    a.rr(286, 9, 350, 27, 6, 'fff7fa', '9a4a72'); a.text(319, 15, 'DAY 100', 'e0517f', 8, None, 0, True)
    # dialogue window: name tag and lines stay empty for the user's words
    a.tint(lambda d, v: d.rounded_rectangle((15, 129, 356, 168), 8, fill=v), '6b3358', .3)
    a.rr(13, 126, 353, 165, 8, 'fff4f8', '9a4a72'); a.rr(15, 128, 351, 163, 6, 'fff4f8', 'ffa3bf')
    a.grad(20, 131, 346, 160, 'fffafc', 'ffe9f1', 6)
    a.rr(26, 118, 92, 132, 5, 'ff7fa3', '9a4a72'); a.line((30, 120, 88, 120), 'ffc1d3')
    for x in (43, 55, 67):
        heart(a, x, 123, 'ffffff')
    a.poly([(334, 153), (342, 153), (338, 158)], 'ff6f97')
    a.save('widget_lovesim')


# ---------------------------------------------------------------- fighting game
def fight():
    rnd = random.Random(21)
    a = Art('d9483f')
    cx, cy = 183, 74
    def split(y):  # jagged border between the two sides
        k = (y % 34)
        return round(200 - y * .2 + (k * .7 if k < 17 else (34 - k) * .7) - 6)
    for y in range(H):
        for x in range(W):
            t = math.atan2(y - cy, x - cx)
            ray = int((t + math.pi) / (2 * math.pi) * 44) % 2
            far = min(1, math.hypot(x - cx, (y - cy) * 1.5) / 210)
            far = round(far * 9) / 9
            c = mix('ffb45c', 'c9353f', far) if x < split(y) else mix('7fd4ff', '3a4fb8', far)
            a.im.putpixel((x, y), mix(c, 'ffffff', .10) if ray else c)
    for off, c in ((5, '3a1d4a'), (3, 'ffd23f'), (1, 'ffffff')):
        for y in range(H):
            a.line((split(y) - off, y, split(y) + off, y), c)
    # stage floor
    for y in range(128, H):
        for x in range(W):
            c = a.im.getpixel((x, y))
            left = x < split(y)
            u = (x - cx) / (1 + (y - 128) / 34)
            base = ('7c2a45' if left else '2c2f72')
            if int((u + 400) // 24) % 2 == int(math.sqrt(max(0, y - 128)) // 1.7) % 2:
                base = mix(base, 'ffffff', .13)
            a.im.putpixel((x, y), hx(base))
    a.rect(0, 126, W, 128, 'ffd98a', '3a1d4a')
    # sparks
    for _ in range(26):
        x, y = rnd.randrange(12, 355), rnd.randrange(36, 122)
        if abs(x - cx) > 40:
            s = rnd.choice([1, 2])
            a.line((x - s, y, x + s, y), 'fff2b0'); a.line((x, y - s, x, y + s), 'fff2b0')
    # health bars
    for s in (0, 1):
        X = (lambda v: v) if s == 0 else (lambda v: W - 1 - v)
        def bar(x0, y0, x1, y1, f, o=None):
            p, q = sorted((X(x0), X(x1))); a.rect(p, y0, q, y1, f, o)
        bar(17, 11, 160, 26, 'fff6e0', '3a1d4a'); bar(20, 14, 157, 23, '6e1f3c', '3a1d4a')
        life = 34 if s == 0 else 66
        p, q = sorted((X(life), X(156)))
        a.grad(p, 15, q, 22, 'fff08a', 'f5a623', 5); a.line((p, 16, q, 16), 'fffbd8')
        p, q = sorted((X(life - 12), X(life - 1))); a.rect(p, 15, q, 22, 'f0486f')
        a.text(20 if s == 0 else 331, 30, '1P' if s == 0 else '2P', 'fff6e0', 8, '3a1d4a')
        for i in range(2):
            star(a, X(152 - i * 14), 34, 5, 'ffd23f' if i == s else '6e5a86', '3a1d4a')
    a.rr(164, 7, 203, 30, 4, '3a1d4a', 'ffffff'); a.text(184, 11, '99', 'ffd23f', 16, 'c2472f', 1, True)
    # VS
    a.tint(lambda d, v: d.ellipse((138, 48, 230, 116), fill=v), 'ffffff', .22)
    for dx in (-3, -2, 0, 2, 3):
        for dy in (-3, -2, 0, 2, 3, 5):
            a.text(149 + dx, 64 + dy, 'V', '3a1d4a', 32); a.text(185 + dx, 72 + dy, 'S', '3a1d4a', 32)
    a.text(149, 66, 'V', 'b32b3a', 32); a.text(149, 64, 'V', 'ff5a52', 32)
    a.text(185, 74, 'S', '2b56b8', 32); a.text(185, 72, 'S', '5cc4ff', 32)
    # FIGHT!
    for dx in (-2, 0, 2):
        for dy in (-2, 0, 2, 3):
            a.text(136 + dx, 145 + dy, 'FIGHT!', '3a1d4a', 16)
    a.text(136, 146, 'FIGHT!', 'e8752f', 16); a.text(136, 145, 'FIGHT!', 'ffe066', 16)
    a.save('widget_fight')


# ---------------------------------------------------------------- virtual pet
def pet():
    a = Art('d6e8b4')
    a.grad(0, 0, W, H, 'd9eab8', 'c1d99d', 10)
    for x in range(1, W, 3):  # LCD dots
        a.tint(lambda d, v: d.line((x, 0, x, H), fill=v), 'ffffff', .10)
    for y in range(1, H, 3):
        a.tint(lambda d, v: d.line((0, y, W, y), fill=v), 'ffffff', .10)
    k, dim = '4a5f3e', 'a5bf86'
    # icon rows on the screen
    a.line((14, 28, 352, 28), k); a.line((14, 145, 352, 145), k)
    for i in range(4):  # hunger hearts
        x = 25 + i * 13
        for j, r in enumerate(['.##.##.', '#######', '#######', '.#####.', '..###..', '...#...']):
            for n, c in enumerate(r):
                if c == '#':
                    a.rect(x + n, 15 + j, x + n, 15 + j, k if i < 3 else dim)
    a.text(184, 14, 'MY PET', k, 8, None, 0, True)
    a.text(303, 14, 'LV.99', k, 8)
    def icon(x, rows, c):
        for j, r in enumerate(rows):
            for n, q in enumerate(r):
                if q == '#':
                    a.rect(x + n, 151 + j, x + n, 151 + j, c)
    icons = [
        ['...##....', '..####...', '.######..', '.#.##.#..', '.######..', '.######..', '..####...', '...##....', '.........'],  # seed
        ['....#....', '...###...', '..#####..', '.#######.', '#########', '.#.....#.', '.#.##..#.', '.#.##..#.', '.#######.'],  # house
        ['..#####..', '.#.....#.', '#..#.#..#', '#.......#', '#.#...#.#', '#..###..#', '.#.....#.', '..#####..', '.........'],  # smile
        ['..####...', '.##......', '##....###', '##.....#.', '##....###', '.##......', '..####...', '.........', '.........'],  # sleep moon
        ['....#....', '....#....', '...###...', '#########', '.#######.', '..#####..', '..##.##..', '.##...##.', '.........'],  # star
        ['.#.....#.', '.##...##.', '.#######.', '##.###.##', '#########', '.###.###.', '..#####..', '.........', '.........'],  # friend
    ]
    for i, ic in enumerate(icons):
        icon(42 + i * 55, ic, k if i == 2 else '7f9a68')
    a.d.rounded_rectangle((148, 149, 165, 161), 2, outline=hx(k))
    # small room details, close to the edges so the pets keep the middle
    a.line((14, 138, 352, 138), '9db97f')
    for x in range(18, 346, 12):
        a.line((x, 141, x + 5, 141), 'b0c993')
    for j, r in enumerate(['....#....', '...###...', '..#####..', '..#.#.#..', '.#######.', '#########', '.#######.']):  # the famous mess
        for n, c in enumerate(r):
            if c == '#':
                a.rect(326 + n * 2, 123 + j * 2, 327 + n * 2, 124 + j * 2, k)
    a.line((323, 116, 325, 120), k); a.line((346, 116, 344, 120), k)
    a.poly([(17, 129), (41, 129), (37, 137), (21, 137)], '7f9a68', k)  # seed bowl
    for x, y in ((21, 125), (26, 123), (31, 125), (35, 124)):
        a.rect(x, y, x + 2, y + 3, k); a.rect(x + 1, y + 1, x + 1, y + 2, 'c9dfa6')
    a.line((15, 129, 43, 129), k)
    for x, y in [(24, 42), (334, 42), (342, 51)]:
        a.rect(x, y - 2, x + 1, y + 3, '8ba673'); a.rect(x - 2, y, x + 3, y + 1, '8ba673')
    a.save('widget_pet')


# ---------------------------------------------------------------- certificates
MARRIAGE = {'en': 'MARRIAGE LICENSE', 'ko': '혼인 계약서', 'ja': '結婚契約書'}
FRIENDS = {'en': 'BFF CONTRACT', 'ko': '절친 계약서', 'ja': '親友契約書'}


def marriage(lang='en'):
    """The paper fills the widget; the gold line follows its round corners."""
    a = Art('fffaf0')
    a.grad(0, 0, W, H, 'fffcf4', 'fdf1e0', 8)
    a.rr(4, 3, 362, 168, 31, None, 'b98a45', 1)
    a.rr(5, 4, 361, 167, 30, None, 'e9bd62', 2)
    a.rr(9, 8, 357, 163, 26, None, 'f3d99a', 1)
    a.title(21, MARRIAGE[lang], 'b0476a', None if lang == 'ja' else 'f6cfd6', lang != 'ja')
    for x0, x1 in ((26, 170), (198, 341)):
        a.line((x0, 36, x1, 36), 'e9bd62')
    heart(a, 181, 34, 'e0517f')
    # faint heart seal
    cx, cy = 184, 90
    a.d.ellipse((cx - 50, cy - 50, cx + 50, cy + 50), outline=hx('f8e3cf'), width=2)
    a.d.ellipse((cx - 43, cy - 43, cx + 43, cy + 43), outline=hx('f8e3cf'))
    for i in range(40):
        t = i * math.pi / 20
        x, y = round(cx + 46 * math.cos(t)), round(cy + 46 * math.sin(t))
        a.rect(x, y, x + 1, y + 1, 'f5d3c6')
    big_heart(a, 152, 63, 'fdebe6', 'f8d9d3', False, 5)
    # rings
    for x, c in ((177, 'e9bd62'), (189, 'd5dbe8')):
        a.d.ellipse((x - 8, 146, x + 8, 161), outline=hx('8a5a35'), width=4)
        a.d.ellipse((x - 7, 147, x + 7, 160), outline=hx(c), width=2)
    a.poly([(173, 141), (181, 141), (177, 147)], 'aee6ff', '5a86a8')
    # signature lines
    for x0, x1 in ((34, 158), (208, 332)):
        heart(a, x0, 149, 'e0517f')
        a.line((x0 + 12, 156, x1, 156), 'a87f6a')
    # clear of the signature lines, where the app writes the names
    stamp(a, 302, 53, ['APPROVED'], 'd9303f', 79, 15)
    a.save(f'widget_marriage_{lang}')


def friends(lang='en'):
    """The notebook page fills the widget."""
    a = Art('fffdf3')
    for y in range(47, H, 11):
        a.line((0, y, W, y), 'dcebf5')
    a.line((25, 0, 25, H), 'ffb3b8')
    for y in range(35, 135, 18):
        a.el(10, y, 18, y + 8, 'c3d3e2', '4b5f80')
    # title with highlighter
    a.rect(*((76, 19, 292, 28) if lang == 'en' else (108, 20, 260, 29)), 'ffe773')
    a.title(15 if lang == 'en' else 17, FRIENDS[lang], '3a5a94', None, lang != 'ja')
    a.line((33, 33, 344, 33), '4b5f80')
    a.line((33, 35, 344, 35), '4b5f80')
    # faint star seal
    cx, cy = 184, 89
    a.el(cx - 50, cy - 50, cx + 50, cy + 50, 'fff7d6', 'ffe9a0')
    a.d.ellipse((cx - 45, cy - 45, cx + 45, cy + 45), outline=hx('ffe9a0'), width=2)
    star(a, cx, cy + 2, 39, 'ffefb5', 'ffe08a', .5)
    # stickers beside the title
    a.el(42, 7, 64, 29, 'ffe066', '8a5a24')
    a.rect(48, 13, 49, 16, '6b4427')
    a.rect(56, 13, 57, 16, '6b4427')
    a.d.arc((47, 11, 59, 24), 20, 160, fill=hx('6b4427'), width=2)
    a.line((47, 11, 50, 9), 'fffbd8')
    star(a, 322, 19, 10, 'ff9f7a', '8a3f3a')
    star(a, 322, 19, 5, 'ffd0b8', 'ffd0b8')
    # signatures with red thumbprints
    for x0, tx in ((46, 150), (174, 278)):
        a.text(x0, 150, 'x', '3a5a94', 8)
        a.line((x0 + 11, 158, tx - 11, 158), '6f86ad')
        a.el(tx - 8, 144, tx + 7, 165, 'ffd5d2')
        for q in range(0, 8, 2):
            a.d.ellipse((tx - 8 + q, 144 + q, tx + 7 - q, 165 - q), outline=hx('e0473f'))
        a.line((tx - 6, 160, tx + 5, 162), 'fffdf3')
    stamp(a, 316, 152, ['FOR', 'EVER'], 'e0473f', 47, 23)
    a.save(f'widget_friends_{lang}')


def small(a, x, y, s, f, center=False):
    """12px line in any language; Latin in Press Start 8."""
    if s.isascii():
        a.text(x, y + 2, s, f, 8, center=center)
        return
    font = ImageFont.truetype(GALMURI, 12)
    if center:
        x -= round(a.d.textlength(s, font=font) / 2)
    a.d.text((x, y), s, font=font, fill=hx(f))


def text_w(a, s):
    return round(a.d.textlength(s, font=ImageFont.truetype(*((PS, 8) if s.isascii() else (GALMURI, 12)))))


def plane(a, x, y, body='ffffff', o='3f6c9c', wing='cfe4f6'):
    """Side view flying right, about 34 wide, nose at x + 34."""
    a.poly([(x, y - 7), (x + 5, y - 7), (x + 11, y), (x + 3, y + 1)], wing, o)
    a.d.rounded_rectangle((x + 2, y - 2, x + 34, y + 7), 4, fill=hx(body), outline=hx(o))
    a.poly([(x + 14, y + 4), (x + 22, y + 4), (x + 13, y + 14), (x + 8, y + 14)], wing, o)
    for i in range(4):
        a.rect(x + 11 + i * 4, y + 1, x + 12 + i * 4, y + 2, o)
    a.rect(x + 29, y, x + 31, y + 2, '8fc4ea')


# ---------------------------------------------------------------- messenger
CHAT = {
    'ko': ('우리 톡방', '뭐 해?', '네 생각!', '메시지 보내기'),
    'ja': ('ふたりの部屋', 'なにしてる?', '君のこと考えてた', 'メッセージ'),
    'en': ('OUR CHAT', 'WYD?', 'MISS U!', 'MESSAGE'),
}


def chat(lang='en'):
    """A made-up messenger, on purpose unlike any real one's colors."""
    name, hi, reply, hint = CHAT[lang]
    a = Art('efe8fb')
    a.grad(0, 26, W, 146, 'f3edfd', 'e4dcf8', 8)
    for y in range(36, 146, 22):
        for x in range(10 + (y // 22 % 2) * 14, W, 28):
            a.rect(x, y, x + 1, y + 1, 'd9cdf3')
    a.rect(0, 0, W, 25, 'ffffff')
    a.line((0, 26, W, 26), 'cbbdec')
    w = text_w(a, name)
    small(a, 184 - w // 2, 7, name, '4b3a7a')
    heart(a, 184 + w // 2 + 6, 10, 'ff6f96')

    def bubble(x, y, s, fill, edge, ink, right):
        w = text_w(a, s) + 17
        x0 = x - w if right else x
        a.rr(x0, y, x0 + w, y + 20, 7, fill, edge)
        t = [(x0 + w - 1, y + 5), (x0 + w + 6, y + 4), (x0 + w - 1, y + 11)] if right else [(x0 + 1, y + 5), (x0 - 6, y + 4), (x0 + 1, y + 11)]
        a.poly(t, fill, edge)
        a.rect(*((x0 + w - 3, y + 6, x0 + w - 1, y + 9) if right else (x0 + 1, y + 6, x0 + 3, y + 9)), fill)
        small(a, x0 + 9, y + 4, s, ink)
        return x0, x0 + w

    _, e = bubble(20, 33, hi, 'ffffff', 'cbbdec', '4b3a7a', False)
    heart(a, e + 6, 44, 'ff8fae')
    s, _ = bubble(346, 33, reply, '8f78dc', '6d56bb', 'ffffff', True)
    heart(a, s - 13, 44, 'ff8fae')
    a.rect(0, 146, W, H, 'ffffff')
    a.line((0, 145, W, 145), 'cbbdec')
    a.rect(35, 157, 43, 158, '7a63b8')
    a.rect(39, 153, 40, 162, '7a63b8')
    a.rr(54, 149, 306, 167, 9, 'f3edfd', 'cbbdec')
    small(a, 66, 152, hint, 'ab9ad3')
    a.el(315, 149, 333, 167, 'ff7f9f', 'c9506f')
    a.poly([(321, 153), (330, 158), (321, 163), (323, 158)], 'ffffff')
    a.save(f'widget_chat_{lang}')


# ---------------------------------------------------------------- boarding pass
def ticket():
    a = Art('fbfdff')
    for y in range(34, 140, 8):  # faint security dots
        for x in range(6 + y // 8 % 2 * 6, 270, 12):
            a.rect(x, y, x, y, 'dbe9f5')
    a.rect(0, 0, W, 27, '4f9be0')
    a.rect(0, 26, W, 27, '3a7fc2')
    a.rect(0, 28, W, 30, 'ffd166')
    a.text(34, 9, 'BOARDING PASS', 'ffffff', 12, '2f6cab')
    plane(a, 212, 11)
    # route
    for t in range(0, 33):
        if t % 2 == 0:
            u = t / 32
            x, y = round(44 + 200 * u), round(66 - 4 * 22 * u * (1 - u))
            a.rect(x, y, x + 2, y + 1, '9cc3e6')
    for x, s in ((36, 'ME'), (252, 'YOU')):
        a.el(x - 5, 64, x + 5, 74, 'ff7f9f', 'c9506f')
        a.poly([(x - 4, 72), (x + 4, 72), (x, 79)], 'ff7f9f')
        a.el(x - 2, 67, x + 2, 71, 'ffffff')
    # passport stamps
    for cx, cy, col, s in ((144, 92, 'c9def2', 'LOVE'), ):
        a.d.ellipse((cx - 36, cy - 36, cx + 36, cy + 36), outline=hx(col), width=2)
        a.d.ellipse((cx - 31, cy - 31, cx + 31, cy + 31), outline=hx(col))
        big_heart(a, cx - 19, cy - 17, 'e3eefa', col, False, 3)
    # name lines
    a.line((0, 139, 274, 139), 'dbe9f5')
    for x0, x1 in ((32, 140), (156, 264)):
        heart(a, x0, 151, 'ff7f9f')
        a.line((x0 + 11, 158, x1, 158), '7ba7d0')
    # stub
    a.rect(279, 31, W, H, 'eaf4ff')
    for y in range(32, H, 6):
        a.rect(278, y, 279, y + 2, '8db6dc')
    for y in (28, 172):
        a.el(272, y - 7, 285, y + 7, '3a7fc2' if y < 50 else 'c9def2')
    a.rr(292, 38, 340, 98, 4, '3b4f8a', '26345f')  # the passport
    a.line((297, 39, 297, 97), '5a70b3')
    a.el(306, 49, 332, 75, None, 'ffd98a')
    a.d.ellipse((313, 49, 325, 75), outline=hx('ffd98a'))
    a.line((306, 62, 332, 62), 'ffd98a')
    heart(a, 316, 59, 'ffd98a')
    a.rect(307, 82, 331, 83, 'ffd98a')
    a.rect(311, 87, 327, 88, 'ffd98a')
    a.text(317, 106, 'SEAT', '5b8fc2', 8, center=True)
    a.text(317, 118, '1A+1B', '2f5f96', 8, center=True)
    rnd = random.Random(9)
    x = 293
    while x < 340:
        w = rnd.choice([1, 1, 2, 3])
        a.rect(x, 133, min(x + w - 1, 340), 158, '26345f')
        x += w + rnd.choice([1, 2, 2])
    a.save('widget_ticket')


# ---------------------------------------------------------------- film camera
def film():
    """One frame of 35mm film: a faded seaside snapshot with a light leak."""
    rnd = random.Random(21)
    a = Art('1f1a1c')
    top, bot = 21, 150
    # the photo: washed-out sky, soft clouds, quiet sea, pale sand
    a.grad(0, top, W, 84, '9fc7c4', 'f3e6cd', 12)
    # one big lazy cloud, a torn-off scrap, thin haze: all leaning with the wind
    body, lit, dim = 'f3e8d6', 'fdf6e6', 'dfdccd'
    a.poly([(47, 56), (53, 53), (59, 53), (62, 49), (68, 48), (71, 43), (77, 40), (84, 40), (88, 43), (93, 41),
            (99, 42), (103, 46), (109, 46), (113, 50), (121, 50), (126, 53), (139, 54), (147, 56), (133, 57),
            (124, 57), (119, 59), (108, 58), (101, 60), (88, 60), (82, 58), (70, 59), (61, 57)], body)
    a.poly([(66, 57), (73, 55), (81, 56), (88, 54), (97, 55), (104, 53), (112, 55), (122, 55), (118, 58), (107, 57),
            (100, 59), (89, 59), (82, 57), (71, 58)], dim)
    a.poly([(86, 49), (90, 47), (95, 48), (93, 50), (88, 51)], dim)
    a.poly([(70, 47), (74, 43), (79, 41), (84, 42), (86, 45), (82, 48), (76, 49), (72, 50)], lit)
    a.poly([(90, 44), (95, 42), (99, 44), (101, 47), (96, 46)], lit)
    a.poly([(58, 54), (63, 51), (67, 50), (68, 53), (62, 55)], lit)
    a.poly([(105, 48), (109, 47), (112, 51), (107, 51)], lit)
    for x0, x1, y in ((39, 45, 57), (92, 109, 62), (113, 118, 62), (150, 156, 57)):  # frayed bits
        a.line((x0, y, x1, y), 'e6e2d2')
    for x0, x1, y in ((20, 74, 77), (49, 118, 79), (133, 146, 78), (188, 226, 80), (262, 309, 79)):  # far haze
        a.line((x0, y, x1, y), 'f3e8d2')
    # the scrap: wind-pulled to the right
    a.poly([(229, 45), (234, 42), (238, 43), (242, 39), (249, 38), (253, 41), (259, 40), (264, 43), (275, 44),
            (266, 46), (256, 46), (251, 48), (241, 47), (236, 48)], body)
    a.poly([(239, 44), (243, 41), (249, 40), (252, 43), (246, 44), (242, 46)], lit)
    a.line((241, 47, 251, 47), dim)
    a.line((254, 46, 263, 46), dim)
    for x0, x1, y in ((168, 203, 33), (181, 224, 34), (212, 231, 35), (147, 159, 37), (272, 283, 49)):
        a.line((x0, y, x1, y), 'c9dacf')
    a.grad(0, 85, W, 124, '6fa7a8', 'a5cdc2', 7)
    a.line((0, 85, W, 85), '5b9296')
    for _ in range(70):
        x, y = rnd.randrange(W), rnd.randrange(88, 115)
        a.rect(x, y, x + rnd.randrange(3, 11), y, rnd.choice(['c2dfd2', '8dbdb7', 'e4eedd']))
    # headland: grass on top of a broken rock face
    a.poly([(289, 92), (293, 87), (299, 85), (302, 81), (309, 79), (313, 76), (W, 74), (W, 97), (352, 96), (338, 94),
            (322, 95), (305, 93)], 'a58d78')
    a.poly([(296, 92), (301, 87), (307, 88), (311, 83), (318, 86), (316, 93), (306, 92)], '8a7365')
    a.poly([(325, 94), (329, 85), (336, 88), (341, 84), (347, 89), (344, 94), (336, 93)], '8a7365')
    a.poly([(353, 95), (357, 87), (363, 89), (W, 85), (W, 96)], '8a7365')
    for x0, y0, x1, y1 in ((303, 84, 308, 82), (319, 83, 324, 84), (330, 83, 335, 82), (348, 84, 354, 83)):
        a.line((x0, y0, x1, y1), 'c4ab91')
    a.poly([(300, 84), (303, 80), (309, 78), (314, 75), (330, 74), (348, 72), (W, 72), (W, 80), (358, 82), (351, 80),
            (343, 83), (334, 80), (325, 82), (317, 80), (309, 83), (305, 82)], '7f9b75')
    for x0, x1, y in ((311, 318, 77), (338, 349, 75), (354, 362, 74), (322, 327, 78)):
        a.line((x0, y, x1, y), '9cb488')
    for x0, x1, y in ((284, 297, 93), (301, 311, 94), (315, 333, 96), (338, 349, 95), (351, 366, 98), (292, 299, 95)):
        a.line((x0, y, x1, y), 'eef3e6')  # surf at its foot
    # keeper's cottage
    a.rect(338, 66, 353, 75, 'f6ead6', '9c8878')
    a.rect(348, 67, 352, 74, 'e0d0bb')
    a.poly([(335, 67), (340, 60), (352, 60), (356, 67)], 'b8604f', '8e4c42')
    a.line((341, 62, 351, 62), 'cf7a66')
    a.rect(349, 56, 351, 60, 'a86f5c')
    a.rect(341, 69, 344, 72, '7d9a9c')
    # tower: a tapering round wall, lit from the left
    ty, by = 45, 76
    for y in range(ty, by + 1):
        half = 4.6 + (y - ty) * 3.4 / (by - ty)
        x0, x1 = round(322 - half), round(322 + half)
        for x in range(x0, x1 + 1):
            u = (x - x0) / (x1 - x0)
            sag = round(1.6 * (1 - (2 * u - 1) ** 2))  # bands wrap round it
            red = ((y - sag - ty) // 7) % 2 == 1
            if red:
                c = 'e08a72' if u < .22 else 'cf6552' if u < .7 else 'ab4c42'
            else:
                c = 'fffaec' if u < .45 else 'f4e8d5' if u < .7 else 'd9c8b4'
            a.rect(x, y, x, y, c)
        a.rect(x0 - 1, y, x0 - 1, y, '9c8878')
        a.rect(x1 + 1, y, x1 + 1, y, '7d685d')
    a.rect(321, 71, 323, 76, '7a4f48')
    a.rect(321, 57, 322, 59, '6b7f82')
    a.rect(312, 77, 332, 78, 'c9b49c', '9c8878')
    # gallery, lamp room and dome
    a.rect(314, 43, 330, 44, '6d4a45')
    a.line((316, 45, 328, 45), '8e6a60')
    for x in range(314, 331, 4):
        a.line((x, 40, x, 42), '6d4a45')
    a.line((314, 39, 330, 39), '6d4a45')
    a.rect(318, 34, 326, 42, 'ffe08a', '6d4a45')
    a.rect(319, 35, 321, 41, 'fff6cf')
    a.line((322, 35, 322, 41), '9c7a55')
    a.poly([(316, 33), (318, 30), (321, 28), (323, 28), (326, 30), (328, 33)], 'c25b4a', '8e4c42')
    a.line((319, 31, 321, 29), 'e08a72')
    a.line((322, 24, 322, 27), '6d4a45')
    # shore
    for x in range(W):
        e = 118 + round(2.4 * math.sin(x / 17) + 1.6 * math.sin(x / 7))
        a.line((x, e, x, bot), 'ead6b2')
        a.line((x, e - 1, x, e + 1), 'fff9ea')
        a.line((x, e + 2, x, e + 4), 'd8c09b')
    for _ in range(80):
        x, y = rnd.randrange(W), rnd.randrange(126, bot)
        a.rect(x, y, x + 1, y, rnd.choice(['d9c199', 'f5e6c8']))
    # shells washed up along the tide line; none under the date
    flat = ('...ooooo...', '.oowcwcwoo.', 'owcwcwcwcwo', 'occwcwcwcco', '.occwcwcco.', '..oocccoo..', '...ooooo...')
    lean = ('.....oooo..', '...oocwcwo.', '..ocwcwcwco', '.occwcwcwco', '.occcwcwcco', 'oocccccwco.', 'ooocccooo..',
            '.oooo......')

    def fan(x, y, c, d, h, rows):  # scallop, ribs fanning from the hinge
        for dy, row in enumerate(rows):
            for dx, k in enumerate(row):
                if k != '.':
                    a.rect(x + dx, y + dy, x + dx, y + dy, {'o': d, 'c': c, 'w': h}[k])

    def small(x, y, c, d):  # half shell lying on its side
        a.poly([(x, y + 2), (x + 1, y), (x + 3, y), (x + 5, y + 2), (x + 4, y + 3), (x + 1, y + 3)], c, d)

    def spire(x, y, c, d, h):  # turret shell pointing left
        a.poly([(x, y + 4), (x + 4, y + 1), (x + 8, y), (x + 10, y + 2), (x + 9, y + 5), (x + 5, y + 5)], c, d)
        for dx in (3, 6):
            a.line((x + dx, y + 2, x + dx + 1, y + 4), d)
        a.line((x + 7, y + 1, x + 8, y + 1), h)

    for x, y, w in ((37, 140, 9), (84, 146, 7), (97, 131, 5), (172, 144, 10), (188, 131, 5), (199, 145, 9),
                    (246, 129, 5), (296, 130, 9), (340, 143, 10), (21, 130, 5), (150, 135, 4)):
        a.line((x + 1, y, x + w, y), 'cdb48d')  # shadows
    fan(37, 133, 'f2b8a4', 'b9776a', 'fbe0d2', lean)
    small(79 + 5, 142, 'fff3e2', 'b49a80')
    small(96, 127, 'e9c3a0', 'a98263')
    spire(172, 138, 'f1dcb8', 'a5825f', 'fffaec')
    small(187, 127, 'f0b3ae', 'b1746f')
    fan(198, 139, 'ecd3ba', 'a98a70', 'fffaec', flat)
    small(245, 125, 'fff3e2', 'b49a80')
    spire(295, 124, 'e8b79d', 'a26c5c', 'fbe0d2')
    fan(339, 136, 'e9bfc0', 'a9797c', 'fbe4e0', flat)
    small(20, 126, 'f1dcb8', 'a5825f')
    for x, y, c in ((61, 137, 'fff6e6'), (66, 139, 'c9a184'), (139, 146, 'e5a898'), (151, 134, 'fff6e6'), (232, 140, 'c9a184'),
                    (214, 147, 'fff6e6'), (271, 131, 'e5a898'), (330, 131, 'fff6e6'), (108, 142, 'c9a184')):
        a.rect(x, y, x + 1, y, c)  # chips
    # the burned-in date (258, 136) is today's: the app draws it
    # film edges: sprocket holes and frame markings
    a.line((0, top - 1, W, top - 1), '0f0c0d')
    a.line((0, bot + 1, W, bot + 1), '0f0c0d')
    for x in range(10, W, 25):
        for y in (3, 162):
            a.rr(x, y, x + 12, y + 7, 2, 'fff3e0', '574a45')
    for y, marks in ((12, ((86, 'FILM 400'), (262, '24'))), (153, ((66, '12'), (174, '12A')))):
        for x, s in marks:
            a.text(x, y, s, 'e79a3c', 8)
    a.poly([(287, 12), (287, 18), (292, 15)], 'e79a3c')
    a.save('widget_film')


def film_over():
    """What lies over the photo and the characters in it: light leak, vignette
    and grain, on nothing."""
    rnd = random.Random(22)
    top, bot = 21, 150
    rgb = [[0.0, 0.0, 0.0] for _ in range(W * H)]  # premultiplied
    al = [0.0] * (W * H)

    def tint(draw, color, alpha):
        m = Image.new('L', (W, H), 0)
        draw(ImageDraw.Draw(m), 255)
        c = hx(color)
        for i, v in enumerate(m.getdata()):
            if v and top <= i // W <= bot:
                rgb[i] = [q * (1 - alpha) + n * alpha for q, n in zip(rgb[i], c)]
                al[i] = al[i] * (1 - alpha) + alpha
    # light leaks, stepped so they stay pixel art
    for k in range(9):
        tint(lambda d, v: d.ellipse((-74 + k * 5, 2 + k * 4, 72 - k * 7, 176 - k * 5), fill=v), 'ff7a3c', .085)
    for k in range(6):
        tint(lambda d, v: d.polygon([(286 + k * 9, top), (322 + k * 7, top), (W, 84 - k * 4), (W, 112 - k * 9)], fill=v), 'ff9a5a', .075)
    # vignette
    for k in range(4):
        def edge(d, v, k=k):
            d.rectangle((0, top, W, bot), fill=v)
            d.rounded_rectangle((4 + k * 5, top + 1 + k * 3, W - 5 - k * 5, bot - 1 - k * 3), 22, fill=0)
        tint(edge, '4a2f35', .07)
    for i in range(top * W, (bot + 1) * W):  # grain
        n = rnd.choice((-1, -1, 0, 0, 0, 1, 1))
        if n:
            c, alpha = ((74, 47, 53), .05) if n < 0 else ((255, 244, 226), .055)
            rgb[i] = [q * (1 - alpha) + v * alpha for q, v in zip(rgb[i], c)]
            al[i] = al[i] * (1 - alpha) + alpha
    im = Image.new('RGBA', (W, H))
    im.putdata([tuple(round(v / a) for v in c) + (round(a * 255),) if a else (0, 0, 0, 0) for c, a in zip(rgb, al)])
    im.resize((W * DOT, H * DOT), Image.NEAREST).crop((0, 1, 1100, 515)).save(f'{OUT}/widget_film_over.png', optimize=True)


# ---------------------------------------------------------------- fishbowl
def fish(a, x, y, c, k=1):
    """About 19 wide, centered on x, y; k = -1 swims left."""
    o = mix(c, '5b2f55', .6)
    a.poly([(x - 6 * k, y), (x - 13 * k, y - 5), (x - 11 * k, y), (x - 13 * k, y + 5)], c, o)
    a.el(x - 7, y - 5, x + 7, y + 5, c, o)
    a.line((x - 2 * k, y - 3, x - 2 * k, y + 3), mix(c, 'ffffff', .6))
    a.rect(x + 3 * k, y - 2, x + 3 * k, y - 1, '3b2738')


def blade(a, x, y, h, lean, c, w=5, phase=0.0):
    """One ribbon leaf: wide at the root, a thin bent tip, lit on one side."""
    dark, light = mix(c, '123c46', .42), mix(c, 'f2ffc0', .42)
    for k in range(h):
        u = k / h
        cx = x + lean * u * u + 3.2 * u * math.sin(u * 5 + phase)
        half = w / 2 * (1 - u ** 2.2)
        x0, x1 = round(cx - half), round(cx + half)
        a.line((x0, y - k, x1, y - k), c)
        if x1 - x0 >= 2:
            a.d.point((x1, y - k), hx(dark))
            a.d.point((x0, y - k), hx(light))
        if x1 - x0 >= 4:
            a.d.point(((x0 + x1) // 2, y - k), hx(mix(c, '123c46', .2)))


def stem_plant(a, x, y, h, c, phase=0.0, leaf=9):
    """A water plant with pairs of small leaves, smaller toward the top."""
    dark, light = mix(c, '123c46', .45), mix(c, 'f2ffc0', .4)
    def at(k):
        return round(x + 3 * math.sin(k / 17 + phase) * k / h)
    for k in range(h):
        a.d.point((at(k), y - k), hx(dark))
        a.d.point((at(k) + 1, y - k), hx(c))
    for n, k in enumerate(range(4, h, 6)):
        size = leaf * (1 - .6 * k / h)
        for s in (-1, 1):
            q = k + (2 if s > 0 else 0)
            for m in range(round(size)):
                v = m / size
                lx = at(q) + s * (m + 1)
                ly = y - q - round(size * .55 * math.sin(v * 1.9))
                th = round(1.6 * math.sin(math.pi * min(1, v + .18)))
                a.line((lx, ly - th, lx, ly + th), c)
                a.d.point((lx, ly - th), hx(light))
                a.d.point((lx, ly + th), hx(dark))
    for s in (-2, 0, 2):  # new leaves at the tip
        a.d.line((at(h), y - h + 2, at(h) + s, y - h - 4), fill=hx(light))


def fishbowl():
    """The widget itself is the tank: the picture runs to every edge, with no
    drawn rim (one that curves with the corners left empty margins)."""
    a = Art('a9e2ef')
    a.grad(0, 12, W, H, 'b4e8f3', '4fa3cc', 16)
    a.rect(0, 0, W, 9, 'eefafd')
    for x in range(W):  # the surface
        y = 9 + round(1.6 * math.sin(x / 13) + .8 * math.sin(x / 5))
        a.line((x, y, x, 14), 'cdf0f7')
        a.line((x, y, x, y + 1), 'ffffff')
    for x in (60, 146, 236, 326):  # light falling through the water
        a.tint(lambda d, v: d.polygon([(x, 14), (x + 22, 14), (x - 16, H), (x - 58, H)], fill=v), 'ffffff', .13)
    # far plants, almost lost in the blue
    for x, h, lean in ((8, 104, 8), (22, 84, 12), (70, 58, -9), (96, 44, 8), (150, 34, 6), (216, 36, -6), (268, 50, -8), (290, 66, 8), (330, 92, -10), (360, 108, -8)):
        blade(a, x, 152, h, lean, '69b5c0', 5, x)
        blade(a, x + 6, 152, round(h * .75), lean + 6, '62adbd', 4, x + 1)
    # ribbon grass clumps at both sides, back leaves darker
    for x, k in ((20, 1), (346, -1)):
        for dx, h, lean, col, w in (
                (-12, 92, -9, '2f8763', 6), (-2, 118, 9, '2f8763', 6), (12, 84, 17, '2f8763', 5),
                (-16, 66, -13, '46a76d', 6), (-7, 104, -5, '46a76d', 6), (6, 98, 11, '46a76d', 6), (18, 60, 19, '46a76d', 5),
                (-11, 50, -11, '74c779', 5), (1, 76, 5, '74c779', 5), (11, 48, 14, '74c779', 5)):
            blade(a, x + dx * k, 156, h, lean * k, col, w, dx)
    # leafy stems, green and red
    stem_plant(a, 62, 154, 58, '5fb45f', .4, 10)
    stem_plant(a, 77, 154, 42, '86c95f', 1.7, 9)
    stem_plant(a, 292, 154, 64, 'd8697a', 2.2, 10)
    stem_plant(a, 307, 154, 46, 'e88a86', .8, 9)
    stem_plant(a, 278, 154, 36, '5fb45f', 1.1, 8)
    # pebbles along the whole floor
    rnd = random.Random(8)
    a.rect(0, 150, W, H, 'e9c79a')
    for _ in range(820):
        x, y = rnd.randrange(-4, W), rnd.randrange(147, H)
        a.el(x, y, x + 6, y + 4, rnd.choice(['f7dcb4', 'ffb7c5', 'bfe3f2', 'fff3da', 'd9ae7c']))
    for x, col in ((6, '74c779'), (40, '86c95f'), (178, '74c779'), (190, '5fb45f'), (252, '86c95f'), (326, '74c779'), (362, '86c95f')):
        for dx, h, lean in ((-5, 9, -5), (-2, 14, -2), (1, 16, 2), (4, 11, 5)):
            blade(a, x + dx, 157, h, lean, col, 3, dx)
    star(a, 104, 160, 8, 'ff9d7a', 'b35f4c', .5)
    a.d.pieslice((222, 152, 240, 170), 180, 360, fill=hx('fff0f3'), outline=hx('c98a9b'))
    for x in (227, 231, 235):
        a.line((231, 160, x, 154), 'c98a9b')
    fish(a, 84, 46, 'ff9d5c')
    fish(a, 110, 64, 'ffb98a')
    fish(a, 184, 34, 'ff8fae')
    fish(a, 262, 50, 'ffd25e', -1)
    fish(a, 306, 36, 'a99bea', -1)
    for x, y, r in ((64, 74, 4), (70, 60, 3), (65, 48, 2), (184, 80, 4), (190, 66, 3), (185, 54, 2), (270, 82, 3), (274, 70, 2), (142, 30, 2), (228, 38, 3)):
        a.el(x - r, y - r, x + r, y + r, 'dff6fb', 'ffffff')
    a.save('widget_fishbowl')


# ---------------------------------------------------------------- pastel pack
def suds(a, blobs):
    """One soft heap of foam out of (x, y, r) blobs: shadow, body, a few rims."""
    for x, y, r in blobs:
        a.el(x - r - 1, y - r - 1, x + r + 1, y + r + 1, 'f6b9c8')
    for x, y, r in blobs:
        a.el(x - r, y - r, x + r, y + r, 'ffe9ee')
    for x, y, r in blobs:
        a.el(x - r, y - r, x + r - 2, y + r - 3, 'ffffff')
    for n, (x, y, r) in enumerate(blobs):
        if r > 7 and n % 3 == 0:
            a.d.arc((x - r + 3, y - r + 3, x + r - 3, y + r - 3), 20, 95, fill=hx('fbd3dc'))


def dots(a, art, x, y, key):
    """Sets a sprite written one letter a dot, top left corner at x, y."""
    for v, row in enumerate(art.split()):
        for u, ch in enumerate(row):
            if ch != '.':
                a.d.point((x + u, y + v), hx(key[ch]))


FRUIT = {'o': 'cf6379', 'R': 'ff8b9c', 'D': 'f27488', 'L': 'ffb5bf', 'w': 'fff1f0', 'y': 'ffe9b8', 'g': '9bd49a', 'G': '6fb380'}
WHOLE_BERRY = """
.....g...g.....
..ggGgg.ggGgg..
...gGGgggGGg...
..ooRggGggRoo..
.oLLRRRgRRRRRo.
.oLLRRRRRRRRDo.
.oLRRyRRRyRRDo.
.oRRRRRRRRRRDo.
..oRyRRRyRRDo..
..oRRRRRRRRDo..
...oRRyRRRDo...
....oRRRRDo....
.....oRRDo.....
......ooo......
"""
CUT_BERRY = """
...ooo.ooo...
..oRRRoRRRo..
.oRLLLRLLLRo.
oRLLwwLwwLLRo
oRLwwwwwwwLRo
oRLLwwwwwLLRo
.oRLwwwwwLRo.
.oRLLwwwLLRo.
..oRLLwLLRo..
...oRLLLRo...
....oRLRo....
.....ooo.....
"""


def afloat(a, x, y, w):
    """Waterline under something floating: a soft shadow and one ripple."""
    a.line((x - w + 2, y, x + w - 2, y), 'ffa9bb')
    a.line((x - w - 2, y + 1, x + w + 2, y + 1), 'ffeef1')
    a.line((x - w + 3, y + 3, x + w - 5, y + 3), 'ffdde4')


def curve(pts, n=8):
    """Closed smooth outline through the points."""
    out, m = [], len(pts)
    for i in range(m):
        p0, p1, p2, p3 = (pts[(i + k) % m] for k in (-1, 0, 1, 2))
        for k in range(n):
            u = k / n
            out.append(tuple(.5 * (2 * p1[q] + (p2[q] - p0[q]) * u + (2 * p0[q] - 5 * p1[q] + 4 * p2[q] - p3[q]) * u * u + (3 * p1[q] - p0[q] - 3 * p2[q] + p3[q]) * u ** 3) for q in (0, 1)))
    return out


def duckling(a, x, y):
    """Rubber duck in one flowing outline, about 46 by 43, facing right."""
    body, light, shade, ink = 'ffe58f', 'fff2ba', 'f8d072', 'd7a650'
    def at(pts):
        return [(round(x + u * 1.1), round(y + v * 1.08)) for u, v in pts]
    def mask(pts):
        m = Image.new('L', (W, H), 0)
        ImageDraw.Draw(m).polygon(at(curve(pts)), fill=255)
        px = m.load()
        return {(i, k) for i in range(max(0, x - 4), x + 60) for k in range(max(0, y - 4), y + 56) if px[i, k]}
    a.poly(at([(32, 9), (36, 9), (39, 11), (39, 13), (37, 15), (32, 16)]), 'ffb27a', 'd98850')
    a.d.line(at([(34, 13), (38, 13)]), fill=hx('d98850'))
    m = mask([(24, 1), (30, 3), (34, 9), (33, 15), (30, 19), (33, 23), (36, 29), (33, 36), (25, 40), (14, 39), (6, 34), (2, 27), (0, 19), (6, 22), (13, 24), (18, 21), (16, 15), (15, 8), (18, 3)])
    for i, k in m:
        edge = any(q not in m for q in ((i - 1, k), (i + 1, k), (i, k - 1), (i, k + 1)))
        a.d.point((i, k), hx(ink if edge else shade if (i + 2, k + 5) not in m else light if (i - 4, k - 4) not in m and k < y + 16 else body))
    wing = mask([(10, 28), (16, 26), (24, 26), (27, 29), (24, 33), (17, 35), (12, 33)])
    for i, k in wing:
        low = (i, k + 1) not in wing or (i - 1, k) not in wing and k > y + 31
        a.d.point((i, k), hx(ink if low else light if (i, k - 2) not in wing else body))
    ex, ey = at([(27, 9)])[0]
    a.rect(ex, ey, ex + 1, ey + 2, '5b3b3a')
    a.d.point((ex, ey), hx('ffffff'))
    a.rect(ex - 4, ey + 5, ex - 1, ey + 6, 'ffc3a6')


def milkbath():
    """A heap of foam on one side, open pink milk on the other."""
    rnd = random.Random(21)
    a = Art('fff3ea')
    a.grad(0, 0, W, 80, 'fff6ec', 'ffe4e2', 8)
    a.tint(lambda d, v: d.polygon([(66, 0), (118, 0), (196, 80), (132, 80)], fill=v), 'ffffff', .5)
    a.tint(lambda d, v: d.polygon([(126, 0), (142, 0), (226, 80), (206, 80)], fill=v), 'ffffff', .5)
    # far rim of the tub, tilted: high on the left, dipping right
    rim = [round(56 + 17 * math.sin(x / 235 + .25)) for x in range(W)]
    for x, y in enumerate(rim):
        a.line((x, y, x, y + 9), 'fffdfb')
        a.d.point((x, y), hx('efc4ca'))
        a.line((x, y + 7, x, y + 9), 'f6d5d8')
        for q in range(y + 10, H):
            u = (q - y) / (H - y)
            a.d.point((x, q), hx(mix('ffdbe2', 'ffb4c5', round(u * 7) / 7)))
        a.d.point((x, y + 10), hx('f3a3b5'))
    # long slow swirls, not a texture
    for x0, y0, l, amp in ((112, 88, 74, 3), (150, 112, 46, 2), (246, 118, 52, 3), (92, 132, 34, 2), (276, 146, 40, 2)):
        for k in range(l):
            y = y0 + round(amp * math.sin(k / l * 5))
            a.rect(x0 + k, y, x0 + k, y + (1 if l * .25 < k < l * .7 else 0), 'ffeaee')
    for art, x, y, w in ((WHOLE_BERRY, 165, 116, 5), (CUT_BERRY, 185, 91, 4), (CUT_BERRY, 270, 108, 4)):
        dots(a, art, x, y, FRUIT)
        rows = art.split()
        afloat(a, x + len(rows[0]) // 2, y + len(rows) - 2, w)
    # foam climbs the left side and thins out to the right
    heap = [(rnd.randrange(-4, 66), 0, rnd.randrange(8, 17)) for _ in range(30)]
    heap = [(x, round(rnd.uniform(60 + x * 1.0, 150)), r) for x, _, r in heap]
    suds(a, sorted(heap, key=lambda q: q[1]))
    low = [(x, 163 + rnd.randrange(-5, 6) + round(max(0, x - 120) / 40), rnd.randrange(7, 16)) for x in range(-4, 290, 9)]
    suds(a, low + [(130, 153, 8), (222, 154, 7), (239, 156, 8), (116, 154, 9)])
    suds(a, [(322, 158, 5), (331, 160, 7), (341, 157, 4)])

    duckling(a, 9, 28)
    suds(a, [(14, 72, 9), (28, 76, 8), (43, 78, 7)])
    for x, y, r in ((92, 40, 6), (104, 27, 3), (84, 22, 2), (166, 52, 3), (322, 52, 4)):
        a.d.ellipse((x - r, y - r, x + r, y + r), outline=hx('f7c6d1'))
        a.rect(x - r // 2, y - r // 2, x - r // 2 + 1, y - r // 2, 'ffffff')
    a.save('widget_milkbath')


def tones(c):
    """light, body, shade, outline of one candy color."""
    return mix(c, 'ffffff', .5), c, deepen(c, 1), mix(deepen(c, 3), '94587a', .22)


def deepen(c, k):
    """k steps darker in its own hue, so mint shades to mint and not to gray."""
    import colorsys
    h, s, v = colorsys.rgb_to_hsv(*(int(c[i:i + 2], 16) / 255 for i in (0, 2, 4)))
    return '%02x%02x%02x' % tuple(round(q * 255) for q in colorsys.hsv_to_rgb(h, min(1, s * (1 + .28 * k)), v * (1 - .055 * k)))


def body(a, draw, tone, lift=4, line=True):
    """Fills what draw(d) paints on a mask: outline, light above, shade below."""
    m = Image.new('L', (W + 80, H + 80), 0)
    draw(ImageDraw.Draw(m))
    px, box = m.load(), m.getbbox()
    inside = {(x, y) for y in range(box[1], box[3]) for x in range(box[0], box[2]) if px[x, y]}
    light, mid, shade, ink = tone
    for x, y in inside:
        edge = any(q not in inside for q in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)) if q[0] >= 40 and q[1] >= 40)
        if x < 40 or y < 40 or x >= W + 40 or y >= H + 40:
            continue
        col = ink if edge and line else shade if (x + lift // 2, y + lift) not in inside else light if (x - lift + 1, y - lift + 1) not in inside else mid
        a.d.point((x - 40, y - 40), hx(col))
    return {(x - 40, y - 40) for x, y in inside}


def shape(a, pts, tone, lift=4, line=True):
    return body(a, lambda d: d.polygon([(round(x + 40), round(y + 40)) for x, y in curve(pts)], fill=255), tone, lift, line)


LEAF = [((0, 0), (1, 0), (2, 0), (1, 1)), ((0, 0), (1, 0), (0, 1), (1, 1), (2, 1)), ((1, 0), (0, 1), (1, 1)), ((0, 0), (1, 0), (2, 1)), ((0, 0), (1, 0), (2, 0), (3, 0), (1, 1), (2, 1))]


def foliage(a, clumps, tones, rnd, dense=1.0):
    """Clumps dabbed on leaf by leaf, back to front, lit from the upper left.
    tones run dark to light."""
    n = len(tones)
    for cx, cy, rx, ry in clumps:
        dabs = []
        for _ in range(int(rx * ry * dense)):
            th, q = rnd.uniform(0, 2 * math.pi), rnd.random() ** .5
            u, v = q * math.cos(th), q * math.sin(th)
            lit = .52 - .36 * u - .62 * v + rnd.gauss(0, .07)
            dabs.append((lit, u, v))
        dabs.sort()
        for lit, u, v in dabs:
            col = tones[max(0, min(n - 1, int(lit * n)))]
            for dx, dy in rnd.choice(LEAF):
                a.d.point((round(cx + u * rx) + dx, round(cy + v * ry) + dy), hx(col))


def tufts(a, x0, x1, f, col, rnd, tip=None):
    """Fills below a line that ends in blades of grass, not in a curve."""
    x = x0
    while x < x1:
        w, up = rnd.choice((1, 1, 2, 2, 3, 5)), rnd.choice((0, 0, 1, 1, 2, 3))
        for k in range(w):
            y = f(x) - (up if k == w // 2 else up // 2)
            a.line((x, y, x, H), col)
            if tip and up > 1 and k == w // 2:
                a.d.point((x, y), hx(tip))
            x += 1


def blades(a, x, y, col, rnd, n=3):
    for k in range(n):
        h = rnd.randrange(2, 6)
        u = x + k * 2 - n
        a.d.line((u, y, u, y - h + 1), fill=hx(col))
        a.d.point((u + rnd.choice((-1, 1)), y - h), hx(col))


def cumulus(a, heads, base, rnd):
    """Cloud with lit crowns and a shaded, frayed belly."""
    for x, y, r in heads:
        a.el(x - r, y - r, x + r, y + r, 'e6edf8')
    for x, y, r in heads:
        a.el(x - r, y - r, x + r - 3, y + r - 5, 'fffdf6')
    for x, y, r in heads:  # crowns overlap: a soft crease under each
        for k in range(200, 330, 9):
            if rnd.random() < .3:
                th = math.radians(k - 180)
                a.rect(round(x + (r - 4) * math.cos(th)), round(y + (r - 5) * math.sin(th)), round(x + (r - 4) * math.cos(th)) + 2, round(y + (r - 5) * math.sin(th)), 'eef0f8')
    lo, hi = min(q[0] - q[2] for q in heads), max(q[0] + q[2] for q in heads)
    a.rect(lo - 2, base, hi + 2, base + 40, SKY[2])
    x = lo + 2
    while x < hi - 4:
        w = rnd.randrange(5, 19)
        y = base + rnd.choice((-3, -1, 0, 0, 1))
        a.line((x, y, min(hi - 3, x + w), y), rnd.choice(('e6edf8', 'dbe5f5', 'e6edf8')))
        x += rnd.randrange(4, 15)


SKY = ('cbe7f8', 'd9eefa', 'e8f5fa')


def picnic():
    """Few colors, light from the upper left, nothing on the grass but the mat."""
    rnd = random.Random(27)
    a = Art(SKY[2])
    a.rect(0, 0, W, 12, SKY[0])
    a.rect(0, 13, W, 34, SKY[1])
    for y0, col, other in ((12, SKY[0], SKY[1]), (34, SKY[1], SKY[2])):  # bands fray into each other
        for _ in range(34):
            x, w = rnd.randrange(-10, W), rnd.randrange(6, 34)
            y = y0 + rnd.randrange(-3, 5)
            a.line((x, y, x + w, y), col if y > y0 else other)
    cumulus(a, [(226, 60, 13), (246, 50, 17), (270, 38, 22), (296, 46, 19), (318, 56, 15), (338, 62, 11), (284, 60, 18)], 67, rnd)
    for x, y, w in ((206, 71, 30), (250, 74, 52), (322, 72, 26), (346, 34, 17), (190, 44, 15), (196, 46, 22), (338, 36, 30)):
        a.line((x, y, x + w, y), 'f3f6fa')
    # far: hazy ridge, then a wood
    tufts(a, 0, W, lambda x: 84 - round(7 * math.sin(x / 71 + .6) + 2 * math.sin(x / 13)), 'cfe2ee', rnd)
    foliage(a, [(x, 95 + rnd.randrange(-3, 4), rnd.randrange(9, 17), rnd.randrange(6, 11)) for x in range(-4, W + 8, 11)], ['a9d6c6', 'b7dfca', 'c6e8d0', 'd6f0d8'], rnd, 1.6)
    # meadow
    G = ('93cd9c', 'a5d9a6', 'b7e2b1', 'cbecc3', 'e2f6d8')
    tufts(a, 0, W, lambda x: 101 + round(3 * math.sin(x / 44)), G[3], rnd, G[4])
    for _ in range(26):  # strokes of light lying on the slope
        x, y = rnd.randrange(60, W), rnd.randrange(105, 117)
        a.line((x, y, x + rnd.randrange(5, 24), y), G[4])
    tufts(a, 0, W, lambda x: 119 + round(4 * math.sin(x / 62 + 2) + 2 * math.sin(x / 19)), G[2], rnd, G[3])
    for _ in range(60):
        x, y = rnd.randrange(W), rnd.randrange(124, 170)
        blades(a, x, y, rnd.choice((G[1], G[1], G[3])), rnd, rnd.choice((1, 2, 3)))
    # shade of the tree: broken up by spots of sun
    for y in range(126, H):
        u = (y - 126) / 46
        x1 = round(104 - 30 * abs(u - .45) + 7 * math.sin(y * .9) + 4 * math.sin(y * 2.3))
        a.line((0, y, x1, y), G[1])
        for _ in range(3):
            x = x1 + rnd.randrange(2, 14)
            a.line((x, y, x + rnd.randrange(2, 7), y), G[1])
    for _ in range(17):
        x, y = rnd.randrange(4, 92), rnd.randrange(130, 170)
        a.rect(x, y, x + rnd.randrange(3, 9), y + 1, G[2])
        a.line((x + 1, y - 1, x + 4, y - 1), G[2])
    for _ in range(24):
        blades(a, rnd.randrange(0, 90), rnd.randrange(132, H), G[0], rnd, rnd.choice((2, 3)))
    # trunk
    # plain and soft: one color, one shade, a handful of marks
    wood, shade, ink = 'cfab97', 'be9583', 'a87d6c'
    tr = [(-6, 160), (4, 153), (11, 142), (15, 126), (15, 104), (12, 80), (6, 56), (-2, 34), (24, 24), (29, 46), (35, 62), (36, 84), (35, 106), (38, 126), (46, 141), (60, 150), (48, 151), (39, 149), (34, 155), (26, 150), (17, 153), (10, 160)]
    bough = [(29, 66), (42, 50), (62, 41), (96, 35), (128, 27), (98, 40), (66, 48), (48, 58), (35, 78)]
    a.poly(bough, wood, ink)
    a.poly(tr, wood, ink)
    a.poly([(29, 64), (42, 52), (46, 56), (35, 74)], wood)  # the bough grows out of the trunk
    m = Image.new('L', (W, H), 0)
    d = ImageDraw.Draw(m)
    d.polygon([(27, 58), (36, 58), (35, 70), (35, 106), (38, 127), (46, 142), (58, 150), (42, 148), (35, 138), (30, 122), (29, 104), (31, 88)], fill=255)
    d.polygon([(36, 73), (48, 56), (66, 46), (98, 39), (66, 44), (47, 53)], fill=255)
    d.polygon([(0, 24), (36, 24), (36, 72), (31, 70), (28, 64), (24, 66), (20, 65), (17, 61), (13, 63), (0, 62)], fill=255)  # under the blossom
    px = m.load()
    for y in range(H):
        for x in range(130):
            if px[x, y] and a.im.getpixel((x, y)) == hx(wood):
                a.d.point((x, y), hx(shade))
    for x, y, l in ((20, 78, 6), (24, 98, 5), (19, 116, 7), (27, 132, 5)):
        a.d.line((x, y, x, y + l), fill=hx(shade))
        a.d.point((x + 1, y + l + 1), hx(shade))
    for x in (2, 9, 20, 29, 41, 52):  # a little grass at the roots
        blades(a, x, 157 - (x > 34) * 4, rnd.choice((G[0], G[1])), rnd, 3)
    # blossom, big masses first
    B = ['eda5bc', 'f4b5c8', 'fac5d4', 'ffd6e1', 'ffe6ec', 'fff6f6']
    foliage(a, [(6, 42, 24, 17), (70, 28, 30, 16), (118, 24, 22, 13), (34, 24, 36, 21), (146, 17, 19, 10), (94, 13, 30, 15), (0, 14, 30, 22), (52, 6, 36, 17), (130, 5, 27, 12), (168, 8, 14, 7), (12, 54, 13, 8), (106, 33, 13, 7), (184, 13, 6, 4), (90, 3, 24, 9), (72, 13, 15, 8)], B, rnd, 1.5)
    for x, y in ((44, 34), (80, 24), (24, 12), (112, 17), (62, 40)):  # a few sprays catch the sun
        foliage(a, [(x, y, 9, 6)], B[2:], rnd, 1.2)
    # a young bough lower down: same wood, same blossom, only smaller
    a.poly([(34, 104), (43, 99), (51, 92), (61, 88), (52, 95), (44, 102), (35, 109)], wood, ink)
    a.d.line([(36, 107), (44, 101), (51, 95)], fill=hx(shade))
    a.d.line([(46, 97), (47, 91), (45, 87)], fill=hx(ink))
    a.rect(33, 105, 35, 107, shade)
    twig = random.Random(4)  # its own dice, so the rest of the picture stays put
    foliage(a, [(46, 86, 8, 5), (66, 90, 7, 4), (57, 85, 11, 6), (63, 82, 6, 4)], B, twig, 1.7)
    foliage(a, [(53, 82, 4, 3)], B[2:], twig, 1.4)
    # petals on the wind and on the grass
    for x, y in ((150, 38), (163, 47), (143, 58), (181, 55), (176, 72), (203, 66), (197, 88), (228, 84), (222, 100), (251, 97), (166, 94), (120, 62), (98, 72), (110, 90), (276, 108), (301, 101), (64, 84), (142, 108)):
        a.d.line((x, y, x + 1, y), fill=hx('fff0f0'))
        a.d.point((x + (y % 2), y + 1), hx('f7b3c6'))
    for _ in range(38):
        x, y = rnd.randrange(0, 120), rnd.randrange(134, 171)
        a.d.line((x, y, x + rnd.randrange(2), y), fill=hx(rnd.choice(('fac6d2', 'ffe1e3'))))
    # blanket: shadow, cloth with a wavy hem, two creases
    A, Bq, C, D = (88, 137), (262, 131), (300, 160), (100, 168)

    def cloth(u, v):
        x = (A[0] * (1 - u) + Bq[0] * u) * (1 - v) + (D[0] * (1 - u) + C[0] * u) * v
        y = (A[1] * (1 - u) + Bq[1] * u) * (1 - v) + (D[1] * (1 - u) + C[1] * u) * v
        return round(x + 1.6 * math.sin(v * 9)), round(y + 1.3 * math.sin(u * 15) * v + .8 * math.sin(u * 31))
    hem = [cloth(k / 60, 0) for k in range(61)] + [cloth(1, k / 20) for k in range(21)] + [cloth(1 - k / 60, 1) for k in range(61)] + [cloth(0, 1 - k / 20) for k in range(21)]
    a.d.polygon([(x + 2, y + 3) for x, y in hem], fill=hx(G[0]))
    a.d.polygon(hem, fill=hx('fffaf6'))
    for i in range(560):
        for k in range(90):
            u, v = i / 559, k / 89
            q = int(u * 17 + .3) % 2 + int(v ** .85 * 5) % 2
            shade = abs(u - .37 - .1 * v) < .008 or abs(u - .71 + .06 * v) < .007
            a.d.point(cloth(u, v), hx((('fffaf6', 'dbe4fb', 'bccbf4'), ('eceaf6', 'cad5f2', 'a9baea'))[shade][q]))
    a.d.line(hem + hem[:1], fill=hx('93a6dc'))
    # flowers: a drift on the right, strays elsewhere
    for x, y, k in ((347, 134, 0), (352, 141, 1), (341, 141, 0), (359, 136, 0), (357, 148, 0), (346, 148, 2), (363, 143, 1), (333, 135, 2), (352, 129, 0), (330, 143, 0), (12, 166, 2), (22, 169, 0), (50, 167, 2), (147, 124, 0), (155, 127, 0), (209, 121, 1)):
        a.d.line((x, y + 2, x + (x % 3) - 1, y + 6), fill=hx(G[0]))
        a.d.point((x + 2, y + 5), hx(G[0]))
        col, sh = (('fffaf0', 'dcd6e6'), ('ffd3e2', 'f3afc4'), ('e3d5fa', 'c5b2ea'))[k]
        for u, v in ((-1, -1), (1, -1), (-1, 1), (1, 1), (0, -2), (-2, 0)):
            a.d.point((x + u, y + v), hx(col))
        a.d.line((x - 1, y, x + 2, y), fill=hx(col))
        a.d.line((x, y - 1, x, y + 1), fill=hx(col))
        a.d.point((x + 1, y + 1), hx(sh))
        a.d.point((x, y + 2), hx(sh))
        a.d.point((x, y), hx('ffd86b'))
    a.save('widget_picnic')


if __name__ == '__main__':
    for f in (wanted, claw, news, cctv, lovesim, fight, pet, ticket, film, film_over, fishbowl, milkbath, picnic):
        f()
    for lang in ('en', 'ko', 'ja'):
        marriage(lang)
        friends(lang)
        chat(lang)
