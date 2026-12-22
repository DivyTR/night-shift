"""A small modelling kit on top of Blender's Python module (bpy).

Props are built from bevelled primitives into named layers. Every face carries a flat
colour (vertex colours, so no albedo textures), a gloss value (stored in the colour's
alpha) and a lightmap density. `Kit.build()` turns a layer into one mesh object.

Units are metres. x runs along the room, y goes away from the camera, z is up.
"""
import math
from contextlib import contextmanager
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

FONTS = Path(__file__).resolve().parents[2] / "assets" / "fonts"


def srgb(h, k=1.0):
    """'#rrggbb' to linear RGB, times k."""
    h = h.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(h[i:i + 2], 16) / 255.0
        out.append((c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4) * k)
    return tuple(out)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system = "METRIC"


class Kit:
    def __init__(self):
        self.layers = {}
        self.stack = [Matrix.Identity(4)]
        self.layer = "static"
        self.dens = 1.0
        self._fonts = {}

    # --- where things go -----------------------------------------------------------------

    @contextmanager
    def at(self, x=0.0, y=0.0, z=0.0, rz=0.0, rx=0.0, ry=0.0, s=1.0):
        m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(rz), 4, "Z") \
            @ Matrix.Rotation(math.radians(ry), 4, "Y") @ Matrix.Rotation(math.radians(rx), 4, "X") \
            @ Matrix.Scale(s, 4)
        self.stack.append(self.stack[-1] @ m)
        try:
            yield
        finally:
            self.stack.pop()

    @contextmanager
    def into(self, layer=None, dens=None):
        old = self.layer, self.dens
        self.layer = layer or self.layer
        self.dens = dens if dens is not None else self.dens
        try:
            yield
        finally:
            self.layer, self.dens = old

    def put(self, bm, m, col, gloss=0.0, dens=None):
        if isinstance(col, str):
            col = srgb(col)
        d = self.layers.setdefault(self.layer, {"v": [], "f": [], "c": [], "d": [], "smooth": []})
        m = self.stack[-1] @ m
        flip = m.determinant() < 0
        base = len(d["v"])
        bm.verts.index_update()
        d["v"].extend((m @ v.co)[:] for v in bm.verts)
        for f in bm.faces:
            idx = [base + v.index for v in f.verts]
            d["f"].append(idx[::-1] if flip else idx)
            d["c"].append((col[0], col[1], col[2], gloss))
            d["d"].append(self.dens if dens is None else dens)
            d["smooth"].append(f.smooth)
        bm.free()

    # --- primitives ----------------------------------------------------------------------

    def box(self, sx, sy, sz, x=0, y=0, z=0, col="#888888", bev=0.008, seg=2, rz=0, rx=0, ry=0,
            gloss=0.0, skip="", dens=None, taper=None, centre=False):
        """A box standing on (x, y, z), or centred there. skip: faces to leave out, from
        'l r f b d u' (left, right, front, back, down, up)."""
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts:
            v.co.x *= sx
            v.co.y *= sy
            v.co.z = v.co.z * sz + (0 if centre else sz / 2)
            if taper and v.co.z > (0 if centre else sz / 2):
                v.co.x *= taper[0]
                v.co.y *= taper[1]
        if skip:
            dirs = {"l": (-1, 0, 0), "r": (1, 0, 0), "f": (0, -1, 0), "b": (0, 1, 0), "d": (0, 0, -1), "u": (0, 0, 1)}
            bm.normal_update()
            dead = [f for f in bm.faces if any(f.normal.dot(Vector(dirs[c])) > 0.9 for c in skip)]
        else:
            dead = []
        bev = min(bev, 0.49 * min(sx, sy, sz))
        if bev > 0:
            deadset = set(dead)
            edges = [e for e in bm.edges if not (e.link_faces and all(f in deadset for f in e.link_faces))]
            marks = [f.normal.copy() for f in dead]
            bmesh.ops.bevel(bm, geom=edges, offset=bev, segments=seg, profile=0.5, affect="EDGES", clamp_overlap=True)
            bm.normal_update()
            if marks:
                dead = [f for f in bm.faces if any(f.normal.dot(n) > 0.98 for n in marks)]
        if dead:
            bmesh.ops.delete(bm, geom=dead, context="FACES")
        for f in bm.faces:
            f.smooth = bev > 0
        m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(rz), 4, "Z") \
            @ Matrix.Rotation(math.radians(ry), 4, "Y") @ Matrix.Rotation(math.radians(rx), 4, "X")
        self.put(bm, m, col, gloss, dens)

    def cyl(self, r, h, x=0, y=0, z=0, col="#888888", r2=None, seg=24, bev=0.0, axis="z", gloss=0.0,
            caps=True, dens=None, rx=0, ry=0, rz=0):
        """A cylinder (or cone) from (x, y, z) along an axis."""
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=caps, cap_tris=False, segments=seg, radius1=r,
                              radius2=r if r2 is None else r2, depth=h)
        for v in bm.verts:
            v.co.z += h / 2
        if bev > 0:
            edges = [e for e in bm.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-5]
            bmesh.ops.bevel(bm, geom=edges, offset=bev, segments=2, profile=0.5, affect="EDGES", clamp_overlap=True)
        bm.normal_update()
        for f in bm.faces:
            f.smooth = True
        rot = {"z": Matrix.Identity(4), "x": Matrix.Rotation(math.pi / 2, 4, "Y"),
               "y": Matrix.Rotation(-math.pi / 2, 4, "X")}[axis]
        m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(rz), 4, "Z") \
            @ Matrix.Rotation(math.radians(ry), 4, "Y") @ Matrix.Rotation(math.radians(rx), 4, "X") @ rot
        self.put(bm, m, col, gloss, dens)

    def lathe(self, profile, x=0, y=0, z=0, col="#888888", seg=28, gloss=0.0, dens=None, close=False):
        """Spins a profile of (radius, height) points around z."""
        bm = bmesh.new()
        rings = []
        for r, h in profile:
            if r < 1e-5:
                rings.append([bm.verts.new((0, 0, h))])
            else:
                rings.append([bm.verts.new((r * math.cos(a), r * math.sin(a), h))
                              for a in (2 * math.pi * i / seg for i in range(seg))])
        for a, b in zip(rings, rings[1:]):
            for i in range(seg):
                j = (i + 1) % seg
                if len(a) == 1 and len(b) == 1:
                    continue
                if len(a) == 1:
                    f = [a[0], b[j], b[i]]
                elif len(b) == 1:
                    f = [a[i], a[j], b[0]]
                else:
                    f = [a[i], a[j], b[j], b[i]]
                bm.faces.new(f).smooth = True
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        self.put(bm, Matrix.Translation((x, y, z)), col, gloss, dens)

    def ball(self, r, x=0, y=0, z=0, col="#888888", sc=(1, 1, 1), seg=20, gloss=0.0, dens=None, rz=0, rx=0, ry=0):
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=max(6, seg // 2), radius=r)
        for f in bm.faces:
            f.smooth = True
        m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(rz), 4, "Z") \
            @ Matrix.Rotation(math.radians(ry), 4, "Y") @ Matrix.Rotation(math.radians(rx), 4, "X") \
            @ Matrix.Diagonal((*sc, 1))
        self.put(bm, m, col, gloss, dens)

    def tube(self, pts, r, col="#888888", seg=8, gloss=0.0, smooth=6, dens=None, caps=True, r_end=None):
        """A round tube through points (Catmull-Rom smoothed)."""
        p = [Vector(q) for q in pts]
        path = []
        if smooth > 1 and len(p) > 2:
            ext = [p[0] * 2 - p[1]] + p + [p[-1] * 2 - p[-2]]
            for i in range(1, len(ext) - 2):
                a, b, c, d = ext[i - 1:i + 3]
                for s in range(smooth):
                    t = s / smooth
                    path.append(0.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t
                                       + (3 * b - a - 3 * c + d) * t ** 3))
            path.append(p[-1])
        else:
            path = p
        bm = bmesh.new()
        rings = []
        up = Vector((0, 0, 1))
        n = None
        for i, q in enumerate(path):
            t = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
            if n is None:
                n = t.cross(up)
                if n.length < 1e-3:
                    n = t.cross(Vector((1, 0, 0)))
            n = (n - t * n.dot(t)).normalized()
            b = t.cross(n)
            rr = r if r_end is None else r + (r_end - r) * i / max(1, len(path) - 1)
            rings.append([bm.verts.new(q + (n * math.cos(a) + b * math.sin(a)) * rr)
                          for a in (2 * math.pi * k / seg for k in range(seg))])
        for a, b in zip(rings, rings[1:]):
            for k in range(seg):
                bm.faces.new([a[k], a[(k + 1) % seg], b[(k + 1) % seg], b[k]]).smooth = True
        if caps:
            bm.faces.new(rings[0][::-1])
            bm.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        self.put(bm, Matrix.Identity(4), col, gloss, dens)

    def poly(self, pts, col="#888888", gloss=0.0, dens=None, two_sided=False):
        """One flat polygon through 3D points (counter-clockwise from its front)."""
        bm = bmesh.new()
        vs = [bm.verts.new(p) for p in pts]
        bm.faces.new(vs)
        if two_sided:
            bm.faces.new([bm.verts.new(p) for p in reversed(pts)])
        self.put(bm, Matrix.Identity(4), col, gloss, dens)

    def prism(self, pts, depth, x=0, y=0, z=0, col="#888888", bev=0.0, axis="y", gloss=0.0, dens=None):
        """A 2D outline extruded: in the xz plane along y, or in the xy plane along z."""
        bm = bmesh.new()
        if axis == "y":
            a = [bm.verts.new((p[0], 0, p[1])) for p in pts]
            b = [bm.verts.new((p[0], depth, p[1])) for p in pts]
        elif axis == "x":
            a = [bm.verts.new((0, p[0], p[1])) for p in pts]
            b = [bm.verts.new((depth, p[0], p[1])) for p in pts]
        else:
            a = [bm.verts.new((p[0], p[1], 0)) for p in pts]
            b = [bm.verts.new((p[0], p[1], depth)) for p in pts]
        bm.faces.new(a)
        bm.faces.new(b[::-1])
        for i in range(len(pts)):
            j = (i + 1) % len(pts)
            bm.faces.new([a[j], a[i], b[i], b[j]])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if bev > 0:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bev, segments=2, profile=0.5, affect="EDGES", clamp_overlap=True)
            for f in bm.faces:
                f.smooth = True
        self.put(bm, Matrix.Translation((x, y, z)), col, gloss, dens)

    def leaf(self, length, width, m, col, bend=0.5, fold=0.25, seg=6, dens=None):
        """A curved leaf from the origin along +y of matrix m, folded along its midrib."""
        bm = bmesh.new()
        rows = []
        for i in range(seg + 1):
            t = i / seg
            w = width * math.sin(math.pi * min(1.0, t * 0.92 + 0.06)) ** 0.8 * (1.0 if t < 1 else 0.02)
            y = length * math.sin(t * bend) / max(bend, 1e-3) if bend else length * t
            z = -length * (1 - math.cos(t * bend)) / max(bend, 1e-3) if bend else 0
            rows.append([bm.verts.new((-w, y, z + w * fold)), bm.verts.new((0, y, z)), bm.verts.new((w, y, z + w * fold))])
        for a, b in zip(rows, rows[1:]):
            for k in (0, 1):
                bm.faces.new([a[k], a[k + 1], b[k + 1], b[k]]).smooth = True
        self.put(bm, m, col, 0.25, dens)

    def text(self, s, size, x=0, y=0, z=0, col="#ffffff", depth=0.004, font="AtkinsonHyperlegibleNext-Bold.ttf",
             align="CENTER", rx=90, rz=0, ry=0, gloss=0.0, dens=0.6):
        """Extruded lettering standing up, facing the camera (-y) by default."""
        path = str(FONTS / font)
        if path not in self._fonts:
            self._fonts[path] = bpy.data.fonts.load(path)
        cu = bpy.data.curves.new("t", "FONT")
        cu.body = s
        cu.font = self._fonts[path]
        cu.size = size
        cu.align_x = align
        cu.align_y = "CENTER"
        cu.extrude = depth / 2
        cu.resolution_u = 2
        ob = bpy.data.objects.new("t", cu)
        bpy.context.collection.objects.link(ob)
        bpy.context.view_layer.update()
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        bm = bmesh.new()
        bm.from_mesh(me)
        bpy.data.objects.remove(ob)
        bpy.data.meshes.remove(me)
        m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(rz), 4, "Z") \
            @ Matrix.Rotation(math.radians(ry), 4, "Y") @ Matrix.Rotation(math.radians(rx), 4, "X")
        self.put(bm, m, col, gloss, dens)

    # --- to Blender objects --------------------------------------------------------------

    def build(self, layer, name=None):
        d = self.layers[layer]
        me = bpy.data.meshes.new(name or layer)
        me.from_pydata(d["v"], [], d["f"])
        me.update()
        n_loops = len(me.loops)
        cols = np.repeat(np.array(d["c"], dtype=np.float32), [len(f) for f in d["f"]], axis=0)
        # Gamma encoded: the engine stores 8 bits a channel, too few for linear dark colours.
        cols[:, :3] = cols[:, :3] ** (1 / 2.2)
        attr = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        assert len(cols) == n_loops
        attr.data.foreach_set("color", cols.ravel())
        dens = me.attributes.new("dens", "FLOAT", "FACE")
        dens.data.foreach_set("value", np.array(d["d"], dtype=np.float32))
        me.polygons.foreach_set("use_smooth", np.array(d["smooth"], dtype=bool))
        ob = bpy.data.objects.new(name or layer, me)
        bpy.context.collection.objects.link(ob)
        return ob


def activate(ob):
    bpy.context.view_layer.update()
    for o in bpy.context.scene.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def weighted_normals(ob, angle=50):
    """Smooth shading that keeps big faces flat, so bevels catch the light."""
    activate(ob)
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    lim = math.radians(angle)
    for e in bm.edges:
        e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(0.0) < lim \
            and all(f.smooth for f in e.link_faces)
    bm.to_mesh(me)
    bm.free()
    mod = ob.modifiers.new("wn", "WEIGHTED_NORMAL")
    mod.keep_sharp = True
    mod.weight = 100
    bpy.ops.object.modifier_apply(modifier="wn")
