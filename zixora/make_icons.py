#!/usr/bin/env python3
"""Generate Zixora Premium icon assets from the clean Z logo.

Source: ~/workspace/zixora-vpn-content/icons/z_logo_clean.png (448x250, Z bbox 260x240).
- Launcher/banner: native light-blue/white gradient Z on navy #091F5B.
- Splash/logo/stat: Z mask in a solid colour (gradient would vanish on light backgrounds).
Outputs under rebrand/zixora/icons/ + rebrand/zixora/logo.png (mirrors the fork overlay layout).
"""
from PIL import Image, ImageDraw
import os

SRC = '/home/hatch/workspace/zixora-vpn-content/icons/z_logo_clean.png'
BASE = '/home/hatch/workspace/zixora-hiddify/rebrand/zixora'
ICONS = os.path.join(BASE, 'icons')
NAVY = (9, 31, 91, 255)        # #091F5B
PRIMARY = (51, 77, 174, 255)   # #334DAE
WHITE = (255, 255, 255, 255)

logo = Image.open(SRC).convert('RGBA')
bbox = logo.getbbox()           # (95, 3, 355, 243)
z = logo.crop(bbox)             # 260x240 native-gradient Z
print('Z crop:', z.size)


def paste_fit(canvas, img, max_w, max_h):
    s = min(max_w / img.width, max_h / img.height)
    nw, nh = max(1, round(img.width * s)), max(1, round(img.height * s))
    r = img.resize((nw, nh), Image.LANCZOS)
    canvas.alpha_composite(r, ((canvas.width - nw) // 2, (canvas.height - nh) // 2))
    return canvas


def solid_z(color):
    out = Image.new('RGBA', z.size, color)
    out.putalpha(z.split()[3])
    return out


def save(img, path, **kw):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path, **kw)
    print('wrote', path, img.size)


# --- Launcher squares: navy bg, Z SMALLER than the first app's icon ---
# (first app's Z fills 45% of the side; Premium at 0.45 still looked too big
# on his phone, so 0.36) ---
for d, size in [('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)]:
    for name in ('ic_launcher.webp', 'ic_launcher_round.webp'):
        c = Image.new('RGBA', (size, size), NAVY)
        paste_fit(c, z, round(size * 0.36), round(size * 0.36))
        save(c, os.path.join(ICONS, f'mipmap-{d}', name), lossless=True)

# --- Adaptive foreground 432x432: transparent, Z at 120px ---
# (the launcher crops the 108dp layer to a ~66dp safe zone, so a Z at 39% of
# the layer reads as ~64% of the visible icon — that is why 168px still
# looked too big. 120px = 28% of the layer = ~45% of the visible icon,
# matching the first app's visible size) ---
c = Image.new('RGBA', (432, 432), (0, 0, 0, 0))
paste_fit(c, z, 120, 120)
save(c, os.path.join(ICONS, 'drawable', 'ic_launcher_foreground.png'))

# --- TV banner 320x180: navy, Z centred ---
c = Image.new('RGBA', (320, 180), NAVY)
paste_fit(c, z, 280, 150)
save(c, os.path.join(ICONS, 'mipmap-xhdpi', 'ic_banner.png'))

# --- Adaptive banner foreground 640x360: transparent, Z centred ---
c = Image.new('RGBA', (640, 360), (0, 0, 0, 0))
paste_fit(c, z, 300, 200)
save(c, os.path.join(ICONS, 'drawable', 'ic_banner_foreground.png'))

# --- Notification small icon: solid WHITE Z on transparent ---
for d, size, fit in [('mdpi', 24, 20), ('hdpi', 36, 30)]:
    c = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    paste_fit(c, solid_z(WHITE), fit, fit)
    save(c, os.path.join(ICONS, f'drawable-{d}', 'ic_stat_logo.png'))

# --- Launch splash 324x324: solid #334DAE Z (matches original 216px-wide coverage) ---
c = Image.new('RGBA', (324, 324), (0, 0, 0, 0))
paste_fit(c, solid_z(PRIMARY), 216, 216)
save(c, os.path.join(ICONS, 'drawable-xxxhdpi', 'splash.png'))

# --- Flutter splash logo ~512px: solid #334DAE Z on transparent ---
c = Image.new('RGBA', (512, 512), (0, 0, 0, 0))
paste_fit(c, solid_z(PRIMARY), 410, 410)
save(c, os.path.join(BASE, 'logo.png'))

# --- Android 12 splash vector Z polygon (108 viewport), fill #334DAE ---
pts = [(24, 28), (84, 28), (84, 42), (48, 66), (84, 66), (84, 80),
       (24, 80), (24, 66), (60, 42), (24, 42)]
path = 'M%d,%d ' % pts[0] + ' '.join('L%d,%d' % p for p in pts[1:]) + ' Z'
vector = '''<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <path
        android:pathData="%s"
        android:fillColor="#334DAE" />
</vector>
''' % path
os.makedirs(os.path.join(BASE, 'drawable'), exist_ok=True)
with open(os.path.join(BASE, 'drawable', 'android12splash.xml'), 'w') as f:
    f.write(vector)
print('wrote', os.path.join(BASE, 'drawable', 'android12splash.xml'))

# --- QA render of the vector polygon (same points, 4x) to eyeball the Z shape ---
qa = Image.new('RGBA', (432, 432), (251, 248, 255, 255))
ImageDraw.Draw(qa).polygon([(x * 4, y * 4) for x, y in pts], fill=(51, 77, 174, 255))
qa.save('/home/hatch/workspace/zixora-hiddify/rebrand/z-vector-qa.png')
print('wrote z-vector-qa.png')
