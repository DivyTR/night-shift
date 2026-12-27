"""The title screen's street: Halden & Rowe's office at night, the warehouse next door, a wet
road with a car and one of the firm's trucks. Your window is the warm one.

    python street.py build | bake [px] [samples]    -> assets/3d/street.glb, street_light.png

Metres; x right, y away from the camera (the office front is y = 0), z up.
"""
import math
import random
import sys
import time
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
import props as P  # noqa: E402
from kit import Kit, activate, reset, weighted_normals  # noqa: E402
from lightbake import bake, cull, denoise, export, pack, unwrap  # noqa: E402
from office import area, bake_material, point, setup_cycles, spot  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "assets" / "3d"
MERGED = ("static", "floor", "brick")
LOOSE = ("glow_lamps", "glow_sign", "glow_rooms", "car", "car_glow", "truck", "truck_glow")
X0, X1 = -12.6, 0.2  # The office front.
FLOORS = (3.7, 6.75, 9.8)  # Window sills' floor levels above the ground floor.
ROOF = 13.0
COLS = [X0 + 1.45 + i * 1.98 for i in range(6)]
W, H = 1.36, 1.75  # Windows.
MINE = (4, 1)  # Your window: column and floor.
LAMPS = [(-7.6, -2.6), (3.4, -2.6), (14.2, -2.6)]
FRAME, STONE, BRICK = "#232a3a", "#6a6f80", "#5d3a34"


def window_at(c, f):
    return COLS[c] - W / 2, COLS[c] + W / 2, FLOORS[f] + 0.85, FLOORS[f] + 0.85 + H


