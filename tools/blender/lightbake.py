"""Shared by the scene scripts: one lightmap atlas, light layers baked with Cycles, denoised
and packed into textures, and the glTF export."""
import math
import subprocess
import sys
import tempfile
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix

from kit import activate

DECODE = 1.6  # Brightest value stored: texel = sqrt(light / DECODE).


def _skyline(w, h, size):
    """Packs rectangles (integer arrays, tallest first) into a square; None if they don't fit."""
    sky = [(0, 0, size)]  # x, y, width
    pos = np.zeros((len(w), 2), np.int32)
    for i in np.argsort(-h, kind="stable"):
        rw, rh = int(w[i]), int(h[i])
        best = None
        for j in range(len(sky)):
            x = sky[j][0]
            if x + rw > size:
                break
            y, left, m = 0, rw, j
            while left > 0:
                y = max(y, sky[m][1])
                left -= sky[m][2]
                m += 1
            if y + rh <= size and (best is None or (y, x) < best[:2]):
                best = (y, x, j)
        if best is None:
            return None
        y, x, j = best
        pos[i] = x, y
        end = x + rw
        new = [(x, y + rh, rw)]
        m = j
        while m < len(sky) and sky[m][0] < end:
            sx, sy, sw = sky[m]
            if sx + sw > end:
                new.append((end, sy, sx + sw - end))
            m += 1
        sky[j:m] = new
        merged = [sky[0]]
        for seg in sky[1:]:
            if seg[1] == merged[-1][1]:
                merged[-1] = (merged[-1][0], seg[1], merged[-1][2] + seg[2])
            else:
                merged.append(seg)
        sky = merged
    return pos


def unwrap(ob, px=2048, pad=2):
    """One non-overlapping UV layout for a px-wide lightmap, with each island scaled by its
    faces' density and at least `pad` texels between islands' edges and their neighbours."""
    activate(ob)
    me = ob.data
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.0, area_weight=0.0, correct_aspect=False, scale_to_bounds=False)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    nl, nf = len(me.loops), len(me.polygons)
    uv = np.empty(nl * 2, np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2).astype(np.float64)
    vi, start, total = np.empty(nl, np.int32), np.empty(nf, np.int32), np.empty(nf, np.int32)
    dens, areas = np.empty(nf, np.float32), np.empty(nf, np.float32)
    me.loops.foreach_get("vertex_index", vi)
    me.polygons.foreach_get("loop_start", start)
    me.polygons.foreach_get("loop_total", total)
    me.polygons.foreach_get("area", areas)
    me.attributes["dens"].data.foreach_get("value", dens)
    face_of = np.repeat(np.arange(nf), total)
    nxt = np.arange(nl) + 1
    nxt[start + total - 1] = start
    # Islands: faces that share a vertex at the same place in UV space.
    q = np.round(uv * 1e5).astype(np.int64)
    _, node = np.unique((vi.astype(np.int64) << 40) ^ (q[:, 0] << 20) ^ q[:, 1], return_inverse=True)
    parent = list(range(nf))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    first = {}
    for f, n in zip(face_of.tolist(), node.tolist()):
        if n in first:
            a, b = find(first[n]), find(f)
            if a != b:
                parent[b] = a
        else:
            first[n] = f
    _, isl = np.unique([find(f) for f in range(nf)], return_inverse=True)
    n_isl = isl.max() + 1
    li = isl[face_of]
    # UV units to metres, times the density.
    uv_area = 0.5 * np.abs(np.bincount(face_of, uv[:, 0] * uv[nxt, 1] - uv[nxt, 0] * uv[:, 1], nf)).sum()
    k = np.bincount(isl, dens, n_isl) / np.bincount(isl, minlength=n_isl) * math.sqrt(areas.sum() / uv_area)
    uv *= k[li][:, None]
    # Turn each island so its longest edge lies flat, then on its long side.
    e = uv[nxt] - uv
    ln = np.hypot(e[:, 0], e[:, 1])
    order = np.lexsort((ln, li))
    longest = order[np.append(np.flatnonzero(np.diff(li[order])), nl - 1)]
    ang = -np.arctan2(e[longest, 1], e[longest, 0])
    c, s = np.cos(ang)[li], np.sin(ang)[li]
    uv = np.stack([uv[:, 0] * c - uv[:, 1] * s, uv[:, 0] * s + uv[:, 1] * c], 1)

    def bounds():
        lo, hi = np.full((n_isl, 2), np.inf), np.full((n_isl, 2), -np.inf)
        for i in (0, 1):
            np.minimum.at(lo[:, i], li, uv[:, i])
            np.maximum.at(hi[:, i], li, uv[:, i])
        return lo, hi
    lo, hi = bounds()
    tall = (hi - lo)[:, 1] > (hi - lo)[:, 0]
    uv = np.where(tall[li][:, None], np.stack([-uv[:, 1], uv[:, 0]], 1), uv)
    lo, hi = bounds()
    wh = hi - lo
    lo_s, hi_s, best = 5.0, 400.0, None
    for _ in range(11):
        mid = (lo_s + hi_s) / 2
        cells = np.maximum(np.ceil(wh * mid), 1).astype(np.int32) + 2 * pad
        pos = _skyline(cells[:, 0], cells[:, 1], px) if (cells.prod(axis=1).sum() <= px * px and cells.max() <= px) else None
        if pos is None:
            hi_s = mid
        else:
            lo_s, best = mid, (mid, pos)
    scale, pos = best
    uv = ((uv - lo[li]) * scale + pos[li] + pad) / px
    me.uv_layers.active.data.foreach_set("uv", uv.astype(np.float32).ravel())
    used = (wh.prod(axis=1).sum() * scale * scale) / px / px
    print("atlas: %d islands, %.0f%% used, %.0f m2, %.0f texels/m at density 1" % (n_isl, used * 100, areas.sum(), scale))


