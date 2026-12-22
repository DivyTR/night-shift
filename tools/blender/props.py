"""Furniture and props for the Halden & Rowe SOC, modelled with kit.Kit.

Everything is original. Each function builds one prop at the kit's current origin; people
sit facing +y, fronts face -y unless noted.
"""
import math
import random

from mathutils import Matrix, Vector

STEEL = "#8d97a6"
DARK = "#23272f"
BLACK = "#14171c"
WOOD = "#a47a54"
WOOD_DARK = "#7c5a3e"
PAPER = "#e8e3d4"
RED = "#c0392b"
AMBER = "#e0a43a"
GREEN = "#3f8f5f"


def office_chair(k, col="#2f3a50", turn=0.0):
    """A task chair: five-star base, gas lift, cushion, curved back and arms."""
    with k.at(rz=turn):
        for i in range(5):
            a = math.radians(i * 72 + 18)
            c, s = math.cos(a), math.sin(a)
            k.tube([(0, 0, 0.115), (c * 0.15, s * 0.15, 0.1), (c * 0.29, s * 0.29, 0.07)], 0.02, DARK, 6, smooth=3, r_end=0.014)
            k.cyl(0.028, 0.03, c * 0.3 - 0.015 * s, s * 0.3 + 0.015 * c, 0.028, BLACK, seg=12, axis="x", rz=math.degrees(a) + 90, bev=0.006)
        k.cyl(0.045, 0.06, 0, 0, 0.09, DARK, seg=16, bev=0.01)
        k.cyl(0.024, 0.26, 0, 0, 0.14, STEEL, seg=14, gloss=0.6)
        k.box(0.24, 0.2, 0.04, 0, 0, 0.38, DARK, bev=0.012)
        k.box(0.5, 0.48, 0.085, 0, 0.02, 0.42, col, bev=0.036, seg=4, gloss=0.05)
        # The back: a padded shell that leans, on a bent bar.
        k.tube([(0, -0.12, 0.4), (0, -0.27, 0.42), (0, -0.3, 0.6), (0, -0.285, 0.78)], 0.018, DARK, 8, smooth=4)
        k.box(0.46, 0.075, 0.5, 0, -0.25, 0.58, col, bev=0.034, seg=4, rx=9, gloss=0.05, taper=(0.86, 1.0))
        k.box(0.3, 0.02, 0.12, 0, -0.3, 0.63, DARK, bev=0.008, rx=9)
        for sx in (-1, 1):
            k.tube([(sx * 0.2, 0.0, 0.41), (sx * 0.29, -0.01, 0.43), (sx * 0.3, -0.02, 0.62)], 0.014, DARK, 8, smooth=4)
            k.box(0.06, 0.25, 0.03, sx * 0.3, 0.0, 0.62, BLACK, bev=0.012, seg=3)


def desk(k, w=1.7, d=0.8, drawers=1):
    """A wooden top on a steel frame, with a drawer unit on one side (1 right, -1 left)."""
    k.box(w, d, 0.036, 0, 0, 0.714, WOOD, bev=0.008, gloss=0.35)
    for sx in (-1, 1):
        x = sx * (w / 2 - 0.09)
        for y in (-d / 2 + 0.07, d / 2 - 0.07):
            k.box(0.045, 0.045, 0.714, x, y, 0, "#3a4150", bev=0.006, gloss=0.3)
        k.box(0.045, d - 0.18, 0.04, x, 0, 0.66, "#3a4150", bev=0.005)
        k.box(0.045, d - 0.18, 0.03, x, 0, 0.1, "#3a4150", bev=0.005)
    k.box(w - 0.22, 0.02, 0.3, 0, d / 2 - 0.06, 0.38, "#3a4150", bev=0.004)
    if drawers:
        x = drawers * (w / 2 - 0.36)
        k.box(0.42, d - 0.14, 0.6, x, 0, 0.07, "#4c566b", bev=0.01, gloss=0.2)
        for i in range(3):
            z = 0.1 + i * 0.19
            k.box(0.39, 0.02, 0.175, x, -d / 2 + 0.065, z, "#5a657c", bev=0.006, gloss=0.25)
            k.box(0.13, 0.016, 0.014, x, -d / 2 + 0.05, z + 0.12, STEEL, bev=0.005, gloss=0.7)


