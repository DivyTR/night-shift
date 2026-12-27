"""The half of the office behind the old camera, for looking around in first person: the
front wall with the lift, a drinks machine, lockers and a whiteboard, the ceiling, and the
landing behind the warehouse doors. Its own meshes and lightmap, hidden in the wide view."""
import math

import numpy as np

import props as P

FRONT = -2.4  # The front wall's y.
LIFT = (-0.6, 0.62)  # Centre x, half width of the opening.
MACHINE = (3.1, 0.47)
WALL, WALL_LOW, TRIM = "#46547a", "#39456a", "#28304a"
INK = "#27406b"


def wall(k, h):
    """In its own frame: x runs right as you face it, y = 0 is its face, -y comes at you."""
    cx, half = -LIFT[0], LIFT[1]
    for x0, x1, z0 in ((-10.0, cx - half, 0.0), (cx - half, cx + half, 2.25), (cx + half, 10.0, 0.0)):
        for a, b, col in ((z0, 1.0, WALL_LOW), (max(z0, 1.0), h, WALL)):
            if b - a > 0.01:
                k.box(x1 - x0, 0.16, b - a, (x0 + x1) / 2, 0.08, a, col, bev=0, skip="b", dens=0.6)
    for x0, x1 in ((-10.0, cx - half - 0.12), (cx + half + 0.12, 10.0)):
        k.box(x1 - x0, 0.022, 0.13, (x0 + x1) / 2, -0.011, 0, TRIM, bev=0.006, gloss=0.15)
        k.box(x1 - x0, 0.026, 0.045, (x0 + x1) / 2, -0.013, 0.98, TRIM, bev=0.006, gloss=0.15)
    for x in np.arange(-9.5, 10.0, 0.8):
        if not cx - half - 0.2 < x < cx + half + 0.2 and not 2.9 < x < 5.5:
            k.box(0.045, 0.02, h - 1.02, x, -0.01, 1.02, WALL, bev=0.005)
    k.box(20.0, 0.2, 0.2, 0, -0.1, 3.02, "#333c55", bev=0.012, dens=0.35)


def lift(k):
    cx, half = -LIFT[0], LIFT[1]
    for s in (-1, 1):
        k.box(0.12, 0.2, 2.25, cx + s * (half + 0.06), 0.04, 0, P.STEEL, bev=0.008, gloss=0.6)
        k.box(half - 0.004, 0.03, 2.24, cx + s * half / 2, 0.11, 0, "#7f8a9b", bev=0.004, gloss=0.65)
        for z in (0.35, 1.1, 1.85):
            k.box(half - 0.12, 0.004, 0.012, cx + s * half / 2, 0.094, z, "#69748a", bev=0)
    k.box(2 * half + 0.24, 0.2, 0.14, cx, 0.04, 2.25, P.STEEL, bev=0.008, gloss=0.6)
    k.box(2 * half, 0.12, 0.012, cx, 0.05, 0.0, "#5b6577", bev=0.003, gloss=0.6)
    # The floor indicator over it and the call button beside it.
    k.box(0.46, 0.05, 0.2, cx, -0.03, 2.46, "#12151c", bev=0.01, gloss=0.4)
    with k.into("glow_front"):
        k.text("3", 0.14, cx - 0.09, -0.058, 2.56, "#ffb04a", depth=0.002)
        k.prism([(-0.035, 0.03), (0.035, 0.03), (0.0, -0.035)], 0.002, cx + 0.09, -0.058, 2.56, "#6b3d16")
        k.cyl(0.013, 0.006, cx + half + 0.32, -0.026, 1.12, "#ffb04a", axis="y", seg=16)
    k.box(0.11, 0.024, 0.2, cx + half + 0.32, -0.012, 1.02, P.STEEL, bev=0.006, gloss=0.6)
    k.cyl(0.024, 0.008, cx + half + 0.32, -0.03, 1.12, "#3b4354", axis="y", seg=20, gloss=0.5)
    k.text("FLOOR 3", 0.13, cx + half + 0.85, -0.012, 1.92, "#c9d1d9")
    k.text("SECURITY OPERATIONS", 0.062, cx + half + 0.85, -0.012, 1.79, "#8fa0c2")
    # A mat to wipe the rain off.
    k.box(1.5, 0.85, 0.014, cx, -0.62, 0.001, "#232a36", bev=0.004)
    k.box(1.38, 0.73, 0.004, cx, -0.62, 0.0135, "#2f3848", bev=0.001, seg=1)