def bake(obs, px, groups, only=None, margin=6):
    """Bakes each group of lights into a float image that these objects share; returns
    name -> (px, px, 3)."""
    if len(obs) > 1:
        margin = 2  # Blender widens one object's islands straight over the next one's: stay within `pad`.
    sc = bpy.context.scene
    img = bpy.data.images.new("bake", px, px, float_buffer=True, alpha=False)
    img.colorspace_settings.name = "Non-Color"
    for m in {m for ob in obs for m in ob.data.materials}:
        t = m.node_tree.nodes.new("ShaderNodeTexImage")
        t.image = img
        m.node_tree.nodes.active = t
    out = {}
    for name, ls in groups.items():
        if only and name not in only:
            continue
        for g in groups.values():
            for li in g:
                li.hide_render = li not in ls
        activate(obs[0])
        for ob in obs:
            ob.select_set(True)
        bpy.ops.object.bake(type="DIFFUSE", pass_filter={"DIRECT", "INDIRECT"}, margin=margin, margin_type="EXTEND", use_clear=True)
        a = np.empty(px * px * 4, np.float32)
        img.pixels.foreach_get(a)
        out[name] = a.reshape(px, px, 4)[:, :, :3].copy()
        print("baked", name, "max %.2f mean %.3f" % (out[name].max(), out[name].mean()), flush=True)
    sc.render.bake.use_pass_direct = True
    return out