def office(k):
    # Brick around the window holes, in columns.
    holes = [window_at(c, f) for c in range(6) for f in range(3)]
    k.layer = "brick"
    xs = sorted({X0, X1, *[v for h in holes for v in h[:2]]})
    for a, b in zip(xs, xs[1:]):
        col = sorted([h for h in holes if h[0] < (a + b) / 2 < h[1]], key=lambda h: h[2])
        z = FLOORS[0]
        for h in col + [(0, 0, ROOF, ROOF)]:
            if h[2] - z > 0.01:
                k.box(b - a, 0.35, h[2] - z, (a + b) / 2, 0.175, z, BRICK, bev=0, skip="b", dens=0.7)
            z = h[3]
    k.box(0.35, 8.65, ROOF - FLOORS[0], X1 - 0.175, 4.675, FLOORS[0], BRICK, bev=0, skip="l", dens=0.4)
    k.layer = "static"
    # A stone ground floor with shop-like bays, string courses and a cornice.
    k.box(X1 - X0, 0.4, 0.5, (X0 + X1) / 2, 0.16, 0, STONE, bev=0.02)
    k.box(X1 - X0 + 0.1, 0.5, 0.34, (X0 + X1) / 2, 0.2, FLOORS[0] - 0.34, STONE, bev=0.03)
    k.box(X1 - X0 + 0.04, 0.4, 0.1, (X0 + X1) / 2, 0.16, FLOORS[1] + 0.35, STONE, bev=0.02)
    k.box(X1 - X0 + 0.3, 0.62, 0.3, (X0 + X1) / 2, 0.12, ROOF - 0.15, STONE, bev=0.05)
    k.box(X1 - X0 + 0.1, 0.4, 0.55, (X0 + X1) / 2, 0.2, ROOF + 0.15, "#4e4148", bev=0.02)
    for i in range(20):
        k.box(0.12, 0.14, 0.18, X0 + 0.3 + i * (X1 - X0 - 0.6) / 19, -0.14, ROOF - 0.33, STONE, bev=0.02, dens=0.6)
    piers = [X0 + 0.28, X0 + 2.4, X0 + 4.5, X0 + 6.55, X0 + 8.5, X0 + 10.5, X1 - 0.28]
    door = 3
    for x in piers:
        k.box(0.5, 0.42, FLOORS[0] - 0.8, x, 0.15, 0.46, "#585d6e", bev=0.02)
        for i in range(5):
            k.box(0.52, 0.44, 0.025, x, 0.15, 0.95 + i * 0.45, "#474b5a", bev=0.004, dens=0.6)
    for i, (a, b) in enumerate(zip(piers, piers[1:])):
        a, b = a + 0.25, b - 0.25
        cx, w = (a + b) / 2, b - a
        k.box(w, 0.14, 0.52, cx, 0.24, 2.9, "#2d3345", bev=0.01)
        if i == door:
            continue
        k.box(w, 0.12, 0.62, cx, 0.24, 0.4, "#2d3345", bev=0.01)
        k.box(w, 0.02, 1.85, cx, 0.33, 1.02, "#151b2e", bev=0, gloss=0.7)
        for x in (a + 0.04, cx, b - 0.04):
            k.box(0.07, 0.12, 1.9, x, 0.26, 1.0, FRAME, bev=0.008)
        for z in (1.0, 2.35, 2.88):
            k.box(w, 0.12, 0.06, cx, 0.26, z, FRAME, bev=0.008)
        for j in range(7):  # blinds, half down
            k.box(w - 0.1, 0.01, 0.035, cx, 0.318, 2.8 - j * 0.075, "#39435c", bev=0, dens=0.5)
    # The entrance: a lit lobby behind glass doors, and a canopy with the name on it.
    a, b = piers[door] + 0.25, piers[door + 1] - 0.25
    cx, w = (a + b) / 2, b - a
    k.box(w, 0.02, 2.9, cx, 2.4, 0, "#8a7358", bev=0)
    k.box(w, 2.1, 0.02, cx, 1.35, 0.0, "#6b5a48", bev=0)
    k.box(w, 2.1, 0.05, cx, 1.35, 2.85, "#8a8272", bev=0)
    for x in (a, b):
        k.box(0.03, 2.1, 2.9, x, 1.35, 0, "#7d6a52", bev=0)
    k.box(0.9, 0.4, 1.0, cx + 0.15, 1.7, 0, "#5d4632", bev=0.02)
    k.box(0.3, 0.02, 0.4, cx - 0.35, 2.38, 1.5, "#c9b27a", bev=0)
    for x in (a + 0.05, cx, b - 0.05):
        k.box(0.09, 0.08, 2.5, x, 0.28, 0, FRAME, bev=0.008)
    for z in (0.0, 2.45, 2.85):
        k.box(w, 0.08, 0.09, cx, 0.28, z, FRAME, bev=0.008)
    for s in (-1, 1):
        k.box(0.03, 0.05, 0.5, cx + s * 0.12, 0.21, 0.95, P.STEEL, bev=0.01, gloss=0.6)
    k.box(w + 0.9, 1.3, 0.16, cx, -0.45, 3.0, "#262d3f", bev=0.02)
    k.text("HALDEN & ROWE", 0.2, cx, -1.115, 3.08, "#e2d3b0")
    k.box(w + 0.6, 1.1, 0.14, cx, -0.4, 0, "#7a7f8e", bev=0.02)
    # Windows: frames, sills, dark rooms; someone else's light here and there.
    rng = random.Random(12)
    for c in range(6):
        for f in range(3):
            x0, x1, z0, z1 = window_at(c, f)
            cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
            k.box(W + 0.24, 0.5, 0.12, cx, 0.1, z0 - 0.12, STONE, bev=0.02)
            k.box(W + 0.2, 0.44, 0.2, cx, 0.16, z1, STONE, bev=0.02)
            for x in (x0 + 0.04, x1 - 0.04):
                k.box(0.08, 0.1, H, x, 0.22, z0, FRAME, bev=0.008)
            for z in (z0, z0 + H * 0.52, z1 - 0.08):
                k.box(W, 0.1, 0.07, cx, 0.22, z, FRAME, bev=0.008)
            k.box(0.05, 0.08, H, cx, 0.22, z0, FRAME, bev=0.006)
            if (c, f) == MINE:
                my_room(k, x0, x1, z0, z1)
                continue
            lit = (c, f) in ((0, 2), (5, 0))
            if lit:
                with k.into("glow_rooms"):
                    k.box(W, 0.01, H, cx, 0.35, z0, "#3a5a86" if f else "#5f6f8f", bev=0, skip="b")
            else:
                k.box(W, 0.01, H, cx, 0.35, z0, ("#121830", "#161d36", "#10162a")[rng.randrange(3)], bev=0, gloss=0.8, skip="b")
            if rng.random() < 0.55:
                n = rng.randrange(4, 12)
                for j in range(n):
                    k.box(W - 0.14, 0.012, 0.04, cx, 0.32, z1 - 0.12 - j * 0.075, "#46506b", bev=0, dens=0.5)
    # Down pipe, roof plant, a mast, and the sign on its frame.
    k.cyl(0.06, ROOF - 0.4, X0 + 0.16, -0.08, 0.2, "#2d3345", seg=10)
    for z in (2.0, 5.2, 8.4, 11.4):
        k.box(0.18, 0.06, 0.06, X0 + 0.16, -0.05, z, "#2d3345", bev=0.01)
    for x, w2, h2 in ((-11.0, 1.8, 1.1), (-2.0, 1.4, 0.9)):
        k.box(w2, 1.4, h2, x, 2.4, ROOF, "#3a4154", bev=0.03)
        k.cyl(0.36, 0.06, x, 1.68, ROOF + h2 / 2, "#1f2534", axis="y", seg=20)
    k.cyl(0.03, 3.2, -0.9, 1.6, ROOF, "#39435c", seg=8)
    sx, sw = (X0 + X1) / 2, 8.4
    for x in np.linspace(sx - sw / 2, sx + sw / 2, 6):
        k.box(0.07, 0.07, 1.9, x, 0.5, ROOF + 0.4, "#2b3246", bev=0.01)
        k.tube([(x, 1.5, ROOF + 0.6), (x, 0.5, ROOF + 2.1)], 0.03, "#2b3246", 6, smooth=1)
    for z in (ROOF + 1.05, ROOF + 2.2):
        k.box(sw + 0.3, 0.07, 0.07, sx, 0.5, z, "#2b3246", bev=0.01)
    with k.into("glow_sign"):
        k.text("HALDEN & ROWE", 1.18, sx, 0.4, ROOF + 1.66, "#ffb24d", depth=0.14)


