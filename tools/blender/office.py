"""The SOC office in 3D: geometry, lights, baked light layers and the exported model.

    python office.py build        geometry only -> assets/3d/office.glb
    python office.py bake [px] [samples]   also bakes the light layers
                                          (always all of them: the unwrap comes out different
                                          every time, so old layers never fit a new model)
    python office.py preview out.png       a quick Cycles render from the game camera

Needs Blender's Python module (pip install bpy numpy pillow). The light is baked in
layers so the game can switch lamps off, flash the wallboard or bring up the dawn and the
whole room responds: lamps in colour, the others as one channel each (tinted in-game).
"""
import math
import random
import sys
import time
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
import front as F  # noqa: E402
import props as P  # noqa: E402
from kit import Kit, activate, reset, weighted_normals  # noqa: E402
from lightbake import bake, cull, denoise, export, pack, unwrap  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "3d"
BACK = 6.4  # The back wall's y.
H = 3.55  # Wall height.
X0, X1 = -10.0, 10.0
WALL, WALL_LOW, TRIM = "#46547a", "#39456a", "#28304a"
WINDOW = (-5.6, -1.7, 0.92, 2.78)  # x0, x1, z0, z1
SERVER = (5.35, 7.25, 0.0, 2.35)
SERVER_DEEP = 2.3
DOOR = (8.5, 9.42, 0.0, 2.12)
DESK = (0.7, 4.5)
DEV_DESK = (-3.0, 4.35, -112.0)  # x, y, turn
DAY_DESK = (5.15, 2.55, 168.0)
LAPTOP_Y = -0.11  # From the middle of the desk: within reach of the chair.
BOARD_WALL = (2.72, 2.2, 2.5, 1.32)  # The wallboard: centre x, z, width, height.
CLOCK = (-0.72, 2.62)
CASE_BOARD = (7.9, 1.62, 0.92, 0.72)


def wall_with_holes(k, holes, x0, x1, y, h, thick=0.16):
    """The back wall as boxes around rectangular openings (x0, x1, z0, z1)."""
    xs = sorted({x0, x1, *[v for a in holes for v in a[:2]]})
    for a, b in zip(xs, xs[1:]):
        mid = (a + b) / 2
        hole = next((o for o in holes if o[0] < mid < o[1]), None)
        spans = [(0.0, h)] if hole is None else [(0.0, hole[2]), (hole[3], h)]
        for z0, z1 in spans:
            if z1 - z0 < 0.01:
                continue
            # The lower third is a darker, panelled dado.
            for c0, c1, col in ((z0, min(z1, 1.0), WALL_LOW), (max(z0, 1.0), z1, WALL)):
                if c1 - c0 > 0.01:
                    k.box(b - a, thick, c1 - c0, mid, y + thick / 2, c0, col, bev=0, skip="b", dens=0.5)


def shell(k):
    # Floors: two flat pieces of their own (the planks and tiles are drawn in the shader).
    with k.into("floor", 0.5):
        k.poly([(-6.05, -2.4, 0), (X1, -2.4, 0), (X1, BACK, 0), (-6.05, BACK, 0)], "#7d5c43")
        k.poly([(X0, -2.4, 0), (-6.05, -2.4, 0), (-6.05, BACK, 0), (X0, BACK, 0)], "#59627a")
        k.poly([(SERVER[0] - 0.1, BACK, 0), (SERVER[1] + 0.1, BACK, 0), (SERVER[1] + 0.1, BACK + SERVER_DEEP, 0),
                (SERVER[0] - 0.1, BACK + SERVER_DEEP, 0)], "#3a4252")
    k.box(0.05, 8.8, 0.012, -6.05, 2.0, 0, "#8d97a6", bev=0.003, gloss=0.5)

    wall_with_holes(k, [WINDOW, SERVER, DOOR], X0, X1, BACK, H)
    for x, s in ((X0, -1), (X1, 1)):
        openings = [(1.25, 3.05, 0.0, 2.2)] if s < 0 else []
        ys = [-2.4, *[v for o in openings for v in o[:2]], BACK]
        for a, b in zip(ys, ys[1:]):
            hole = next((o for o in openings if o[0] < (a + b) / 2 < o[1]), None)
            for z0, z1, col in ((0, 1.0, WALL_LOW), (1.0, H, WALL)):
                if hole:
                    z0 = max(z0, hole[3])
                if z1 - z0 > 0.01:
                    k.box(0.16, b - a, z1 - z0, x + s * 0.08, (a + b) / 2, z0, col, bev=0, skip="r" if s > 0 else "l", dens=0.5)

    # Skirting, dado rail and battens, broken by the openings.
    def rail(z, h, d, col, x0=X0, x1=X1):
        cuts = [o for o in (WINDOW, SERVER, DOOR) if o[2] < z + h and o[3] > z]
        a = x0
        for o in sorted(cuts) + [(x1, x1, 0, 0)]:
            if o[0] - a > 0.02:
                k.box(o[0] - a, d, h, (a + o[0]) / 2, BACK - d / 2, z, col, bev=0.006, gloss=0.15)
            a = o[1]
    rail(0, 0.13, 0.022, TRIM)
    rail(0.98, 0.045, 0.026, TRIM)
    for x in np.arange(X0 + 0.5, X1, 0.8):
        if any(o[0] - 0.06 < x < o[1] + 0.06 for o in (SERVER, DOOR)) or x < -6.9:
            continue
        z0 = 1.02
        if WINDOW[0] - 0.12 < x < WINDOW[1] + 0.12:
            z0 = WINDOW[3] + 0.12
        elif abs(x - BOARD_WALL[0]) < BOARD_WALL[2] / 2 + 0.05:
            z0 = BOARD_WALL[1] + BOARD_WALL[3] / 2 + 0.08
        k.box(0.045, 0.02, 3.0 - z0, x, BACK - 0.01, z0, WALL, bev=0.005)
    for x, s in ((X0, 1), (X1, -1)):
        for y0, y1 in (((-2.4, 1.13), (3.17, BACK)) if s > 0 else ((-2.4, BACK),)):
            k.box(0.022, y1 - y0, 0.13, x + s * 0.011, (y0 + y1) / 2, 0, TRIM, bev=0.006)
            k.box(0.026, y1 - y0, 0.045, x + s * 0.013, (y0 + y1) / 2, 0.98, TRIM, bev=0.006)

    # Overhead: a steel beam, a spiral duct and a cable tray run the length of the room.
    k.box(X1 - X0, 0.2, 0.2, 0, BACK - 0.1, 3.02, "#333c55", bev=0.012)
    k.cyl(0.19, X1 - X0, X0, BACK - 0.48, 3.27, "#7b8598", axis="x", seg=24, gloss=0.5, caps=False)
    for x in np.arange(X0 + 0.4, X1, 0.62):
        k.cyl(0.198, 0.035, x, BACK - 0.48, 3.27, "#8d97a6", axis="x", seg=24, gloss=0.5, caps=False)
    for x in (-7.4, -3.6, 0.7, 4.4, 8.4):
        k.box(0.03, 0.42, 0.02, x, BACK - 0.45, 3.06, "#4a546b", bev=0)
        k.cyl(0.006, 0.6, x, BACK - 0.68, 3.06, "#4a546b", seg=6)
        k.cyl(0.006, 0.6, x, BACK - 0.27, 3.06, "#4a546b", seg=6)
    for z, y in ((3.11, 0.9), (3.11, 0.98), (3.11, 1.06)):
        k.cyl(0.013, X1 - X0, X0, BACK - y, z, ("#b45a3c", "#4a546b", "#8d97a6")[int(round((y - 0.9) / 0.08))], axis="x", seg=8, dens=0.5)

    # Brick-dark piers either side of the desks break up the long wall.
    for x in (-6.05, 4.42):
        k.box(0.34, 0.2, H, x, BACK - 0.1, 0, "#4c577a", bev=0.014)
        k.box(0.4, 0.24, 0.2, x, BACK - 0.12, 0, TRIM, bev=0.012)


