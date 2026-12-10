"""Copies the tested pipeline and its prepared assets into functions_ai/
(the server can only deploy files inside its own folder).

  python tool/outfit_lab/sync_server.py
"""
import shutil
from pathlib import Path

import lab

HERE = Path(__file__).resolve().parent
SERVER = HERE.parent.parent / 'functions_ai'

lab.prepare()
assets = SERVER / 'assets'
assets.mkdir(parents=True, exist_ok=True)
for old in assets.glob('*.png'):
    old.unlink()
for name in ['base_grid.png', 'keep_grid.png', 'base_canvas_white.png',
             'mask_flux.png', 'mask_flux_glasses.png']:
    shutil.copy(lab.WORK / name, assets / name)
for style in sorted(lab.WORK.glob('style_*.png')):
    shutil.copy(style, assets / style.name)
shutil.copy(HERE / 'lab.py', SERVER / 'lab_core.py')
print('synced ->', SERVER)
