"""Outfit lab: dress the base hamster in the clothes from a photo with an
image model, then force the result back onto the character's pixel grid.

Standalone test bench. Not used by the app; nothing goes to Firebase.

  python lab.py prepare                 # base grid, masks, style refs
  python lab.py run --provider openai   # photos/*.jpg|png -> out/raw/...
  python lab.py run --provider gemini
  python lab.py run --provider flux
  python lab.py post                    # out/raw -> out/final (+ lineups)
  python lab.py report                  # out/report.html
  python lab.py selftest                # checks post-processing, no API

  python lab.py run --provider runware --model google:gemini-nano-banana@3

Keys come from the environment only: OPENAI_API_KEY, GEMINI_API_KEY,
BFL_API_KEY, RUNWARE_API_KEY. They are never printed or written to disk.

Only Python 3 + Pillow. Photos and outputs stay in this folder (git-ignored).
"""
import argparse
import base64
import io
import json
import math
import os
import statistics
import sys
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path

from PIL import Image, ImageFilter

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
CHAR = REPO / 'assets' / 'images' / 'character'
BASE_SRC = CHAR / 'woman' / 'character.png'
# Finished outfit characters drawn in the house style (clean 4 px grid).
STYLE_REFS = [
    CHAR / 'woman' / 'character (75).png',
    CHAR / 'woman' / 'character (76).png',
    CHAR / 'woman' / 'character (77).png',
]
PHOTOS = HERE / 'photos'
# The server copy of this file reads the prepared base, masks and style
# references from its own assets folder.
WORK = Path(os.environ['OUTFIT_WORK']) if os.environ.get('OUTFIT_WORK') else HERE / 'work'
OUT = HERE / 'out'

GRID = 160          # cells per side, like every cleaned character
CELL = 4            # px per cell in the 640 app image
CANVAS = 1024       # what the models see
CANVAS_CELL = 6     # px per cell on the model canvas (160 * 6 = 960)
PAD = (CANVAS - GRID * CANVAS_CELL) // 2  # 32

def _lum(c):
    return 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]


def _blue(c):
    return c[3] and c[2] > c[0] + 8


def _hair(c):
    return c[3] and _lum(c) < 125 and not _blue(c)