def window(k):
    x0, x1, z0, z1 = WINDOW
    w, h, cx = x1 - x0, z1 - z0, (x0 + x1) / 2
    fr = "#232a3d"
    for x in (x0 + 0.035, x1 - 0.035):
        k.box(0.07, 0.2, h, x, BACK + 0.06, z0, fr, bev=0.008, gloss=0.25)
    for z in (z0, z1 - 0.07):
        k.box(w, 0.2, 0.07, cx, BACK + 0.06, z, fr, bev=0.008, gloss=0.25)
    for i in (1, 2, 3):
        k.box(0.05, 0.09, h, x0 + w * i / 4, BACK + 0.05, z0, fr, bev=0.008, gloss=0.25)
    k.box(w, 0.08, 0.045, cx, BACK + 0.05, z0 + h * 0.7, fr, bev=0.008, gloss=0.25)
    k.box(w + 0.24, 0.27, 0.045, cx, BACK - 0.08, z0 - 0.045, "#8b94a8", bev=0.012, gloss=0.35)
    for x in (x0 - 0.05, x1 + 0.05):
        k.box(0.1, 0.03, h + 0.1, x, BACK - 0.012, z0, TRIM, bev=0.008)
    k.box(w + 0.2, 0.03, 0.12, cx, BACK - 0.012, z1, TRIM, bev=0.008)
    # A roller blind, half forgotten.
    k.cyl(0.035, w - 0.1, x0 + 0.05, BACK - 0.05, z1 - 0.02, "#cfc6b2", axis="x", seg=14)
    k.box(w * 0.245, 0.006, 0.42, x0 + w * 0.125, BACK - 0.05, z1 - 0.44, "#b9b09c", bev=0)
    k.box(w * 0.25, 0.02, 0.025, x0 + w * 0.125, BACK - 0.05, z1 - 0.46, "#cfc6b2", bev=0.006)
    with k.at(x0 + 0.95, BACK - 0.1, z0):
        P.little_plant(k, 7)
    with k.at(x1 - 0.5, BACK - 0.1, z0, rz=25):
        P.little_plant(k, 9)
    for i, (c, h2, t) in enumerate((("#9c4a3c", 0.22, 0.03), ("#d8c9a4", 0.24, 0.042), ("#3f6377", 0.2, 0.035), ("#6e8f5e", 0.23, 0.028))):
        k.box(t, 0.15, h2, x0 + 2.12 + i * 0.043, BACK - 0.1, z0, c, bev=0.004)
    for x in (cx - 0.9, cx + 0.95):
        with k.at(x, BACK, 0):
            P.radiator(k, 1.5)
    with k.into("glass"):
        k.poly([(x0, BACK + 0.07, z0), (x1, BACK + 0.07, z0), (x1, BACK + 0.07, z1), (x0, BACK + 0.07, z1)], "#ffffff")


def server_room(k):
    x0, x1, _, z1 = SERVER
    fr = "#1f2534"
    split = x0 + 0.92  # Fixed glass on the left, the door on the right.
    for x in (x0 + 0.03, split, x1 - 0.03):
        k.box(0.06, 0.16, z1, x, BACK + 0.04, 0, fr, bev=0.008, gloss=0.3)
    k.box(x1 - x0, 0.16, 0.07, (x0 + x1) / 2, BACK + 0.04, z1 - 0.07, fr, bev=0.008, gloss=0.3)
    k.box(split - x0, 0.1, 0.34, (x0 + split) / 2, BACK + 0.04, 0, "#2f3850", bev=0.008)
    k.box(split - x0, 0.1, 0.05, (x0 + split) / 2, BACK + 0.04, 1.2, fr, bev=0.006)
    dx0, dx1 = split + 0.03, x1 - 0.06
    dw = dx1 - dx0
    dm = (dx0 + dx1) / 2
    for x in (dx0 + 0.06, dx1 - 0.06):
        k.box(0.12, 0.05, z1 - 0.09, x, BACK + 0.03, 0.01, "#3b4764", bev=0.008, gloss=0.3)
    for z, h in ((0.01, 0.3), (1.0, 0.13), (z1 - 0.2, 0.12)):
        k.box(dw - 0.2, 0.05, h, dm, BACK + 0.03, z, "#3b4764", bev=0.008, gloss=0.3)
    k.box(0.035, 0.05, 0.16, dx0 + 0.07, BACK - 0.02, 0.98, P.STEEL, bev=0.008, gloss=0.7)
    k.tube([(dx0 + 0.07, BACK - 0.03, 1.08), (dx0 + 0.07, BACK - 0.075, 1.08), (dx0 + 0.2, BACK - 0.075, 1.08)], 0.011, P.STEEL, 8, 0.7, smooth=2)
    with k.into("glass"):
        for a, b, z0, z2 in ((x0 + 0.06, split - 0.03, 0.34, z1 - 0.07), (dx0 + 0.12, dx1 - 0.12, 0.31, z1 - 0.2)):
            k.poly([(a, BACK + 0.04, z0), (b, BACK + 0.04, z0), (b, BACK + 0.04, z2), (a, BACK + 0.04, z2)], "#ffffff")
    # The keypad on the pier side of the door, and the sign above it.
    k.box(0.1, 0.03, 0.16, x1 + 0.13, BACK - 0.015, 1.1, "#1b1f27", bev=0.008, gloss=0.3)
    for r in range(4):
        for c in range(3):
            k.box(0.018, 0.006, 0.018, x1 + 0.106 + c * 0.024, BACK - 0.033, 1.115 + r * 0.024, "#c9d1d9", bev=0.002, seg=1, dens=0.5)
    k.box(0.9, 0.03, 0.2, (x0 + x1) / 2, BACK - 0.02, 2.5, "#1f2534", bev=0.008)
    k.text("SERVERS", 0.15, (x0 + x1) / 2, BACK - 0.037, 2.6, "#c9d1d9")
    # Inside: walls, a raised floor feel, three racks and their cables.
    y1 = BACK + SERVER_DEEP
    k.box(x1 - x0 + 0.4, 0.1, 2.9, (x0 + x1) / 2, y1 + 0.05, 0, "#39435e", bev=0, dens=0.5)
    for x, s in ((x0 - 0.15, -1), (x1 + 0.15, 1)):
        k.box(0.1, SERVER_DEEP, 2.9, x + s * 0.05, BACK + 0.16 + SERVER_DEEP / 2, 0, "#39435e", bev=0, dens=0.5)
    for i in range(3):
        with k.at(x0 + 0.24 + i * 0.7, y1 - 0.55, 0):
            P.server_rack(k, 11 + i)
    for i in range(6):
        c = ("#4a86d8", "#e0a43a", "#4a86d8", "#c9d1d9", "#d0533f", "#4a86d8")[i]
        k.tube([(x0 + 0.05 + i * 0.34, y1 - 0.5, 1.96), (x0 + 0.1 + i * 0.34, y1 - 0.45, 2.3), (x0 + 0.5 + i * 0.2, y1 - 0.3, 2.45), (x0 + 1.0 + i * 0.1, y1 - 0.2, 2.9)],
               0.016, c, 6, smooth=5, dens=0.5)


