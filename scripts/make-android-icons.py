# Makes the Android app icons from icon-1024.png (used by the Android build on GitHub).
# Android icons have two layers: a plain background colour and the brain on top,
# kept inside the middle of the canvas so every phone's icon shape (circle, squircle...) shows it whole.
import os, sys
from PIL import Image, ImageDraw

root = os.path.join(os.path.dirname(__file__), '..')
res = os.path.join(root, 'android', 'app', 'src', 'main', 'res')
src = Image.open(os.path.join(root, 'icon-1024.png')).convert('RGBA')
bg = src.getpixel((8, 8))
hexbg = '#%02X%02X%02X' % bg[:3]

sizes = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}
for name, k in sizes.items():
    d = os.path.join(res, 'mipmap-' + name)
    os.makedirs(d, exist_ok=True)
    # older phones: the whole square icon, plus a round version
    n = round(48 * k)
    sq = src.resize((n, n), Image.LANCZOS)
    sq.save(os.path.join(d, 'ic_launcher.png'))
    mask = Image.new('L', (n, n), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, n - 1, n - 1), fill=255)
    rnd = Image.new('RGBA', (n, n), (0, 0, 0, 0))
    rnd.paste(sq, (0, 0), mask)
    rnd.save(os.path.join(d, 'ic_launcher_round.png'))
    # newer phones: the top layer, icon shrunk to 80% so the brain sits in the safe middle
    f = round(108 * k)
    inner = round(f * 0.8)
    fg = Image.new('RGBA', (f, f), bg)
    fg.paste(src.resize((inner, inner), Image.LANCZOS), ((f - inner) // 2, (f - inner) // 2))
    fg.save(os.path.join(d, 'ic_launcher_foreground.png'))

vals = os.path.join(res, 'values')
os.makedirs(vals, exist_ok=True)
with open(os.path.join(vals, 'ic_launcher_background.xml'), 'w') as fh:
    fh.write('<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
             '    <color name="ic_launcher_background">%s</color>\n</resources>\n' % hexbg)
print('Android icons made, background', hexbg)