def denoise(a):
    """Runs an image through Open Image Denoise, by way of the compositor."""
    px = a.shape[0]
    sc = bpy.context.scene
    img = bpy.data.images.new("noisy", px, px, float_buffer=True, alpha=False)
    img.colorspace_settings.name = "Non-Color"
    rgba = np.ones((px, px, 4), np.float32)
    rgba[:, :, :3] = a
    img.pixels.foreach_set(rgba.ravel())
    img.update()
    img.pack()
    tree = bpy.data.node_groups.new("denoise", "CompositorNodeTree")
    tree.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
    n_in = tree.nodes.new("CompositorNodeImage")
    n_in.image = img
    dn = tree.nodes.new("CompositorNodeDenoise")
    out = tree.nodes.new("NodeGroupOutput")
    tree.links.new(n_in.outputs["Image"], dn.inputs["Image"])
    tree.links.new(dn.outputs["Image"], out.inputs[0])
    keep = (sc.compositing_node_group, sc.render.resolution_x, sc.render.resolution_y, sc.render.engine,
            sc.view_settings.view_transform, sc.view_settings.exposure)
    sc.compositing_node_group = tree
    sc.render.resolution_x = sc.render.resolution_y = px
    sc.render.resolution_percentage = 100
    sc.view_settings.view_transform = "Raw"
    sc.view_settings.exposure = 0
    sc.render.use_compositing = True
    sc.render.compositor_device = "CPU"
    sc.render.image_settings.file_format = "OPEN_EXR"
    sc.render.image_settings.color_depth = "32"
    old_samples = sc.cycles.samples
    sc.cycles.samples = 1
    hidden = [o for o in sc.objects if not o.hide_render]
    for o in hidden:
        o.hide_render = True
    if sc.camera is None:
        c = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        sc.collection.objects.link(c)
        sc.camera = c
    path = Path(tempfile.mkdtemp()) / "dn.exr"
    sc.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    for o in hidden:
        o.hide_render = False
    sc.cycles.samples = old_samples
    (sc.compositing_node_group, sc.render.resolution_x, sc.render.resolution_y, sc.render.engine,
     sc.view_settings.view_transform, sc.view_settings.exposure) = keep
    res = bpy.data.images.load(str(path))
    res.colorspace_settings.name = "Non-Color"
    b = np.empty(px * px * 4, np.float32)
    res.pixels.foreach_get(b)
    bpy.data.images.remove(res)
    bpy.data.images.remove(img)
    return b.reshape(px, px, 4)[:, :, :3].copy()


def pack(path, rgb, decode=DECODE, quality=None):
    """Saves light as an 8-bit image of square roots, dithered so dark gradients don't band."""
    from PIL import Image
    v = np.sqrt(np.clip(rgb / decode, 0, 1))
    rng = np.random.default_rng(1)
    v = np.clip(v * 255 + rng.uniform(-0.5, 0.5, v.shape), 0, 255)
    im = Image.fromarray(np.round(v).astype(np.uint8)[::-1], "RGB")
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path)
    print("saved", path.name, im.size, "clipped %.2f%%" % (100 * (rgb > decode).mean()))


def export(objects, path):
    for o in bpy.context.scene.objects:
        o.select_set(False)
    for o in objects:
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=False, export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_active_vertex_color_when_no_material=True, export_materials="EXPORT",
                              export_image_format="NONE", export_animations=False, export_lights=False,
                              export_cameras=False, export_extras=False, export_tangents=False)
    print("exported", Path(path).name, "%.2f MB" % (Path(path).stat().st_size / 1e6))


def cull(ob, cams, big=0.004):
    """Moves faces no camera can ever see (backs, undersides, hidden walls) into a second
    object that still blocks light in the bake but isn't exported."""
    import bmesh
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    me = ob.data
    cams = [Vector(c) for c in cams]
    bm = bmesh.new()
    bm.from_mesh(me)
    tree = BVHTree.FromBMesh(bm)
    hidden = set()
    for f in bm.faces:
        c, n = f.calc_center_median(), f.normal
        facing = [q for q in cams if n.dot(q - c) > 0.0]
        if not facing:
            hidden.add(f.index)
            continue
        if f.calc_area() < big:
            continue
        pts = [c] + [c.lerp(v.co, 0.9) for v in f.verts] + [c.lerp((a.co + b.co) / 2, 0.93) for a, b in ((e.verts[0], e.verts[1]) for e in f.edges)]
        seen = False
        for q in facing:
            for p in pts:
                o = p + n * 0.002
                d = q - o
                if tree.ray_cast(o, d.normalized(), d.length)[0] is None:
                    seen = True
                    break
            if seen:
                break
        if not seen:
            hidden.add(f.index)
    bm.free()
    other = ob.copy()
    other.data = me.copy()
    other.name = ob.name + "_hidden"
    bpy.context.collection.objects.link(other)
    for o, drop_hidden in ((ob, True), (other, False)):
        b2 = bmesh.new()
        b2.from_mesh(o.data)
        b2.faces.ensure_lookup_table()
        dead = [f for f in b2.faces if (f.index in hidden) == drop_hidden]
        bmesh.ops.delete(b2, geom=dead, context="FACES")
        b2.to_mesh(o.data)
        b2.free()
    print("culled %d of %d faces" % (len(hidden), len(hidden) + len(ob.data.polygons)))
    return other