def my_room(k, x0, x1, z0, z1):
    """Your window: a desk lamp, a screen, and somebody working late."""
    cx, w, d = (x0 + x1) / 2, x1 - x0 + 0.9, 2.3
    z = z0 - 0.8
    h = 2.9
    with k.into(dens=1.6):
        k.box(w, 0.04, h, cx, 0.36 + d, z, "#a8906e", bev=0)
        for x in (cx - w / 2, cx + w / 2):
            k.box(0.04, d, h, x, 0.36 + d / 2, z, "#a8906e", bev=0)
        k.box(w, d, 0.04, cx, 0.36 + d / 2, z + h, "#b9ab90", bev=0)
        k.box(w, d, 0.04, cx, 0.36 + d / 2, z, "#6b4d38", bev=0)
        k.box(1.3, 0.6, 0.05, cx, 0.95, z + 0.72, P.WOOD, bev=0.01, gloss=0.3)
        k.box(0.44, 0.03, 0.28, cx - 0.2, 1.0, z + 0.86, "#1b1f27", bev=0.01)
        k.box(0.06, 0.05, 0.12, cx - 0.2, 1.02, z + 0.76, "#1b1f27", bev=0.005)
        with k.at(cx - 0.56, 0.86, z + 0.77, rz=180):
            P.desk_lamp(k)
        with k.at(cx + 0.56, 0.72, z + 0.77):
            P.little_plant(k, 5)
        k.box(0.44, 0.07, 0.5, cx + 0.3, 1.98, z + 0.62, "#31425f", bev=0.03)
        k.box(0.48, 0.44, 0.08, cx + 0.3, 1.64, z + 0.42, "#31425f", bev=0.03)
        k.box(0.7, 0.03, 0.5, cx - 0.32, 0.36 + d - 0.05, z + 1.35, "#b98a5a", bev=0.01)
        for i in range(5):
            k.box(0.1, 0.01, 0.12, cx - 0.56 + i * 0.12, 0.36 + d - 0.08, z + 1.5 + (i % 2) * 0.12, P.PAPER, bev=0)
    with k.into("glow_lamps"):
        k.ball(0.035, cx - 0.41, 0.86, z + 1.17, "#fff0c8", seg=12)