def morgans_door(k):
    x0, x1, _, z1 = DOOR
    cx, w = (x0 + x1) / 2, x1 - x0
    for x in (x0 + 0.03, x1 - 0.03):
        k.box(0.1, 0.2, z1 + 0.03, x, BACK + 0.0, 0, "#553f30", bev=0.01, gloss=0.2)
    k.box(w + 0.04, 0.2, 0.09, cx, BACK, z1 - 0.02, "#553f30", bev=0.01, gloss=0.2)
    k.box(w - 0.1, 0.045, 0.95, cx, BACK + 0.03, 0.008, "#8a6549", bev=0.006, gloss=0.25)
    k.box(w - 0.32, 0.012, 0.62, cx, BACK + 0.004, 0.17, "#7c5a40", bev=0.005, gloss=0.25)
    for x in (x0 + 0.12, x1 - 0.12):
        k.box(0.14, 0.045, 1.15, x, BACK + 0.03, 0.95, "#8a6549", bev=0.006, gloss=0.25)
    k.box(w - 0.1, 0.045, 0.16, cx, BACK + 0.03, z1 - 0.18, "#8a6549", bev=0.006, gloss=0.25)
    k.box(w - 0.36, 0.012, 1.0, cx, BACK + 0.04, 0.95, "#55627f", bev=0, gloss=0.5)  # frosted glass, dark inside
    k.text("M. REYES", 0.082, cx, BACK + 0.028, 1.66, "#d6dbe6")
    k.text("SOC SHIFT LEAD", 0.041, cx, BACK + 0.028, 1.575, "#d6dbe6")
    k.ball(0.028, x0 + 0.13, BACK - 0.035, 1.02, "#c9a45a", gloss=0.8, seg=14)
    k.cyl(0.03, 0.008, x0 + 0.13, BACK + 0.0, 1.02, "#c9a45a", axis="y", seg=16, gloss=0.8)


def warehouse_doors(k):
    """Double doors in the left wall: the way down to the warehouse floor."""
    x = X0
    y0, y1, z1 = 1.25, 3.05, 2.2
    for y in (y0 + 0.02, y1 - 0.02):
        k.box(0.24, 0.12, z1 + 0.05, x, y, 0, "#c9a227", bev=0.01, gloss=0.2)
    k.box(0.24, y1 - y0 + 0.1, 0.1, x, (y0 + y1) / 2, z1, "#c9a227", bev=0.01, gloss=0.2)
    for i in range(9):  # hazard stripes on the head of the frame
        k.box(0.245, 0.09, 0.101, x, y0 + 0.1 + i * 0.2, z1 - 0.0005, "#1b1f27", bev=0, rx=0)
    for i, y in enumerate(((y0 * 3 + y1) / 4 + 0.03, (y0 + y1 * 3) / 4 - 0.03)):
        k.layer = "leaf_%d" % i  # Their own meshes, so Dev can go through.
        k.box(0.05, 0.8, z1 - 0.02, x - 0.03, y, 0.005, "#5b6b72", bev=0.008, gloss=0.25)
        k.box(0.056, 0.2, 0.55, x - 0.03, y, 1.35, "#12161e", bev=0.006, gloss=0.7)
        k.box(0.012, 0.74, 0.22, x, y, 0.03, P.STEEL, bev=0.003, gloss=0.6)
        k.box(0.03, 0.6, 0.05, x + 0.05, y, 1.02, "#c0392b", bev=0.012, gloss=0.4)
        for s in (-1, 1):
            k.box(0.05, 0.03, 0.06, x + 0.025, y + s * 0.28, 1.015, P.DARK, bev=0.004)
    k.layer = "static"
    k.box(0.05, 0.46, 0.17, x + 0.03, (y0 + y1) / 2, 2.42, "#12161e", bev=0.008)
    k.text("WAREHOUSE", 0.12, x + 0.012, (y0 + y1) / 2, 2.78, "#c9d1d9", rz=90)


def exit_sign(k):
    with k.into("glow_always"):
        k.box(0.012, 0.42, 0.13, X0 + 0.058, 2.15, 2.44, "#1f8f5a", bev=0)
    with k.into("glow_text"):
        k.text("EXIT", 0.1, X0 + 0.07, 2.15, 2.506, "#eafff2", rz=90, depth=0.002)


