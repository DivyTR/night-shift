"""The people of the night shift: you, Dev Chauhan and Morgan Reyes, as rigged models.

    python people.py                 -> assets/3d/people.glb
    python people.py preview out.png    a Cycles line-up

Each person is one skinned mesh in an A-pose, facing -y (towards the camera), feet at the
origin. Clothes and limbs are lofts whose rings carry bone weights; faces are simple on
purpose. The game poses the bones in code (scripts/room3d/person.gd); the `eyes`, `mouth`
and `brows` bones are scaled for blinks and talking.
"""
import math
import random
import sys
from pathlib import Path

import bpy
import bmesh  # Only importable once bpy is.
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).parent))
from kit import Kit, activate, reset, srgb, weighted_normals  # noqa: E402
from lightbake import export  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "assets" / "3d" / "people.glb"
ARM_OUT = 32  # Degrees the arms stand away from the body in the rest pose.

# name: (parent, head, tail) for a 1.72 m person; heights scale with the person.
SH, HIP = 0.158, 0.082
UP, FORE = 0.265, 0.235


def joints():
    s, c = math.sin(math.radians(ARM_OUT)), math.cos(math.radians(ARM_OUT))
    j = {
        "hips": (None, (0, 0, 0.88), (0, 0, 0.98)),
        "spine": ("hips", (0, 0, 0.98), (0, 0, 1.14)),
        "chest": ("spine", (0, 0, 1.14), (0, 0, 1.36)),
        "neck": ("chest", (0, 0.008, 1.36), (0, 0, 1.43)),
        "head": ("neck", (0, 0, 1.43), (0, 0, 1.72)),
        "eyes": ("head", (0, -0.1, 1.575), (0, -0.1, 1.6)),
        "mouth": ("head", (0, -0.105, 1.503), (0, -0.105, 1.52)),
        "brows": ("head", (0, -0.1, 1.615), (0, -0.1, 1.635)),
    }
    for side, m in (("L", 1), ("R", -1)):  # Their left is +x when they face the camera.
        sh = Vector((m * SH, 0.005, 1.325))
        el = sh + Vector((m * s, 0, -c)) * UP
        wr = el + Vector((m * s, 0, -c)) * FORE
        j["arm." + side] = ("chest", sh[:], el[:])
        j["fore." + side] = ("arm." + side, el[:], wr[:])
        j["hand." + side] = ("fore." + side, wr[:], (wr + Vector((m * s, 0, -c)) * 0.09)[:])
        j["thigh." + side] = ("hips", (m * HIP, 0, 0.87), (m * (HIP + 0.004), -0.004, 0.47))
        j["shin." + side] = ("thigh." + side, (m * (HIP + 0.004), -0.004, 0.47), (m * (HIP + 0.006), 0.012, 0.085))
        j["foot." + side] = ("shin." + side, (m * (HIP + 0.006), 0.012, 0.085), (m * (HIP + 0.012), -0.12, 0.03))
    return j


class Person(Kit):
    """A kit whose vertices also carry bone weights."""

    def __init__(self):
        super().__init__()
        self.w = []
        self.bone = {"head": 1.0}
        self.layer = "body"

    def on(self, *bones):
        self.bone = {b: 1.0 / len(bones) for b in bones}
        return self

    def put(self, bm, m, col, gloss=0.0, dens=None):
        self.w.extend([self.bone] * len(bm.verts))
        super().put(bm, m, col, gloss, dens)

    def surface(self):
        """What has been modelled so far, to lay things on."""
        d = self.layers[self.layer]
        return BVHTree.FromPolygons([Vector(v) for v in d["v"]], d["f"])

    def hug(self, pts, r, col, lift=0.3, seg=6, gloss=0.0, r_end=None):
        """A cord lying on the front of the body along (x, z) points."""
        tree = self.surface()
        out = []
        for i in range(len(pts) - 1):
            for t in range(4):
                out.append(tuple(a + (b - a) * t / 4 for a, b in zip(pts[i], pts[i + 1])))
        out.append(pts[-1])
        path = []
        for x, z in out:
            hit = tree.ray_cast(Vector((x, -1, z)), Vector((0, 1, 0)))
            if hit[0]:
                path.append((hit[0] + hit[1] * r * lift)[:])
        self.tube(path, r, col, seg, gloss, smooth=0, r_end=r_end)

    def loft(self, rings, col, seg=20, power=2.0, gloss=0.0, side=(1, 0, 0), caps=(True, True)):
        """Skin over rings: (centre, (half width, half depth), {bone: weight}[, colour]).
        The width runs along `side`, squared off when power > 2. A ring's colour paints the
        band that starts there."""
        d = self.layers.setdefault(self.layer, {"v": [], "f": [], "c": [], "d": [], "smooth": []})
        base = len(d["v"])
        cs = [Vector(r[0]) for r in rings]
        cur = col
        for i, r in enumerate(rings):
            t = (cs[min(i + 1, len(cs) - 1)] - cs[max(i - 1, 0)]).normalized()
            u = Vector(side)
            u = (u - t * u.dot(t)).normalized()
            v = t.cross(u)
            p = r[4] if len(r) > 4 else power
            for k in range(seg):
                a = 2 * math.pi * k / seg
                c, s = math.cos(a), math.sin(a)
                x = math.copysign(abs(c) ** (2 / p), c) * r[1][0]
                y = math.copysign(abs(s) ** (2 / p), s) * r[1][1]
                d["v"].append((self.stack[-1] @ (cs[i] + u * x + v * y))[:])
                self.w.append(r[2])
            if i:
                rgb = srgb(cur) if isinstance(cur, str) else cur
                for k in range(seg):
                    q = (k + 1) % seg
                    a0, b0 = base + (i - 1) * seg, base + i * seg
                    d["f"].append([a0 + k, a0 + q, b0 + q, b0 + k])
                    d["c"].append((*rgb, gloss))
                    d["d"].append(1.0)
                    d["smooth"].append(True)
            if len(r) > 3 and r[3]:
                cur = r[3]
        for end, on in ((0, caps[0]), (len(rings) - 1, caps[1])):
            if on:
                rgb = srgb(rings[0][3] or col) if end == 0 and len(rings[0]) > 3 else (srgb(cur) if isinstance(cur, str) else cur)
                ring = [base + end * seg + k for k in range(seg)]
                d["f"].append(ring[::-1] if end == 0 else ring)
                d["c"].append((*rgb, gloss))
                d["d"].append(1.0)
                d["smooth"].append(True)