def warehouse(k):
    x0, x1, y, h = 2.6, 26.0, 3.2, 6.4
    bays = [(5.2, 8.6), (11.0, 14.4), (16.8, 20.2)]
    col = "#4a5168"
    xs = [x0] + [v for b in bays for v in b] + [x1]
    for i in range(0, len(xs), 2):
        k.box(xs[i + 1] - xs[i], 0.2, h, (xs[i] + xs[i + 1]) / 2, y + 0.1, 0, col, bev=0, skip="b", dens=0.5)
    for a, b in bays:
        k.box(b - a, 0.2, h - 3.7, (a + b) / 2, y + 0.1, 3.7, col, bev=0, skip="b", dens=0.5)
    x = x0 + 0.15
    while x < x1:  # corrugated cladding
        inside = next((b for b in bays if b[0] - 0.12 < x < b[1] + 0.12), None)
        z = 3.95 if inside else 1.1
        k.box(0.1, 0.06, h - z, x, y - 0.02, z, "#525a73", bev=0.012, seg=1, dens=0.35)
        x += 0.3
    k.box(x1 - x0 + 0.3, 0.5, 0.22, (x0 + x1) / 2, y + 0.1, h, "#39415a", bev=0.03)
    k.box(0.2, 6.0, h, x0 + 0.1, y + 3.0, 0, "#434a60", bev=0, dens=0.35)
    k.text("WAREHOUSE 2", 0.62, 8.3, y - 0.06, 5.35, "#c5cbd8", depth=0.03, align="CENTER")
    for i, (a, b) in enumerate(bays):
        cx, w = (a + b) / 2, b - a
        for s in (a - 0.09, b + 0.09):
            k.box(0.2, 0.3, 3.8, s, y, 0, "#2c3347", bev=0.02)
        k.box(w + 0.4, 0.3, 0.22, cx, y, 3.7, "#2c3347", bev=0.02)
        for s in (a + 0.02, b - 0.02):
            k.box(0.25, 0.22, 0.9, s, y - 0.2, 0.0, "#c9a227", bev=0.03)
        if i == 1:
            bay_inside(k, a, b, y)
        else:
            for j in range(24):
                k.box(w, 0.05, 0.145, cx, y + 0.12, 0.02 + j * 0.152, "#5b647e", bev=0.02, seg=1, dens=0.5)
        k.text(str(i + 1), 0.5, a - 0.62, y - 0.07, 3.2, "#e0a43a", depth=0.02)
        # A shaded lamp over each door.
        k.tube([(cx, y - 0.02, 4.45), (cx, y - 0.45, 4.6), (cx, y - 0.62, 4.42)], 0.03, "#2c3347", 8, smooth=4)
        k.cyl(0.24, 0.13, cx, y - 0.62, 4.26, "#2c3347", r2=0.09, seg=20)
        if i != 2:
            with k.into("glow_lamps"):
                k.cyl(0.15, 0.03, cx, y - 0.62, 4.245, "#ffdca8", seg=16)