def laptop(k, tilt=18):
    """An open laptop facing -y. Its screen is a separate, live quad: see SCREENS."""
    k.box(0.36, 0.25, 0.016, 0, 0, 0, "#9aa3b2", bev=0.006, seg=2, gloss=0.6)
    k.box(0.31, 0.11, 0.002, 0, 0.045, 0.0155, "#333944", bev=0)
    for r in range(5):
        n = 13
        for c in range(n):
            if r == 0 and 3 <= c <= 8:
                if c == 3:
                    k.box(0.125, 0.017, 0.005, -0.144 + 0.024 * 5.5, 0.002, 0.0165, BLACK, bev=0.0015, seg=1, dens=0.5)
                continue
            k.box(0.0195, 0.017, 0.005, -0.144 + c * 0.024, 0.002 + r * 0.0215, 0.0165, BLACK, bev=0.0015, seg=1, dens=0.5, skip="d")
    k.box(0.1, 0.062, 0.0012, 0, -0.07, 0.0158, "#838c9b", bev=0)
    with k.at(0, 0.122, 0.014, rx=-tilt):
        k.box(0.36, 0.009, 0.235, 0, 0.0045, 0, "#9aa3b2", bev=0.004, seg=2, gloss=0.6)
        k.box(0.346, 0.002, 0.221, 0, -0.0005, 0.007, BLACK, bev=0.001, seg=1)
    k.cyl(0.006, 0.26, -0.13, 0.122, 0.012, "#5b6371", axis="x", seg=10)


def monitor(k, w=0.6, h=0.35, lift=0.14):
    """A desktop monitor facing -y; the screen is a live quad."""
    k.box(0.24, 0.19, 0.014, 0, 0.02, 0, DARK, bev=0.006, gloss=0.3)
    k.box(0.05, 0.03, lift + 0.12, 0, 0.05, 0.01, DARK, bev=0.008, gloss=0.3)
    k.box(0.16, 0.03, 0.12, 0, 0.034, lift + h / 2 - 0.06, "#1b1f27", bev=0.01)
    k.box(w, 0.026, h, 0, 0.012, lift, "#1b1f27", bev=0.007, gloss=0.25)
    k.box(w * 0.7, 0.03, h * 0.55, 0, 0.03, lift + h * 0.2, "#1b1f27", bev=0.012)


def keyboard(k, w=0.42):
    k.box(w, 0.14, 0.014, 0, 0, 0, "#2b303a", bev=0.005, rx=2)
    n = 15
    for r in range(5):
        for c in range(n):
            if r == 0 and 4 <= c <= 9:
                if c == 4:
                    k.box(0.15, 0.019, 0.008, -w / 2 + 0.03 + 6.5 * 0.0258, -0.048, 0.012, "#444b59", bev=0.002, seg=1, dens=0.4)
                continue
            k.box(0.0215, 0.019, 0.008, -w / 2 + 0.03 + c * 0.0258, -0.048 + r * 0.024, 0.012 + r * 0.0008, "#444b59",
                  bev=0.002, seg=1, dens=0.4, skip="d")


def mouse(k):
    k.ball(0.032, 0, 0, 0.012, "#2b303a", sc=(1, 1.6, 0.75), seg=16, gloss=0.3)


def mug(k, col="#e9edf2", inside="#2a1a10", s=1.0):
    k.lathe([(0, 0.002), (0.034 * s, 0), (0.038 * s, 0.006), (0.04 * s, 0.09 * s), (0.037 * s, 0.092 * s),
             (0.035 * s, 0.085 * s), (0.034 * s, 0.076 * s)], col=col, seg=22, gloss=0.5)
    k.lathe([(0.0345 * s, 0.076 * s), (0, 0.076 * s)], col=inside, seg=22, gloss=0.6)
    k.tube([(0.037 * s, 0, 0.075 * s), (0.063 * s, 0, 0.07 * s), (0.064 * s, 0, 0.032 * s), (0.037 * s, 0, 0.022 * s)],
           0.0062 * s, col, 7, 0.5, smooth=5)


def desk_phone(k):
    """The body; the handset is its own layer so it can rattle."""
    k.prism([(-0.1, 0), (0.1, 0), (0.1, 0.062), (-0.1, 0.02)], 0.17, -0.085, 0, 0, "#262b35", axis="x", bev=0.006, gloss=0.3)
    with k.at(0.028, -0.02, 0.0385, rx=11.8):
        for r in range(4):
            for c in range(3):
                k.box(0.019, 0.015, 0.006, -0.012 + c * 0.024, -0.05 + r * 0.021, 0, "#c9d1d9", bev=0.002, seg=1, dens=0.5)
        k.box(0.075, 0.034, 0.004, 0.012, 0.057, 0, "#7f9a86", bev=0.002, seg=1)


def handset(k):
    k.box(0.036, 0.19, 0.02, 0, 0, 0.022, "#1c2028", bev=0.009, seg=3, gloss=0.3)
    for y in (-0.075, 0.075):
        k.cyl(0.026, 0.026, 0, y, 0.004, "#1c2028", seg=18, bev=0.006, gloss=0.3)