def machine(k):
    """A drinks machine, lit from inside: the brightest thing at this end of the room."""
    w, d, h = MACHINE[1] * 2, 0.78, 1.86
    x = -MACHINE[0]
    with k.at(x, -d / 2 - 0.04, 0):
        k.box(w, d - 0.3, h, 0, 0.15, 0.03, "#8c3a32", bev=0.012, gloss=0.35)
        for s in (-1, 1):
            k.box(0.05 if s < 0 else 0.24, 0.32, h - 0.65, s * (w / 2 - (0.025 if s < 0 else 0.12)), -0.16, 0.45, "#8c3a32", bev=0.012, gloss=0.35)
        k.box(w, 0.32, 0.42, 0, -0.16, 0.03, "#8c3a32", bev=0.012, gloss=0.35)
        k.box(w, 0.32, 0.23, 0, -0.16, h - 0.2, "#8c3a32", bev=0.012, gloss=0.35)
        gx, gw = -0.095, w - 0.29
        with k.into("glow_front"):
            k.box(gw - 0.01, 0.004, 1.19, gx, -0.002, 0.46, "#5d7f8c", bev=0, dens=0.5)
            k.box(w - 0.08, 0.006, 0.15, 0, -0.321, h - 0.16, "#b9dfe6", bev=0)
            k.box(0.1, 0.004, 0.05, w / 2 - 0.12, -0.322, 1.36, "#3fd08a", bev=0)
        cans = ("#d8503f", "#e2a23a", "#4fae6d", "#3f8fd0", "#c9d1d9", "#a45fc0")
        for r in range(5):
            z = 0.47 + r * 0.24
            k.box(gw, 0.3, 0.014, gx, -0.15, z - 0.014, "#c9d1d9", bev=0, gloss=0.4, dens=0.6)
            for c in range(7):
                if (r * 7 + c * 3) % 11 == 4:
                    continue  # Sold out.
                with k.into("glow_front"):
                    k.cyl(0.03, 0.125, gx - gw / 2 + 0.055 + c * (gw - 0.11) / 6, -0.24, z, cans[(r * 2 + c // 2) % 6], seg=12, dens=0.5)
        k.text("COLD DRINKS", 0.088, 0, -0.327, h - 0.085, "#24505c", depth=0.002)
        k.box(0.13, 0.012, 0.2, w / 2 - 0.12, -0.322, 1.05, "#2b303a", bev=0.004, gloss=0.3)
        for i in range(12):
            k.box(0.022, 0.006, 0.022, w / 2 - 0.152 + (i % 3) * 0.032, -0.332, 1.08 + (i // 3) * 0.04, "#c9d1d9", bev=0.002, seg=1)
        k.box(0.012, 0.01, 0.05, w / 2 - 0.12, -0.324, 0.94, P.BLACK, bev=0)
        k.box(gw - 0.1, 0.01, 0.17, gx, -0.322, 0.16, P.BLACK, bev=0.003, gloss=0.3)
        k.box(0.15, 0.002, 0.1, gx + 0.12, -0.3225, 0.98, P.PAPER, bev=0, ry=-5)
        k.text("NO CHANGE", 0.021, gx + 0.12, -0.325, 1.03, "#c0392b", depth=0.001, ry=-5)


def lockers(k):
    cols = ("#52679a", "#52679a", "#4a5d8b", "#52679a", "#4a5d8b", "#52679a", "#52679a")
    for i, c in enumerate(cols):
        x = -5.1 - i * 0.41
        k.box(0.405, 0.48, 1.82, x, -0.25, 0.08, c, bev=0.006, gloss=0.3)
        k.box(0.37, 0.014, 1.74, x, -0.492, 0.12, c, bev=0.006, gloss=0.35)
        for j in range(5):
            k.box(0.2, 0.004, 0.011, x, -0.5, 1.62 + j * 0.032, "#28304a", bev=0)
        k.box(0.03, 0.022, 0.09, x + 0.14, -0.505, 0.98, P.STEEL, bev=0.005, gloss=0.7)
        k.box(0.085, 0.004, 0.045, x, -0.501, 1.5, P.PAPER, bev=0)
        k.text(str(31 + i), 0.032, x, -0.505, 1.522, "#28304a", depth=0.001)
    k.box(2.87, 0.44, 0.08, -5.1 - 3 * 0.41, -0.24, 0, P.BLACK, bev=0)
    k.box(0.1, 0.003, 0.1, -5.1, -0.502, 1.28, "#f2d060", bev=0, ry=8)
    k.cyl(0.035, 0.002, -5.92, -0.503, 1.3, "#d0533f", axis="y", seg=20)
    with k.at(-5.5, -0.24, 1.9, rz=6):
        P.archive_box(k)
    with k.at(-6.9, -0.25, 1.9):
        P.parcel(k, 0.44, 0.34, 0.26)


def whiteboard(k):
    """What the evening shift left on the board."""
    cx, w, h, z = 4.2, 2.5, 1.2, 1.02
    k.box(w + 0.06, 0.03, h + 0.06, cx, -0.018, z - 0.03, P.STEEL, bev=0.008, gloss=0.5)
    k.box(w, 0.01, h, cx, -0.036, z, "#dfe5ea", bev=0, gloss=0.35, dens=1.2)
    k.box(w * 0.7, 0.07, 0.018, cx, -0.06, z - 0.045, P.STEEL, bev=0.005, gloss=0.5)
    for i, c in enumerate(("#27406b", "#c0392b", "#3f8f5f")):
        k.cyl(0.009, 0.13, cx - 0.5 + i * 0.17, -0.062, z - 0.017, c, axis="x", seg=8)
    k.box(0.15, 0.05, 0.035, cx + 0.45, -0.06, z - 0.027, "#5b6577", bev=0.006)
    y = -0.0425

    def write(s, size, x, zz, col=INK):
        k.text(s, size, cx + x, y, z + zz, col, depth=0.001, align="LEFT", dens=0.4)

    def line(x0, z0, x1, z1, col=INK, t=0.007):
        d = math.hypot(x1 - x0, z1 - z0)
        k.box(d, 0.0012, t, cx + (x0 + x1) / 2, y, z + (z0 + z1) / 2, col, bev=0, ry=-math.degrees(math.atan2(z1 - z0, x1 - x0)), centre=True, dens=0.4)

    write("HANDOVER", 0.1, -1.17, 1.08)
    line(-1.17, 1.015, -0.6, 1.02)
    for i, s in enumerate(("Read the mail first", "VPN from abroad: check travel", "Write down WHY you closed it", "Wake Morgan if it's real")):
        k.box(0.03, 0.0012, 0.03, cx - 1.15, y, z + 0.895 - i * 0.12, "#c0392b", bev=0, dens=0.4)
        write(s, 0.062, -1.09, 0.91 - i * 0.12)
    write("Days since someone", 0.058, -1.17, 0.31)
    write("clicked the link:", 0.058, -1.17, 0.235)
    write("O", 0.17, -0.55, 0.275, "#c0392b")  # The font's zero has a slash.
    # The network, more or less.
    for x, zz, s in ((0.3, 0.98, "INTERNET"), (0.3, 0.62, "VPN"), (0.92, 0.62, "MAIL"), (0.3, 0.24, "WAREHOUSE"), (0.92, 0.24, "OFFICE")):
        bw, bh = 0.2, 0.075
        for a in ((x - bw, zz - bh, x + bw, zz - bh), (x - bw, zz + bh, x + bw, zz + bh), (x - bw, zz - bh, x - bw, zz + bh), (x + bw, zz - bh, x + bw, zz + bh)):
            line(*a)
        k.text(s, 0.052, cx + x, y, z + zz, INK, depth=0.001, dens=0.4)
    for a in ((0.3, 0.9, 0.3, 0.7), (0.5, 0.92, 0.84, 0.7), (0.3, 0.54, 0.3, 0.32), (0.92, 0.54, 0.92, 0.32), (0.5, 0.24, 0.72, 0.24)):
        line(*a, col="#3f8f5f")
    write("????", 0.07, 0.62, 0.42, "#c0392b")


def noticeboard(k):
    cx, w, h, z = 8.0, 1.5, 0.95, 1.2
    k.box(w + 0.08, 0.03, h + 0.08, cx, -0.018, z - 0.04, "#6b4a33", bev=0.008, gloss=0.2)
    k.box(w, 0.01, h, cx, -0.036, z, "#5d7a68", bev=0)
    papers = ((-0.52, 0.5, 0.24, 0.33, P.PAPER, -3), (-0.2, 0.55, 0.24, 0.3, "#cfe0e6", 2), (0.14, 0.42, 0.3, 0.42, P.PAPER, 1),
              (0.52, 0.56, 0.2, 0.28, "#f0c96a", -4), (-0.4, 0.1, 0.3, 0.22, "#f2d9c0", 3), (0.5, 0.14, 0.26, 0.3, P.PAPER, 4), (-0.02, 0.08, 0.17, 0.2, "#9fd3a8", -6))
    for i, (x, zz, pw, ph, c, r) in enumerate(papers):
        k.box(pw, 0.002, ph, cx + x, -0.0425 - i * 0.0004, z + zz, c, bev=0, ry=r, dens=0.8)
        k.cyl(0.011, 0.008, cx + x, -0.052, z + zz + ph - 0.03, ("#c0392b", "#3f6377", "#e0a43a")[i % 3], axis="y", seg=10, gloss=0.4)
        for j in range(int(ph / 0.045) - 2):
            k.box(pw * (0.72 - 0.16 * ((i + j) % 3)), 0.001, 0.008, cx + x, -0.0465, z + zz + 0.03 + j * 0.04, "#7b8290", bev=0, ry=r, dens=0.4)
    # A low shelf of binders under it.
    k.box(1.7, 0.34, 0.03, cx, -0.18, 0.78, P.WOOD, bev=0.006, gloss=0.3)
    for zz in (0.05, 0.41):
        k.box(1.64, 0.32, 0.025, cx, -0.17, zz, "#8a6549", bev=0.004, gloss=0.2)
    for x in (-0.835, -0.28, 0.28, 0.835):
        k.box(0.03, 0.33, 0.78, cx + x, -0.175, 0, "#8a6549", bev=0.004, gloss=0.2)
    cols = ("#3f6377", "#9c4a3c", "#d8c9a4", "#3f6377", "#6e8f5e", "#4d5870")
    for r in range(2):
        for c in range(24):
            if (c * 5 + r * 3) % 9 in (3, 4):
                continue
            x = cx - 0.79 + c * 0.0675
            if min(abs(x - cx - v) for v in (-0.28, 0.28)) < 0.05:
                continue
            k.box(0.056, 0.25, 0.28 + 0.02 * ((c * 7) % 2), x, -0.17, (0.075, 0.435)[r], cols[(c * 3 + r) % 6], bev=0.005, gloss=0.15, dens=0.7)
            k.box(0.034, 0.003, 0.08, x, -0.297, (0.2, 0.56)[r], P.PAPER, bev=0, dens=0.5)
    with k.at(cx + 0.6, -0.18, 0.81):
        P.little_plant(k, 31)
    k.box(0.3, 0.22, 0.05, cx - 0.5, -0.18, 0.81, "#9c4a3c", bev=0.005, rz=7)
    k.box(0.28, 0.2, 0.04, cx - 0.49, -0.18, 0.86, "#3f6377", bev=0.005, rz=-5)


def side_walls(k):
    # The firm's name on the right-hand wall.
    k.text("HALDEN & ROWE", 0.5, 9.985, 0.35, 2.3, "#c9d1d9", rz=-90, depth=0.05, dens=0.5)
    k.text("LOGISTICS  /  MANCHESTER", 0.135, 9.992, 0.35, 1.88, "#aebbd4", rz=-90, depth=0.02, dens=1.5)
    # Left of the warehouse doors: how to lift a box, and how not to open a mail.
    for y, col, a, b, c in ((-0.95, "#c9a227", "BEND YOUR", "KNEES", "#1b1f27"), (0.2, "#2f6f73", "THINK", "THEN CLICK", "#eaf6f2")):
        k.box(0.014, 0.66, 0.92, -9.992, y, 1.3, "#10141b", bev=0.004, gloss=0.3)
        k.box(0.004, 0.62, 0.88, -9.984, y, 1.32, col, bev=0)
        k.text(a, 0.085, -9.979, y, 2.09, c, rz=90, depth=0.002, dens=2.0)
        k.text(b, 0.085, -9.979, y, 1.99, c, rz=90, depth=0.002, dens=2.0)
    for z0, s in ((1.42, 0.3), (1.72, 0.2)):  # parcels, stacked properly
        k.box(0.004, s, s * 0.9, -9.981, -0.95, z0, "#1b1f27", bev=0)
    k.prism([(-0.13, 0.17), (-0.13, -0.15), (-0.05, -0.08), (0.02, -0.21), (0.07, -0.18), (0.0, -0.05), (0.11, -0.05)], 0.004, -9.983, 0.2, 1.68, "#eaf6f2", axis="x")


def ceiling(k, h):
    with k.into("ceiling", 0.3):
        k.poly([(-10, FRONT, h), (-10, 6.4, h), (10, 6.4, h), (10, FRONT, h)], "#3a4460")
        k.poly([(5.2, 6.4, 2.9), (5.2, 8.9, 2.9), (7.5, 8.9, 2.9), (7.5, 6.4, 2.9)], "#39435e")
        for x in np.arange(-8.75, 10, 2.5):
            k.box(0.2, 8.8, 0.16, x, 2.0, h - 0.16, "#333c55", bev=0.01, skip="u")
        for y, c, r in ((-1.35, "#8d97a6", 0.035), (-1.5, "#b45a3c", 0.02), (1.7, "#8d97a6", 0.02)):
            k.cyl(r, 20.0, -10.0, y, h - 0.21, c, axis="x", seg=10, gloss=0.4, caps=False)
        for x in (-6.2, -1.2, 3.8, 8.6):
            k.cyl(0.05, 0.03, x, 0.6, h - 0.03, "#dfe3e8", seg=18, bev=0.006)
        for x in (-5.0, 5.0):  # strip lights the night shift never switches on
            k.box(1.5, 0.2, 0.07, x, 0.1, h - 0.3, "#8d97a6", bev=0.01, gloss=0.3)
            k.box(1.44, 0.14, 0.012, x, 0.1, h - 0.31, "#aab3c0", bev=0.004, gloss=0.4)
            for s in (-0.6, 0.6):
                k.cyl(0.006, 0.23, x + s, 0.1, h - 0.23, P.DARK, seg=6)


def lobby_light(k):
    """A small lamp over the lift, left on for whoever comes in at half past two."""
    k.cyl(0.13, 0.05, LIFT[0], -1.35, 3.0, "#2b303a", seg=28, bev=0.01, gloss=0.4)
    k.cyl(0.008, 0.5, LIFT[0], -1.35, 3.05, P.BLACK, seg=6)
    with k.into("glow_front_lamps"):
        k.cyl(0.1, 0.012, LIFT[0], -1.35, 2.99, "#ffe2b0", seg=28)


def landing(k):
    """Behind the warehouse doors: a landing at the top of the stairs, as Dev sees it."""
    x0, x1, y0, y1, h = -13.0, -10.16, 0.8, 3.5, 2.75
    grey, low = "#5a6472", "#c9a227"
    k.box(x1 - x0, y1 - y0, 0.02, (x0 + x1) / 2, (y0 + y1) / 2, -0.02, "#4a5260", bev=0, dens=0.5)
    k.box(0.1, y1 - y0, h, x0 - 0.05, (y0 + y1) / 2, 0, grey, bev=0, dens=0.5)
    for y, s in ((y0, -1), (y1, 1)):
        k.box(x1 - x0, 0.1, h, (x0 + x1) / 2, y + s * 0.05, 0, grey, bev=0, dens=0.5)
        k.box(x1 - x0, 0.012, 0.1, (x0 + x1) / 2, y - s * 0.006, 1.05, low, bev=0)
    k.box(x1 - x0, y1 - y0, 0.05, (x0 + x1) / 2, (y0 + y1) / 2, h, "#3a4252", bev=0, dens=0.4)
    k.box(0.012, y1 - y0, 0.1, x0 + 0.006, (y0 + y1) / 2, 1.05, low, bev=0)
    k.text("STAIRS", 0.2, x0 + 0.008, 2.15, 1.72, "#e8e3d4", rz=90)
    k.text("GOODS IN  /  DOCKS 1-3", 0.095, x0 + 0.008, 2.15, 1.5, "#e8e3d4", rz=90)
    with k.into("glow_front_lamps"):
        k.box(0.5, 0.1, 0.04, -11.6, 2.15, h - 0.06, "#ffe2b0", bev=0.004)


def corner(k):
    with k.at(9.35, -1.85, 0, rz=-8):
        P.parcel(k, 0.5, 0.45, 0.4, "#c09a6a")
        with k.at(-0.02, 0.0, 0.4, rz=12):
            P.archive_box(k)
    with k.at(4.22, FRONT + 0.36, 0):
        P.big_plant(k, 12)
    with k.at(1.95, FRONT + 0.2, 0):
        P.bin(k, "#3f6b4f", 0.62, 0.17)


def build(k, h):
    with k.into("front"):
        with k.at(0, FRONT, 0, rz=180):
            wall(k, h)
            lift(k)
            machine(k)
            lockers(k)
            whiteboard(k)
            noticeboard(k)
        side_walls(k)
        lobby_light(k)
        landing(k)
        corner(k)
    ceiling(k, h)