def wall_items(k):
    cx, z, w, h = BOARD_WALL
    k.box(w + 0.09, 0.07, h + 0.09, cx, BACK - 0.06, z - h / 2 - 0.045, "#12151c", bev=0.012, gloss=0.35)
    k.box(0.5, 0.06, 0.4, cx, BACK - 0.02, z - 0.2, P.DARK, bev=0)
    k.tube([(cx + 0.9, BACK - 0.02, z - h / 2 - 0.04), (cx + 0.92, BACK - 0.02, 1.25), (cx + 0.88, BACK - 0.02, 0.8)], 0.01, P.BLACK, 6, smooth=4)
    k.box(0.62, 0.05, 0.25, CLOCK[0], BACK - 0.03, CLOCK[1] - 0.125, "#12151c", bev=0.012, gloss=0.4)
    # Poster: the railway slogan, borrowed by every security team.
    px = 4.98
    k.box(0.52, 0.018, 0.74, px, BACK - 0.012, 1.42, "#10141b", bev=0.004, gloss=0.3)
    k.box(0.48, 0.006, 0.7, px, BACK - 0.024, 1.44, "#1d3a3d", bev=0)
    for i, t in enumerate(("SEE IT?", "SAY IT.")):
        k.text(t, 0.115, px, BACK - 0.029, 1.98 - i * 0.13, "#7fe0b4")
    k.cyl(0.115, 0.004, px, BACK - 0.0275, 1.64, "#7fe0b4", axis="y", seg=30)
    k.cyl(0.055, 0.004, px, BACK - 0.03, 1.64, "#1d3a3d", axis="y", seg=24)
    k.cyl(0.028, 0.004, px, BACK - 0.0325, 1.64, "#e0a43a", axis="y", seg=18)
    with k.at(px + 0.02, BACK - 0.2, 0):
        P.water_cooler(k)
        with k.into("water"):
            P.cooler_bottle(k)
    # The case board: cork in a wooden frame (its cards are added by the game).
    bx, bz, bw, bh = CASE_BOARD
    k.box(bw + 0.08, 0.035, bh + 0.08, bx, BACK - 0.025, bz - bh / 2 - 0.04, "#6b4a33", bev=0.01, gloss=0.2)
    k.box(bw, 0.012, bh, bx, BACK - 0.042, bz - bh / 2, "#b98a5a", bev=0.002)
    k.box(0.4, 0.012, 0.07, bx, BACK - 0.02, bz + bh / 2 + 0.07, "#1f2534", bev=0.004)
    k.text("CASE BOARD", 0.052, bx, BACK - 0.029, bz + bh / 2 + 0.105, "#c9d1d9")
    # Odds and ends: a fire extinguisher, switches, notices.
    with k.at(-6.42, BACK - 0.1, 0.24):
        P.extinguisher(k)
    k.box(0.16, 0.004, 0.22, -6.42, BACK - 0.004, 1.2, "#c23a2c", bev=0)
    k.text("FIRE", 0.05, -6.42, BACK - 0.008, 1.31, "#ffffff", depth=0.002)
    k.box(0.08, 0.012, 0.12, 8.32, BACK - 0.006, 1.12, "#dfe3e8", bev=0.004)
    k.box(0.03, 0.01, 0.045, 8.32, BACK - 0.016, 1.158, "#ffffff", bev=0.003)
    for i, (x, z, c, r) in enumerate(((-1.36, 1.72, P.PAPER, 2), (-1.1, 1.62, "#f0c96a", -4), (-1.32, 1.42, "#cfe0e6", -2))):
        k.box((0.21, 0.15, 0.21)[i], 0.003, (0.28, 0.15, 0.16)[i], x, BACK - 0.004, z, c, bev=0, ry=r)
        for j in range(4 - i):
            k.box(0.13 - 0.03 * (j % 2) - 0.03 * i, 0.002, 0.008, x, BACK - 0.0075, z + 0.05 + j * 0.032, "#7b8290", bev=0, ry=r)


def credenza(k):
    x = 2.85
    k.box(2.1, 0.44, 0.6, x, BACK - 0.24, 0.08, "#8a6549", bev=0.01, gloss=0.25)
    k.box(2.0, 0.36, 0.08, x, BACK - 0.24, 0, P.BLACK, bev=0)
    k.box(2.16, 0.48, 0.03, x, BACK - 0.25, 0.68, P.WOOD, bev=0.008, gloss=0.35)
    for i in range(4):
        k.box(0.505, 0.016, 0.56, x - 0.785 + i * 0.523, BACK - 0.465, 0.1, "#936d50", bev=0.006, gloss=0.25)
        k.box(0.016, 0.02, 0.14, x - 0.785 + i * 0.523 + (0.2 if i % 2 == 0 else -0.2), BACK - 0.48, 0.42, P.STEEL, bev=0.005, gloss=0.7)
    with k.at(x - 0.72, BACK - 0.25, 0.71):
        P.printer(k)
    cols = ("#3f6377", "#3f6377", "#9c4a3c", "#d8c9a4", "#3f6377", "#6e8f5e", "#9c4a3c")
    for i, c in enumerate(cols):
        k.box(0.062, 0.26, 0.31, x + 0.1 + i * 0.068, BACK - 0.2, 0.71, c, bev=0.006, gloss=0.15)
        k.box(0.036, 0.003, 0.09, x + 0.1 + i * 0.068, BACK - 0.332, 0.85, P.PAPER, bev=0)
    with k.at(x + 0.86, BACK - 0.24, 0.71):
        P.little_plant(k, 21)