def desk_lamp(k):
    """An articulated lamp; its shade opens down over the desk to -x."""
    k.cyl(0.085, 0.018, 0, 0, 0, "#c9822e", seg=28, bev=0.006, gloss=0.5)
    k.tube([(0, 0, 0.015), (0.03, 0, 0.23)], 0.008, "#c9822e", 8, 0.5, smooth=1)
    k.ball(0.016, 0.03, 0, 0.235, "#7a4f1c", seg=12)
    k.tube([(0.03, 0, 0.235), (-0.13, 0, 0.43)], 0.008, "#c9822e", 8, 0.5, smooth=1)
    k.ball(0.014, -0.13, 0, 0.43, "#7a4f1c", seg=12)
    with k.at(-0.145, 0, 0.425, ry=22):
        k.lathe([(0.018, 0.03), (0.03, 0.028), (0.045, 0.0), (0.078, -0.07), (0.074, -0.07), (0.04, 0.0), (0.0, 0.015)],
                col="#c9822e", seg=26, gloss=0.5)
        with k.into("glow_lamps"):
            k.ball(0.026, 0, 0, -0.038, "#ffd9a0", seg=14)


def little_plant(k, seed=3):
    rng = random.Random(seed)
    k.lathe([(0, 0), (0.038, 0), (0.05, 0.075), (0.053, 0.08), (0.046, 0.08), (0.044, 0.068), (0, 0.068)], col="#b3623c", seg=20)
    k.lathe([(0.044, 0.069), (0, 0.072)], col="#2a1e16", seg=14)
    for i in range(16):
        a = i * 2.4 + rng.uniform(-0.2, 0.2)
        pitch = rng.uniform(0.35, 1.2)
        m = Matrix.Translation((0, 0, 0.07)) @ Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(pitch, 4, "X")
        k.leaf(rng.uniform(0.08, 0.12), 0.012, m, rng.choice(["#4fa06a", "#3f8f5f", "#66b17c"]), bend=0.7, seg=4)


def big_plant(k, seed=5):
    """The thriving plant nobody waters: broad leaves on arching stems, in a woven pot."""
    rng = random.Random(seed)
    k.lathe([(0, 0), (0.17, 0), (0.2, 0.05), (0.215, 0.33), (0.2, 0.36), (0.19, 0.33), (0, 0.33)], col="#a88a64", seg=28)
    for i in range(6):
        k.lathe([(0.183 + i * 0.006, 0.05 + i * 0.05), (0.192 + i * 0.006, 0.062 + i * 0.05), (0.186 + i * 0.006, 0.075 + i * 0.05)], col="#8d7050", seg=28)
    k.lathe([(0.19, 0.335), (0, 0.345)], col="#2a1e16", seg=18)
    greens = ["#2f7a4d", "#3b8d5a", "#276842", "#4a9c66"]
    for i in range(17):
        a = i * 2.39996
        out = 0.12 + 0.034 * (i % 7) + rng.uniform(0, 0.1)
        top = 0.62 + 0.055 * (16 - i) + rng.uniform(-0.05, 0.05)
        c, s = math.cos(a), math.sin(a)
        end = Vector((c * out * 1.5, s * out * 1.5, top))
        k.tube([(c * 0.04, s * 0.04, 0.33), (c * out * 0.7, s * out * 0.7, 0.33 + (top - 0.33) * 0.65), end], 0.0075, "#4d7a4a", 6, smooth=5, r_end=0.004)
        m = Matrix.Translation(end) @ Matrix.Rotation(a - math.pi / 2, 4, "Z") @ Matrix.Rotation(rng.uniform(0.1, 0.5), 4, "X")
        k.leaf(rng.uniform(0.26, 0.36), rng.uniform(0.08, 0.11), m, greens[i % 4], bend=1.1, fold=0.3, seg=7)


def pendant(k, drop, shade="#2b303a"):
    """A dome pendant whose rim is at the origin, hanging on a cord."""
    k.lathe([(0.0, 0.2), (0.035, 0.2), (0.045, 0.17), (0.12, 0.14), (0.2, 0.07), (0.235, 0.0), (0.228, 0.0)], col=shade, seg=36, gloss=0.4)
    k.lathe([(0.228, 0.0), (0.195, 0.065), (0.115, 0.132), (0.0, 0.16)], col="#e9dcc4", seg=36)
    k.cyl(0.006, drop, 0, 0, 0.2, BLACK, seg=6)
    with k.into("glow_lamps"):
        k.ball(0.055, 0, 0, 0.045, "#ffe2b0", seg=16)


