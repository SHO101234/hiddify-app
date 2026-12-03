#!/usr/bin/env python3
"""Colourise the Zixora Premium world map (v1.0.4).

Input : the grey equirectangular asset (2550x1208, land = opaque grey ~188,
        ocean = transparent).  Output: same dimensions, same coastline pixels,
        only colours change — so world_map_panel.dart's marker projection
        (latTop 85.25, latSpan 170.5) stays exact.

Method: connected-component labelling (scipy ndimage, 8-connectivity) on the
land mask (alpha > 128). The 4 big landmasses get distinct soft colours;
every smaller island takes the colour of the nearest big landmass by
centroid distance (so e.g. Borneo stays green with Asia, New Zealand stays
terracotta with Australia). Ocean = soft light blue with a very subtle
vertical gradient. Partial-alpha coastline pixels are blended, so the
coastlines stay smooth.
"""
import numpy as np
from PIL import Image
from scipy import ndimage

SRC = "/home/hatch/workspace/zixora-hiddify/app/assets/images/world_map.png"
DST = "/home/hatch/workspace/zixora-hiddify/rebrand/zixora/images/world_map.png"

# soft land colours (R, G, B)
PALETTE = [
    (168, 213, 162),  # Afro-Eurasia — soft green
    (242, 206, 132),  # Americas — soft amber
    (240, 165, 138),  # Australia — soft terracotta
    (156, 200, 232),  # Greenland — soft sky blue
]

# ocean: subtle vertical gradient, soft light blue
OCEAN_TOP = np.array((198, 231, 245), dtype=float)
OCEAN_BOTTOM = np.array((169, 214, 238), dtype=float)

im = Image.open(SRC)
assert im.size == (2550, 1208), im.size
a = np.array(im.convert("RGBA")).astype(float)
alpha = a[:, :, 3]
land = alpha > 128

lab, n = ndimage.label(land, structure=np.ones((3, 3)))
sizes = ndimage.sum_labels(land, lab, range(1, n + 1)).astype(int)
order = np.argsort(-sizes)
print(f"components: {n}; largest sizes: {sorted(sizes, reverse=True)[:6]}")

# the 4 big landmasses, by size: Afro-Eurasia, Americas, Australia, Greenland
big = [int(i + 1) for i in order[:4]]
centroids = {}
for b in big:
    ys, xs = np.where(lab == b)
    centroids[b] = (ys.mean(), xs.mean())
for b, c in zip(big, PALETTE):
    print(f"  component {b}: size={sizes[b - 1]} centroid={centroids[b]} -> colour {c}")

# colour of every component: big ones from the palette, small ones from the
# nearest big landmass by EDGE distance (closest pixel to closest pixel —
# so Japan/Borneo stay green with Asia, New Zealand stays terracotta with
# Australia; centroid distance mis-assigned them)
dist_to_big = {b: ndimage.distance_transform_edt(lab != b) for b in big}
comp_colour = {}
for i in range(1, n + 1):
    if i in big:
        comp_colour[i] = np.array(PALETTE[big.index(i)], dtype=float)
    else:
        ys, xs = np.where(lab == i)
        nearest = min(big, key=lambda b: dist_to_big[b][ys, xs].mean())
        comp_colour[i] = np.array(PALETTE[big.index(nearest)], dtype=float)

h, w = alpha.shape
ys = np.arange(h)[:, None, None]
ocean = OCEAN_TOP + (OCEAN_BOTTOM - OCEAN_TOP) * (ys / max(h - 1, 1))
ocean = np.broadcast_to(ocean, (h, w, 3)).copy()

# land colour per pixel (fully opaque land keeps its colour exactly)
land_rgb = np.zeros((h, w, 3), dtype=float)
for i in range(1, n + 1):
    land_rgb[lab == i] = comp_colour[i]

# blend by alpha: out = land*alpha + ocean*(1-alpha); fully opaque output
t = (alpha / 255.0)[:, :, None]
out = (land_rgb * t + ocean * (1 - t)).astype(np.uint8)
Image.fromarray(out, "RGB").save(DST)
print(f"saved {DST}  size={Image.open(DST).size} mode={Image.open(DST).mode}")

# sanity: every fully-opaque land pixel kept its assigned land colour, and
# every transparent pixel became the ocean gradient (same positions, only
# colours changed)
check_land = (alpha == 255)
print("opaque-land pixels recoloured (not ocean):",
      bool((out[check_land] != ocean[check_land]).all()))
print("transparent pixels are ocean gradient:",
      bool((out[alpha == 0] == ocean[alpha == 0].astype(np.uint8)).all()))