def my_desk(k):
    x, y = DESK
    with k.at(x, y, 0):
        # A rug marks out your corner of the night.
        k.prism([(math.cos(a) * 1.62, math.sin(a) * 1.22 - 0.35) for a in np.linspace(0, 2 * math.pi, 56, endpoint=False)],
                0.012, 0, 0, 0.001, "#8a5a48", axis="z", dens=0.9)
        k.prism([(math.cos(a) * 1.5, math.sin(a) * 1.1 - 0.35) for a in np.linspace(0, 2 * math.pi, 56, endpoint=False)],
                0.004, 0, 0, 0.0125, "#c08a5c", axis="z", dens=0.9)
        k.prism([(math.cos(a) * 1.38, math.sin(a) * 0.98 - 0.35) for a in np.linspace(0, 2 * math.pi, 56, endpoint=False)],
                0.004, 0, 0, 0.016, "#8a5a48", axis="z", dens=0.9)
        P.desk(k, 1.8, 0.82)
        with k.into(dens=2.2), k.at(0, 0, 0.75):
            k.box(0.86, 0.42, 0.004, -0.02, -0.16, 0, "#2c3446", bev=0.0015, seg=1, gloss=0.1)
            with k.at(0, LAPTOP_Y, 0.004):
                P.laptop(k)
            with k.at(0.3, -0.2, 0.004, rz=-6):
                P.mouse(k)
            with k.at(-0.55, 0.06, 0, rz=14):
                P.desk_phone(k)
            with k.at(0.47, 0.04, 0, rz=-35):
                P.mug(k, "#e9edf2", "#2a1a10", 1.1)
            with k.at(0.74, 0.22, 0):
                P.desk_lamp(k)
            with k.at(-0.79, 0.27, 0):
                P.little_plant(k, 3)
            # A notebook with a pen, sticky notes and tonight's paperwork.
            with k.at(0.66, -0.2, 0, rz=9):
                k.box(0.17, 0.235, 0.014, 0, 0, 0, "#243a5e", bev=0.004)
                k.box(0.16, 0.225, 0.004, 0.002, 0, 0.0125, P.PAPER, bev=0.001, seg=1)
                for i in range(9):
                    k.box(0.12 - 0.02 * (i % 3), 0.003, 0.0006, -0.005, 0.09 - i * 0.02, 0.0166, "#5b6fa8", bev=0)
                k.cyl(0.0045, 0.14, 0.03, -0.06, 0.021, "#c0392b", axis="y", seg=8, rz=-24, gloss=0.5)
            for i, c in enumerate(("#f2d060", "#f2a65e", "#9fd3a8")):
                k.box(0.076, 0.076, 0.0015, 0.36 + i * 0.012, 0.27 - i * 0.03, 0.0005 + i * 0.001, c, bev=0, rz=(8, -6, 15)[i])
            for i in range(3):
                k.box(0.21, 0.297, 0.0012, -0.6 + i * 0.012, -0.24 + i * 0.006, 0.0006 + i * 0.0015, P.PAPER, bev=0, rz=(-6, 3, 10)[i])
            for i in range(11):
                k.box(0.15 - 0.03 * ((i * 5) % 3), 0.0035, 0.0006, -0.578, -0.12 - i * 0.021, 0.0049, "#7b8290", bev=0, rz=10)
            # Headphones, for the quiet hours.
            with k.at(-0.31, 0.24, 0.0, rz=-20):
                for sx in (-1, 1):
                    k.cyl(0.037, 0.024, sx * 0.075 - 0.012, 0, 0.037, P.BLACK, axis="x", seg=18, bev=0.008)
                k.tube([(-0.077, 0, 0.05), (-0.07, 0, 0.13), (0, 0, 0.17), (0.07, 0, 0.13), (0.077, 0, 0.05)], 0.008, "#c9822e", 8, smooth=6)
            k.tube([(0.18, 0.0, 0.012), (0.34, 0.24, 0.008), (0.3, 0.39, 0.008), (0.31, 0.415, -0.1), (0.31, 0.42, -0.5)], 0.0045, P.BLACK, 6, smooth=6)
            k.tube([(-0.55, 0.15, 0.012), (-0.5, 0.3, 0.008), (-0.44, 0.415, 0.0), (-0.44, 0.42, -0.4)], 0.004, P.BLACK, 6, smooth=6)
        with k.at(1.18, 0.15, 0):
            P.bin(k)
        with k.at(0.0, -0.7, 0.02):
            P.office_chair(k, "#31425f", 0)
        with k.into("handset", 1.0), k.at(-0.55, 0.06, 0.75, rz=14), k.at(-0.052, 0.0, 0.04, rx=11.8):
            P.handset(k)


def dev_desk(k):
    x, y, turn = DEV_DESK
    with k.at(x, y, 0, rz=turn):
        P.desk(k, 1.5, 0.76, drawers=1)
        with k.into(dens=1.5), k.at(0, 0, 0.75):
            with k.at(0.0, 0.17, 0):
                P.monitor(k, 0.6, 0.35, 0.13)
            with k.at(0.0, -0.17, 0):
                P.keyboard(k)
            with k.at(0.31, -0.15, 0):
                P.mouse(k)
            with k.at(0.56, 0.16, 0, rz=70):
                P.hard_hat(k)
            with k.at(-0.55, -0.12, 0, rz=8):
                k.box(0.23, 0.32, 0.006, 0, 0, 0, "#7c5a3e", bev=0.002, seg=1)
                k.box(0.205, 0.28, 0.003, 0, -0.008, 0.006, P.PAPER, bev=0, )
                k.box(0.08, 0.03, 0.014, 0, 0.142, 0.004, P.STEEL, bev=0.004, gloss=0.7)
                for i in range(9):
                    k.box(0.15 - 0.025 * (i % 3), 0.004, 0.0006, -0.01, 0.1 - i * 0.026, 0.0092, "#6b7280", bev=0)
            with k.at(-0.56, 0.22, 0):  # a two-way radio in its charger
                k.box(0.075, 0.085, 0.04, 0, 0, 0, P.BLACK, bev=0.008)
                k.box(0.055, 0.034, 0.13, 0, 0, 0.03, "#2b303a", bev=0.007)
                k.cyl(0.006, 0.09, -0.016, 0, 0.155, P.BLACK, seg=8)
                k.cyl(0.008, 0.016, 0.014, 0, 0.158, "#e0a43a", seg=10)
            for i in range(2):
                k.box(0.1, 0.075, 0.002, 0.3 + i * 0.02, 0.29 - 0.02 * i, 0.0005 + 0.0015 * i, ("#f2d060", "#9fd3a8")[i], bev=0, rz=10 - 25 * i)
        with k.at(0.0, -0.64, 0):
            P.office_chair(k, "#3b4b45", 0)
    # Returns waiting to go back down to the warehouse.
    with k.at(x + 1.35, y + 1.15, 0, rz=8):
        P.parcel(k, 0.52, 0.42, 0.36)
        with k.at(0.03, 0.01, 0.36, rz=-14):
            P.parcel(k, 0.36, 0.3, 0.24, "#c09a6a")
    with k.at(x + 1.82, y + 1.3, 0, rz=-12):
        P.parcel(k, 0.34, 0.34, 0.3, "#a98258")


def day_desk(k):
    """Whoever works days left hours ago: dark screens and a cold mug."""
    x, y, turn = DAY_DESK
    with k.at(x, y, 0, rz=turn):
        P.desk(k, 1.6, 0.78, drawers=-1)
        with k.into(dens=1.3), k.at(0, 0, 0.75):
            for mx, rz in ((-0.33, 9), (0.33, -9)):
                with k.at(mx, 0.14, 0, rz=rz):
                    P.monitor(k, 0.58, 0.34, 0.13)
            with k.at(0.0, -0.17, 0):
                P.keyboard(k)
            with k.at(0.31, -0.17, 0):
                P.mouse(k)
            with k.at(0.6, -0.2, 0, rz=30):
                P.mug(k, "#d0533f", "#1a100a", 1.05)
            with k.at(-0.68, 0.24, 0):
                P.little_plant(k, 14)
            for i in range(4):
                k.box(0.21, 0.297, 0.0014, -0.52 + i * 0.008, -0.2, 0.0006 + i * 0.0016, P.PAPER, bev=0, rz=(8, 2, -5, 4)[i])
            for i, c in enumerate(("#f2d060", "#f2a65e", "#9fd3a8", "#f2d060")):
                k.box(0.07, 0.002, 0.07, -0.55 + i * 0.075, 0.165 + 0.0, 0.2 + (i % 2) * 0.09, c, bev=0, rz=9)
        with k.at(0.1, -0.78, 0):
            P.office_chair(k, "#6b3f3a", 24)
    with k.at(x + 1.25, y - 0.1, 0):
        P.bin(k)