def fridge(k):
    w, d, h = 0.72, 0.66, 1.86
    k.box(w, d, h, 0, 0, 0.03, "#c3cad3", bev=0.02, seg=3, gloss=0.35)
    k.box(w - 0.05, d - 0.1, 0.05, 0, 0, 0, DARK, bev=0.004)
    k.box(w - 0.01, 0.045, 1.12, 0, -d / 2 - 0.02, 0.09, "#d2d8e0", bev=0.016, seg=3, gloss=0.4)
    k.box(w - 0.01, 0.045, 0.64, 0, -d / 2 - 0.02, 1.235, "#d2d8e0", bev=0.016, seg=3, gloss=0.4)
    for z, l in ((0.62, 0.5), (1.3, 0.32)):
        k.tube([(w / 2 - 0.07, -d / 2 - 0.045, z), (w / 2 - 0.07, -d / 2 - 0.085, z + 0.02), (w / 2 - 0.07, -d / 2 - 0.085, z + l - 0.02),
                (w / 2 - 0.07, -d / 2 - 0.045, z + l)], 0.011, STEEL, 8, 0.7, smooth=2)
    # Magnets, a rota and somebody's drawing.
    y = -d / 2 - 0.0445
    for x, z, sx, sz, c, r in ((-0.17, 1.55, 0.15, 0.2, PAPER, 3), (0.06, 1.62, 0.11, 0.08, "#f0c96a", -5), (-0.05, 1.4, 0.1, 0.1, "#8fc3d6", 4)):
        k.box(sx, 0.003, sz, x, y, z, c, bev=0, ry=r)
    for x, z, c in ((-0.17, 1.735, RED), (0.06, 1.69, "#2a7f70"), (-0.05, 1.49, AMBER), (0.2, 1.7, "#5b8dd6"), (0.14, 1.42, RED)):
        k.cyl(0.014, 0.01, x, y - 0.008, z, c, seg=12, axis="y", bev=0.003)
    for i in range(4):
        k.box(0.1, 0.0015, 0.006, -0.17, y - 0.002, 1.58 + i * 0.03, "#8a8f99", bev=0, ry=3)


def coffee_machine(k):
    k.box(0.3, 0.4, 0.06, 0, 0, 0, "#1f232b", bev=0.012, gloss=0.4)
    k.box(0.3, 0.2, 0.4, 0, 0.1, 0.05, "#2f353f", bev=0.016, gloss=0.45)
    k.box(0.3, 0.38, 0.13, 0, 0.01, 0.34, "#3a414d", bev=0.02, seg=3, gloss=0.5)
    k.box(0.24, 0.2, 0.012, 0, -0.08, 0.058, STEEL, bev=0.003, gloss=0.7)
    for i in range(7):
        k.box(0.006, 0.17, 0.004, -0.09 + i * 0.03, -0.08, 0.07, BLACK, bev=0)
    k.box(0.07, 0.08, 0.07, 0, -0.07, 0.275, STEEL, bev=0.012, gloss=0.7)
    for sx in (-0.014, 0.014):
        k.cyl(0.007, 0.03, sx, -0.08, 0.25, STEEL, seg=10, gloss=0.7)
    k.lathe([(0.075, 0.47), (0.095, 0.58), (0.1, 0.585), (0.1, 0.6), (0, 0.605)], 0, 0.06, 0, "#3b332c", seg=24, gloss=0.6)  # bean hopper
    k.box(0.12, 0.006, 0.05, 0.03, -0.181, 0.385, BLACK, bev=0.002, seg=1, gloss=0.6)
    for i in range(3):
        k.cyl(0.011, 0.008, -0.11 + i * 0.028, -0.187, 0.41, "#c9d1d9", seg=12, axis="y", bev=0.002)
    with k.at(0, -0.08, 0.072):
        mug(k)


def kettle(k):
    k.cyl(0.08, 0.02, 0, 0, 0, BLACK, seg=22, bev=0.005)
    k.lathe([(0.078, 0.02), (0.08, 0.05), (0.062, 0.19), (0.05, 0.2), (0, 0.21)], col="#aeb7c4", seg=24, gloss=0.75)
    k.ball(0.012, 0, 0, 0.215, BLACK, seg=10)
    k.tube([(0.06, 0, 0.18), (0.13, 0, 0.17), (0.12, 0, 0.06), (0.078, 0, 0.05)], 0.011, BLACK, 8, smooth=5)
    k.tube([(-0.06, 0, 0.13), (-0.1, 0, 0.185)], 0.014, "#aeb7c4", 8, 0.7, smooth=1, r_end=0.009)


def microwave(k):
    k.box(0.5, 0.36, 0.29, 0, 0, 0.01, "#2b303a", bev=0.012, gloss=0.35)
    k.box(0.33, 0.012, 0.22, -0.065, -0.182, 0.045, BLACK, bev=0.004, gloss=0.7)
    k.box(0.018, 0.03, 0.2, 0.115, -0.2, 0.055, STEEL, bev=0.006, gloss=0.7)
    k.cyl(0.02, 0.016, 0.185, -0.182, 0.09, STEEL, seg=16, axis="y", bev=0.003, rz=180)