def bay_inside(k, a, b, y):
    cx, w, d = (a + b) / 2, b - a + 3.0, 7.0
    k.box(w, 0.1, 5, cx, y + d, 0, "#8a7a66", bev=0, dens=0.4)
    for s in (-1, 1):
        k.box(0.1, d, 5, cx + s * w / 2, y + 0.2 + d / 2, 0, "#7c6e5c", bev=0, dens=0.4)
    k.box(w, d, 0.02, cx, y + 0.2 + d / 2, -0.005, "#6d6a68", bev=0, dens=0.5)
    k.box(w, d, 0.05, cx, y + 0.2 + d / 2, 4.6, "#59544c", bev=0, dens=0.3)
    # Racking with boxes, and a pallet by the door.
    rng = random.Random(3)
    for z in (0.1, 1.45, 2.8):
        k.box(w - 0.5, 0.9, 0.08, cx, y + d - 0.8, z, "#c06a2c", bev=0.01, dens=0.5)
        x = cx - w / 2 + 0.7
        while x < cx + w / 2 - 0.7:
            s = rng.uniform(0.45, 0.8)
            k.box(s, 0.7, rng.uniform(0.45, 0.95), x, y + d - 0.8, z + 0.08, rng.choice(["#b98b5c", "#a77a4c", "#c79c6c", "#8d97a6"]), bev=0.015, dens=0.5)
            x += s + rng.uniform(0.08, 0.35)
    for x in np.linspace(cx - w / 2 + 0.35, cx + w / 2 - 0.35, 4):
        k.box(0.1, 0.1, 4.3, x, y + d - 1.3, 0, "#33507a", bev=0.01, dens=0.5)
    with k.at(a + 0.95, y + 1.6, 0, rz=6):
        k.box(1.2, 1.0, 0.13, 0, 0, 0, "#8f6d4b", bev=0.01)
        for (dx, dy, dz, c) in ((-0.28, 0, 0.13, "#b98b5c"), (0.3, 0.05, 0.13, "#c79c6c"), (-0.05, 0.0, 0.66, "#a77a4c")):
            k.box(0.55, 0.6, 0.5, dx, dy, dz, c, bev=0.015)