def corners(k):
    # Kitchen along the back wall.
    with k.at(-9.92, BACK, 0):
        P.kitchen(k, 2.55)
    with k.at(-6.95, BACK - 0.36, 0):
        P.fridge(k)
    with k.at(-9.62, 4.05, 0):
        P.bin(k, "#58657d", 0.62, 0.19)
    # The lounge by the window.
    with k.at(-4.6, 0.42, 0):
        k.box(3.1, 2.0, 0.012, 0.1, 0.72, 0.001, "#3f5a6b", bev=0.004)
        k.box(2.86, 1.76, 0.003, 0.1, 0.72, 0.0125, "#d2c4a3", bev=0.001, seg=1)
        k.box(2.74, 1.64, 0.003, 0.1, 0.72, 0.0145, "#3f5a6b", bev=0.001, seg=1)
        P.sofa(k)
        with k.at(0.15, 1.16, 0.016):
            P.low_table(k)
    # Right wall: files, archive boxes and the coat rack.
    for i in range(3):
        with k.at(9.66, 4.95 - i * 0.49, 0, rz=-90):
            P.filing_cabinet(k, ("#56617a", "#56617a", "#4d5870")[i])
    with k.at(9.66, 4.7, 1.32, rz=-86):
        P.archive_box(k)
    with k.at(9.68, 4.18, 1.32, rz=-95):
        P.archive_box(k, col="#9c7f5a")
        with k.at(0.02, 0, 0.275, rz=6):
            P.archive_box(k, 0.36, 0.3, 0.2)
    with k.at(9.6, 5.85, 0):
        P.coat_rack(k)
    # Front right: a pallet of parcels that missed the last van.
    with k.at(7.5, 0.55, 0, rz=-7):
        for y in (-0.42, 0, 0.42):
            k.box(1.25, 0.1, 0.09, 0, y, 0, "#8f6d4b", bev=0.004)
        for i in range(6):
            k.box(0.14, 1.0, 0.022, -0.55 + i * 0.22, 0, 0.09, "#a07c56", bev=0.004)
        with k.at(-0.28, 0.14, 0.112, rz=3):
            P.parcel(k, 0.6, 0.55, 0.42)
        with k.at(0.34, 0.12, 0.112, rz=-4):
            P.parcel(k, 0.5, 0.5, 0.34, "#c09a6a")
        with k.at(-0.02, 0.1, 0.535, rz=11):
            P.parcel(k, 0.44, 0.4, 0.28, "#a98258")
        with k.at(0.4, -0.3, 0.112, rz=10):
            P.parcel(k, 0.3, 0.24, 0.18, "#b89468")
    with k.at(9.42, 2.95, 0):
        P.big_plant(k)


def build(k):
    shell(k)
    window(k)
    server_room(k)
    morgans_door(k)
    warehouse_doors(k)
    exit_sign(k)
    wall_items(k)
    credenza(k)
    my_desk(k)
    dev_desk(k)
    day_desk(k)
    corners(k)
    F.build(k, H)
    with k.at(DESK[0], DESK[1] - 0.25, 2.32):
        P.pendant(k, 3.0, "#c9822e")
    with k.at(DEV_DESK[0] + 0.1, DEV_DESK[1] - 0.1, 2.36):
        P.pendant(k, 3.0, "#3b4764")
    with k.at(-8.3, 3.7, 2.4):
        P.pendant(k, 3.0, "#4f6f76")
    with k.at(7.3, 4.1, 2.4):
        P.pendant(k, 3.0, "#3b4764")


# --- Live screens: quads with UVs, textured by the game ------------------------------------

def screen_quad(name, m, w, h):
    from mathutils import Matrix, Vector  # noqa: F401
    me = bpy.data.meshes.new(name)
    vs = [m @ Vector(p) for p in ((-w / 2, 0, 0), (w / 2, 0, 0), (w / 2, 0, h), (-w / 2, 0, h))]
    me.from_pydata([v[:] for v in vs], [], [[0, 1, 2, 3]])
    uv = me.uv_layers.new(name="UVMap")
    for i, c in enumerate(((0, 0), (1, 0), (1, 1), (0, 1))):
        uv.data[i].uv = c
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    return ob


def screens():
    from mathutils import Matrix
    T, R = Matrix.Translation, lambda a, ax: Matrix.Rotation(math.radians(a), 4, ax)
    cx, z, w, h = BOARD_WALL
    out = [screen_quad("screen_wallboard", T((cx, BACK - 0.0965, z - h / 2)), w, h),
           screen_quad("screen_clock", T((CLOCK[0], BACK - 0.0565, CLOCK[1] - 0.095)), 0.55, 0.19)]
    lap = T((DESK[0], DESK[1], 0.75)) @ T((0, LAPTOP_Y, 0.004)) @ T((0, 0.122, 0.014)) @ R(-18, "X") @ T((0, -0.0028, 0.0135))
    out.append(screen_quad("screen_laptop", lap, 0.332, 0.332 * 9 / 16 + 0.018))
    dev = T((DEV_DESK[0], DEV_DESK[1], 0.75)) @ R(DEV_DESK[2], "Z") @ T((0, 0.17, 0)) @ T((0, -0.0022, 0.13 + 0.018))
    out.append(screen_quad("screen_dev", dev, 0.564, 0.314))
    return out


# --- Lights, one set per baked layer ---------------------------------------------------------

def area(name, loc, size, power, color, rot=(0, 0, 0), spread=180):
    li = bpy.data.lights.new(name, "AREA")
    li.shape = "RECTANGLE"
    li.size, li.size_y = size
    li.energy = power
    li.color = color
    li.spread = math.radians(spread)
    ob = bpy.data.objects.new(name, li)
    ob.location = loc
    ob.rotation_euler = [math.radians(a) for a in rot]
    bpy.context.collection.objects.link(ob)
    return ob


def point(name, loc, power, color, r=0.06):
    li = bpy.data.lights.new(name, "POINT")
    li.energy = power
    li.color = color
    li.shadow_soft_size = r
    ob = bpy.data.objects.new(name, li)
    ob.location = loc
    bpy.context.collection.objects.link(ob)
    return ob


def spot(name, loc, power, color, angle, blend=0.6, r=0.06, rot=(0, 0, 0)):
    li = bpy.data.lights.new(name, "SPOT")
    li.energy = power
    li.color = color
    li.spot_size = math.radians(angle)
    li.spot_blend = blend
    li.shadow_soft_size = r
    ob = bpy.data.objects.new(name, li)
    ob.location = loc
    ob.rotation_euler = [math.radians(a) for a in rot]
    bpy.context.collection.objects.link(ob)
    return ob