def drawer_front(k, w, h, x, y, z, col, handle=True):
    k.box(w, 0.022, h, x, y, z, col, bev=0.006, gloss=0.2)
    k.box(w - 0.09, 0.006, h - 0.09, x, y - 0.011, z + 0.045, col, bev=0.003, gloss=0.2)
    if handle:
        k.tube([(x - 0.055, y - 0.01, z + h - 0.075), (x - 0.055, y - 0.035, z + h - 0.075), (x + 0.055, y - 0.035, z + h - 0.075),
                (x + 0.055, y - 0.01, z + h - 0.075)], 0.006, STEEL, 7, 0.7, smooth=1)


def kitchen(k, w=2.9):
    """Units along the back wall from x=0 to w; the wall is at y=0."""
    col, col2, top = "#4f6f76", "#456269", "#c3b9a6"
    k.box(w, 0.52, 0.1, w / 2, -0.28, 0, BLACK, bev=0)
    k.box(w, 0.58, 0.78, w / 2, -0.29, 0.1, col2, bev=0.004)
    n = 5
    u = w / n
    for i in range(n):
        x = u * (i + 0.5)
        if i == 1:
            for j, (z, h) in enumerate(((0.11, 0.27), (0.39, 0.24), (0.64, 0.23))):
                drawer_front(k, u - 0.012, h - 0.012, x, -0.592, z, col)
        else:
            drawer_front(k, u - 0.012, 0.75, x, -0.592, 0.115, col)
    k.box(w + 0.02, 0.63, 0.036, w / 2, -0.305, 0.88, top, bev=0.007, gloss=0.4)
    # Tiled splashback, slightly uneven.
    rng = random.Random(8)
    for r in range(4):
        for c in range(int(w / 0.15)):
            tone = rng.choice(["#8fa3ad", "#97abb4", "#889ca6"])
            k.box(0.146, 0.008, 0.136, 0.075 + c * 0.15, -0.004, 0.92 + r * 0.14, tone, bev=0.003, seg=1, gloss=0.6, dens=0.7, skip="b")
    # Sink and tap.
    sx = u * 3.5
    k.box(0.46, 0.38, 0.006, sx, -0.31, 0.915, STEEL, bev=0.002, seg=1, gloss=0.7)
    k.box(0.4, 0.32, 0.004, sx, -0.31, 0.92, "#5e6774", bev=0.001, seg=1, gloss=0.5)
    k.tube([(sx, -0.09, 0.915), (sx, -0.09, 1.14), (sx, -0.13, 1.21), (sx, -0.23, 1.2), (sx, -0.25, 1.14)], 0.012, STEEL, 10, 0.8, smooth=5)
    k.tube([(sx + 0.05, -0.09, 0.92), (sx + 0.05, -0.09, 0.98), (sx + 0.1, -0.09, 1.0)], 0.008, STEEL, 8, 0.8, smooth=3)
    # Wall cupboards, an open shelf with mugs between them, and the light strip under it all.
    for x0, cnt in ((0.0, 2), (u * 4, 1)):
        k.box(u * cnt, 0.34, 0.62, x0 + u * cnt / 2, -0.17, 1.62, col2, bev=0.005)
        for i in range(cnt):
            with k.at(x0 + u * (i + 0.5), 0, 0):
                k.box(u - 0.012, 0.022, 0.6, 0, -0.35, 1.63, col, bev=0.006, gloss=0.2)
                k.box(u - 0.1, 0.006, 0.51, 0, -0.361, 1.675, col, bev=0.003, gloss=0.2)
                k.tube([(-0.05, -0.36, 1.67), (-0.05, -0.385, 1.67), (0.05, -0.385, 1.67), (0.05, -0.36, 1.67)], 0.006, STEEL, 7, 0.7, smooth=1)
    sh0, sh1 = u * 2, u * 4
    for z in (1.62, 1.93):
        k.box(sh1 - sh0, 0.26, 0.026, (sh0 + sh1) / 2, -0.13, z, WOOD, bev=0.005, gloss=0.2)
    for i, c in enumerate(("#e9edf2", "#d5674f", "#5c8f86", "#e0a43a", "#e9edf2", "#7f8ba3")):
        with k.at(sh0 + 0.12 + i * 0.17, -0.13, 1.646, rz=20 + i * 37):
            mug(k, c, "#cfd4da")
    for i, (c, h, r) in enumerate((("#cdb58a", 0.16, 0.045), ("#6d4a35", 0.2, 0.05), ("#b9c3b0", 0.14, 0.045))):
        x = sh0 + 0.15 + i * 0.14
        k.cyl(r, h, x, -0.13, 1.956, c, seg=18, bev=0.006, gloss=0.4)
        k.cyl(r * 0.9, 0.02, x, -0.13, 1.956 + h, WOOD_DARK, seg=18, bev=0.005)
    for i in range(4):
        k.box(0.03 + 0.012 * (i % 3), 0.17, 0.2 + 0.02 * (i % 2), sh0 + 0.68 + i * 0.045, -0.13, 1.956,
              ("#9c4a3c", "#d8c9a4", "#3f6377", "#6e8f5e")[i], bev=0.004)
    with k.into("glow_lamps"):
        k.box(w - 0.1, 0.03, 0.012, w / 2, -0.2, 1.606, "#dcecff", bev=0)
    with k.at(u * 0.62, -0.3, 0.916):
        coffee_machine(k)
    with k.at(u * 1.75, -0.24, 0.916, rz=30):
        kettle(k)
    with k.at(u * 4.45, -0.22, 0.916):
        microwave(k)
    with k.at(u * 1.25, -0.42, 0.916, rz=-40):
        mug(k, "#d5674f", "#cfd4da")
    # Fruit bowl with one sad lemon's friends.
    with k.at(u * 2.45, -0.34, 0.916):
        k.lathe([(0.05, 0), (0.1, 0.03), (0.13, 0.07), (0.125, 0.07), (0.09, 0.03), (0, 0.012)], col="#d9d2c0", seg=24, gloss=0.4)
        for x, y, z, c in ((0.03, 0.02, 0.055, "#c9503b"), (-0.04, 0.03, 0.055, "#d98a35"), (0.0, -0.045, 0.055, "#8fae4b"), (0.005, 0.01, 0.1, "#d98a35")):
            k.ball(0.036, x, y, z, c, seg=14, gloss=0.3)