def street(k):
    k.layer = "floor"
    # Pavement in front of the buildings, kerbs, the road, and the kerb on our side.
    k.poly([(-34, -3.1, 0), (34, -3.1, 0), (34, 9, 0), (-34, 9, 0)], "#5c6070", )
    k.poly([(-34, -12.4, -0.13), (34, -12.4, -0.13), (34, -3.35, -0.13), (-34, -3.35, -0.13)], "#262a35")
    k.poly([(-34, -20, 0), (34, -20, 0), (34, -12.6, 0), (-34, -12.6, 0)], "#50545f")
    k.layer = "static"
    x = -24.0
    while x < 27:
        k.box(0.98, 0.26, 0.15, x, -3.22, -0.13, "#8b8f9c", bev=0.02, dens=0.6)
        k.box(0.98, 0.26, 0.15, x, -12.5, -0.13, "#8b8f9c", bev=0.02, dens=0.5)
        x += 1.0
    for x in np.arange(-23, 27, 4.0):
        k.box(2.0, 0.12, 0.004, x, -7.6, -0.129, "#c9c6b8", bev=0, dens=0.8)
    for dy in (-0.55, -0.75):
        k.box(52, 0.09, 0.004, 1, -3.35 + dy + 0.2, -0.129, "#c9a227", bev=0, dens=0.6)
    for x, y in LAMPS:
        k.cyl(0.11, 0.7, x, y, 0, "#252b3b", seg=14, r2=0.09, bev=0.01)
        k.cyl(0.06, 5.6, x, y, 0.7, "#252b3b", seg=12, r2=0.045)
        k.tube([(x, y, 6.2), (x, y - 0.25, 6.75), (x, y - 1.2, 6.9)], 0.045, "#252b3b", 9, smooth=5)
        k.box(0.3, 0.75, 0.12, x, y - 1.45, 6.86, "#252b3b", bev=0.04)
        with k.into("glow_lamps"):
            k.box(0.2, 0.55, 0.03, x, y - 1.45, 6.835, "#ffcf8a", bev=0)
    for x in (-3.4, -1.2, 5.6, 8.2, 10.8):
        k.cyl(0.085, 0.95, x, -2.85, 0, "#1d2230", seg=14, bev=0.02, r2=0.075)
        k.cyl(0.09, 0.09, x, -2.85, 0.72, "#d9dde3", seg=14, r2=0.088, gloss=0.4)
    # A pillar box, a bench, a bin and a cone.
    px, py = -11.4, -2.1
    k.cyl(0.27, 0.16, px, py, 0, "#14161c", seg=24)
    k.cyl(0.24, 1.25, px, py, 0.16, "#b3261e", seg=24, gloss=0.3)
    k.cyl(0.29, 0.09, px, py, 1.4, "#b3261e", seg=24, bev=0.02, gloss=0.3)
    k.cyl(0.2, 0.09, px, py, 1.48, "#b3261e", seg=24, r2=0.07, gloss=0.3)
    k.box(0.24, 0.02, 0.035, px, py - 0.243, 1.22, "#0c0d10", bev=0)
    k.box(0.15, 0.01, 0.19, px, py - 0.243, 0.86, P.PAPER, bev=0)
    bx = -9.6
    for i in range(4):
        k.box(1.7, 0.09, 0.035, bx, -1.75 + i * 0.11, 0.46, "#7a5638", bev=0.008)
    for i in range(3):
        k.box(1.7, 0.03, 0.09, bx, -1.36 + i * 0.02, 0.62 + i * 0.12, "#7a5638", bev=0.008)
    for s in (-0.7, 0.7):
        k.box(0.06, 0.45, 0.46, bx + s, -1.58, 0, "#1d2230", bev=0.01)
        k.box(0.06, 0.05, 0.5, bx + s, -1.34, 0.45, "#1d2230", bev=0.01)
    k.cyl(0.24, 0.9, 1.45, -2.1, 0, "#23303a", seg=18, bev=0.02)
    k.cyl(0.26, 0.12, 1.45, -2.1, 0.9, "#1a242c", seg=18, r2=0.18)
    k.box(0.36, 0.36, 0.03, 15.6, 1.4, 0, "#c4521f", bev=0.01)
    k.cyl(0.14, 0.62, 15.6, 1.4, 0.03, "#d8602a", r2=0.03, seg=18)
    k.cyl(0.105, 0.13, 15.6, 1.4, 0.24, "#e9e6dc", r2=0.083, seg=18)


def wheel(k, x, y, r=0.32, w=0.2):
    k.cyl(r, w, x, y - w / 2, r - 0.13, "#0f1116", axis="y", seg=22, bev=0.03)
    k.cyl(r * 0.6, w + 0.02, x, y - w / 2 - 0.01, r - 0.13, "#8d97a6", axis="y", seg=16, gloss=0.5)


