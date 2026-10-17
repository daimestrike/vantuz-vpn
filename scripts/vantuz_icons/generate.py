"""Builds every platform icon from the SVGs in this folder.

Run: scripts/vantuz_icons/generate.sh  (renders with macOS AppKit, packs with Pillow)
"""
import os
import subprocess
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
RENDER, TMP = sys.argv[1], sys.argv[2]


def render(svg, size):
    out = os.path.join(TMP, f'{os.path.splitext(svg)[0]}_{size}.png')
    if not os.path.exists(out):
        subprocess.run([RENDER, os.path.join(HERE, svg), out, str(size)], check=True)
    return Image.open(out).convert('RGBA')


def save(img, *path):
    dest = os.path.join(ROOT, *path)
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    img.save(dest)


def circle(img):
    mask = Image.new('L', img.size, 0)
    ImageDraw.Draw(mask).ellipse((0, 0, img.size[0] - 1, img.size[1] - 1), fill=255)
    out = Image.new('RGBA', img.size, (0, 0, 0, 0))
    out.paste(img, mask=mask)
    return out


res = ('android', 'app', 'src', 'main', 'res')
densities = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}
for name, k in densities.items():
    for old in ('ic_launcher.webp', 'ic_launcher_round.webp'):
        p = os.path.join(ROOT, *res, f'mipmap-{name}', old)
        if os.path.exists(p):
            os.remove(p)
    legacy = round(48 * k)
    full = render('icon_full.svg', 1024).resize((legacy, legacy), Image.LANCZOS)
    save(full, *res, f'mipmap-{name}', 'ic_launcher.png')
    save(circle(full), *res, f'mipmap-{name}', 'ic_launcher_round.png')
    adaptive = round(108 * k)
    save(render('icon_background.svg', 1024).resize((adaptive, adaptive), Image.LANCZOS),
         *res, f'mipmap-{name}', 'ic_launcher_background.png')
    save(render('adaptive_foreground.svg', 1024).resize((adaptive, adaptive), Image.LANCZOS),
         *res, f'mipmap-{name}', 'ic_launcher_foreground.png')
    stat = round(24 * k)
    save(render('tray_white.svg', 512).resize((stat, stat), Image.LANCZOS), *res, f'drawable-{name}', 'ic_stat_logo.png')

# Android TV banner (320x180 at xhdpi)
banner = render('icon_background.svg', 1024).resize((320, 320), Image.LANCZOS).crop((0, 70, 320, 250))
plunger = render('logo.svg', 512).resize((150, 150), Image.LANCZOS)
banner.alpha_composite(plunger, (85, 15))
save(banner, *res, 'mipmap-xhdpi', 'ic_banner.png')

# Windows app icon
ico_sizes = [(s, s) for s in (16, 24, 32, 48, 64, 128, 256)]
win_icon = os.path.join(ROOT, 'windows', 'runner', 'resources', 'app_icon.ico')
render('icon_full.svg', 1024).resize((256, 256), Image.LANCZOS).save(win_icon, sizes=ico_sizes)

# Tray icons (macOS uses them as templates, so only their shape matters there)
tray = {
    'tray_icon': 'tray_black.svg',
    'tray_icon_dark': 'tray_white.svg',
    'tray_icon_connected': 'tray_connected.svg',
    'tray_icon_disconnected': 'tray_disconnected.svg',
}
for name, svg in tray.items():
    img = render(svg, 512)
    save(img.resize((128, 128), Image.LANCZOS), 'assets', 'images', f'{name}.png')
    img.resize((256, 256), Image.LANCZOS).save(
        os.path.join(ROOT, 'assets', 'images', f'{name}.ico'), sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64)])

# In-app logo, splash image and the source icons
save(render('logo.svg', 1024).resize((768, 768), Image.LANCZOS), 'assets', 'images', 'source', 'ic_launcher_splash.png')
save(render('icon_full.svg', 1024), 'assets', 'images', 'source', 'ic_launcher_border.png')
print('icons written')