def radiator(k, w=1.5):
    n = int(w / 0.06)
    for i in range(n):
        k.box(0.046, 0.07, 0.52, -w / 2 + 0.03 + i * 0.06, -0.075, 0.13, "#7f8797", bev=0.016, seg=2, gloss=0.2, dens=0.7)
    for z in (0.16, 0.6):
        k.cyl(0.014, w + 0.04, -w / 2 - 0.02, -0.075, z, "#7f8797", seg=8, axis="x")
    k.tube([(w / 2 + 0.02, -0.075, 0.16), (w / 2 + 0.07, -0.075, 0.14), (w / 2 + 0.07, -0.075, 0)], 0.012, "#7f8797", 7, smooth=3)
    k.cyl(0.024, 0.05, w / 2 + 0.07, -0.075, 0.12, "#c9d1d9", seg=12, bev=0.005)


def water_cooler(k):
    k.box(0.32, 0.32, 0.95, 0, 0, 0, "#c9d1d9", bev=0.022, seg=3, gloss=0.35)
    k.box(0.26, 0.05, 0.24, 0, -0.145, 0.62, "#8d97a6", bev=0.01)
    k.box(0.2, 0.06, 0.02, 0, -0.17, 0.62, DARK, bev=0.004)
    for x, c in ((-0.05, "#4a86d8"), (0.05, "#d0533f")):
        k.box(0.035, 0.05, 0.03, x, -0.185, 0.78, c, bev=0.006)
    k.cyl(0.07, 0.05, 0, 0, 0.94, "#8d97a6", seg=18)
    k.cyl(0.035, 0.32, 0.2, -0.08, 0.6, "#e9edf2", seg=14)


def cooler_bottle(k):
    k.lathe([(0.03, 0.98), (0.04, 1.0), (0.13, 1.06), (0.137, 1.08), (0.137, 1.18), (0.13, 1.19), (0.137, 1.2), (0.137, 1.32), (0.12, 1.37), (0, 1.385)],
            col="#6fa8dc", seg=26, gloss=0.8)


def filing_cabinet(k, col="#56617a"):
    k.box(0.46, 0.6, 1.32, 0, 0, 0, col, bev=0.01, gloss=0.25)
    for i in range(4):
        z = 0.04 + i * 0.32
        k.box(0.43, 0.02, 0.3, 0, -0.308, z, col, bev=0.007, gloss=0.3)
        k.box(0.13, 0.018, 0.02, 0, -0.325, z + 0.2, STEEL, bev=0.006, gloss=0.7)
        k.box(0.1, 0.004, 0.045, 0, -0.32, z + 0.235, PAPER, bev=0)