def car(k):
    """A small hatchback driving towards +x; its middle at the origin."""
    k.layer = "car"
    body = "#3f5d7a"
    k.prism([(-1.95, 0.12), (1.9, 0.12), (2.0, 0.35), (1.92, 0.62), (1.05, 0.78), (0.95, 0.8), (-1.9, 0.82), (-2.0, 0.5)], 1.64, 0, -0.82, 0, body, bev=0.09, gloss=0.6)
    k.prism([(-1.82, 0.78), (0.98, 0.78), (0.3, 1.26), (-1.25, 1.3), (-1.7, 1.1)], 1.4, 0, -0.7, 0, "#141a26", bev=0.05, gloss=0.8)
    k.prism([(-1.3, 1.24), (0.3, 1.2), (0.2, 1.31), (-1.2, 1.35)], 1.34, 0, -0.67, 0, body, bev=0.03, gloss=0.6)
    for x in (-0.42, 0.42):
        k.box(0.07, 1.43, 0.5, x - 0.1, 0, 0.78, body, bev=0.01, ry=0)
    for x in (-1.22, 1.22):
        for y in (-0.76, 0.76):
            wheel(k, x, y)
    k.box(0.06, 1.5, 0.16, -1.99, 0, 0.18, "#14161c", bev=0.02)
    with k.into("car_glow"):
        for y in (-0.6, 0.6):
            k.box(0.05, 0.32, 0.13, 1.95, y, 0.5, "#fff3d0", bev=0)
            k.box(0.05, 0.26, 0.14, -1.985, y, 0.56, "#e0301e", bev=0)
        k.box(0.12, 0.02, 0.07, -1.9, -0.835, 0.58, "#e0301e", bev=0)


def truck(k):
    """One of the firm's trucks, driving towards -x; its middle at the origin."""
    k.layer = "truck"
    k.box(6.2, 2.4, 2.75, 0.9, 0, 0.75, "#d9dce2", bev=0.04, gloss=0.2)
    k.box(6.22, 2.41, 0.34, 0.9, 0, 1.1, "#e0912f", bev=0, gloss=0.2)
    k.text("HALDEN & ROWE", 0.62, 0.9, -1.215, 2.45, "#1f2a44", depth=0.01)
    k.text("LOGISTICS", 0.3, 0.9, -1.215, 1.93, "#1f2a44", depth=0.01)
    k.prism([(-4.1, 0.35), (-2.35, 0.35), (-2.35, 2.75), (-3.45, 2.75), (-3.98, 1.75), (-4.12, 1.6)], 2.3, 0, -1.15, 0, "#e0912f", bev=0.08, gloss=0.4)
    k.prism([(-3.96, 1.72), (-3.5, 2.6), (-3.36, 2.6), (-3.36, 1.72)], 2.36, 0, -1.18, 0, "#141a26", bev=0.02, gloss=0.8)
    k.box(0.75, 2.34, 0.78, -2.9, 0, 1.75, "#141a26", bev=0.04, gloss=0.8)
    k.box(6.8, 0.9, 0.3, 0.4, 0, 0.4, "#1d2230", bev=0.02)
    for x in (-3.2, 1.9, 2.95):
        for y in (-1.03, 1.03):
            wheel(k, x, y, 0.44, 0.3)
    with k.into("truck_glow"):
        for y in (-0.85, 0.85):
            k.box(0.05, 0.34, 0.2, -4.12, y, 0.75, "#fff3d0", bev=0)
            k.box(0.05, 0.2, 0.3, 4.02, y, 0.8, "#e0301e", bev=0)
        for x in (-1.6, 0.9, 3.3):
            k.box(0.12, 0.03, 0.06, x, -1.215, 0.82, "#ff9a2e", bev=0)
        for x in (-3.3, -2.8):
            k.box(0.12, 0.3, 0.05, x, 0, 2.78, "#ff9a2e", bev=0)


