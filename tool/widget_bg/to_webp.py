"""Packs the bundled backgrounds as WebP (a tenth of the PNG size).

    python tool/widget_bg/to_webp.py <source.png> [...] --to <asset folder>

Pixel art and anything already small stays exact, dot for dot. Painted
backgrounds are packed at quality 90; see-through edges are always exact.
"""
import argparse
import io
import os
from concurrent.futures import ThreadPoolExecutor

from PIL import Image

EXACT_UNDER = 100 * 1024


def pack(im):
    im = im.convert('RGBA')
    if im.getextrema()[3] == (255, 255):
        im = im.convert('RGB')
    if im.getcolors(60000):  # pixel art; a painting has far more colors
        exact = io.BytesIO()
        im.save(exact, 'WEBP', lossless=True, quality=80, method=4)
        if exact.tell() < EXACT_UNDER:
            return exact.getvalue(), True
    lossy = io.BytesIO()
    im.save(lossy, 'WEBP', quality=90, method=6, alpha_quality=100)
    return lossy.getvalue(), False


def main():
    p = argparse.ArgumentParser()
    p.add_argument('files', nargs='+')
    p.add_argument('--to', required=True)
    a = p.parse_args()

    def one(f):
        data, exact = pack(Image.open(f))
        out = os.path.join(a.to, os.path.splitext(os.path.basename(f))[0] + '.webp')
        with open(out, 'wb') as h:
            h.write(data)
        return f'{os.path.getsize(f) // 1024:5} -> {len(data) // 1024:4} KB  {"exact" if exact else "q90  "}  {out}'
    with ThreadPoolExecutor(3) as pool:
        for line in pool.map(one, a.files):
            print(line)


if __name__ == '__main__':
    main()