def lights():
    """Layer name -> its lights. Colours are white where the game tints the layer."""
    warm, soft, cool, white = (1.0, 0.72, 0.42), (1.0, 0.8, 0.58), (0.72, 0.88, 1.0), (1, 1, 1)
    x, y = DESK
    wx = (WINDOW[0] + WINDOW[1]) / 2
    wz = (WINDOW[2] + WINDOW[3]) / 2
    groups = {
        "lamps": [
            point("mine", (x, y - 0.25, 2.36), 105, warm),
            point("dev", (DEV_DESK[0] + 0.1, DEV_DESK[1] - 0.1, 2.4), 46, soft),
            point("kitchen", (-8.3, 3.7, 2.44), 52, (0.92, 0.95, 1.0)),
            point("doors", (7.3, 4.1, 2.44), 46, soft),
            area("strip", (-8.65, BACK - 0.2, 1.6), (2.4, 0.04), 16, cool),
            area("fill", (0.0, -1.6, 5.2), (17.0, 2.0), 150, (0.82, 0.86, 1.0), (38, 0, 0)),
            point("lobby", (F.LIFT[0], -1.35, 2.9), 48, soft),
            area("fill_front", (0.0, 2.4, 5.2), (18.0, 2.0), 95, (1.0, 0.9, 0.78), (-42, 0, 0)),
            point("landing", (-11.6, 2.15, 2.5), 22, soft, 0.15),
            spot("desklamp", (x + 0.74 - 0.155, y + 0.22, 0.75 + 0.385), 5, warm, 120, 0.8, 0.03, (0, 22, 0)),
        ],
        "laptop": [area("lap", (x, y + 0.055, 0.89), (0.32, 0.19), 3.2, white, (72, 0, 0))],
        "wallboard": [area("wb", (BOARD_WALL[0], BACK - 0.12, BOARD_WALL[1]), (BOARD_WALL[2], BOARD_WALL[3]), 45, white, (90, 0, 0))],
        "devscreen": [],
        "night": [area("sky", (wx, BACK + 0.6, wz + 0.5), (5.0, 2.6), 60, white, (66, 0, 0)),
                  spot("moon", (wx - 4.6, BACK + 7.5, 7.2), 5200, white, 40, 0.3, 0.12, (0, 0, 0))],
        "dawn": [area("dsky", (wx, BACK + 0.6, wz + 0.4), (5.0, 2.6), 110, white, (72, 0, 0)),
                 spot("sun", (wx + 5.4, BACK + 9.0, 4.4), 26000, white, 34, 0.25, 0.14, (0, 0, 0))],
        "servers": [area("racks", ((SERVER[0] + SERVER[1]) / 2, BACK + SERVER_DEEP - 1.02, 1.1), (1.9, 1.8), 14, white, (90, 0, 0)),
                    area("top", ((SERVER[0] + SERVER[1]) / 2, BACK + 1.0, 2.8), (1.2, 0.5), 12, white, (0, 0, 0)),
                    # The drinks machine never sleeps either.
                    area("drinks", (F.MACHINE[0] + 0.1, F.FRONT + 0.86, 1.1), (0.7, 1.3), 6, white, (-90, 0, 0))],
    }
    from mathutils import Matrix, Vector
    a = math.radians(DEV_DESK[2])
    c = Vector((DEV_DESK[0], DEV_DESK[1], 0.75 + 0.13 + 0.17)) + Vector((-math.sin(a), math.cos(a), 0)) * 0.16
    dv = area("devs", c, (0.56, 0.31), 9, white)
    dv.matrix_world = Matrix.Translation(c) @ Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(math.pi / 2, 4, "X")
    groups["devscreen"].append(dv)
    for name, target in (("moon", (wx + 1.2, 2.6, 0)), ("sun", (wx - 1.0, 2.2, 0.0))):
        ob = bpy.data.objects[name]
        d = Vector(target) - Vector(ob.location)
        ob.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    return groups


# --- Materials for the bake --------------------------------------------------------------------

def bake_material(img=None):
    m = bpy.data.materials.new("bake")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    d = nt.nodes.new("ShaderNodeBsdfDiffuse")
    a = nt.nodes.new("ShaderNodeVertexColor")
    a.layer_name = "Col"
    g = nt.nodes.new("ShaderNodeGamma")
    g.inputs[1].default_value = 2.2
    nt.links.new(a.outputs["Color"], g.inputs[0])
    nt.links.new(g.outputs[0], d.inputs["Color"])
    nt.links.new(d.outputs[0], out.inputs[0])
    if img:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = img
        t.select = True
        nt.nodes.active = t
    return m


def setup_cycles(samples):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    c = sc.cycles
    c.device = "CPU"
    c.samples = samples
    c.use_adaptive_sampling = False
    c.max_bounces = 6
    c.diffuse_bounces = 5
    c.caustics_reflective = c.caustics_refractive = False
    c.sample_clamp_indirect = 4.0
    sc.render.threads_mode = "AUTO"
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.0
    return sc


MERGED = ("static", "floor", "water")  # One mesh, one atlas; a material slot each.
MOVING = ("glass", "glow_lamps", "glow_always", "glow_text", "glow_front", "glow_front_lamps", "handset", "leaf_0", "leaf_1")
SOLID = ("handset", "leaf_0", "leaf_1")
FRONT = ("front", "ceiling")  # The half behind the wide view's camera: a mesh and an atlas of its own.
LAYERS = MERGED + FRONT + MOVING


def make_objects():
    reset()
    k = Kit()
    build(k)
    obs = {}
    for name in LAYERS:
        obs[name] = k.build(name)
        if name in ("static", "water") + FRONT + SOLID:
            weighted_normals(obs[name])
    return k, obs


def merge(obs, mat_for, layers=MERGED, name="office"):
    """Joins lightmapped layers into one object with a material per layer."""
    for n in layers:
        obs[n].data.materials.append(mat_for(n))
    activate(obs[layers[0]])
    for n in layers:
        obs[n].select_set(True)
    bpy.ops.object.join()
    ob = obs[layers[0]]
    ob.name = ob.data.name = name
    for n in layers[1:]:
        obs.pop(n)
    return ob


def split_ceiling(ob):
    """The ceiling as an object again, sharing the front's atlas: the fill light comes in
    from above it, so it mustn't cast shadows."""
    activate(ob)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.context.scene.tool_settings.mesh_select_mode = (False, False, True)
    bpy.ops.object.mode_set(mode="OBJECT")
    for f in ob.data.polygons:
        f.select = f.material_index == 1
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.separate(type="SELECTED")
    bpy.ops.object.mode_set(mode="OBJECT")
    top = next(o for o in bpy.context.selected_objects if o != ob)
    top.name = top.data.name = "ceiling"
    top.visible_shadow = False
    return top