def lights():
    sodium = (1.0, 0.6, 0.26)
    warm = (1.0, 0.66, 0.34)
    ls = []
    for i, (x, y) in enumerate(LAMPS):
        ls.append(spot("lamp%d" % i, (x, y - 1.45, 6.78), 4200, sodium, 155, 0.7, 0.18, (0, 0, 0)))
        ls.append(point("halo%d" % i, (x, y - 1.45, 6.6), 420, sodium, 0.15))
    x0, x1, z0, z1 = window_at(*MINE)
    cx = (x0 + x1) / 2
    ls += [point("mine", (cx - 0.36, 1.1, z0 + 0.5), 190, warm, 0.05),
           point("ceiling", (cx, 1.5, z1 + 0.5), 60, warm, 0.1),
           area("mine_out", (cx, 0.3, (z0 + z1) / 2), (1.2, 1.6), 45, warm, (-90, 0, 0)),
           point("screen", (cx - 0.2, 1.25, z0 + 0.35), 6, (0.6, 0.8, 1.0), 0.1),
           area("lobby", (-5.05, 1.4, 2.8), (1.2, 1.4), 130, (1.0, 0.75, 0.48), (0, 0, 0)),
           area("sign", ((X0 + X1) / 2, -0.1, ROOF + 1.7), (8.0, 1.0), 160, sodium, (90, 0, 180)),
           area("sign_back", ((X0 + X1) / 2, 0.55, ROOF + 1.5), (8.0, 1.0), 60, sodium, (-60, 0, 180)),
           area("bay", (12.7, 6.2, 4.4), (4.0, 4.0), 900, (1.0, 0.76, 0.46), (0, 0, 0)),
           spot("bay_out", (12.7, 6.0, 3.6), 900, (1.0, 0.72, 0.4), 95, 0.6, 0.5, (55, 0, 180))]
    for x in (6.9, 12.7):
        ls.append(spot("door%d" % x, (x, 2.58, 4.2), 700, warm, 130, 0.8, 0.1, (0, 0, 0)))
    sky = area("sky", (0, -12, 26), (60, 30), 5200, (0.36, 0.48, 1.0), (0, 0, 0))
    moon = bpy.data.lights.new("moon", "SUN")
    moon.energy, moon.color, moon.angle = 2.4, (0.5, 0.65, 1.0), 0.02
    mo = bpy.data.objects.new("moon", moon)
    mo.rotation_euler = (math.radians(48), 0, math.radians(38))
    bpy.context.collection.objects.link(mo)
    return {"light": ls + [sky, mo]}


def make(px=0, samples=24):
    reset()
    k = Kit()
    k.layer = "static"
    office(k)
    warehouse(k)
    street(k)
    car(k)
    truck(k)
    obs = {n: k.build(n) for n in MERGED + LOOSE}
    for n in ("static", "car", "truck"):
        weighted_normals(obs[n])
    for n in MERGED:
        m = bake_material()
        m.name = "street_" + n
        obs[n].data.materials.append(m)
    activate(obs["static"])
    for n in MERGED:
        obs[n].select_set(True)
    bpy.ops.object.join()
    ob = obs["static"]
    ob.name = ob.data.name = "street"
    cull(ob, [(x, y, z) for x in (-3, 1, 4) for y, z in ((-22, 2.2), (-16, 3.0))] + [(-2.8, -10, 6.5), (-3.2, -4, 7.6), (-3.2, -2, 7.9), (-3.0, -7, 7.0)])
    unwrap(ob, px or 2048)
    for n in LOOSE:
        obs[n].data.materials.append(bpy.data.materials.new(n))
        obs[n].hide_render = True
    if px:
        setup_cycles(samples)
        img = denoise(bake([ob], px, lights())["light"])
        tmp = OUT.parent.parent / "build" / "bake"
        tmp.mkdir(parents=True, exist_ok=True)
        np.save(tmp / "street.npy", img)
        pack(OUT / "street_light.png", img)
    # The ground is its own mesh: the mirrored street under it doesn't need one.
    activate(ob)
    bpy.ops.mesh.separate(type="MATERIAL")
    parts = list(bpy.context.selected_objects)
    for p in parts:
        p.name = p.data.name = p.data.materials[0].name if len(p.data.materials) == 1 else p.material_slots[p.data.polygons[0].material_index].material.name
    export(parts + [obs[n] for n in LOOSE], OUT / "street.glb")


if __name__ == "__main__":
    t0 = time.time()
    if len(sys.argv) > 1 and sys.argv[1] == "bake":
        make(int(sys.argv[2]) if len(sys.argv) > 2 else 1024, int(sys.argv[3]) if len(sys.argv) > 3 else 16)
    else:
        make()
    print("%.1fs" % (time.time() - t0))