def archive_box(k, w=0.4, d=0.32, h=0.27, col="#a98a62", label=True):
    k.box(w, d, h, 0, 0, 0, col, bev=0.006)
    k.box(w + 0.016, d + 0.016, 0.07, 0, 0, h - 0.055, col, bev=0.006)
    if label:
        k.box(0.14, 0.002, 0.08, 0, -d / 2 - 0.001, 0.07, PAPER, bev=0)
        k.box(0.1, 0.002, 0.012, 0, -d / 2 - 0.0025, 0.12, "#5b6371", bev=0)


def parcel(k, w, d, h, col="#b08a5e", tape="#d8c08e"):
    k.box(w, d, h, 0, 0, 0, col, bev=0.006)
    k.box(0.05, d + 0.003, h + 0.003, 0, 0, 0, tape, bev=0.004, gloss=0.4, skip="d")
    k.box(0.11, 0.003, 0.075, w * 0.24, -d / 2 - 0.001, h * 0.45, PAPER, bev=0)
    for i in range(4):
        k.box(0.07 - 0.012 * (i % 2), 0.002, 0.005, w * 0.24, -d / 2 - 0.0035, h * 0.45 + 0.014 + i * 0.014, DARK, bev=0)


def sofa(k, w=2.0, col="#8a4b35"):
    """A two-seater facing +y, so the camera mostly sees its back."""
    for sx in (-1, 1):
        for y in (-0.33, 0.33):
            k.cyl(0.022, 0.12, sx * (w / 2 - 0.12), y, 0, WOOD_DARK, r2=0.03, seg=10)
        k.box(0.2, 0.84, 0.5, sx * (w / 2 - 0.1), 0, 0.11, col, bev=0.06, seg=5, gloss=0.12)
    k.box(w - 0.34, 0.76, 0.24, 0, 0.03, 0.11, col, bev=0.03, seg=3)
    k.box(w - 0.1, 0.22, 0.66, 0, -0.33, 0.12, col, bev=0.07, seg=5, gloss=0.12)
    for sx in (-1, 1):
        k.box(w / 2 - 0.22, 0.6, 0.15, sx * (w / 4 - 0.1), 0.1, 0.33, "#99573f", bev=0.05, seg=4, gloss=0.12)
        k.box(w / 2 - 0.23, 0.17, 0.4, sx * (w / 4 - 0.1), -0.17, 0.44, "#99573f", bev=0.06, seg=4, rx=-10, gloss=0.12)
    k.box(0.4, 0.12, 0.38, 0.48, -0.03, 0.5, "#d9a441", bev=0.055, seg=4, rx=-16, rz=8)
    # A blanket over the back.
    k.box(0.62, 0.27, 0.03, -0.42, -0.33, 0.765, "#5f7f8c", bev=0.013, seg=3)
    k.box(0.62, 0.025, 0.42, -0.42, -0.452, 0.36, "#5f7f8c", bev=0.01, seg=2)
    for i in range(5):
        k.box(0.03, 0.028, 0.42, -0.66 + i * 0.12, -0.453, 0.36, "#d9d2c0", bev=0.008, seg=1)


def low_table(k):
    k.cyl(0.42, 0.034, 0, 0, 0.36, WOOD, seg=44, bev=0.01, gloss=0.35)
    for i in range(3):
        a = math.radians(90 + i * 120)
        k.tube([(math.cos(a) * 0.3, math.sin(a) * 0.3, 0), (math.cos(a) * 0.22, math.sin(a) * 0.22, 0.36)], 0.016, DARK, 8, smooth=1)
    k.box(0.21, 0.28, 0.008, -0.08, 0.06, 0.394, "#c94f3d", bev=0.002, rz=18)
    k.box(0.21, 0.28, 0.008, -0.05, 0.04, 0.402, "#e4ddca", bev=0.002, rz=-8)
    k.box(0.12, 0.06, 0.002, -0.05, 0.11, 0.41, "#3f6377", bev=0, rz=-8)
    with k.at(0.2, -0.1, 0.394, rz=140):
        mug(k, "#5c8f86", "#2a1a10")


def printer(k):
    k.box(0.5, 0.42, 0.2, 0, 0, 0, "#3b4250", bev=0.018, seg=3, gloss=0.3)
    k.box(0.48, 0.4, 0.09, 0, 0.005, 0.2, "#555e70", bev=0.022, seg=3, gloss=0.3)
    k.box(0.32, 0.13, 0.012, 0, -0.24, 0.06, "#2b303a", bev=0.004)
    k.box(0.21, 0.12, 0.004, 0, -0.245, 0.074, PAPER, bev=0)
    k.box(0.36, 0.02, 0.04, 0, -0.205, 0.09, BLACK, bev=0.004)
    k.box(0.12, 0.05, 0.01, 0.14, -0.17, 0.288, BLACK, bev=0.003, rx=20)
    k.box(0.22, 0.02, 0.24, 0, 0.17, 0.25, "#555e70", bev=0.008, rx=-18)
    k.box(0.2, 0.004, 0.24, 0, 0.152, 0.27, PAPER, bev=0, rx=-18)