# --- Heads ----------------------------------------------------------------------------------

HEAD_C = Vector((0, 0.0, 1.575))
HEAD_R = Vector((0.113, 0.122, 0.142))


def head_shape(n, grow=0.0):
    """A point on the head for a unit direction: an egg with a jaw, a flat face and a
    fuller back."""
    p = Vector((n.x * (HEAD_R.x + grow), n.y * (HEAD_R.y + grow), n.z * (HEAD_R.z + grow)))
    if n.z < 0:
        k = -n.z
        p.x *= 1 - 0.2 * k ** 1.6
        p.y = p.y * (1 - 0.1 * k) - 0.012 * k
    if n.y < 0:
        p.y *= 1 - 0.1 * (-n.y) ** 2
    else:
        p.y *= 1.05
    return HEAD_C + p


def head_patch(k, keep, grow, col, thick=0.0, seg=48, gloss=0.0):
    """A shell over part of the head (hair, a beard): keep(direction) in 0..1 fades its
    thickness to nothing at the edges."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=seg // 2, radius=1.0)
    dead = []
    for v in bm.verts:
        n = v.co.normalized()
        a = keep(n)
        # Below zero it sinks into the head, so the edge follows the outline, not the mesh.
        v.co = head_shape(n, grow * max(-1.0, min(1.0, a)))
        if a <= -0.02:
            dead.append(v)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(v in set(dead) for v in f.verts)], context="FACES")
    for f in bm.faces:
        f.smooth = True
    k.put(bm, Matrix.Identity(4), col, gloss)


def nape(az):
    """How far a hairline has come down behind the ear: 0 at the ear, 1 across the neck."""
    t = max(0.0, min(1.0, (az - 100) / 38))
    return t * t * (3 - 2 * t)


def on_head(az, el, grow=0.0):
    """Azimuth 0 is the face, 90 their left; elevation 90 the crown."""
    a, e = math.radians(az), math.radians(el)
    return head_shape(Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e))), grow)


def lock(k, pts, r, col, grow=0.01, flat=0.55, gloss=0.18):
    """A lock of hair along points given as (azimuth, elevation[, extra grow])."""
    ps = [on_head(p[0], p[1], grow + (p[2] if len(p) > 2 else 0)) for p in pts]
    path = []
    ext = [ps[0] * 2 - ps[1]] + ps + [ps[-1] * 2 - ps[-2]]
    for i in range(1, len(ext) - 2):
        a, b, c, d = ext[i - 1:i + 3]
        for s in range(5):
            t = s / 5
            path.append(0.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    path.append(ps[-1])
    n = len(path) - 1
    rings = []
    for i, p in enumerate(path):
        t = i / n
        w = r * (0.35 + 0.65 * math.sin(math.pi * min(1, 0.18 + t * 0.62))) * (1 - max(0, t - 0.72) / 0.28 * 0.93)
        rings.append((p[:], (w, w * flat), {"head": 1.0}))
    # The width runs along the head's surface, across the lock.
    mid = path[n // 2]
    t = (path[-1] - path[0]).normalized()
    out = (mid - HEAD_C).normalized()
    k.loft(rings, col, seg=10, side=t.cross(out)[:], gloss=gloss)


def face(k, skin, dark, brow, eye="#1a1512", lips=None, brow_w=0.036, brow_tilt=6, nose=1.0):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=36, v_segments=22, radius=1.0)
    for v in bm.verts:
        v.co = head_shape(v.co.normalized())
    for f in bm.faces:
        f.smooth = True
    k.on("head").put(bm, Matrix.Identity(4), skin, 0.08)
    for m in (-1, 1):
        k.ball(0.03, m * 0.112, 0.012, 1.565, skin, sc=(0.42, 0.8, 1.15), seg=16, rz=m * 18)
        k.ball(0.017, m * 0.121, 0.006, 1.567, dark, sc=(0.4, 0.8, 1.15), seg=12, rz=m * 18)
    # Nose: a soft wedge with a rounded tip.
    k.loft([((0, -0.104, 1.594), (0.0085, 0.006), {"head": 1.0}), ((0, -0.114, 1.572), (0.0115 * nose, 0.009), {"head": 1.0}),
            ((0, -0.124, 1.549), (0.0165 * nose, 0.013), {"head": 1.0}), ((0, -0.118, 1.536), (0.0145 * nose, 0.01), {"head": 1.0}),
            ((0, -0.107, 1.531), (0.007, 0.004), {"head": 1.0})], skin, seg=14, gloss=0.1)
    k.on("eyes")
    for m in (-1, 1):
        c = on_head(m * 23, 0.5, -0.0045)
        k.ball(0.0175, c.x, c.y, 1.577, eye, sc=(0.78, 0.5, 1.12), seg=16, gloss=0.75, rz=m * 20)
        k.ball(0.0048, c.x + 0.0045, c.y - 0.0092, 1.5845, "#ffffff", sc=(1, 0.5, 1), seg=8, gloss=0.3)
    k.on("brows")
    for m in (-1, 1):
        a, b, c = on_head(m * (23 - brow_w * 260), 17, 0.001), on_head(m * 23, 19.5, 0.0025), on_head(m * (23 + brow_w * 270), 16 - brow_tilt * 0.4, 0.001)
        k.tube([a, b, c], 0.0058, brow, 8, smooth=5, r_end=0.0032)
    k.on("mouth")
    pts = [on_head(az, -30.5 + 2.4 * (az / 13) ** 2, 0.0005) for az in (-13, -7, 0, 7, 13)]
    k.tube(pts, 0.0036, lips or dark, 7, smooth=4)
    k.on("head")


# --- Bodies ---------------------------------------------------------------------------------

def mix(a, b, t):
    """Weights sliding from bone a to bone b."""
    t = max(0.0, min(1.0, t))
    t = t * t * (3 - 2 * t)
    if t <= 0.001:
        return {a: 1.0}
    if t >= 0.999:
        return {b: 1.0}
    return {a: 1 - t, b: t}


def neck(k, skin):
    k.loft([((0, 0.012, 1.33), (0.056, 0.054), {"chest": 1.0}), ((0, 0.012, 1.38), (0.05, 0.05), mix("chest", "neck", 0.5)),
            ((0, 0.006, 1.42), (0.048, 0.05), {"neck": 1.0}), ((0, 0.002, 1.48), (0.052, 0.056), {"head": 1.0})], skin, seg=18)


def hand(k, side, skin, J):
    m = 1 if side == "L" else -1
    w = Vector(J["hand." + side][1])
    d = (Vector(J["hand." + side][2]) - w).normalized()
    front = Vector((0, -1, 0))  # The thumb side.
    out = d.cross(front) * -m  # The back of the hand, away from the body.
    b = {"hand." + side: 1.0}
    k.loft([((w - d * 0.02)[:], (0.021, 0.018), mix("fore." + side, "hand." + side, 0.5)), ((w + d * 0.012)[:], (0.025, 0.017), b),
            ((w + d * 0.045)[:], (0.034, 0.0165), b), ((w + d * 0.074)[:], (0.034, 0.014), b), ((w + d * 0.086)[:], (0.029, 0.01), b)],
           skin, seg=14, side=front[:], gloss=0.08)
    k.on("hand." + side)
    for i, (off, ln) in enumerate(((0.0245, 0.052), (0.0085, 0.06), (-0.0075, 0.056), (-0.0225, 0.045))):
        a = w + d * 0.076 + front * off
        c = a + d * ln * 0.55 - out * 0.004
        e = a + d * ln - out * (0.013 + 0.002 * i)
        k.tube([a[:], c[:], e[:]], 0.0092, skin, 8, 0.08, smooth=3, r_end=0.0074)
        k.ball(0.0076, *e, skin, seg=8, gloss=0.08)
    a = w + d * 0.018 + front * 0.022
    k.tube([a[:], (a + front * 0.02 + d * 0.024)[:], (a + front * 0.026 + d * 0.052 - out * 0.004)[:]], 0.0115, skin, 9, 0.08, smooth=4, r_end=0.0082)
    k.ball(0.0084, *(a + front * 0.026 + d * 0.052 - out * 0.004), skin, seg=8, gloss=0.08)


def arm(k, side, J, col, cuff, r=(0.064, 0.058, 0.05, 0.043), long=True, band=None, skin=None):
    """A sleeve from inside the shoulder to the wrist, creased a little at the elbow."""
    m = 1 if side == "L" else -1
    A, F = "arm." + side, "fore." + side
    sh, el, wr = (Vector(J[A][1]), Vector(J[F][1]), Vector(J["hand." + side][1]))
    d = (el - sh).normalized()
    rings = [((m * 0.06, 0.004, 1.272), (r[0] * 0.72, r[0] * 0.86), {"chest": 1.0}),
             ((m * 0.105, 0.005, 1.296), (r[0] * 0.95, r[0] * 1.02), mix("chest", A, 0.2)),
             ((m * 0.142, 0.005, 1.306), (r[0] * 1.08, r[0] * 1.1), mix("chest", A, 0.42)),
             ((sh + d * 0.022)[:], (r[0] * 1.09, r[0] * 1.1), mix("chest", A, 0.66)),
             ((sh + d * 0.055)[:], (r[0] * 1.05, r[0] * 1.05), mix("chest", A, 0.86)),
             ((sh + d * 0.095)[:], (r[0], r[0]), {A: 1.0})]
    for t in (0.5, 0.72):
        rings.append(((sh + d * UP * t)[:], (r[0] + (r[1] - r[0]) * t,) * 2, {A: 1.0}, band if band and t == 0.5 else (col if band else None)))
    for off, w, fat in ((-0.045, 0.12, 1.0), (-0.02, 0.32, 1.06), (0.0, 0.5, 1.02), (0.02, 0.68, 1.07), (0.045, 0.88, 1.0)):
        rings.append(((el + d * off)[:], (r[1] * fat, r[1] * fat), mix(A, F, w)))
    if long:
        for t, fat in ((0.4, 1.0), (0.62, 1.04), (0.78, 0.98)):
            rings.append(((el + d * FORE * t)[:], ((r[1] + (r[3] - r[1]) * t) * fat,) * 2, {F: 1.0}))
        rings.append(((el + d * FORE * 0.86)[:], (r[3] * 1.05, r[3] * 1.05), {F: 1.0}, cuff))
        rings.append(((el + d * FORE * 0.87)[:], (r[3] * 0.92, r[3] * 0.92), {F: 1.0}))
        rings.append(((el + d * FORE * 1.03)[:], (r[3] * 0.86, r[3] * 0.84), mix(F, "hand." + side, 0.25)))
        rings.append(((el + d * FORE * 1.035)[:], (r[3] * 0.6, r[3] * 0.58), mix(F, "hand." + side, 0.3)))
    k.loft(rings, col, seg=18, side=(0, -1, 0), power=2.15)


def leg(k, side, J, col, shoe, sole, boots=False):
    m = 1 if side == "L" else -1
    T, S, F = "thigh." + side, "shin." + side, "foot." + side
    x = m * HIP
    rings = [((x * 0.75, 0.0, 0.92), (0.074, 0.088), {"hips": 1.0}), ((x * 0.9, 0, 0.85), (0.084, 0.097), mix("hips", T, 0.45)),
             ((x, 0, 0.79), (0.083, 0.094), mix("hips", T, 0.85)), ((x, -0.002, 0.68), (0.075, 0.084), {T: 1.0})]
    for z, w, f in ((0.545, 0.1, 1.0), (0.505, 0.3, 1.04), (0.47, 0.5, 1.02), (0.435, 0.7, 1.05), (0.39, 0.9, 1.0)):
        rings.append(((m * (HIP + 0.004), -0.004, z), (0.063 * f, 0.069 * f), mix(T, S, w)))
    rings += [((m * (HIP + 0.005), 0.004, 0.27), (0.06, 0.065), {S: 1.0}), ((m * (HIP + 0.006), 0.006, 0.15), (0.06, 0.066), {S: 1.0}),
              ((m * (HIP + 0.006), 0.006, 0.085), (0.064, 0.072), {S: 1.0}), ((m * (HIP + 0.006), 0.006, 0.08), (0.045, 0.05), {S: 1.0})]
    k.loft(rings, col, seg=20, power=2.2)
    k.on(F)
    fx = m * (HIP + 0.012)
    with k.at(fx, 0, 0, rz=m * 7):
        k.prism([(-0.043, 0.055), (0.043, 0.055), (0.05, 0.0), (0.049, -0.09), (0.034, -0.155), (0.0, -0.172), (-0.034, -0.155), (-0.049, -0.09), (-0.05, 0.0)],
                0.024, 0, 0, 0.0, sole, bev=0.007, axis="z")
        f = {F: 1.0}
        k.loft([((0, 0.055, 0.055), (0.03, 0.03), f), ((0, 0.04, 0.056), (0.043, 0.042), f), ((0, 0.0, 0.06), (0.047, 0.05), f),
                ((0, -0.05, 0.051), (0.046, 0.037), f), ((0, -0.1, 0.043), (0.046, 0.028), f), ((0, -0.14, 0.038), (0.037, 0.021), f),
                ((0, -0.163, 0.034), (0.018, 0.012), f)], shoe, seg=18, power=2.3, gloss=0.22)
        if boots:
            k.cyl(0.052, 0.09, 0, 0.012, 0.06, shoe, seg=18, bev=0.01)
        for i in range(3):
            k.box(0.05 - i * 0.003, 0.007, 0.006, 0, -0.045 - i * 0.022, 0.0835 - i * 0.0085, "#d8dde6" if not boots else "#7c5a3e", bev=0.002, seg=1, rx=20)


def torso(k, rings, col, power=2.5, gloss=0.0):
    k.loft(rings, col, seg=32, power=power, gloss=gloss)


def lanyard(k, strap, z_badge=1.1, y=-0.142, card="#f3f1ea"):
    k.on("chest")
    for m in (-1, 1):
        k.hug([(m * 0.064, 1.378), (m * 0.055, 1.34), (m * 0.04, 1.28), (m * 0.02, 1.21), (0.0, z_badge + 0.045)], 0.0055, strap)
    k.box(0.016, 0.006, 0.02, 0, y - 0.001, z_badge + 0.032, "#8d97a6", bev=0.002, seg=1, gloss=0.6)
    k.box(0.054, 0.004, 0.076, 0, y - 0.002, z_badge - 0.042, card, bev=0.003, seg=1, gloss=0.3)
    k.box(0.024, 0.002, 0.028, -0.009, y - 0.005, z_badge - 0.012, "#7a93b8", bev=0, seg=1)
    k.box(0.036, 0.002, 0.005, 0, y - 0.005, z_badge - 0.024, "#5b6371", bev=0, seg=1)
    k.box(0.028, 0.002, 0.004, -0.004, y - 0.005, z_badge - 0.033, "#9aa3b2", bev=0, seg=1)


def player(k, J):
    skin, dark, hair = "#c98f68", "#a86f4e", "#3a271c"
    jacket, rib = "#2a8290", "#1c5f6b"
    for s in "LR":
        leg(k, s, J, "#2e3750", "#e6e2d6", "#c9c3b2")
    torso(k, [((0, 0, 0.80), (0.118, 0.092), {"hips": 1.0}), ((0, 0.0, 0.83), (0.148, 0.108), {"hips": 1.0}), ((0, 0, 0.9), (0.15, 0.108), {"hips": 1.0}),
              ((0, 0, 0.93), (0.13, 0.095), {"hips": 1.0})], "#2e3750")
    # A zipped bomber jacket with ribbed hem, cuffs and collar.
    torso(k, [((0, 0, 0.868), (0.13, 0.095), {"hips": 1.0}, rib), ((0, 0, 0.872), (0.158, 0.12), {"hips": 1.0}), ((0, 0, 0.925), (0.16, 0.123), mix("hips", "spine", 0.2)),
              ((0, 0, 0.932), (0.152, 0.116), mix("hips", "spine", 0.25), jacket), ((0, 0, 0.945), (0.176, 0.137), mix("hips", "spine", 0.35)),
              ((0, 0, 1.0), (0.176, 0.136), {"spine": 1.0}), ((0, 0, 1.08), (0.17, 0.132), mix("spine", "chest", 0.3)),
              ((0, 0, 1.18), (0.175, 0.134), {"chest": 1.0}), ((0, 0.002, 1.27), (0.178, 0.128), {"chest": 1.0}), ((0, 0.004, 1.325), (0.163, 0.112), {"chest": 1.0}),
              ((0, 0.006, 1.362), (0.12, 0.092), {"chest": 1.0}), ((0, 0.008, 1.385), (0.083, 0.075), {"chest": 1.0}, rib), ((0, 0.008, 1.392), (0.077, 0.074), {"chest": 1.0}),
              ((0, 0.008, 1.418), (0.074, 0.072), {"chest": 1.0}), ((0, 0.008, 1.424), (0.066, 0.064), {"chest": 1.0}), ((0, 0.008, 1.395), (0.058, 0.056), {"chest": 1.0})], jacket)
    k.on("chest")
    k.hug([(0, 1.42), (0, 1.38), (0, 1.3), (0, 1.2), (0, 1.1)], 0.0045, "#d9dde3", gloss=0.6)
    k.on("spine").hug([(0, 1.1), (0, 1.02), (0, 0.94)], 0.0045, "#d9dde3", gloss=0.6)
    for m in (-1, 1):
        k.hug([(m * 0.072, 1.045), (m * 0.118, 0.968)], 0.0045, rib)
    for s in "LR":
        arm(k, s, J, jacket, rib)
        hand(k, s, skin, J)
    neck(k, skin)
    lanyard(k, "#e0a43a", 1.12)
    face(k, skin, dark, hair)
    # Short, thick hair, pushed to one side.
    def cover(n):
        az = math.degrees(math.atan2(abs(n.x), -n.y))
        el = math.degrees(math.asin(max(-1, min(1, n.z))))
        line = 36 if az < 48 else (36 - (az - 48) * 0.95 if az < 82 else 4 - nape(az) * 40)
        return (el - line) / 9.0
    head_patch(k, cover, 0.017, hair, gloss=0.16)
    rng = random.Random(4)
    for az0, el0, az1, el1, r in ((38, 62, -10, 40, 0.036), (30, 74, -34, 42, 0.038), (52, 52, 16, 37, 0.031), (10, 80, -56, 44, 0.037),
                                  (58, 66, 44, 36, 0.028), (-30, 78, -74, 34, 0.034), (100, 72, 78, 24, 0.033), (-80, 74, -98, 20, 0.033)):
        k_mid = ((az0 + az1) / 2, max(el0, el1) * 0.5 + min(el0, el1) * 0.5 + 9, 0.014)
        lock(k, [(az0, el0, 0.0), k_mid, (az1, el1, 0.007)], r, ("#432d20", "#3a271c", "#4b3425")[rng.randrange(3)], grow=0.014)
    for az, r in ((130, 0.036), (165, 0.038), (-160, 0.038), (-128, 0.036)):
        lock(k, [(az, 66, 0.002), (az + 4, 30, 0.008), (az + 2, -8, 0.002)], r, "#3a271c", grow=0.012)


def dev(k, J):
    skin, dark, hair = "#8f5d3f", "#6d4430", "#17120f"
    shirt, vest, silver = "#39414f", "#e9c832", "#dfe6ee"
    trousers = "#2c3444"
    for s in "LR":
        leg(k, s, J, trousers, "#5a3d28", "#1b1f27", boots=True)
        m = 1 if s == "L" else -1
        k.on("thigh." + s).box(0.022, 0.1, 0.13, m * (HIP + 0.072), 0.0, 0.58, "#343d50", bev=0.008)
    torso(k, [((0, 0, 0.79), (0.12, 0.094), {"hips": 1.0}), ((0, 0.0, 0.83), (0.156, 0.115), {"hips": 1.0}), ((0, 0, 0.92), (0.158, 0.117), {"hips": 1.0}),
              ((0, 0, 0.95), (0.14, 0.1), {"hips": 1.0})], trousers)
    torso(k, [((0, 0, 0.9), (0.15, 0.112), {"hips": 1.0}), ((0, 0, 1.0), (0.168, 0.13), {"spine": 1.0}), ((0, 0, 1.1), (0.17, 0.132), mix("spine", "chest", 0.4)),
              ((0, 0, 1.24), (0.18, 0.132), {"chest": 1.0}), ((0, 0.004, 1.325), (0.168, 0.114), {"chest": 1.0}), ((0, 0.006, 1.365), (0.122, 0.092), {"chest": 1.0}),
              ((0, 0.008, 1.392), (0.074, 0.072), {"chest": 1.0}, "#2b313d"), ((0, 0.008, 1.412), (0.069, 0.068), {"chest": 1.0}), ((0, 0.008, 1.38), (0.055, 0.055), {"chest": 1.0})], shirt)
    # The hi-vis vest: yellow with two silver bands, open at the neck.
    W = lambda z: mix("hips", "spine", (z - 0.88) / 0.1) if z < 1.0 else mix("spine", "chest", (z - 1.0) / 0.16)  # noqa: E731
    rows = [(0.872, 0.172, 0.13, vest), (0.95, 0.181, 0.14, silver), (0.99, 0.183, 0.142, vest), (1.1, 0.185, 0.145, silver), (1.142, 0.187, 0.146, vest),
            (1.24, 0.192, 0.143, vest), (1.315, 0.184, 0.126, vest), (1.352, 0.15, 0.106, vest)]
    torso(k, [((0, 0, 0.87), (0.16, 0.118), {"hips": 1.0}, vest)] + [((0, 0.003 if z > 1.3 else 0, z), (rx, ry), W(z), c) for z, rx, ry, c in rows]
          + [((0, 0.006, 1.362), (0.128, 0.094), {"chest": 1.0}, vest)], vest, gloss=0.12)
    k.on("chest")
    tree = k.surface()
    for m in (-1, 1):  # silver bands over the shoulders
        path = []
        for i in range(25):
            t = math.radians(-32 + 244 * i / 24)
            d = Vector((0, -math.cos(t), math.sin(t)))
            hit = tree.ray_cast(Vector((m * 0.098, 0, 1.2)) + d * 0.6, -d)
            path.append((hit[0] + hit[1] * 0.0005)[:])
        rings = [(q, (0.0155, 0.0045), {"chest": 1.0}) for q in path]
        k.loft(rings, silver, seg=8, power=4, gloss=0.35)
    k.hug([(0.0, 1.35), (0.0, 1.25), (0.0, 1.15)], 0.0048, "#b89a1e")
    k.on("spine").hug([(0.0, 1.15), (0.0, 1.0), (0.0, 0.88)], 0.0048, "#b89a1e")
    k.on("chest")
    k.box(0.044, 0.026, 0.085, 0.105, -0.152, 1.165, "#1b1f27", bev=0.006, gloss=0.3)
    k.cyl(0.0055, 0.075, 0.12, -0.152, 1.245, "#1b1f27", seg=8)
    k.box(0.03, 0.004, 0.02, 0.105, -0.166, 1.215, "#3fb68b", bev=0.002, seg=1)
    for s in "LR":
        arm(k, s, J, shirt, "#2b313d", r=(0.066, 0.06, 0.052, 0.045))
        hand(k, s, skin, J)
    neck(k, skin)
    face(k, skin, dark, hair, lips="#5a3226", brow_w=0.04, brow_tilt=2, nose=1.2)
    def cover(n):
        az = math.degrees(math.atan2(abs(n.x), -n.y))
        el = math.degrees(math.asin(max(-1, min(1, n.z))))
        line = 37 if az < 50 else (37 - (az - 50) * 0.95 if az < 84 else 4 - nape(az) * 38)
        return (el - line) / 4.0
    head_patch(k, cover, 0.0125, hair, seg=96, gloss=0.1)
    head_patch(k, lambda n: (cover(n) - 0.6) / 7.0, 0.023, hair, gloss=0.1)
    def beard(n):
        az = math.degrees(math.atan2(abs(n.x), -n.y))
        el = math.degrees(math.asin(max(-1, min(1, n.z))))
        top = -21 if az < 18 else (-21 + (az - 18) * 0.62 if az < 62 else 8)
        if az < 15 and -37.5 < el < -25.5:
            return -1  # the mouth
        if az > 86:
            return -1
        return min((top - el) / 5.0, (86 - az) / 6.0)
    head_patch(k, beard, 0.0115, hair, seg=72, gloss=0.08)
    k.on("head").tube([on_head(-17, -24.5, 0.004), on_head(-9, -21, 0.0065), on_head(0, -22, 0.007), on_head(9, -21, 0.0065), on_head(17, -24.5, 0.004)],
                      0.0062, hair, 8, smooth=5)


def morgan(k, J):
    skin, dark = "#dba883", "#b9845f"
    hair, grey = "#33363d", "#9aa0aa"
    blazer, lapel = "#40557f", "#34466a"
    for s in "LR":
        leg(k, s, J, "#262d3d", "#3a2a20", "#1b1512")
    torso(k, [((0, 0, 0.80), (0.118, 0.092), {"hips": 1.0}), ((0, 0.0, 0.83), (0.148, 0.108), {"hips": 1.0}), ((0, 0, 0.95), (0.148, 0.108), {"hips": 1.0}),
              ((0, 0, 0.96), (0.13, 0.095), {"hips": 1.0})], "#262d3d")
    torso(k, [((0, 0, 0.94), (0.14, 0.1), {"hips": 1.0}), ((0, 0, 1.1), (0.156, 0.118), {"spine": 1.0}), ((0, 0, 1.25), (0.164, 0.118), {"chest": 1.0}),
              ((0, 0.004, 1.33), (0.145, 0.103), {"chest": 1.0}), ((0, 0.007, 1.375), (0.085, 0.078), {"chest": 1.0}), ((0, 0.008, 1.42), (0.066, 0.066), {"chest": 1.0}),
              ((0, 0.008, 1.395), (0.056, 0.056), {"chest": 1.0})], "#eef0f2")
    W = lambda z: mix("hips", "spine", (z - 0.88) / 0.1) if z < 1.0 else mix("spine", "chest", (z - 1.0) / 0.16)  # noqa: E731
    # The blazer: a shell with an opening down the front.
    d = k.layers.setdefault("body", {"v": [], "f": [], "c": [], "d": [], "smooth": []})
    rows = [(0.80, 0.178, 0.137, 26), (0.86, 0.178, 0.138, 15), (0.95, 0.172, 0.135, 7), (1.03, 0.17, 0.134, 6), (1.1, 0.172, 0.135, 11), (1.2, 0.178, 0.133, 20),
            (1.28, 0.178, 0.126, 27), (1.33, 0.165, 0.112, 33), (1.364, 0.122, 0.094, 40), (1.39, 0.084, 0.08, 46), (1.414, 0.076, 0.076, 52)]
    seg = 40
    for shell in (0.0, -0.009):
        base = len(d["v"])
        for z, rx, ry, gap in rows:
            for i in range(seg + 1):
                a = math.radians(-90 + gap + (360 - 2 * gap) * i / seg)
                c, s = math.cos(a), math.sin(a)
                p = 2 / 2.5
                d["v"].append((math.copysign(abs(c) ** p, c) * (rx + shell), math.copysign(abs(s) ** p, s) * (ry + shell) + 0.004, z))
                k.w.append(W(z))
        for r in range(len(rows) - 1):
            for i in range(seg):
                q = [base + r * (seg + 1) + i, base + r * (seg + 1) + i + 1, base + (r + 1) * (seg + 1) + i + 1, base + (r + 1) * (seg + 1) + i]
                d["f"].append(q if shell == 0 else q[::-1])
                d["c"].append((*srgb(blazer if shell == 0 else lapel), 0.05))
                d["d"].append(1.0)
                d["smooth"].append(True)
    k.on("chest")
    for m in (-1, 1):  # lapels
        k.loft([((m * 0.052, -0.05, 1.405), (0.016, 0.004), {"chest": 1.0}), ((m * 0.066, -0.097, 1.35), (0.024, 0.005), {"chest": 1.0}),
                ((m * 0.062, -0.127, 1.27), (0.03, 0.005), {"chest": 1.0}), ((m * 0.042, -0.139, 1.17), (0.022, 0.005), {"chest": 1.0}),
                ((m * 0.02, -0.142, 1.07), (0.006, 0.004), {"chest": 0.4, "spine": 0.6})], lapel, seg=10, side=(1, 0, 0), power=3)
        k.box(0.034, 0.01, 0.045, m * 0.03, -0.07, 1.378, "#ffffff", bev=0.004, rx=-38, ry=m * 24)
    k.on("spine").cyl(0.0075, 0.005, 0.012, -0.141, 1.0, "#1b2438", axis="y", seg=12, rz=180)
    for s in "LR":
        arm(k, s, J, blazer, "#f3f4f5", r=(0.062, 0.056, 0.05, 0.043))
        hand(k, s, skin, J)
    neck(k, skin)
    lanyard(k, "#e0a43a", 1.13, -0.137)
    face(k, skin, dark, "#4a4d55", brow_tilt=8)
    def cover(n):
        az = math.degrees(math.atan2(abs(n.x), -n.y))
        el = math.degrees(math.asin(max(-1, min(1, n.z))))
        line = 41 if az < 44 else (41 - (az - 44) * 1.0 if az < 80 else (5 if az < 106 else 5 - (az - 106) * 0.75))
        return (el - line) / 8.0
    head_patch(k, cover, 0.02, hair, gloss=0.22)
    # Combed back from a side parting, with the grey streak and grey temples.
    for az, c, r in ((60, hair, 0.026), (48, "#3b3f47", 0.026), (36, hair, 0.027), (24, "#3b3f47", 0.027), (12, grey, 0.025), (0, hair, 0.028), (-12, "#3b3f47", 0.029),
                     (-25, hair, 0.029), (-38, "#3b3f47", 0.027), (-51, hair, 0.026), (-62, "#3b3f47", 0.025)):
        lock(k, [(az, 43 - abs(az) * 0.12 + (3 if c == hair else 0), 0.0), (az * 1.08, 52, 0.02), (az * 1.3, 70, 0.021), (az * 2.2, 86, 0.013), (180 + az * 0.7, 62, 0.007)], r, c, grow=0.015, flat=0.5, gloss=0.26)
    for m in (-1, 1):
        for el0, el1, c in ((40, 30, hair), (28, 16, "#3b3f47"), (15, 3, grey)):
            lock(k, [(m * (54 + (40 - el0) * 0.7), el0, 0.0), (m * 86, el0 + 3, 0.004), (m * 118, (el0 + el1) / 2, 0.004), (m * 150, el1 - 6, 0.0)],
                 0.024, c, grow=0.017, flat=0.42, gloss=0.26)
    for az in (165, 195):
        lock(k, [(az, 62, 0.002), (az, 24, 0.008), (az, -26, 0.0)], 0.036, hair, grow=0.014, flat=0.42, gloss=0.26)


# --- Building -------------------------------------------------------------------------------

def shade(ob, rays=72):
    """Bakes soft self-shadowing into the vertex colours: under the chin, between the arms
    and the body, inside collars."""
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    tree = BVHTree.FromBMesh(bm)
    dirs = []
    for i in range(rays):
        z = 1 - 2 * (i + 0.5) / rays
        a = i * 2.399963
        r = math.sqrt(1 - z * z)
        dirs.append(Vector((r * math.cos(a), r * math.sin(a), z)))
    ao = np.ones(len(bm.verts), np.float32)
    for v in bm.verts:
        n = v.normal
        o = v.co + n * 0.012  # Clear of zips and cords, which would leave smears.
        hit = tot = 0.0
        for d in dirs:
            c = d.dot(n)
            if c > 0.05:
                tot += c
                h = tree.ray_cast(o, d, 0.22)
                if h[0] is not None:
                    hit += c * (1 - h[3] / 0.22) ** 0.6
        ao[v.index] = 1 - 0.72 * hit / max(tot, 1e-6)
    bm.free()
    attr = me.color_attributes["Col"]
    n = len(me.loops)
    c = np.empty(n * 4, np.float32)
    attr.data.foreach_get("color", c)
    c = c.reshape(-1, 4)
    vi = np.empty(n, np.int32)
    me.loops.foreach_get("vertex_index", vi)
    c[:, :3] *= (ao[vi] ** (1 / 2.2))[:, None]
    attr.data.foreach_set("color", c.ravel())


def make(name, build, height):
    J = joints()
    k = Person()
    build(k, J)
    ob = k.build("body", name)
    assert len(k.w) == len(ob.data.vertices), (len(k.w), len(ob.data.vertices))
    groups = {b: ob.vertex_groups.new(name=b) for b in J}
    for i, w in enumerate(k.w):
        for b, x in w.items():
            groups[b].add([i], x, "REPLACE")
    weighted_normals(ob, 60)
    shade(ob)
    arm_data = bpy.data.armatures.new(name + "_rig")
    rig = bpy.data.objects.new(name + "_rig", arm_data)
    bpy.context.collection.objects.link(rig)
    activate(rig)
    bpy.ops.object.mode_set(mode="EDIT")
    for b, (parent, h, t) in J.items():
        e = arm_data.edit_bones.new(b)
        e.head, e.tail = h, t
        if parent:
            e.parent = arm_data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    ob.parent = rig
    ob.modifiers.new("rig", "ARMATURE").object = rig
    s = height / 1.72
    rig.scale = (s, s, s)
    print(name, len(ob.data.polygons), "faces")
    return ob, rig


CAST = (("player", player, 1.72), ("dev", dev, 1.8), ("morgan", morgan, 1.7))


def make_all():
    reset()
    return [make(*c) for c in CAST]


def props():
    """What people carry: a mug, upright at the origin with its handle towards the hand."""
    import props as P
    k = Kit()
    k.layer = "mug"
    with k.at(rz=-90):
        P.mug(k, "#e9edf2", "#2a1a10", 1.1)
    ob = k.build("mug")
    weighted_normals(ob, 60)
    ob.data.materials.append(bpy.data.materials.new("mug"))
    return [ob]


def preview(path, close=False):
    import office
    people = make_all()
    sc = office.setup_cycles(40)
    sc.cycles.use_denoising = True
    m = office.bake_material()
    for i, (ob, rig) in enumerate(people):
        ob.data.materials.append(m)
        rig.location.x = (i - 1) * (0.42 if close else 0.95)
        rig.rotation_euler.z = math.radians((18, 0, -18)[i] + (145 if close == "back" else 0))
    k = Kit()
    k.layer = "static"
    k.box(8, 6, 0.02, 0, 0, -0.02, "#5b5f6b", bev=0)
    k.box(8, 0.02, 4, 0, 1.6, 0, "#46547a", bev=0)
    g = k.build("static")
    g.data.materials.append(m)
    office.area("key", (-1.6, -2.4, 3.0), (1.2, 1.2), 90, (1.0, 0.82, 0.62), (42, 0, -32))
    office.area("rim", (2.2, 1.2, 2.6), (1.0, 1.0), 60, (0.5, 0.68, 1.0), (-60, 0, 120))
    office.area("fill", (1.8, -3.0, 1.6), (2.0, 2.0), 26, (0.7, 0.8, 1.0), (75, 0, 30))
    c = bpy.data.cameras.new("c")
    c.angle = math.radians(26 if close else 34)
    co = bpy.data.objects.new("c", c)
    co.location = (0, -3.1, 1.66) if close else (0, -4.9, 1.5)
    co.rotation_euler = (math.radians(89 if close else 83.5), 0, 0)
    bpy.context.collection.objects.link(co)
    sc.camera = co
    sc.render.resolution_x, sc.render.resolution_y = 1200, 700
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.exposure = 0.4
    sc.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    if len(sys.argv) > 2 and sys.argv[1] == "preview":
        preview(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else False)
    else:
        people = make_all()
        for ob, _ in people:
            ob.data.materials.append(bpy.data.materials.new("person"))
        export([o for p in people for o in p] + props(), OUT)