def mannequin(base):
    """The base without its overall straps peeking out under the hair:
    hair where hair surrounds them, bare shoulder skin otherwise. A strap
    left in the locked head area forces every model to draw around it."""
    px = base.load()
    skin = [px[x, y] for y in range(70, 86) for x in range(66, 92)
            if px[x, y][3] and px[x, y][0] > 235 and _lum(px[x, y]) > 215]
    skin.sort(key=_lum)
    shoulder = tuple(int(v * 0.93) for v in skin[len(skin) // 2][:3]) + (255,)
    hair = sorted((px[x, y] for y in range(60, 90) for x in range(40, 120) if _hair(px[x, y])), key=_lum)
    hair_mid = hair[len(hair) // 2]
    for _ in range(3):
        for y in range(80, 100):
            for x in range(50, 110):
                if not _blue(px[x, y]):
                    continue
                around = [px[x + dx, y + dy] for dx, dy in ((1, 0), (-1, 0), (0, -1), (0, 1))]
                px[x, y] = hair_mid if sum(1 for c in around if _hair(c)) >= 2 else shoulder
    return base


# The hamster ears on the 160 grid (left, right): rows 33..50.
EAR_BOXES = ((46, 33, 63, 50), (95, 33, 113, 50))
# The face from just above the eyes (their tops are on row 69) down to the
# chin. Rows above stay free so new bangs never show base forehead skin.
FACE_ROWS = (67, 93)


def _skin(c):
    return c[3] and c[0] > 215 and _lum(c) > 175 and c[0] >= c[2]


# Face props (glasses, sunglasses): unlocked for the model; afterwards the
# full frame (rims + bridge + lower edges) stays — see glasses_frame / post_one.
# Wider/taller than the old eye-only strip so lower rims and temples are not cut.
GLASSES_BAND = (48, 60, 110, 88)  # x0, y0, x1, y1 on the 160 grid


def in_glasses_band(x, y):
    x0, y0, x1, y1 = GLASSES_BAND
    return x0 <= x <= x1 and y0 <= y <= y1


def ear_cells(base):
    px = base.load()
    cells = set()
    for (x0, y0, x1, y1) in EAR_BOXES:
        y1 += 3  # the ear bottom hangs a little below the box
        light = {(x, y) for y in range(y0, y1 + 1) for x in range(x0 - 2, x1 + 3)
                 if px[x, y][3] and _lum(px[x, y]) >= 95}
        # Keep the light area connected to the pink inner ear (not stray
        # hair highlights inside the box).
        pink = [(x, y) for (x, y) in light if px[x, y][0] > 200 and px[x, y][0] - px[x, y][1] > 40]
        ear, stack = set(), list(pink)
        while stack:
            p = stack.pop()
            if p in ear or p not in light:
                continue
            ear.add(p)
            x, y = p
            stack += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
        # The outline: dark cells touching the ear (8 directions), then up to
        # 3 more steps through the darkest outline color only (the rim is
        # 2-3 cells thick at the top), staying near the ear box.
        outline = set()
        for (x, y) in ear:
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    q = (x + dx, y + dy)
                    if q not in ear and px[q][3] and _lum(px[q]) < 95:
                        outline.add(q)
        frontier = set(outline)
        for _ in range(3):
            grown = set()
            for (x, y) in frontier:
                for dx in (-1, 0, 1):
                    for dy in (-1, 0, 1):
                        q = (x + dx, y + dy)
                        if (q in ear or q in outline or not px[q][3] or _lum(px[q]) >= 60
                                or not (x0 - 2 <= q[0] <= x1 + 2 and y0 - 2 <= q[1] <= y1)):
                            continue
                        grown.add(q)
            outline |= grown
            frontier = grown
        cells |= ear | outline
    return cells


def head_mask(base):
    """Cells that never change: the face (skin, eyes, blush, mouth, chin)
    and the hamster ears. Hair, forehead and everything below the chin are
    free, so the photo's hairstyle and neckline can be drawn."""
    px = base.load()
    keep = Image.new('L', (GRID, GRID), 0)
    kp = keep.load()
    # The ears exactly as drawn (always identical in every result): their
    # light cells (pink inside, tan, cream) plus the dark outline around
    # them, but not the hair next to them. Not a box or a circle: the ear
    # bottom reaches below the box and its edge is not round.
    for (x, y) in ear_cells(base):
        kp[x, y] = 255
    # Face skin, then everything it encloses (eyes, mouth, nose).
    y0, y1 = FACE_ROWS
    skin = {(x, y) for y in range(y0, y1 + 1) for x in range(GRID) if _skin(px[x, y])}
    xs = [x for x, _ in skin]
    bx0, bx1 = min(xs) - 1, max(xs) + 1
    outside = set()
    stack = [(x, y) for x in range(bx0, bx1 + 1) for y in (y0 - 1, y1 + 1)]
    stack += [(x, y) for y in range(y0 - 1, y1 + 2) for x in (bx0, bx1)]
    while stack:
        x, y = stack.pop()
        if (x, y) in outside or (x, y) in skin:
            continue
        if not (bx0 <= x <= bx1 and y0 - 1 <= y <= y1 + 1):
            continue
        outside.add((x, y))
        stack += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
    for y in range(y0, y1 + 1):
        for x in range(bx0 + 1, bx1):
            if (x, y) not in outside and px[x, y][3]:
                kp[x, y] = 255
    return keep


PROMPT = (
    'Image 1 is our pixel-art character: a chibi girl with hamster ears. '
    'Image 2 is a photo of a real person; use it ONLY as the hairstyle and outfit reference. '
    'Images 3 and later are other finished characters from the same set; use them '
    'ONLY as the art-style reference.\n\n'
    'Edit image 1: give the character the HAIRSTYLE and HAIR COLOR of the person in '
    'image 2 (length, bangs, parting, updo or bun, ponytail, loose strands, hair '
    'accessories), drawn in the same chibi pixel style, around the unchanged face '
    'and hamster ears. Tied hair stays tied exactly as in the photo: count the '
    'ponytails, pigtails (twin tails), braids and buns and draw the same number on '
    'the same sides (two pigtails = one on each side of the head; one side '
    'ponytail = on that side only); never turn tied hair into loose hair. '
    'Then dress the character in the outfit worn in image 2, and add no bag, '
    'hat or other item the person in image 2 does not have. Reproduce the '
    'garment types, layering, colors, patterns, necklines, sleeve and hem lengths, '
    'frills, off-shoulder cuts, shoes and anything worn on the body (bag, scarf, '
    'belt, jewelry) as faithfully as the tiny pixel size allows. Simplify logos, '
    'text and fine patterns to a few clean pixels but keep their main shapes and '
    'colors. If part of the outfit is hidden or out of frame in the photo (for '
    'example the lower body), complete it naturally so it matches the visible '
    'part. Ignore the person\'s face, body shape, pose and the background.\n\n'
    'Keep EXACTLY from image 1: the face (eyes, blush, mouth, face shape), '
    'expression, the two round hamster ears, skin tone, head size, body '
    'proportions, pose, size and position on the canvas. The new hair and clothes '
    'must fit this small chibi character, not a real human body. The legs keep '
    'their short length and the feet stay exactly where they are in image 1: long '
    'pants, skirts and dresses end at those same feet. Hats and caps sit on top of '
    'the head BETWEEN the two hamster ears: the ears stay fully visible, poking out '
    'at both sides of the hat, never covered or replaced by it.\n\n'
    'Style: identical to images 1 and 3+: chunky square pixels on one fixed grid '
    '(each art pixel is a 6x6 block), 1-pixel dark brown outlines, flat colors with '
    '2-3 cel-shading tones, no gradients, no anti-aliasing, no blur, no texture '
    'noise, no dithering. Plain solid magenta (#FF00FF) background exactly like '
    'image 1, no shadow, no text, no border.'
)


# ------------------------------------------------------------------ utils
def log(*a):
    print(*a, flush=True)


def png_bytes(img):
    buf = io.BytesIO()
    img.save(buf, format='PNG', optimize=True)
    return buf.getvalue()


def b64(data):
    return base64.b64encode(data).decode('ascii')


def http(req, timeout=300):
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return r.status, r.read()
    except urllib.error.HTTPError as e:
        return e.code, e.read()



# Runware sometimes answers "too busy" (rate limit, a full queue, a timeout)
# instead of an image. Those are worth another try after a pause; anything
# else (a refused photo, a bad key, a bad request) fails at once.
RETRY_WAITS = (4, 12, 30)           # seconds before the 2nd, 3rd, 4th try
_RETRY_STATUS = {408, 425, 429, 500, 502, 503, 504}
_RETRY_WORDS = ('rate limit', 'ratelimit', 'too many', 'timeout', 'timed out',
                'overload', 'busy', 'queue', 'unavailable', 'try again', 'retryafter')


def _retry_after(errors):
    """Seconds Runware asks us to wait, if it says (clamped to 1..60)."""
    for e in errors or []:
        v = e.get('retryAfter') if isinstance(e, dict) else None
        if isinstance(v, (int, float)) and v > 0:
            secs = v / 1000 if v > 1000 else v
            return min(max(secs, 1), 60)
    return None


def runware_post(tasks, timeout=200):
    """POSTs [tasks] to Runware and returns the decoded reply, retrying the
    "busy" kinds of failure with pauses. Raises RuntimeError otherwise."""
    key = keyed('RUNWARE_API_KEY')
    body = json.dumps(tasks).encode()
    last = None
    for attempt in range(len(RETRY_WAITS) + 1):
        wait = None
        try:
            req = urllib.request.Request('https://api.runware.ai/v1', method='POST', data=body,
                                         headers={'Authorization': f'Bearer {key}',
                                                  'Content-Type': 'application/json'})
            status, raw = http(req, timeout=timeout)
        except (urllib.error.URLError, TimeoutError, ConnectionError, OSError) as e:
            last = RuntimeError(f'runware network timeout/error: {e}')
        else:
            text = raw.decode('utf-8', 'replace').strip()
            try:
                # raw_decode: tolerate anything after the JSON document.
                res, _ = json.JSONDecoder().raw_decode(text)
            except ValueError:
                res = None
            errors = res.get('errors') if isinstance(res, dict) else None
            if isinstance(res, dict) and not errors and status < 400:
                return res
            detail = (json.dumps(errors, ensure_ascii=False)[:600] if errors
                      else f'not JSON ({len(text)} chars): {text[:200]}')
            last = RuntimeError(f'runware {status}: {detail}')
            low = detail.lower()
            if status not in _RETRY_STATUS and not any(w in low for w in _RETRY_WORDS):
                raise last
            wait = _retry_after(errors)
        if attempt < len(RETRY_WAITS):
            time.sleep(wait or RETRY_WAITS[attempt])
    raise last


def keyed(name):
    v = os.environ.get(name, '').strip()
    if not v:
        sys.exit(f'{name} is not set. Set it in this terminal first (it is never printed).')
    return v


def multipart(fields, files):
    boundary = '----outfitlab' + uuid.uuid4().hex
    body = io.BytesIO()
    for k, v in fields:
        body.write(f'--{boundary}\r\nContent-Disposition: form-data; name="{k}"\r\n\r\n{v}\r\n'.encode())
    for k, fname, data, ctype in files:
        body.write(
            f'--{boundary}\r\nContent-Disposition: form-data; name="{k}"; '
            f'filename="{fname}"\r\nContent-Type: {ctype}\r\n\r\n'.encode())
        body.write(data)
        body.write(b'\r\n')
    body.write(f'--{boundary}--\r\n'.encode())
    return body.getvalue(), f'multipart/form-data; boundary={boundary}'


# ---------------------------------------------------------------- grid ops
def to_grid(img640):
    """640 px art -> GRID x GRID cells (median of the cell's centre,
    alpha by majority)."""
    img = img640.convert('RGBA')
    px = img.load()
    out = Image.new('RGBA', (GRID, GRID), (0, 0, 0, 0))
    op = out.load()
    for cy in range(GRID):
        for cx in range(GRID):
            samples = []
            opaque = 0
            for oy in (1, 2):
                for ox in (1, 2):
                    c = px[cx * CELL + ox, cy * CELL + oy]
                    samples.append(c)
                    if c[3] >= 128:
                        opaque += 1
            if opaque < 2:
                continue
            solid = [c for c in samples if c[3] >= 128]
            op[cx, cy] = tuple(int(statistics.median(c[i] for c in solid)) for i in range(3)) + (255,)
    return out


def grid_to_640(grid):
    return grid.resize((GRID * CELL, GRID * CELL), Image.NEAREST)


def grid_to_canvas(grid, bg=None):
    big = grid.resize((GRID * CANVAS_CELL, GRID * CANVAS_CELL), Image.NEAREST)
    canvas = Image.new('RGBA', (CANVAS, CANVAS), bg or (0, 0, 0, 0))
    canvas.alpha_composite(big, (PAD, PAD))
    return canvas


# The models draw on this background instead of white. White is a clothing
# color; magenta almost never is, so every pixel of background, even a pocket
# walled in by hair and body, can be told apart and removed (see
# remove_background). The file names still say "white".
KEY = (255, 0, 255)


def _is_key(c):
    """Magenta or a magenta blend at an edge (not pink or lavender cloth)."""
    r, g, b = c[0], c[1], c[2]
    return r - g > 110 and b - g > 110 and abs(r - b) < 70


def on_white(img):
    bg = Image.new('RGBA', img.size, KEY + (255,))
    bg.alpha_composite(img.convert('RGBA'))
    return bg.convert('RGB')


# ---------------------------------------------------------------- prepare
def prepare():
    WORK.mkdir(exist_ok=True)
    base = mannequin(to_grid(Image.open(BASE_SRC)))
    base.save(WORK / 'base_grid.png')
    grid_to_640(base).save(WORK / 'base_640.png')
    grid_to_canvas(base).save(WORK / 'base_canvas.png')
    on_white(grid_to_canvas(base)).save(WORK / 'base_canvas_white.png')

    keep = head_mask(base)
    keep.save(WORK / 'keep_grid.png')
    # For the models only: also lock the floor below the feet, so long
    # pants or skirts cannot make the legs longer than the base's.
    floor = keep.copy()
    fp = floor.load()
    feet = base.getchannel('A').getbbox()[3]  # first empty row under the feet
    for y in range(feet, GRID):
        for x in range(GRID):
            fp[x, y] = 255
    keep_canvas = Image.new('L', (CANVAS, CANVAS), 255)
    keep_canvas.paste(floor.resize((GRID * CANVAS_CELL,) * 2, Image.NEAREST), (PAD, PAD))
    # The frame around the 160 grid counts as floor too below the feet line.
    kc = keep_canvas.load()
    top_lock_y = PAD + feet * CANVAS_CELL
    for y in range(CANVAS):
        for x in range(CANVAS):
            inside = PAD <= x < PAD + GRID * CANVAS_CELL and PAD <= y < PAD + GRID * CANVAS_CELL
            if not inside:
                kc[x, y] = 255 if y >= top_lock_y else 0
    # FLUX / Runware: white may change, black is kept.
    Image.eval(keep_canvas, lambda v: 0 if v else 255).save(WORK / 'mask_flux.png')
    # Same, with the glasses band open.
    gk = keep_canvas.copy()
    gx0, gy0, gx1, gy1 = GLASSES_BAND
    gk.paste(0, (PAD + gx0 * CANVAS_CELL, PAD + gy0 * CANVAS_CELL,
                 PAD + (gx1 + 1) * CANVAS_CELL, PAD + (gy1 + 1) * CANVAS_CELL))
    Image.eval(gk, lambda v: 0 if v else 255).save(WORK / 'mask_flux_glasses.png')
    # OpenAI: fully transparent = edit region, opaque = keep.
    m = Image.new('RGBA', (CANVAS, CANVAS), (0, 0, 0, 0))
    m.putalpha(keep_canvas)
    m.save(WORK / 'mask_openai.png')

    for i, ref in enumerate(STYLE_REFS):
        g = to_grid(Image.open(ref))
        on_white(grid_to_canvas(g)).save(WORK / f'style_{i + 1}.png')
    log('prepared ->', WORK)


def photo_input(path):
    # Runware rejects references under 128 px; small web photos are common,
    # so photo_input_image also scales them up.
    return photo_input_image(Image.open(path))


# -------------------------------------------------------------- providers
def run_openai(photo, model):
    key = keyed('OPENAI_API_KEY')
    files = [('image[]', 'base.png', (WORK / 'base_canvas.png').read_bytes(), 'image/png'),
             ('image[]', 'photo.png', png_bytes(photo), 'image/png')]
    for i in range(style_count()):
        files.append(('image[]', f'style_{i + 1}.png', (WORK / f'style_{i + 1}.png').read_bytes(), 'image/png'))
    files.append(('mask', 'mask.png', (WORK / 'mask_openai.png').read_bytes(), 'image/png'))
    fields = [('model', model), ('prompt', PROMPT), ('size', '1024x1024'),
              ('quality', 'high'), ('background', 'transparent'),
              ('output_format', 'png'), ('n', '1')]
    body, ctype = multipart(fields, files)
    req = urllib.request.Request('https://api.openai.com/v1/images/edits', data=body, method='POST',
                                 headers={'Authorization': f'Bearer {key}', 'Content-Type': ctype})
    status, raw = http(req)
    if status != 200:
        raise RuntimeError(f'openai {status}: {raw[:600].decode("utf-8", "replace")}')
    res = json.loads(raw)
    return base64.b64decode(res['data'][0]['b64_json']), {'usage': res.get('usage')}


def run_gemini(photo, model):
    key = keyed('GEMINI_API_KEY')
    parts = [{'type': 'image', 'mime_type': 'image/png', 'data': b64((WORK / 'base_canvas_white.png').read_bytes())},
             {'type': 'image', 'mime_type': 'image/png', 'data': b64(png_bytes(photo))}]
    for i in range(style_count()):
        parts.append({'type': 'image', 'mime_type': 'image/png', 'data': b64((WORK / f'style_{i + 1}.png').read_bytes())})
    parts.append({'type': 'text', 'text': PROMPT})
    body = {
        'model': model,
        'input': parts,
        'response_format': {'type': 'image', 'background': 'transparent', 'mime_type': 'image/png',
                            'aspect_ratio': '1:1', 'image_size': '1K'},
    }
    req = urllib.request.Request(
        'https://generativelanguage.googleapis.com/v1beta/interactions', method='POST',
        data=json.dumps(body).encode(),
        headers={'x-goog-api-key': key, 'Content-Type': 'application/json', 'Api-Revision': '2026-05-20'})
    status, raw = http(req, timeout=600)
    if status != 200:
        raise RuntimeError(f'gemini {status}: {raw[:600].decode("utf-8", "replace")}')
    res = json.loads(raw)
    for step in res.get('steps', []):
        if step.get('type') != 'model_output':
            continue
        for c in step.get('content', []):
            if c.get('type') == 'image':
                return base64.b64decode(c['data']), {'usage': res.get('usage')}
    raise RuntimeError('gemini: no image in response: ' + raw[:400].decode('utf-8', 'replace'))


def run_flux(photo, model):
    key = keyed('BFL_API_KEY')
    uri = lambda data: 'data:image/png;base64,' + b64(data)
    images = [uri((WORK / 'base_canvas_white.png').read_bytes()), uri(png_bytes(photo))]
    for i in range(style_count()):
        images.append(uri((WORK / f'style_{i + 1}.png').read_bytes()))
    body = {
        'prompt': PROMPT, 'images': images[:9],
        'mask': uri((WORK / 'mask_flux.png').read_bytes()),
        'aspect_ratio': 'match_first_image', 'resolution': 'match_first_image',
        'output_format': 'png', 'mode': model, 'safety_tolerance': 2,
    }
    req = urllib.request.Request(f'https://api.bfl.ai/v1/flux-3.1-image', method='POST',
                                 data=json.dumps(body).encode(),
                                 headers={'x-key': key, 'Content-Type': 'application/json'})
    status, raw = http(req, timeout=120)
    if status != 200:
        raise RuntimeError(f'flux {status}: {raw[:600].decode("utf-8", "replace")}')
    job = json.loads(raw)
    deadline = time.time() + 600
    while time.time() < deadline:
        time.sleep(1.5)
        preq = urllib.request.Request(job['polling_url'], headers={'x-key': key})
        status, raw = http(preq, timeout=60)
        if status != 200:
            continue
        res = json.loads(raw)
        st = res.get('status')
        if st == 'Ready':
            status, img = http(urllib.request.Request(res['result']['sample']), timeout=120)
            return img, {'cost_credits': job.get('cost'), 'output_mp': job.get('output_mp')}
        if st in ('Request Moderated', 'Content Moderated', 'Error', 'Task not found'):
            raise RuntimeError(f'flux status {st}: {json.dumps(res)[:400]}')
    raise RuntimeError('flux: timed out')


# Runware models that take settings.background = transparent (per their schemas).
RUNWARE_TRANSPARENT = {
    'openai:gpt-image@2.6-sunburst', 'openai:gpt-image@2.6-flare',
    'google:gemini-nano-banana@3', 'bytedance:seedream@5.5',
}
# Runware models with inputs.maskImage (white = edit, black = kept).
RUNWARE_MASK = {
    'openai:gpt-image@2.6-sunburst', 'openai:gpt-image@2.6-flare',
    'google:gemini-nano-banana@3', 'bfl:flux@3.1-image',
}


FACE_PROPS_PROMPT = (
    '\n\nFace accessories: if the person in image 2 wears glasses or sunglasses, '
    'draw the COMPLETE glasses on the character over the unchanged eyes: full left '
    'and right rims including the lower edges under the eyes, a continuous nose '
    'bridge, same frame shape, thickness and color, as clean pixel lines; clear '
    'lenses so the eyes stay fully visible (tinted only for sunglasses). Do not '
    'crop the bottoms or omit the bridge. Do not move or redraw the eyes.'
)


def run_runware(photo, model, face_props=False):
    """One imageInference task over Runware's HTTP API. Image 1 is the base
    (the mask, where supported, matches its size), image 2 the photo,
    images 3+ the style references."""
    key = keyed('RUNWARE_API_KEY')
    uri = lambda data: 'data:image/png;base64,' + b64(data)
    refs = [uri((WORK / 'base_canvas_white.png').read_bytes()), uri(png_bytes(photo))]
    for i in range(style_count()):
        refs.append(uri((WORK / f'style_{i + 1}.png').read_bytes()))
    inputs = {'referenceImages': refs}
    if model in RUNWARE_MASK:
        inputs['referenceImages'] = refs[:9]
        mask = 'mask_flux_glasses.png' if face_props else 'mask_flux.png'
        inputs['maskImage'] = uri((WORK / mask).read_bytes())
    task = {
        'taskType': 'imageInference',
        'taskUUID': str(uuid.uuid4()),
        'model': model,
        'positivePrompt': PROMPT + (FACE_PROPS_PROMPT if face_props else ''),
        'inputs': inputs,
        'width': CANVAS, 'height': CANVAS,
        'numberResults': 1,
        # A URL keeps the reply small; a base64 image in the reply was
        # once cut off mid-way (the image was charged and lost).
        'outputType': 'URL',
        'outputFormat': 'PNG',
        'includeCost': True,
    }
    if model in RUNWARE_TRANSPARENT:
        task['settings'] = {'background': 'transparent'}

    def call(tasks, timeout=200):
        return runware_post(tasks, timeout=timeout)

    res = call([task])
    deadline = time.time() + 600
    while True:
        rows = [r for r in res.get('data', []) if r.get('taskUUID') == task['taskUUID']]
        done = [r for r in rows if r.get('imageURL') or r.get('imageBase64Data')]
        if done:
            row = done[0]
            if row.get('imageBase64Data'):
                return base64.b64decode(row['imageBase64Data']), {'cost_usd': row.get('cost')}
            for _ in range(3):
                status, img = http(urllib.request.Request(row['imageURL']), timeout=120)
                if status == 200 and img[:8] == b'\x89PNG\r\n\x1a\n':
                    return img, {'cost_usd': row.get('cost'), 'image_url_expires': '7 days'}
                time.sleep(2)
            raise RuntimeError(f'runware: could not download {row["imageURL"]}')
        if time.time() > deadline:
            raise RuntimeError('runware: timed out')
        # Still running (HTTP sync hands over to async after 120 s).
        time.sleep(3)
        res = call([{'taskType': 'getResponse', 'taskUUID': task['taskUUID']}], timeout=60)


PROVIDERS = {
    'openai': (run_openai, 'gpt-image-2.5-sunburst'),
    'gemini': (run_gemini, 'gemini-nano-banana-3'),
    'flux': (run_flux, 'quality'),
    'runware': (run_runware, 'bfl:flux@3.1-image'),
}


def run(provider, model, only, repeat, face_props=False):
    fn, default_model = PROVIDERS[provider]
    if face_props and provider != 'runware':
        sys.exit('--face-props is only wired for --provider runware')
    model = model or default_model
    if not (WORK / 'base_canvas.png').exists():
        prepare()
    photos = sorted(p for p in PHOTOS.iterdir() if p.suffix.lower() in ('.jpg', '.jpeg', '.png', '.webp'))
    if only:
        photos = [p for p in photos if p.stem in only]
    if not photos:
        sys.exit(f'No photos in {PHOTOS}')
    raw_dir = OUT / 'raw'
    raw_dir.mkdir(parents=True, exist_ok=True)
    meta_path = OUT / 'runs.json'
    meta = json.loads(meta_path.read_text('utf-8')) if meta_path.exists() else []
    for p in photos:
        for k in range(repeat):
            safe_model = ''.join(ch if ch.isalnum() or ch in '.-' else '_' for ch in model)
            tag = f'{p.stem}__{provider}__{safe_model}__{k + 1}' + ('__faceprops' if face_props else '')
            log('->', tag)
            t0 = time.time()
            try:
                if face_props:
                    data, info = fn(photo_input(p), model, face_props=True)
                else:
                    data, info = fn(photo_input(p), model)
                (raw_dir / f'{tag}.png').write_bytes(data)
                ok, err = True, None
            except Exception as e:  # keep going with the other photos
                ok, err, info = False, str(e)[:800], {}
                log('   failed:', err)
            secs = round(time.time() - t0, 1)
            meta.append({'tag': tag, 'photo': p.name, 'provider': provider, 'model': model,
                         'face_props': face_props,
                         'ok': ok, 'error': err, 'seconds': secs, **info})
            meta_path.write_text(json.dumps(meta, ensure_ascii=False, indent=1), 'utf-8')
            log(f'   {"ok" if ok else "FAILED"} in {secs}s')


# ------------------------------------------------------- post-processing
def remove_background(img):
    """Alpha from the model if it gave one; else flood away the flat
    background from the borders."""
    img = img.convert('RGBA')
    px = img.load()
    w, h = img.size
    a = img.getchannel('A')
    if a.getextrema()[0] < 250:
        # Already cut out, but a masked model can leave the locked floor as
        # an opaque white block: flood away near-white touching the border.
        bg = (255, 255, 255)
    else:
        border = [px[x, 0] for x in range(0, w, 7)] + [px[0, y] for y in range(0, h, 7)]
        bg = tuple(int(statistics.median(c[i] for c in border)) for i in range(3))
    # Sum of channel differences. Model backgrounds stay within ~13 of their
    # median; pale skin is ~38 from white and ivory cloth ~20, so 16 keeps
    # them even where they touch the background without an outline.
    limit = 16

    def near(c):
        if c[3] < 128:
            return True
        return abs(c[0] - bg[0]) + abs(c[1] - bg[1]) + abs(c[2] - bg[2]) <= limit

    seen = bytearray(w * h)
    stack = [(x, y) for x in range(w) for y in (0, h - 1)] + [(x, y) for y in range(h) for x in (0, w - 1)]
    while stack:
        x, y = stack.pop()
        i = y * w + x
        if seen[i] or not near(px[x, y]):
            continue
        seen[i] = 1
        px[x, y] = (0, 0, 0, 0)
        if x > 0: stack.append((x - 1, y))
        if x < w - 1: stack.append((x + 1, y))
        if y > 0: stack.append((x, y - 1))
        if y < h - 1: stack.append((x, y + 1))
    # Key color anywhere, also walled-in pockets the border flood cannot
    # reach (between a side ponytail and the body, between arm and body).
    for y in range(h):
        for x in range(w):
            c = px[x, y]
            if c[3] and _is_key(c):
                px[x, y] = (0, 0, 0, 0)
    return img


def sampler(img):
    """Read the model output as if it were the 1024 canvas."""
    px = img.load()
    w, h = img.size
    sx, sy = w / CANVAS, h / CANVAS

    def at(cx, cy, s, dx, dy, fx=0.5, fy=0.5):
        x = PAD + CANVAS_CELL * (cx + fx)
        y = PAD + CANVAS_CELL * (cy + fy)
        x = (CANVAS / 2 + s * (x - CANVAS / 2) + dx) * sx
        y = (CANVAS / 2 + s * (y - CANVAS / 2) + dy) * sy
        xi, yi = int(x), int(y)
        if 0 <= xi < w and 0 <= yi < h:
            return px[xi, yi]
        return (0, 0, 0, 0)
    return at


def flat(c):
    if c[3] < 128:
        return (255, 255, 255)
    return c[:3]


def align(img, base, keep):
    """Find the shift and scale that put the model's head on our head."""
    at = sampler(img)
    bp, kp = base.load(), keep.load()
    cells = [(cx, cy) for cy in range(0, GRID, 2) for cx in range(0, GRID, 2) if kp[cx, cy]]
    want = {c: flat(bp[c]) for c in cells}

    def score(s, dx, dy):
        t = 0
        for (cx, cy) in cells:
            a = flat(at(cx, cy, s, dx, dy))
            b = want[(cx, cy)]
            t += abs(a[0] - b[0]) + abs(a[1] - b[1]) + abs(a[2] - b[2])
        return t

    # Start from the hamster ears: every model keeps them, even the ones that
    # redraw the face at another size. Then fine-tune on the face colors.
    best = (score(1, 0, 0), 1.0, 0, 0)
    guess = ear_guess(img, base)
    if guess:
        s, dx, dy = guess
        v = score(s, dx, dy)
        if v < best[0]:
            best = (v, s, dx, dy)
    for dy in range(-48, 49, 8):
        for dx in range(-48, 49, 8):
            v = score(1.0, dx, dy)
            if v < best[0]:
                best = (v, 1.0, dx, dy)
    _, s0, dx0, dy0 = best
    for s in [s0 + 0.01 * i for i in range(-4, 5)]:
        for dy in range(dy0 - 12, dy0 + 13, 2):
            for dx in range(dx0 - 12, dx0 + 13, 2):
                v = score(s, dx, dy)
                if v < best[0]:
                    best = (v, s, dx, dy)
    return best[1:], best[0] / max(1, len(cells))


def _ear_pink(c):
    r, g, b = c[:3]
    return c[3] >= 128 and r > 215 and 120 < g < 200 and 130 < b < 215 and r - g > 40


def _ear_centres(points):
    """Two centroids (left, right ear) of the pink inner-ear pixels."""
    if len(points) < 20:
        return None
    mid = statistics.median(p[0] for p in points)
    left = [p for p in points if p[0] < mid]
    right = [p for p in points if p[0] >= mid]
    if len(left) < 8 or len(right) < 8:
        return None
    c = lambda ps: (sum(p[0] for p in ps) / len(ps), sum(p[1] for p in ps) / len(ps))
    return c(left), c(right)


def ear_guess(img, base):
    """Scale and shift (in canvas px) that put the model's ears on ours."""
    # Our ears, in canvas coordinates.
    bp = base.load()
    ours = [(PAD + CANVAS_CELL * (x + 0.5), PAD + CANVAS_CELL * (y + 0.5))
            for (x0, y0, x1, y1) in EAR_BOXES
            for y in range(y0, y1 + 1) for x in range(x0, x1 + 1) if _ear_pink(bp[x, y])]
    ob = _ear_centres(ours)
    # The model's ears: pink pixels in the top part of the figure (below
    # that, pink is the cheeks).
    px = img.load()
    w, h = img.size
    a = img.getchannel('A').getbbox()
    if not a or not ob:
        return None
    top, bottom = a[1], a[1] + (a[3] - a[1]) * 0.22
    theirs = [(x * CANVAS / w, y * CANVAS / h)
              for y in range(int(top), int(bottom), 2) for x in range(0, w, 2) if _ear_pink(px[x, y])]
    om = _ear_centres(theirs)
    if not om:
        return None
    (b1, b2), (m1, m2) = ob, om
    db = math.hypot(b2[0] - b1[0], b2[1] - b1[1])
    dm = math.hypot(m2[0] - m1[0], m2[1] - m1[1])
    if db < 1:
        return None
    s = dm / db
    c = CANVAS / 2
    dx = m1[0] - c - s * (b1[0] - c)
    dy = m1[1] - c - s * (b1[1] - c)
    return s, round(dx), round(dy)


def snap(img, s, dx, dy):
    at = sampler(img)
    out = Image.new('RGBA', (GRID, GRID), (0, 0, 0, 0))
    op = out.load()
    for cy in range(GRID):
        for cx in range(GRID):
            samples = [at(cx, cy, s, dx, dy, fx, fy) for fy in (0.3, 0.5, 0.7) for fx in (0.3, 0.5, 0.7)]
            solid = [c for c in samples if c[3] >= 128]
            if len(solid) < 5:
                continue
            op[cx, cy] = tuple(int(statistics.median(c[i] for c in solid)) for i in range(3)) + (255,)
    return out


def limit_colors(grid, keep, n=28):
    """Flat palette for the new clothes, no dithering."""
    gp, kp = grid.load(), keep.load()
    cells = [(x, y) for y in range(GRID) for x in range(GRID) if gp[x, y][3] and not kp[x, y]]
    if not cells:
        return grid
    strip = Image.new('RGB', (len(cells), 1))
    sp = strip.load()
    for i, c in enumerate(cells):
        sp[i, 0] = gp[c][:3]
    q = strip.quantize(colors=n, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).convert('RGB')
    qp = q.load()
    for i, c in enumerate(cells):
        gp[c] = qp[i, 0] + (255,)
    return grid


def clean(grid, keep, outline):
    gp, kp = grid.load(), keep.load()
    # A ground line some models draw under the feet: any run wider than the
    # figure can ever be (the base is ~80 cells wide) is not the character.
    for y in range(GRID):
        x = 0
        while x < GRID:
            if not gp[x, y][3]:
                x += 1
                continue
            start = x
            while x < GRID and gp[x, y][3]:
                x += 1
            if x - start > 100:
                for xx in range(start, x):
                    if not kp[xx, y]:
                        gp[xx, y] = (0, 0, 0, 0)
    # Lone pixels floating in the air.
    for y in range(GRID):
        for x in range(GRID):
            if not gp[x, y][3] or kp[x, y]:
                continue
            n = sum(1 for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
                    if 0 <= x + dx < GRID and 0 <= y + dy < GRID and gp[x + dx, y + dy][3])
            if n == 0:
                gp[x, y] = (0, 0, 0, 0)
    # A dark outline wherever the clothes meet the air, like the base art.
    edits = []
    for y in range(GRID):
        for x in range(GRID):
            c = gp[x, y]
            if not c[3] or kp[x, y]:
                continue
            edge = any(not (0 <= x + dx < GRID and 0 <= y + dy < GRID) or not gp[x + dx, y + dy][3]
                       for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            if edge and (0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]) > 95:
                edits.append((x, y))
    for p in edits:
        gp[p] = outline
    return grid


def thin_outline(grid, keep):
    """The base art has a 1-cell outline with a lighter fill right inside.
    Models often draw the rim 2 cells thick (outline plus a dark band), which
    reads as a heavy edge next to shop characters. Where a dark cell sits
    just inside the outline and the cell beyond it is clearly lighter, it
    takes that lighter color, so the rim is 1 cell again. Dark clothes stay
    (the cell beyond is dark too); the locked face and ears are not touched."""
    gp, kp = grid.load(), keep.load()

    def opaque(x, y):
        return 0 <= x < GRID and 0 <= y < GRID and gp[x, y][3]

    edits = {}
    for y in range(GRID):
        for x in range(GRID):
            if not gp[x, y][3]:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                if opaque(x - dx, y - dy):
                    continue                      # not air on this side
                cx, cy, fx, fy = x + dx, y + dy, x + 2 * dx, y + 2 * dy
                if not (opaque(cx, cy) and opaque(fx, fy)) or kp[cx, cy]:
                    continue
                c, f = gp[cx, cy], gp[fx, fy]
                # the inner cell must not touch the air itself
                if any(not opaque(cx + ex, cy + ey) for ex, ey in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                    continue
                if _lum(c) < 70 and _lum(f) >= _lum(c) + 22:
                    edits[(cx, cy)] = f
    for p, col in edits.items():
        gp[p] = col
    return len(edits)


def fix_face_fringe(grid, base, keep):
    """Where the drawn hair meets the locked face, models leave a 1-cell
    halo in some other color (yellowish, grey). Such a cell, touching the
    face skin and next to hair, takes the hair's color. Skin-colored cells
    (bangs gaps, forehead) and anything below the chin stay as drawn."""
    gp, bp, kp = grid.load(), base.load(), keep.load()
    skin = [bp[x, y][:3] for y in range(FACE_ROWS[0], FACE_ROWS[1]) for x in range(GRID)
            if kp[x, y] and bp[x, y][3] and _lum(bp[x, y]) > 200]
    skin_ref = tuple(int(statistics.median(c[i] for c in skin)) for i in range(3)) if skin else (250, 238, 230)

    def dist(a, b):
        return sum(abs(a[i] - b[i]) for i in range(3))

    edits = {}
    for y in range(min(NECK_ROW, GRID)):
        for x in range(GRID):
            c = gp[x, y]
            if not c[3] or kp[x, y] or _lum(c) <= 95 or dist(c, skin_ref) < 60:
                continue
            nb = [(x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
                  if 0 <= x + dx < GRID and 0 <= y + dy < GRID]
            if not any(kp[q] and gp[q][3] and dist(gp[q], skin_ref) < 40 for q in nb):
                continue
            hair = [gp[q] for q in nb if not kp[q] and gp[q][3] and _lum(gp[q]) < 90]
            if not hair:
                continue
            edits[(x, y)] = tuple(int(statistics.median(h[i] for h in hair)) for i in range(3)) + (255,)
    for q, col in edits.items():
        gp[q] = col
    return len(edits)


def fill_hair_pockets(grid, keep):
    """Holes in the hair the model left as background.

    1) Enclosed pockets mostly ringed by hair → fill (classic).
    2) Small bays open to the canvas edge in the crown→shoulder band → fill
       when mostly ringed by hair (lower-side hair often opens to air).
    3) A few morphological passes close shallow notches (3+ hair neighbors).

    Hair colours are sampled from crown through mid-torso sides — not only
    the forehead — so lower-strand shades still match."""
    gp, kp = grid.load(), keep.load()
    # Crown through side/lower hair (past the chin a bit for long styles).
    y_lo = max(0, FOREHEAD_ROWS[0] - 16)
    y_hi = min(GRID, NECK_ROW + 40)
    hair = {}
    for y in range(y_lo, y_hi):
        for x in range(GRID):
            c = gp[x, y]
            if c[3] and not kp[x, y] and 25 <= _lum(c) < 210 and not _skin(c):
                hair[c[:3]] = hair.get(c[:3], 0) + 1
    hair = {c for c, n in hair.items() if n >= 3}
    if not hair:
        return 0

    def is_hair(c, tol=36):
        return any(sum(abs(c[i] - h[i]) for i in range(3)) <= tol for h in hair)

    def ring_stats(comp):
        ring = [gp[x + dx, y + dy]
                for x, y in comp
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
                if 0 <= x + dx < GRID and 0 <= y + dy < GRID and gp[x + dx, y + dy][3]]
        colored = [c for c in ring if _lum(c) >= 55]
        hairy = [c for c in colored if is_hair(c)]
        return colored, hairy

    def median_fill(hairy):
        return tuple(int(statistics.median(c[i] for c in hairy)) for i in range(3)) + (255,)

    seen, filled = set(), 0
    for y0 in range(GRID):
        for x0 in range(GRID):
            if (x0, y0) in seen or gp[x0, y0][3]:
                continue
            comp, stack, edge = [], [(x0, y0)], False
            seen.add((x0, y0))
            while stack:
                x, y = stack.pop()
                comp.append((x, y))
                if x in (0, GRID - 1) or y in (0, GRID - 1):
                    edge = True
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    q = (x + dx, y + dy)
                    if 0 <= q[0] < GRID and 0 <= q[1] < GRID and q not in seen and not gp[q][3]:
                        seen.add(q)
                        stack.append(q)
            if len(comp) > 500:
                continue
            mid_y = sum(p[1] for p in comp) / len(comp)
            in_hair_band = y_lo <= mid_y < y_hi
            colored, hairy = ring_stats(comp)
            if not colored or not hairy:
                continue
            ratio = len(hairy) / len(colored)
            # Enclosed: slightly looser ratio. Open bays: only small ones in
            # the hair band with a stronger hair ring (else leg/arm gaps).
            if edge:
                if not in_hair_band or len(comp) > 140 or ratio < 0.7:
                    continue
            else:
                if ratio < 0.55:
                    continue
            fill = median_fill(hairy)
            for q in comp:
                gp[q] = fill
            filled += len(comp)

    # Close shallow notches / 1-cell gaps along lower hair (iterative).
    for _ in range(3):
        edits = []
        for y in range(y_lo, y_hi):
            for x in range(GRID):
                if gp[x, y][3] or kp[x, y]:
                    continue
                n4 = [(x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
                      if 0 <= x + dx < GRID and 0 <= y + dy < GRID]
                opaque = [gp[q] for q in n4 if gp[q][3]]
                hairy = [c for c in opaque if is_hair(c)]
                if len(hairy) >= 3 or (
                        len(opaque) >= 3 and hairy and len(hairy) / len(opaque) >= 0.75):
                    edits.append(((x, y), median_fill(hairy)))
        if not edits:
            break
        for q, col in edits:
            gp[q] = col
            filled += 1
    return filled


def drop_floaters(grid, max_cells=4):
    """Tiny specks floating apart from the figure (8-connected pieces of at
    most [max_cells]), locked cells included: the ear lock reaches a few base
    pixels that float once the new hair is drawn differently."""
    gp = grid.load()
    seen, dropped = set(), 0
    for y0 in range(GRID):
        for x0 in range(GRID):
            if (x0, y0) in seen or not gp[x0, y0][3]:
                continue
            comp, stack = [], [(x0, y0)]
            seen.add((x0, y0))
            while stack:
                x, y = stack.pop()
                comp.append((x, y))
                for dx in (-1, 0, 1):
                    for dy in (-1, 0, 1):
                        q = (x + dx, y + dy)
                        if (dx or dy) and 0 <= q[0] < GRID and 0 <= q[1] < GRID                                 and q not in seen and gp[q][3]:
                            seen.add(q)
                            stack.append(q)
            if len(comp) <= max_cells:
                for q in comp:
                    gp[q] = (0, 0, 0, 0)
                dropped += len(comp)
    return dropped


def _blush(c):
    return c[3] and c[0] > 220 and c[0] - c[1] > 45 and c[0] - c[2] > 35


def glasses_frame(grid, base):
    """Full glasses in the eye band: left rim, right rim, bridge and lower
    edges kept as one piece. Spanning shapes are kept; if the bridge is
    missing but both eye rims are present, both rims are kept (bridge can
    be patched by paint_glasses_bridge). Separate blobs inside the lenses
    (model-drawn eyes) stay out so base eyes show through."""
    gp = grid.load()
    x0, y0, x1, y1 = GLASSES_BAND

    def ink(x, y):
        c = gp[x, y]
        return c[3] and not _skin(c) and not _blush(c) and _lum(c) < 210

    cells = {(x, y) for y in range(y0, y1 + 1) for x in range(x0, x1 + 1) if ink(x, y)}
    seen, comps = set(), []
    for start in cells:
        if start in seen:
            continue
        comp, stack = set(), [start]
        while stack:
            p = stack.pop()
            if p in seen or p not in cells:
                continue
            seen.add(p)
            comp.add(p)
            x, y = p
            stack += [(x + dx, y + dy) for dx in (-1, 0, 1) for dy in (-1, 0, 1) if dx or dy]
        if len(comp) >= 6:
            comps.append(comp)

    keep, lefts, rights = set(), [], []
    for comp in comps:
        xs = [p[0] for p in comp]
        lo, hi = min(xs), max(xs)
        cx = sum(xs) / len(xs)
        # One connected frame across both eyes (rims + bridge / lower bar).
        if lo <= 72 and hi >= 86 and hi - lo >= 16:
            keep |= comp
        elif cx < 78 and hi - lo >= 4 and len(comp) >= 10:
            lefts.append(comp)
        elif cx > 80 and hi - lo >= 4 and len(comp) >= 10:
            rights.append(comp)
    # Bridge missing: still keep both eye rims as the full glasses pair.
    if lefts and rights:
        for comp in lefts + rights:
            keep |= comp
    return keep


def paint_glasses_bridge(grid, frame):
    """If left and right rims exist but the nose bridge is a gap, draw a
    short bridge from nearby rim colour. Returns cells that were painted
    (also meant to be treated as frame over the locked face)."""
    if not frame:
        return set()
    gp = grid.load()
    x0, y0, x1, y1 = GLASSES_BAND
    left = [p for p in frame if p[0] <= 74]
    right = [p for p in frame if p[0] >= 84]
    if not left or not right:
        return set()
    # Rows where both rims have ink — typical bridge height.
    left_rows = {y for (_, y) in left}
    right_rows = {y for (_, y) in right}
    rows = sorted(left_rows & right_rows)
    if not rows:
        # Nearby rows: allow ±1 so a slight vertical mismatch still bridges.
        rows = sorted(r for r in left_rows if any(abs(r - rr) <= 1 for rr in right_rows))
    if not rows:
        return set()
    # Prefer the middle of the overlapping band (bridge sits between the eyes).
    mid = rows[len(rows) // 2]
    bridge_rows = [r for r in range(mid - 1, mid + 2) if y0 <= r <= y1]
    colours = [gp[x, y] for (x, y) in frame if _lum(gp[x, y]) < 180]
    if not colours:
        return set()
    fill = tuple(int(statistics.median(c[i] for c in colours)) for i in range(3)) + (255,)
    painted = set()
    for y in bridge_rows:
        for x in range(75, 84):
            c = gp[x, y]
            # Empty or face-skin gap only — do not overwrite an existing rim.
            if c[3] and not _skin(c) and not _blush(c) and _lum(c) < 210:
                continue
            gp[x, y] = fill
            painted.add((x, y))
    return painted


FOREHEAD_ROWS = (50, FACE_ROWS[0])  # between the hairline and the face lock


def fix_forehead(grid, base, keep):
    """Forehead above the face lock: new bangs may cover it (hair stays),
    but wherever skin shows it is the base's own forehead skin, so the
    forehead never changes color and the base skin never shows through
    the new bangs.

    Where the new hair leaves forehead bare that the base's bangs covered
    (a center part, hair pulled back), there is no base skin to copy: that
    skin is one flat tone, the base face's main one. Picking per-row tones
    there gave stripes (blush pink, edge greys). Light cells the model
    left inside that bare skin (a pale grey band) become skin too."""
    gp, bp, kp = grid.load(), base.load(), keep.load()
    y0, y1 = FOREHEAD_ROWS
    face_skin = sorted((bp[x, y] for y in range(70, 87) for x in range(60, 100) if _skin(bp[x, y])), key=_lum)
    flat = face_skin[len(face_skin) // 2] if face_skin else (252, 240, 233, 255)

    def bare(c):
        return c[3] and _skin(c)

    for y in range(y0, y1):
        for x in range(GRID):
            if kp[x, y]:
                continue
            g = gp[x, y]
            if not bare(g):
                continue  # hair, outline or nothing: the model's drawing stays
            # One flat tone everywhere: the base's own pixels here carry the
            # shade of its bangs, which reads as a stripe once they are gone.
            gp[x, y] = flat

    # Light, non-hair cells walled in by bare skin (2+ skin sides): skin.
    for _ in range(2):
        edits = []
        for y in range(y0, y1):
            for x in range(1, GRID - 1):
                g = gp[x, y]
                if kp[x, y] or not g[3] or _skin(g) or _lum(g) < 120:
                    continue
                sides = sum(1 for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
                            if 0 <= y + dy < GRID and (_skin(gp[x + dx, y + dy]) or kp[x + dx, y + dy]))
                if sides >= 2:
                    edits.append((x, y))
        for q in edits:
            gp[q] = flat

    # The face lock's top rows carry the base bangs' shadow. Under a bare
    # forehead that shadow is a line: there it takes the flat tone too.
    for y in range(FACE_ROWS[0], FACE_ROWS[0] + 3):
        for x in range(GRID):
            c, above = gp[x, y], gp[x, y - 1]
            if kp[x, y] and _skin(c) and c != flat and above[:3] == flat[:3]:
                gp[x, y] = flat


def remove_ghost_ears(grid, base, keep):
    """Our ears are pasted back exactly (head_mask), but the model draws its
    own pair too, a little bigger, higher or in another colour (even hair
    colour). Whatever it drew around our ears stayed as a second pair.
    1. Beside and above each ear, on its outer side, nothing but our ear may
       stand where the base art is empty: clear it, whatever its colour (a
       bun on top of the head, between the ears, is not touched).
    2. Inside the base silhouette, cells in the ear's colours are the model's
       ear over the head: they become hair. Light hair like the ears is left
       alone there, since it cannot be told apart."""
    gp, bp, kp = grid.load(), base.load(), keep.load()
    cleared = 0
    for i, (x0, y0, x1, y1) in enumerate(EAR_BOXES):
        xs = range(max(0, x0 - 12), x1 + 1) if i == 0 else range(x0, min(GRID, x1 + 13))
        for y in range(max(0, y0 - 12), y1 + 4):
            for x in xs:
                if not kp[x, y] and not bp[x, y][3] and gp[x, y][3]:
                    gp[x, y] = (0, 0, 0, 0)
                    cleared += 1
    pal = {bp[c][:3] for c in ear_cells(base) if _lum(bp[c]) >= 95}

    def earlike(c):
        return c[3] and any(abs(c[0] - p[0]) + abs(c[1] - p[1]) + abs(c[2] - p[2]) <= 60
                            for p in pal)

    hair = [gp[x, y] for y in range(52, 67) for x in range(30, 130)
            if gp[x, y][3] and not kp[x, y]]
    if hair and sum(1 for c in hair if earlike(c)) > 0.4 * len(hair):
        return cleared
    zone = set()
    for (x0, y0, x1, y1) in EAR_BOXES:
        for y in range(max(0, y0 - 12), y1 + 3):
            for x in range(max(0, x0 - 12), min(GRID, x1 + 13)):
                zone.add((x, y))
    gone = [p for p in zone if not kp[p] and bp[p][3] and earlike(gp[p])]
    top = [gp[x, y][:3] for y in range(30, 52) for x in range(64, 96)
           if gp[x, y][3] and not kp[x, y] and _lum(gp[x, y]) < 95]
    if gone and top:
        fill = tuple(int(statistics.median(c[i] for c in top)) for i in range(3)) + (255,)
        for p in gone:
            gp[p] = fill
    return cleared + len(gone)


def clear_locked_floor(img, base):
    """The fit model gets the floor under the feet locked as plain white. When
    the rest of its background is another colour (magenta), that white strip
    is not "the background" and stayed as an opaque block down to the image
    edge: the figure then measured 21 rows taller than the base and the job
    failed. White below the base's floor line is never the character."""
    floor = base.getchannel('A').getbbox()[3]
    w, h = img.size
    y0 = int((PAD + CANVAS_CELL * (floor + 1)) * h / CANVAS)
    px = img.load()
    for y in range(max(0, y0), h):
        for x in range(w):
            c = px[x, y]
            if c[3] and abs(c[0] - 255) + abs(c[1] - 255) + abs(c[2] - 255) <= 24:
                px[x, y] = (0, 0, 0, 0)


def drop_ground_line(grid, keep):
    """A floor line or shadow some models draw under the shoes. In the
    bottom rows every cell of a foot stands on something right above it
    (shop art: 6 exceptions in 11,000 cells); a line runs on past the shoes
    and under the gap between the legs with nothing above. Those cells go,
    row by row from the top, so a thick line goes too."""
    gp, kp = grid.load(), keep.load()
    box = grid.getchannel('A').getbbox()
    if not box:
        return 0
    bottom = box[3] - 1
    cleared = 0
    for y in range(max(1, bottom - 2), bottom + 1):
        for x in range(GRID):
            if not gp[x, y][3] or kp[x, y]:
                continue
            if not any(0 <= x + d < GRID and gp[x + d, y - 1][3] for d in (-1, 0, 1)):
                gp[x, y] = (0, 0, 0, 0)
                cleared += 1
    return cleared


def post_one(raw_path, base, keep, outline, face_props=False):
    img = remove_background(Image.open(raw_path))
    clear_locked_floor(img, base)
    (s, dx, dy), err = align(img, base, keep)
    grid = snap(img, s, dx, dy)
    base_bottom = base.getchannel('A').getbbox()[3]
    got = grid.getchannel('A').getbbox()
    taller = (got[3] - base_bottom) if got else 0
    limit_colors(grid, keep)
    # The face and ears: always the original pixels. Exception at the top of
    # the face: where the model drew new bangs over what was forehead skin
    # in the base, keep the hair (else a pale stripe shows through it).
    gp, bp, kp = grid.load(), base.load(), keep.load()
    fy0 = FACE_ROWS[0]
    frame = glasses_frame(grid, base) if face_props else set()
    if face_props and frame:
        frame |= paint_glasses_bridge(grid, frame)
    for y in range(GRID):
        for x in range(GRID):
            if not kp[x, y]:
                continue
            if (x, y) in frame and not (bp[x, y][3] and _lum(bp[x, y]) < 90):
                continue                              # full glasses frame over the face
            gp[x, y] = bp[x, y]
    remove_ghost_ears(grid, base, keep)
    fix_forehead(grid, base, keep)
    clean(grid, keep, outline)
    fill_hair_pockets(grid, keep)
    drop_floaters(grid)
    drop_ground_line(grid, keep)
    thin_outline(grid, keep)
    fix_face_fringe(grid, base, keep)
    # Rows the figure grew below the base's feet (should be 0).
    return grid, {'scale': s, 'dx': dx, 'dy': dy, 'head_error': round(err, 1),
                  'taller_rows': taller}


def base_outline(base):
    """The base art's darkest common edge color."""
    bp = base.load()
    edge = []
    for y in range(GRID):
        for x in range(GRID):
            c = bp[x, y]
            if c[3] and any(not (0 <= x + dx < GRID and 0 <= y + dy < GRID) or not bp[x + dx, y + dy][3]
                            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                edge.append(c[:3])
    edge.sort(key=lambda c: sum(c))
    dark = edge[: max(1, len(edge) // 3)]
    return tuple(int(statistics.median(c[i] for c in dark)) for i in range(3)) + (255,)


def lineup(grid):
    """The result next to the base and the style references, same scale."""
    tiles = [Image.open(WORK / 'base_640.png').convert('RGBA'), grid_to_640(grid)]
    tiles += [grid_to_640(to_grid(Image.open(p))) for p in STYLE_REFS]
    sheet = Image.new('RGBA', (320 * len(tiles), 320), (243, 247, 253, 255))
    for i, t in enumerate(tiles):
        sheet.alpha_composite(t.resize((320, 320), Image.NEAREST), (320 * i, 0))
    return sheet


def post():
    if not (WORK / 'base_grid.png').exists():
        prepare()
    base = Image.open(WORK / 'base_grid.png').convert('RGBA')
    keep = Image.open(WORK / 'keep_grid.png').convert('L')
    outline = base_outline(base)
    (OUT / 'final').mkdir(parents=True, exist_ok=True)
    (OUT / 'lineup').mkdir(parents=True, exist_ok=True)
    info = {}
    for raw in sorted((OUT / 'raw').glob('*.png')):
        grid, meta = post_one(raw, base, keep, outline, face_props=raw.stem.endswith('__faceprops'))
        grid_to_640(grid).save(OUT / 'final' / raw.name)
        lineup(grid).save(OUT / 'lineup' / raw.name)
        info[raw.stem] = meta
        log('post', raw.stem, meta)
    (OUT / 'post.json').write_text(json.dumps(info, indent=1), 'utf-8')


# ------------------------------------- two stages: free design -> FLUX fit
FIT_PROMPT = (
    'Image 1 is our pixel-art chibi character with hamster ears. Image 2 shows the '
    'same character already wearing the target hairstyle and outfit, but drawn with '
    'the wrong body size. Image 3 is the real photo the outfit comes from (details '
    'only).\n\n'
    'Redraw image 1 wearing EXACTLY the hairstyle, hair color and outfit of image 2 '
    '(same garments, layering, colors, prints, patterns, bags, shoes and '
    'accessories), fitted to the body of image 1. Keep image 1\'s height, head size, '
    'face, hamster ears, shoulder width, arm and leg length, body proportions, pose '
    'and the exact position of the feet. Do not stretch or shrink the body. A hat or '
    'cap sits between the two hamster ears, which stay fully visible poking out at '
    'both sides of it.\n\n'
    'Style: identical to image 1: chunky square pixels on one fixed grid (each art '
    'pixel is a 6x6 block), 1-pixel dark brown outlines, flat colors with 2-3 '
    'cel-shading tones, no gradients, no anti-aliasing, no blur. Plain solid '
    'magenta (#FF00FF) background exactly like image 1, no shadow, no text.'
)


NECK_ROW = 94  # first grid row under the chin


def fit_design_height(design):
    """A stage-1 design often has longer legs. Squash everything below the
    neck so its feet land on the base's feet row: the reference FLUX copies
    then already has the base's proportions (shoes included)."""
    base = Image.open(WORK / 'base_grid.png').convert('RGBA')
    fb = base.getchannel('A').getbbox()[3]
    box = design.getchannel('A').getbbox()
    if not box or box[3] <= fb:
        return design
    fd = box[3]
    out = Image.new('RGBA', design.size, (0, 0, 0, 0))
    out.paste(design.crop((0, 0, GRID, NECK_ROW)), (0, 0))
    body = design.crop((0, NECK_ROW, GRID, fd))
    body = body.resize((GRID, fb - NECK_ROW), Image.NEAREST)
    out.alpha_composite(body, (0, NECK_ROW))
    return out


def runware_edit(model, prompt, images, mask):
    """One masked Runware edit: images (PNG bytes, image 1 first), mask
    (PNG bytes, white = may change). Returns (png bytes, cost USD, seconds)."""
    key = keyed('RUNWARE_API_KEY')
    uri = lambda data: 'data:image/png;base64,' + b64(data)
    task = {
        'taskType': 'imageInference', 'taskUUID': str(uuid.uuid4()), 'model': model,
        'positivePrompt': prompt,
        'inputs': {'referenceImages': [uri(d) for d in images], 'maskImage': uri(mask)},
        'width': CANVAS, 'height': CANVAS, 'numberResults': 1,
        'outputType': 'URL', 'outputFormat': 'PNG', 'includeCost': True,
    }
    t0 = time.time()
    res = runware_post([task], timeout=200)
    row = res['data'][0]
    for _ in range(3):
        try:
            st, img = http(urllib.request.Request(row['imageURL']), timeout=120)
        except (urllib.error.URLError, TimeoutError, ConnectionError, OSError):
            st, img = 0, b''
        if st == 200 and img[:8] == b'\x89PNG\r\n\x1a\n':
            return img, row.get('cost'), round(time.time() - t0, 1)
        time.sleep(2)
    raise RuntimeError('could not download ' + row['imageURL'])


def two_stage(photo_stem, design_final, model='bfl:flux@3.1-image'):
    """Stage 2: FLUX fits the design (a stage-1 result) onto the base with
    the face, ears and floor locked, so height and proportions stay."""
    if not (WORK / 'base_canvas_white.png').exists():
        prepare()
    photo_path = next(p for p in PHOTOS.iterdir() if p.stem == photo_stem)
    design = fit_design_height(to_grid(Image.open(design_final)))
    design = on_white(grid_to_canvas(design))
    images = [(WORK / 'base_canvas_white.png').read_bytes(), png_bytes(design),
              png_bytes(photo_input(photo_path))]
    data, cost, secs = runware_edit(model, FIT_PROMPT, images, (WORK / 'mask_flux.png').read_bytes())
    tag = f'{photo_stem}__twostage__nb3-flux__1'
    (OUT / 'raw').mkdir(parents=True, exist_ok=True)
    (OUT / 'raw' / f'{tag}.png').write_bytes(data)
    meta_path = OUT / 'runs.json'
    meta = json.loads(meta_path.read_text('utf-8')) if meta_path.exists() else []
    meta.append({'tag': tag, 'photo': photo_path.name, 'provider': 'twostage', 'model': 'nano-banana-3 -> ' + model,
                 'ok': True, 'error': None, 'seconds': secs, 'cost_usd': cost, 'design': str(design_final)})
    meta_path.write_text(json.dumps(meta, ensure_ascii=False, indent=1), 'utf-8')
    log(f'two-stage {tag}: {secs}s, cost {cost}')
    return tag


def body_measure(grid):
    """Silhouette numbers to compare with the base: feet row, head height
    (top of ears to chin), shoulder width, widest torso, leg gap row."""
    a = grid.getchannel('A').load()
    rows = [y for y in range(GRID) if any(a[x, y] for x in range(GRID))]
    if not rows:
        return {}
    def width(y):
        xs = [x for x in range(GRID) if a[x, y]]
        return (max(xs) - min(xs) + 1) if xs else 0
    return {
        'top': rows[0], 'feet': rows[-1] + 1,
        'width_at_shoulders(row 100)': width(100),
        'width_at_waist(row 115)': width(115),
        'width_at_knees(row 128)': width(128),
    }


# ------------------------------------------------- one call for the server
NB3 = 'google:gemini-nano-banana@3'
FLUX = 'bfl:flux@3.1-image'


def style_count():
    return len(list(WORK.glob('style_*.png')))


def glasses_on_grid(src, photo, model=FLUX):
    """Puts the photo's glasses on a finished grid (FLUX, full glasses band).
    Keeps the whole frame (rims + bridge + lower edges), patches a missing
    bridge, then puts base eye pixels back on top. Returns (grid, cost USD)."""
    canvas = on_white(grid_to_canvas(src))
    mask = Image.new('L', (CANVAS, CANVAS), 0)
    gx0, gy0, gx1, gy1 = GLASSES_BAND
    mask.paste(255, (PAD + gx0 * CANVAS_CELL, PAD + gy0 * CANVAS_CELL,
                     PAD + (gx1 + 1) * CANVAS_CELL, PAD + (gy1 + 1) * CANVAS_CELL))
    data, cost, _ = runware_edit(model, GLASSES_PROMPT, [png_bytes(canvas), png_bytes(photo)], png_bytes(mask))
    got = snap(remove_background(Image.open(io.BytesIO(data))), 1.0, 0, 0)
    result = src.copy()
    rp, gp = result.load(), got.load()
    x0, y0, x1, y1 = GLASSES_BAND
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            g = gp[x, y]
            if not g[3] or _skin(g) or _blush(g) or _lum(g) > 235:
                continue
            rp[x, y] = g
    # Treat the pasted ink as a full frame; fill a gap at the nose if needed.
    frame = glasses_frame(result, src)
    if frame:
        paint_glasses_bridge(result, frame)
    # Base eyes (dark) stay on top of clear lenses.
    bp = src.load()
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            b = bp[x, y]
            if b[3] and _lum(b) < 90:
                rp[x, y] = b
    return result, cost


CAPTION_MODEL = 'runware:152@2'   # Qwen2.5-VL 7B, about $0.005 a question
GLASSES_QUESTION = (
    'Look only at the face of the main person in this photo. Are they wearing '
    'glasses or sunglasses on their eyes right now (not on the head, not held, '
    'not on a shirt)? Answer with exactly one word: YES or NO.'
)


def photo_wears_glasses(photo):
    """Asks a vision model whether the person in the photo wears glasses.
    Returns (bool, cost USD, answer text). Any doubt or error counts as no:
    a missing pair is far less jarring than glasses that are not there."""
    key = keyed('RUNWARE_API_KEY')
    small = photo.copy()
    small.thumbnail((768, 768))
    buf = io.BytesIO()
    small.convert('RGB').save(buf, 'JPEG', quality=88)
    task = {
        'taskType': 'caption', 'taskUUID': str(uuid.uuid4()), 'model': CAPTION_MODEL,
        'prompt': GLASSES_QUESTION,
        'inputs': {'image': 'data:image/jpeg;base64,' + b64(buf.getvalue())},
        'includeCost': True,
    }
    try:
        res = runware_post([task], timeout=90)
        row = res['data'][0]
        text = (row.get('text') or '').strip()
        return text.upper().lstrip("\"'* ").startswith('YES'), row.get('cost'), text[:80]
    except Exception as e:  # noqa: BLE001
        return False, None, f'error: {e}'[:200]


# How far below the base's feet the fit may reach and still be trimmed
# (cells of 160). More than this is drawn again instead: the feet moved.
FIT_TRIM_ROWS = 6


def trim_below_floor(grid, base):
    """Clear every cell under the base's lowest row."""
    floor = base.getchannel('A').getbbox()[3]
    gp = grid.load()
    for y in range(floor, GRID):
        for x in range(GRID):
            gp[x, y] = (0, 0, 0, 0)


def generate(photo):
    """Photo (PIL image, already cropped to the person) -> the finished
    character as a 640x640 RGBA image, plus a log of costs. Stages:
    Nano Banana 3 designs hair and outfit (and glasses, if any), the design
    is squashed to the base's height, FLUX 3.1 fits it onto the base with
    face, ears and floor locked, then the glasses are added if a vision
    model sees them on the photo (otherwise the eyes stay locked throughout). Raises on any failure (nothing is half-saved)."""
    photo = photo_input_image(photo)
    base = Image.open(WORK / 'base_grid.png').convert('RGBA')
    keep = Image.open(WORK / 'keep_grid.png').convert('L')
    outline = base_outline(base)
    log_ = {'costs': {}}

    # Glasses only when the photo has them: asked of the photo itself, so
    # the design model cannot add a pair the person does not wear. Without
    # glasses the eye band stays locked in every stage.
    wears_glasses, cost0, answer = photo_wears_glasses(photo)
    log_['costs']['glasses_check'] = cost0
    log_['glasses_answer'] = answer

    raw1, info1 = run_runware(photo, NB3, face_props=wears_glasses)
    log_['costs']['design'] = info1.get('cost_usd')
    design, _ = post_one(io.BytesIO(raw1), base, keep, outline, face_props=wears_glasses)

    images = [(WORK / 'base_canvas_white.png').read_bytes(),
              png_bytes(on_white(grid_to_canvas(fit_design_height(design)))),
              png_bytes(photo)]
    grid = None
    for attempt in range(2):
        raw2, cost2, _ = runware_edit(FLUX, FIT_PROMPT, images, (WORK / 'mask_flux.png').read_bytes())
        log_['costs']['fit' if attempt == 0 else 'fit_retry'] = cost2
        grid, meta = post_one(io.BytesIO(raw2), base, keep, outline)
        taller = meta.get('taller_rows', 0)
        if taller <= 2:
            break
        if taller <= FIT_TRIM_ROWS:
            # A little hem, shoe or shadow below the feet: cut it off at the
            # base's floor line (the feet themselves sit above it).
            trim_below_floor(grid, base)
            log_['trimmed_rows'] = taller
            break
        # Much lower than the base: the feet may have moved, so cutting would
        # cost them. Draw it once more; the second miss fails the job.
        log_['fit_retried'] = taller
        if attempt == 1:
            raise RuntimeError(f'fit changed the height ({meta})')

    if wears_glasses:
        grid, cost3 = glasses_on_grid(grid, photo)
        log_['costs']['glasses'] = cost3
        # Ears and the locked face stay the base's, whatever the pass did
        # outside its band (it should not, but this is the last word).
        gp, bp, kp = grid.load(), base.load(), keep.load()
        for y in range(GRID):
            for x in range(GRID):
                if kp[x, y] and not in_glasses_band(x, y):
                    gp[x, y] = bp[x, y]
    log_['glasses'] = wears_glasses
    log_['total_usd'] = round(sum(v or 0 for v in log_['costs'].values()), 4)
    return grid_to_640(grid), log_


def photo_input_image(img):
    img = img.convert('RGB')
    img.thumbnail((1536, 1536))
    short = min(img.size)
    if short < 512:
        k = 512 / short
        img = img.resize((round(img.width * k), round(img.height * k)), Image.LANCZOS)
    return img


# ------------------------------------------------- glasses-only FLUX pass
GLASSES_PROMPT = (
    'Image 1 is a finished pixel-art chibi character. Image 2 is a photo of a '
    'person wearing glasses. Add ONLY the complete glasses from image 2 onto the '
    'character in image 1: full left and right rims (including the lower edges under '
    'the eyes), a continuous nose bridge between the lenses, rim thickness and color '
    'matching the photo, drawn as clean pixel lines around the character\'s existing '
    'eyes, with short temples towards the sides of the head. Do not crop or omit the '
    'bottom of the frames or the bridge. Clear lenses: the eyes stay exactly as they '
    'are and fully visible. Change nothing else: same face, eyes, hair, ears, clothes, '
    'colors, pixel size, outlines and background. No anti-aliasing, no blur.'
)


def glasses_pass(source, photo_stem, model='bfl:flux@3.1-image'):
    """Second stage: put the photo's glasses on an already finished
    character with a FLUX masked edit (only the eye band may change)."""
    key = keyed('RUNWARE_API_KEY')
    src_path = Path(source)
    src = to_grid(Image.open(src_path))
    photo_path = next(p for p in PHOTOS.iterdir() if p.stem == photo_stem)
    canvas = on_white(grid_to_canvas(src))
    mask = Image.new('L', (CANVAS, CANVAS), 0)
    gx0, gy0, gx1, gy1 = GLASSES_BAND
    mask.paste(255, (PAD + gx0 * CANVAS_CELL, PAD + gy0 * CANVAS_CELL,
                     PAD + (gx1 + 1) * CANVAS_CELL, PAD + (gy1 + 1) * CANVAS_CELL))
    uri = lambda data: 'data:image/png;base64,' + b64(data)
    task = {
        'taskType': 'imageInference', 'taskUUID': str(uuid.uuid4()), 'model': model,
        'positivePrompt': GLASSES_PROMPT,
        'inputs': {'referenceImages': [uri(png_bytes(canvas)), uri(png_bytes(photo_input(photo_path)))],
                   'maskImage': uri(png_bytes(mask))},
        'width': CANVAS, 'height': CANVAS, 'numberResults': 1,
        'outputType': 'URL', 'outputFormat': 'PNG', 'includeCost': True,
    }
    t0 = time.time()
    res = runware_post([task], timeout=200)
    row = res['data'][0]
    _, img_bytes = http(urllib.request.Request(row['imageURL']), timeout=120)
    secs = round(time.time() - t0, 1)
    tag = src_path.stem + '__glasses_flux'
    (OUT / 'raw_glasses').mkdir(parents=True, exist_ok=True)
    (OUT / 'raw_glasses' / f'{tag}.png').write_bytes(img_bytes)

    # FLUX keeps locked pixels identical: read it straight onto the grid.
    out = remove_background(Image.open(io.BytesIO(img_bytes)))
    got = snap(out, 1.0, 0, 0)
    frame = glasses_frame(got, src)
    result = src.copy()
    rp, gp, sp = result.load(), got.load(), src.load()
    # Inside the band take FLUX's drawing (frames, and eyes it barely
    # changes: ~1% of eye cells in testing), but keep our own skin, blush
    # and highlights, which FLUX tints slightly.
    x0, y0, x1, y1 = GLASSES_BAND
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            g = gp[x, y]
            if not g[3] or _skin(g) or _blush(g) or _lum(g) > 235:
                continue
            rp[x, y] = g
    grid_to_640(result).save(OUT / 'final' / f'{tag}.png')
    lineup(result).save(OUT / 'lineup' / f'{tag}.png')
    # Everything outside the band must be untouched.
    changed_outside = sum(1 for y in range(GRID) for x in range(GRID)
                          if rp[x, y] != sp[x, y] and not in_glasses_band(x, y))
    log(f'glasses pass {tag}: {secs}s, cost {row.get("cost")}, frame cells {len(frame)}, '
        f'changed outside band {changed_outside}')
    return tag


# ----------------------------------------------------------------- report
def report():
    runs = json.loads((OUT / 'runs.json').read_text('utf-8')) if (OUT / 'runs.json').exists() else []
    postj = json.loads((OUT / 'post.json').read_text('utf-8')) if (OUT / 'post.json').exists() else {}
    by_photo = {}
    for r in runs:
        by_photo.setdefault(r['photo'], []).append(r)
    rows = []
    for photo, rs in by_photo.items():
        cells = []
        for r in rs:
            t = r['tag']
            if not r['ok']:
                cells.append(f'<div class="res"><b>{r["provider"]}</b><p class="err">실패: {r["error"][:200]}</p></div>')
                continue
            m = postj.get(t, {})
            cells.append(f'''
<div class="res" data-tag="{t}">
  <b>{r["provider"]} · {r["model"]}</b> <span class="meta">{r["seconds"]}s · ${r.get("cost_usd") or "-"} · 얼굴 오차 {m.get("head_error", "-")}{(' · <b style="color:#c0392b">키 +' + str(m.get("taller_rows")) + '칸</b>') if (m.get("taller_rows") or 0) > 2 else ''}</span>
  <div class="pair"><img src="raw/{t}.png" class="raw" title="원본 생성"><img src="final/{t}.png" class="px" title="후처리"></div>
  <img src="lineup/{t}.png" class="line" title="기본 · 결과 · 기존 캐릭터">
  <div class="score">{''.join(f'<label>{q} <select data-q="{q}"><option></option>' + ''.join(f'<option>{i}</option>' for i in range(1, 6)) + '</select></label>' for q in ("그림체", "의상 재현", "이질감 없음", "픽셀 예쁨"))}</div>
</div>''')
        rows.append(f'<section><h2>{photo}</h2><div class="row"><img src="../photos/{photo}" class="photo">{"".join(cells)}</div></section>')
    html = f'''<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><title>Outfit lab</title>
<style>
body{{font-family:system-ui,'Malgun Gothic',sans-serif;background:#f3f7fd;color:#2c3340;margin:0;padding:20px}}
h1{{font-size:1.2rem}} h2{{font-size:1rem;margin:24px 0 8px}}
.row{{display:flex;gap:14px;flex-wrap:wrap;align-items:flex-start}}
.photo{{width:220px;border-radius:12px}}
.res{{background:#fff;border:1px solid #dfe7f3;border-radius:14px;padding:10px;width:420px}}
.meta{{color:#7b8496;font-size:.8rem}}
.pair{{display:flex;gap:6px;margin:6px 0}} .pair img{{width:200px;height:200px;background:#eef2f8;border-radius:8px}}
.px,.line{{image-rendering:pixelated}} .line{{width:100%;border-radius:8px}}
.score{{display:flex;flex-wrap:wrap;gap:8px;font-size:.8rem;margin-top:6px}}
.err{{color:#c0392b;font-size:.8rem}}
button{{margin:8px 0;padding:8px 12px;border-radius:10px;border:0;background:#5b8def;color:#fff;font-weight:700}}
</style></head><body>
<h1>Outfit lab 결과 ({len(runs)}건)</h1>
<p>각 결과: 왼쪽 = 모델 원본, 오른쪽 = 160칸 후처리. 아래 줄 = 기본 캐릭터 · 결과 · 기존 캐릭터(같은 크기).</p>
<button id="export">점수 JSON 저장</button>
{''.join(rows)}
<script>
const KEY='outfit-lab-scores';
let s={{}}; try{{s=JSON.parse(localStorage.getItem(KEY)||'{{}}')}}catch(e){{}}
document.querySelectorAll('.res[data-tag]').forEach(r=>{{const t=r.dataset.tag;
 r.querySelectorAll('select').forEach(sel=>{{const q=sel.dataset.q; if(s[t]&&s[t][q]) sel.value=s[t][q];
  sel.onchange=()=>{{s[t]=s[t]||{{}}; s[t][q]=sel.value; try{{localStorage.setItem(KEY,JSON.stringify(s))}}catch(e){{}}}};}});}});
document.getElementById('export').onclick=()=>{{const a=document.createElement('a');
 a.href=URL.createObjectURL(new Blob([JSON.stringify(s,null,1)],{{type:'application/json'}}));a.download='scores.json';a.click();}};
</script></body></html>'''
    (OUT / 'report.html').write_text(html, 'utf-8')
    log('report ->', OUT / 'report.html')


# --------------------------------------------------------------- selftest
def selftest():
    """Fake a model output: the base, moved and resized a little, softened,
    with the clothes recolored. Post-processing must find the head again,
    keep the new clothes and restore the head exactly."""
    prepare()
    base = Image.open(WORK / 'base_grid.png').convert('RGBA')
    keep = Image.open(WORK / 'keep_grid.png').convert('L')
    fake = grid_to_canvas(base, bg=(255, 255, 255, 255)).convert('RGB')
    w = int(CANVAS * 1.04)
    fake = fake.resize((w, w), Image.BICUBIC).crop((0, 0, CANVAS, CANVAS))
    shifted = Image.new('RGB', (CANVAS, CANVAS), 'white')
    shifted.paste(fake, (14, -10))
    shifted = shifted.filter(ImageFilter.GaussianBlur(0.8))
    px = shifted.load()
    for y in range(int(CANVAS * 0.40), CANVAS):
        for x in range(CANVAS):
            r, g, b = px[x, y]
            if r + g + b < 700:
                px[x, y] = (min(255, b + 40), g, r)  # recolor the clothes
    (OUT / 'raw').mkdir(parents=True, exist_ok=True)
    shifted.save(OUT / 'raw' / 'selftest.png')
    grid, meta = post_one(OUT / 'raw' / 'selftest.png', base, keep, base_outline(base))
    gp, bp, kp = grid.load(), base.load(), keep.load()
    head_same = all(gp[x, y] == bp[x, y] for y in range(GRID) for x in range(GRID) if kp[x, y])
    alpha_binary = set(grid.getchannel('A').getdata()) <= {0, 255}
    big = grid_to_640(grid)
    (OUT / 'final').mkdir(parents=True, exist_ok=True)
    big.save(OUT / 'final' / 'selftest.png')
    lineup(grid).save(OUT / 'selftest_lineup.png')
    log('alignment', meta)
    log('head restored exactly:', head_same, '| alpha only 0/255:', alpha_binary, '| size:', big.size)
    (OUT / 'raw' / 'selftest.png').unlink()


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest='cmd', required=True)
    sub.add_parser('prepare')
    r = sub.add_parser('run')
    r.add_argument('--provider', choices=sorted(PROVIDERS), required=True)
    r.add_argument('--model', help='override the default model id')
    r.add_argument('--only', nargs='*', help='photo file stems to run')
    r.add_argument('--repeat', type=int, default=1, help='variants per photo')
    r.add_argument('--face-props', action='store_true',
                   help='unlock the eye band so glasses/sunglasses can be drawn')
    t = sub.add_parser('twostage')
    t.add_argument('--photo', required=True, help='photo file stem')
    t.add_argument('--design', required=True, help='a stage-1 out/final/*.png to copy hair and outfit from')
    g = sub.add_parser('glasses')
    g.add_argument('--source', required=True, help='a finished out/final/*.png')
    g.add_argument('--photo', required=True, help='photo file stem with the glasses')
    sub.add_parser('post')
    sub.add_parser('report')
    sub.add_parser('selftest')
    a = ap.parse_args()
    if a.cmd == 'prepare':
        prepare()
    elif a.cmd == 'run':
        run(a.provider, a.model, a.only, a.repeat, a.face_props)
    elif a.cmd == 'twostage':
        two_stage(a.photo, a.design)
    elif a.cmd == 'glasses':
        glasses_pass(a.source, a.photo)
    elif a.cmd == 'post':
        post()
    elif a.cmd == 'report':
        report()
    else:
        selftest()


if __name__ == '__main__':
    main()