def preview(path, group=None, samples=48, w=960, h=540, cam=((0.7, -6.6, 4.9), (0.7, 3.4, 0.95)), fov=34):
    from mathutils import Vector
    k, obs = make_objects()
    sc = setup_cycles(samples)
    sc.cycles.use_denoising = True
    mat = bake_material()
    for n, o in obs.items():
        o.data.materials.append(mat)
    obs["ceiling"].visible_shadow = False
    for n in ("glass", "glow_lamps", "glow_always", "glow_text", "glow_front_lamps"):
        obs[n].hide_render = True  # Bulbs would shade their own light.
    groups = lights()
    tint = {"laptop": (0.45, 0.8, 0.85), "wallboard": (0.5, 0.75, 0.8), "devscreen": (0.4, 0.75, 0.95), "night": (0.45, 0.58, 1.0),
            "dawn": (1.0, 0.6, 0.35), "servers": (0.25, 0.5, 1.0)}
    for g, ls in groups.items():
        for li in ls:
            if g in tint:
                li.data.color = tint[g]
            li.hide_render = (g != group) if group else (g == "dawn")
    c = bpy.data.cameras.new("c")
    c.sensor_fit = "VERTICAL"
    c.angle_y = math.radians(fov)
    co = bpy.data.objects.new("c", c)
    co.location = cam[0]
    co.rotation_euler = (Vector(cam[1]) - Vector(cam[0])).to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(co)
    sc.camera = co
    sc.render.resolution_x, sc.render.resolution_y = w, h
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.exposure = 0.6
    sc.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def game_cameras():
    """Where the camera can be: following you, on you and Dev talking, and diving into the laptop."""
    cams = [(x, y, z) for x in (-8.5, -5, -2, 1, 4, 7, 9.2) for y, z in ((-5.6, 4.6), (-4.2, 3.4))]
    cams += [(DESK[0] + dx, y, z) for dx in (-0.7, 0.0, 0.7) for y, z in ((1.8, 2.3), (3.2, 1.5), (3.9, 1.15))]
    cams += [(x, y, z) for x in (-8, -5.5, -3, -0.5, 2, 4.5, 7, 9) for y, z in ((-1.2, 2.6), (1.2, 1.7))]
    cams += [(-1.6, 1.8, 1.9), (-2.6, 1.6, 1.8), (-4.0, 1.4, 1.9), (-7.5, 2.4, 2.0), (7.0, 2.4, 2.0), (3.0, 2.4, 2.0)]
    return cams


def eyes():
    """Where your eyes can be in first person: standing about the room, and in your chair."""
    cams = [(x, y, 1.62) for x in (-9.4, -8.2, -6.6, -5.2, -4.0, -2.2, -0.8, 0.7, 2.2, 3.6, 5.2, 6.6, 8.0, 9.3) for y in (-1.9, -0.4, 1.3, 2.7, 3.9, 5.6)]
    cams += [(DESK[0] + x, 3.75, 1.2) for x in (-0.12, 0.12)] + [(DESK[0], 4.05, 1.05)]
    cams += [(x, y, 1.62) for x, y in ((-3.3, 5.6), (-2.2, 5.0), (-4.3, 4.6), (-1.0, 4.6), (2.0, 5.3), (4.0, 5.6), (6.4, 5.95), (8.9, 5.9), (4.2, 3.4), (6.3, 3.2), (0.7, 5.4))]
    return cams


def make(px=0, samples=32):
    """Builds, unwraps and exports the office; with px, bakes the light layers too."""
    _, obs = make_objects()

    def mat(n):
        m = bake_material()
        m.name = "office_" + n
        return m
    office = merge(obs, mat)
    cull(office, game_cameras() + eyes())
    unwrap(office)
    front = merge(obs, mat, FRONT, "front")
    cull(front, eyes() + [(-10.6, y, 1.6) for y in (1.7, 2.6)])
    unwrap(front, 1024)
    top = split_ceiling(front)
    for n in MOVING:
        m = bpy.data.materials.new(n)
        obs[n].data.materials.append(m)
        obs[n].hide_render = n not in SOLID
    quads = screens()
    for q in quads:
        q.data.materials.append(bpy.data.materials.new(q.name))
        q.hide_render = True
    export([office, front, top] + [obs[n] for n in MOVING] + quads, OUT / "office.glb")
    if not px:
        return
    setup_cycles(samples)
    tmp = OUT.parent.parent / "build" / "bake"
    tmp.mkdir(parents=True, exist_ok=True)
    groups = lights()
    for ob, size, name in (([front, top], px // 2, "front"), ([office], px, "office")):
        for n, a in bake(ob, size, groups).items():
            np.save(tmp / ("%s_%s.npy" % (name, n)), denoise(a))
        pack_layers(tmp, name)


def pack_layers(tmp, of="office"):
    """lamps.png in colour; layers_a (laptop, wallboard, Dev's screen) and layers_b
    (night, dawn, servers) with one light per channel."""
    get = lambda n: np.load(tmp / ("%s_%s.npy" % (of, n)))  # noqa: E731
    pack(OUT / (of + "_lamps.png"), get("lamps"))
    for name, chans in ((of + "_layers_a", ("laptop", "wallboard", "devscreen")), (of + "_layers_b", ("night", "dawn", "servers"))):
        pack(OUT / (name + ".png"), np.stack([get(c).mean(axis=2) for c in chans], axis=2))


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else "build"
    t0 = time.time()
    if mode == "preview":
        cams = {"mid": ((0.7, -6.6, 4.9), (0.7, 3.4, 0.95)), "left": ((-6.0, -6.6, 4.9), (-6.0, 3.4, 0.95)),
                "right": ((6.0, -6.6, 4.9), (6.0, 3.4, 0.95)), "desk": ((1.6, 2.6, 2.0), (0.7, 4.6, 0.8)), "all": ((0, -12.5, 7.2), (0, 3.4, 0.9)),
                "dev": ((-1.2, 1.4, 2.0), (-3.2, 4.5, 0.9)),
                "lift": ((0.2, 2.6, 1.62), (-0.2, -2.4, 1.4)), "lockers": ((3.0, 2.2, 1.62), (6.6, -2.4, 1.2)), "whiteboard": ((-3.6, 1.6, 1.62), (-5.0, -2.4, 1.3)),
                "logo": ((4.6, 0.6, 1.62), (10.0, 1.2, 1.6))}
        which = sys.argv[3] if len(sys.argv) > 3 else "mid"
        preview(sys.argv[2], cam=cams[which], fov=60 if which in ("lift", "lockers", "whiteboard", "logo") else 34, samples=int(sys.argv[4]) if len(sys.argv) > 4 else 48)
    elif mode == "build":
        make()
    elif mode == "bake":
        make(int(sys.argv[2]) if len(sys.argv) > 2 else 1024, int(sys.argv[3]) if len(sys.argv) > 3 else 32)
    print("faces", {n: len(bpy.data.objects[n].data.polygons) for n in LAYERS if n in bpy.data.objects}, "%.1fs" % (time.time() - t0))