def coat_rack(k):
    k.cyl(0.19, 0.03, 0, 0, 0, DARK, seg=26, bev=0.01)
    k.cyl(0.018, 1.72, 0, 0, 0.03, WOOD_DARK, seg=12)
    for i in range(6):
        a = math.radians(i * 60)
        c, s = math.cos(a), math.sin(a)
        k.tube([(0, 0, 1.6), (c * 0.1, s * 0.1, 1.6), (c * 0.15, s * 0.15, 1.7)], 0.011, WOOD_DARK, 7, smooth=4)
    # A raincoat and an umbrella: this is Manchester.
    k.prism([(-0.11, 1.62), (0.11, 1.62), (0.21, 1.42), (0.25, 0.86), (0.16, 0.84), (0.13, 0.62), (-0.14, 0.62), (-0.16, 0.86), (-0.25, 0.88), (-0.2, 1.42)],
            0.15, 0.0, -0.2, 0, "#b3872f", bev=0.05)
    k.tube([(0.16, 0.12, 0.05), (0.13, 0.1, 0.8)], 0.03, "#2f3a50", 10, smooth=1, r_end=0.02)
    k.tube([(0.13, 0.1, 0.8), (0.125, 0.1, 0.9), (0.15, 0.1, 0.95), (0.18, 0.1, 0.9)], 0.01, WOOD, 8, smooth=4)


def bin(k, col="#3a4150", h=0.34, r=0.13):
    k.lathe([(0, 0), (r * 0.82, 0), (r, h), (r * 0.94, h), (r * 0.78, 0.02), (0, 0.02)], col=col, seg=22)
    rng = random.Random(2)
    for i in range(5):
        k.ball(0.045, rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), h - 0.06 + i * 0.012, PAPER, seg=7, sc=(1, 0.8, 0.9), rz=i * 50)


def extinguisher(k):
    k.lathe([(0, 0), (0.07, 0), (0.075, 0.02), (0.075, 0.38), (0.05, 0.44), (0.022, 0.46), (0.022, 0.5), (0, 0.5)], col="#c23a2c", seg=22, gloss=0.6)
    k.box(0.04, 0.1, 0.03, 0, -0.01, 0.5, BLACK, bev=0.006)
    k.tube([(0.02, 0, 0.49), (0.09, 0, 0.44), (0.09, 0, 0.18)], 0.011, BLACK, 8, smooth=5)
    k.box(0.1, 0.002, 0.13, 0, -0.077, 0.16, PAPER, bev=0)


def hard_hat(k, col="#e8c547"):
    k.lathe([(0.0, 0.145), (0.05, 0.14), (0.1, 0.105), (0.125, 0.05), (0.13, 0.012), (0.15, 0.0), (0.13, 0.0), (0.12, 0.02), (0.0, 0.09)], col=col, seg=28, gloss=0.5)
    k.box(0.03, 0.24, 0.02, 0, 0, 0.128, col, bev=0.009, gloss=0.5)
    k.ball(0.11, 0, -0.07, 0.008, col, sc=(1, 0.9, 0.08), seg=18, gloss=0.5)


def server_rack(k, seed=1):
    """A 42U rack facing -y; LEDs go to the always-on glow layer (alpha = blink phase)."""
    rng = random.Random(seed)
    w, d, h = 0.6, 0.8, 1.95
    k.box(w, d, h, 0, 0, 0, "#20242d", bev=0.008, dens=0.6)
    k.box(w - 0.08, 0.01, h - 0.12, 0, -d / 2 - 0.001, 0.06, "#0f1217", bev=0, dens=0.6)
    z = 0.09
    while z < h - 0.16:
        u = rng.choice([1, 1, 2, 2, 3]) * 0.052
        k.box(w - 0.1, 0.022, u - 0.006, 0, -d / 2 - 0.008, z, rng.choice(["#2c323d", "#353c49", "#262b35"]), bev=0.003, seg=1, dens=0.5, gloss=0.3)
        with k.into("glow_always"):
            for i in range(rng.randint(2, 7)):
                c = rng.choice(["#4fe0a0", "#4fe0a0", "#58a6ff", "#58a6ff", "#ffb648"])
                k.box(0.011, 0.004, 0.008, -w / 2 + 0.085 + i * 0.024, -d / 2 - 0.021, z + u / 2 - 0.006, c, bev=0, gloss=rng.uniform(0.05, 1.0))
        z += u + 0.004
