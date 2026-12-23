"""Greyboxes of the machines: C (Light, 13), A (Medium, 07) and B (Heavy, 44).

    blender --background --python tools/blender/build_frames.py -- a b c

Writes art/source/frame_X.blend (your working file) and art/frame_X.glb (what Godot loads).
IT WILL NOT TOUCH A .blend THAT ALREADY EXISTS unless you add --force, because that throws
away hand modelling. To export your own work use export_frame.py.

THERE IS NO ARMATURE. The rules the game relies on are:
  1. Each moving part is one object, named as below, with its ORIGIN AT ITS JOINT.
  2. Its rotation is zero and its scale is one (Ctrl+A > Rotation & Scale).
  3. Extra detail is a child of the part it is bolted to.
  4. One material per object. The material NAME picks the in-game material.
Godot measures limb lengths from the origins, so moving a joint re-proportions the rig.

Axes: +X right, +Y forward, +Z up. Metres.
"""
import math
import os
import sys
import bpy
import bmesh
from mathutils import Matrix, Vector as V

HERE = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else bpy.path.abspath("//")
OUT = os.path.join(HERE, "..", "..", "art")

COLORS_C = {
    "shell": (0.78, 0.70, 0.56), "metal": (0.36, 0.32, 0.28), "dark": (0.05, 0.05, 0.06),
    "trim": (0.30, 0.68, 0.55), "suit": (0.04, 0.24, 0.33), "stripe": (0.85, 0.82, 0.70),
    "glow": (0.4, 1.0, 0.95),
}


# ---------------------------------------------------------------- geometry helpers
class Part:
    """Collects shapes in world coordinates, then makes one object per material."""

    def __init__(self, name, pivot):
        self.name, self.pivot, self.bms = name, V(pivot), {}

    def _add(self, mat, bm):
        me = bpy.data.meshes.new("tmp")
        bm.to_mesh(me)
        bm.free()
        self.bms.setdefault(mat, bmesh.new()).from_mesh(me)
        bpy.data.meshes.remove(me)
        return self

    def box(self, mat, center, size, rot=(0, 0, 0), bevel=0.03, taper=1.0):
        """taper scales the top (+Z) face."""
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts:
            k = taper if v.co.z > 0 else 1.0
            v.co = V((v.co.x * size[0] * k, v.co.y * size[1] * k, v.co.z * size[2]))
        if bevel:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(bevel, min(size) * 0.3), segments=1, affect="EDGES")
        m = Matrix.Translation(V(center)) @ (Matrix.Rotation(rot[2], 4, "Z") @ Matrix.Rotation(rot[1], 4, "Y") @ Matrix.Rotation(rot[0], 4, "X"))
        bm.transform(m)
        return self._add(mat, bm)

    def lathe(self, mat, a, b, profile, sides=12):
        """Revolve [(t along a->b, radius), ...]. Zero radius closes the end."""
        a, b = V(a), V(b)
        q = (b - a).to_track_quat("Z", "Y").to_matrix()
        bm, rings = bmesh.new(), []
        for t, r in profile:
            c = a.lerp(b, t)
            if r <= 0.0001:
                rings.append([bm.verts.new(c)])
            else:
                rings.append([bm.verts.new(c + q @ V((math.cos(i * math.tau / sides) * r, math.sin(i * math.tau / sides) * r, 0))) for i in range(sides)])
        for r0, r1 in zip(rings, rings[1:]):
            for i in range(sides):
                j = (i + 1) % sides
                f = [r0[i % len(r0)], r0[j % len(r0)], r1[j % len(r1)], r1[i % len(r1)]]
                f = list(dict.fromkeys(f))
                if len(f) >= 3:
                    bm.faces.new(f)
        for ring in (rings[0], rings[-1]):
            if len(ring) > 1:
                bm.faces.new(ring)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return self._add(mat, bm)

    def tube(self, mat, a, b, r, r2=None, sides=10):
        return self.lathe(mat, a, b, [(0, r), (1, r if r2 is None else r2)], sides)

    def limb(self, mat, a, b, r0, r1, bulge=1.12, sides=10):
        """Rounded, slightly muscular segment for the pilot."""
        n = max((V(b) - V(a)).length, 0.01)
        return self.lathe(mat, a, b, [(-r0 / n * 0.9, 0), (-r0 / n * 0.55, r0 * 0.75), (0, r0), (0.35, (r0 * 0.6 + r1 * 0.4) * bulge),
                                      (1, r1), (1 + r1 / n * 0.55, r1 * 0.75), (1 + r1 / n * 0.9, 0)], sides)

    def slab(self, mat, pts, thickness, normal):
        """Flat plate from an outline, for fins and shields."""
        n = V(normal).normalized() * thickness * 0.5
        bm = bmesh.new()
        lo = [bm.verts.new(V(p) - n) for p in pts]
        hi = [bm.verts.new(V(p) + n) for p in pts]
        bm.faces.new(lo[::-1])
        bm.faces.new(hi)
        for i in range(len(pts)):
            j = (i + 1) % len(pts)
            bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return self._add(mat, bm)

    def loft(self, mat, rings):
        """Join matching outlines, bottom to top. Closed at both ends."""
        bm = bmesh.new()
        vs = [[bm.verts.new(V(p)) for p in ring] for ring in rings]
        for r0, r1 in zip(vs, vs[1:]):
            for i in range(len(r0)):
                j = (i + 1) % len(r0)
                bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
        bm.faces.new(vs[0])
        bm.faces.new(vs[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return self._add(mat, bm)

    def coil(self, mat, a, b, radius, wire, turns, steps=10, sides=5):
        a, b = V(a), V(b)
        q = (b - a).to_track_quat("Z", "Y").to_matrix()
        bm, rings, n = bmesh.new(), [], int(turns * steps)
        for i in range(n + 1):
            t = i / n
            ang = t * turns * math.tau
            out = V((math.cos(ang), math.sin(ang), 0))
            c = a.lerp(b, t)
            rings.append([bm.verts.new(c + q @ (out * (radius + math.cos(k * math.tau / sides) * wire) + V((0, 0, math.sin(k * math.tau / sides) * wire)))) for k in range(sides)])
        for r0, r1 in zip(rings, rings[1:]):
            for k in range(sides):
                bm.faces.new((r0[k], r0[(k + 1) % sides], r1[(k + 1) % sides], r1[k]))
        bm.faces.new(rings[0])
        bm.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return self._add(mat, bm)

    def number(self, mat, text, matrix, size):
        cu = bpy.data.curves.new("num", "FONT")
        cu.body, cu.size, cu.align_x, cu.align_y = text, size, "CENTER", "CENTER"
        cu.extrude, cu.resolution_u = 0.008, 2
        ob = bpy.data.objects.new("num", cu)
        me = bpy.data.meshes.new_from_object(ob)
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.transform(matrix)
        bpy.data.objects.remove(ob)
        return self._add(mat, bm)

    def build(self, root):
        first = None
        for mat, bm in self.bms.items():
            bm.transform(Matrix.Translation(-self.pivot))
            bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
            name = self.name if first is None else f"{self.name}.{mat}"
            me = bpy.data.meshes.new(name)
            bm.to_mesh(me)
            bm.free()
            me.materials.append(bpy.data.materials[mat])
            me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
            me.set_sharp_from_angle(angle=math.radians(32))
            ob = bpy.data.objects.new(name, me)
            bpy.context.scene.collection.objects.link(ob)
            if first is None:
                first = ob
                ob.location = self.pivot
                ob.parent = root
            else:
                ob.parent = first
        return first


def empty(name, world, parent):
    """A socket: a named point that rides on a part."""
    ob = bpy.data.objects.new(name, None)
    ob.empty_display_size = 0.12
    bpy.context.scene.collection.objects.link(ob)
    ob.parent = parent
    ob.location = V(world) - parent.location
    return ob


def two_bone(root, end, pole, a, b):
    """Where the knee goes, so the resting pilot already fits the machine."""
    root, end = V(root), V(end)
    d = end - root
    n = d.normalized()
    x = (a * a - b * b + d.length_squared) / (2 * d.length)
    p = (V(pole) - n * V(pole).dot(n)).normalized()
    return root + n * x + p * math.sqrt(max(a * a - x * x, 0))


COLORS_B = {
    "shell": (0.88, 0.42, 0.03), "metal": (0.20, 0.18, 0.17), "dark": (0.02, 0.02, 0.025),
    "trim": (0.85, 0.74, 0.62), "suit": (0.06, 0.065, 0.085), "stripe": (0.85, 0.74, 0.62),
    "glow": (1.0, 0.45, 0.05),
}


COLORS_A = {
    "shell": (0.62, 0.05, 0.03), "metal": (0.36, 0.32, 0.27), "dark": (0.05, 0.04, 0.045),
    "trim": (0.82, 0.74, 0.60), "suit": (0.80, 0.74, 0.64), "stripe": (0.72, 0.05, 0.03),
    "glow": (1.0, 0.8, 0.4),
}


def start(name, colors):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for n, c in colors.items():
        m = bpy.data.materials.new(n)
        m.diffuse_color = (*c, 1)
        m.use_nodes = True
        bsdf = next(x for x in m.node_tree.nodes if x.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Base Color"].default_value = (*c, 1)
        bsdf.inputs["Roughness"].default_value = 0.6
    root = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(root)
    return root


# ---------------------------------------------------------------- C: Light
def build_c():
    root = start("frame_c", COLORS_C)
    face_back = Matrix.Rotation(math.pi / 2, 4, "X")

    # Pelvis and the number plate behind it.
    p = Part("pelvis", (0, 0, 2.6))
    p.box("metal", (0, -0.22, 2.6), (0.86, 0.22, 0.2)).tube("metal", (-0.56, -0.08, 2.6), (-0.3, -0.08, 2.6), 0.13).tube("metal", (0.3, -0.08, 2.6), (0.56, -0.08, 2.6), 0.13)
    p.box("metal", (-0.38, -0.14, 2.6), (0.14, 0.3, 0.15)).box("metal", (0.38, -0.14, 2.6), (0.14, 0.3, 0.15))
    p.box("shell", (0, -0.37, 2.66), (0.56, 0.1, 0.46), bevel=0.05)
    p.number("dark", "13", Matrix.Translation((0, -0.425, 2.66)) @ face_back, 0.42)
    p.lathe("suit", (0, 0.03, 2.3), (0, 0.03, 2.62), [(0, 0), (0.1, 0.13), (0.45, 0.225), (1, 0.165)], 12)
    p.build(root)

    # Chest: spine and shoulder yoke, plus the pilot's upper body.
    c = Part("chest", (0, -0.02, 2.72))
    c.tube("metal", (-0.12, -0.27, 2.72), (-0.15, -0.36, 3.62), 0.05).tube("metal", (0.12, -0.27, 2.72), (0.15, -0.36, 3.62), 0.05)
    c.box("metal", (0, -0.29, 2.9), (0.4, 0.09, 0.1)).box("metal", (0, -0.31, 3.2), (0.42, 0.09, 0.12))
    c.box("metal", (0, -0.34, 3.66), (1.2, 0.2, 0.17)).box("metal", (0, -0.36, 3.8), (0.3, 0.26, 0.26))
    for s in (-1, 1):
        c.tube("metal", (0.5 * s, -0.3, 3.66), (0.76 * s, -0.2, 3.64), 0.1)
        c.tube("shell", (0.6 * s, -0.2, 3.64), (0.88 * s, -0.2, 3.64), 0.17, sides=14)
    c.lathe("suit", (0, 0.03, 2.56), (0, 0.01, 3.46), [(0, 0.15), (0.12, 0.155), (0.45, 0.225), (0.68, 0.265), (0.82, 0.24), (0.93, 0.1), (1, 0.075)], 14)
    c.tube("suit", (-0.3, 0.01, 3.27), (0.3, 0.01, 3.27), 0.1)
    c.slab("stripe", [(-0.2, 0.31, 3.32), (0.2, 0.31, 3.32), (0.05, 0.27, 2.98), (-0.05, 0.27, 2.98)], 0.03, (0, 1, 0))
    c.build(root)

    # Pilot's head. The pointed visor faces forward.
    h = Part("pilot_head", (0, 0.02, 3.44))
    h.lathe("trim", (0, -0.02, 3.42), (0, -0.02, 3.9), [(0, 0), (0.1, 0.11), (0.45, 0.2), (0.75, 0.175), (0.93, 0.09), (1, 0)], 14)
    h.slab("stripe", [(0, 0.36, 3.5), (0.15, 0.12, 3.72), (0, 0.17, 3.76), (-0.15, 0.12, 3.72)], 0.05, (0, 0.6, 0.8))
    h.build(root)

    # Engine on a pitch gimbal above the yoke. Intake forward, nozzle back.
    e = Part("engine", (0, -0.36, 3.92))
    F, B, ez = 0.8, -1.65, 4.24
    e.lathe("metal", (0, F, ez), (0, B, ez), [(0, 0.2), (0.0, 0.25), (0.1, 0.29), (0.36, 0.35), (0.55, 0.35)], 18)
    e.lathe("shell", (0, F, ez), (0, B, ez), [(0.2, 0.33), (0.23, 0.36), (0.5, 0.385), (0.53, 0.36)], 18)
    e.lathe("metal", (0, F, ez), (0, B, ez), [(0.55, 0.35), (0.8, 0.41), (0.985, 0.46), (0.985, 0.4)], 18)
    e.lathe("dark", (0, F, ez), (0, B, ez), [(0.975, 0.0), (0.989, 0.41)], 18)
    e.lathe("dark", (0, F, ez), (0, B, ez), [(-0.004, 0.205), (0.0, 0.0)], 18)
    e.box("metal", (0, -0.36, 3.92), (0.24, 0.34, 0.2)).box("trim", (0, 0.45, 4.56), (0.2, 0.5, 0.05), rot=(0.07, 0, 0))
    e.tube("metal", (-0.5, -0.95, 4.34), (0.5, -0.95, 4.34), 0.06)
    e.build(root)
    empty("nozzle", (0, B, ez), bpy.data.objects["engine"])

    for side, s in (("L", -1), ("R", 1)):
        X = lambda x, y, z: V((x * s, y, z))
        # Fin, hinged at its leading edge: doubles as an airbrake.
        f = Part(f"fin_{side}", X(0.48, -0.95, 4.34))
        n = X(0.94, 0, -0.34)
        lean = lambda y, z: X(0.48 + (z - 4.34) * 0.36, y, z)
        f.slab("trim", [lean(-0.8, 4.32), lean(-1.42, 4.32), lean(-1.72, 5.27), lean(-1.42, 5.27)], 0.05, n)
        f.slab("stripe", [lean(-1.0, 4.64), lean(-1.52, 4.78), lean(-1.57, 4.95), lean(-1.08, 4.81)], 0.06, n)
        f.build(root)

        # Leg. hip -> knee -> ankle.
        hip, knee, ankle = X(0.56, -0.08, 2.6), X(0.76, 0.4, 1.55), X(0.9, 0.0, 0.42)
        t = Part(f"thigh_{side}", hip)
        t.tube("shell", hip - X(0.02, 0, 0), hip + X(0.2, 0, 0), 0.17, sides=14)
        for dx in (-0.075, 0.075):
            t.tube("metal", hip + X(dx + 0.08, 0, 0), knee + X(dx, 0, 0), 0.055, 0.05, 8)
        t.box("shell", hip.lerp(knee, 0.42) + X(0.12, 0.05, 0), (0.09, 0.27, 0.62), rot=(-0.42, 0, 0), bevel=0.04, taper=0.8)
        top = hip.lerp(knee, 0.45) + X(0.08, -0.2, 0)
        t.box("metal", hip.lerp(knee, 0.45) + X(0.06, -0.1, 0), (0.1, 0.26, 0.1))
        ob = t.build(root)
        empty(f"shock_top_{side}", top, ob)

        k = Part(f"shin_{side}", knee)
        k.tube("shell", knee - X(0.13, 0, 0), knee + X(0.14, 0, 0), 0.16, sides=14)
        for dx in (-0.06, 0.06):
            k.tube("metal", knee + X(dx, 0, 0), ankle + X(dx, 0, 0), 0.055, 0.05, 8)
        k.box("shell", knee.lerp(ankle, 0.3) + X(0.09, 0.09, 0), (0.14, 0.08, 0.5), rot=(0.34, 0, 0), bevel=0.04, taper=1.3)
        # Stirrup hangs inboard, high enough on the shin for the pilot's leg to reach it.
        sm = knee.lerp(ankle, 0.42)
        stir = V((0.47 * s, sm.y - 0.02, sm.z))
        ob = k.build(root)
        empty(f"stirrup_at_{side}", stir, ob)
        empty(f"strut_at_{side}", sm, ob)
        # Telescoping strut: lets the stirrup follow the pilot when the machine over-reaches.
        Part(f"strut_{side}", sm).tube("metal", sm, stir, 0.035, sides=8).build(root)

        st = Part(f"stirrup_{side}", stir)
        st.box("metal", stir + V((0, 0.05, -0.03)), (0.22, 0.42, 0.05), bevel=0.015)
        st.build(root)

        # Hover skate: a chamfered pad with a dark grille underneath.
        a = Part(f"skate_{side}", ankle)
        a.tube("metal", ankle - X(0.13, 0, 0), ankle + X(0.13, 0, 0), 0.1, sides=12)
        a.box("metal", ankle + V((0, -0.02, -0.1)), (0.24, 0.42, 0.14))
        a.box("shell", (0.9 * s, 0.05, 0.23), (0.62, 1.1, 0.15), taper=0.72, bevel=0.03)
        a.box("shell", (0.9 * s, 0.05, 0.135), (0.7, 1.2, 0.07), bevel=0.02)
        a.box("dark", (0.9 * s, 0.05, 0.075), (0.52, 1.0, 0.07), bevel=0.02)
        a.box("glow", (0.9 * s, -0.53, 0.23), (0.32, 0.05, 0.09), bevel=0)
        bot = ankle + X(0.08, -0.24, 0.02)
        a.box("metal", ankle + X(0.05, -0.17, -0.02), (0.1, 0.24, 0.1))
        ob = a.build(root)
        empty(f"shock_bottom_{side}", bot, ob)
        empty(f"heel_{side}", (0.9 * s, -0.55, 0.2), ob)

        # Shock: body and rod slide past each other, the coil is stretched to fit.
        L = (bot - top).length
        d = (bot - top).normalized()
        Part(f"shock_body_{side}", top).tube("dark", top, top + d * L * 0.62, 0.065).tube("metal", top + d * 0.03, top + d * 0.09, 0.155, sides=12).build(root)
        Part(f"shock_rod_{side}", bot).tube("metal", bot, bot - d * L * 0.62, 0.035, sides=8).tube("metal", bot - d * 0.09, bot - d * 0.03, 0.155, sides=12).build(root)
        Part(f"shock_coil_{side}", top).coil("stripe", top + d * 0.08, bot - d * 0.08, 0.115, 0.028, 7).build(root)

        # Arm. shoulder -> elbow -> wrist, with the big shield pod on the forearm.
        sh, el, wr = X(0.84, -0.2, 3.64), X(1.2, -0.34, 2.98), X(1.24, 0.3, 2.5)
        u = Part(f"upperarm_{side}", sh)
        u.tube("shell", sh - X(0, 0.14, 0), sh + X(0, 0.14, 0), 0.13, sides=12).box("metal", sh.lerp(el, 0.5), (0.12, 0.15, 0.62), rot=(-0.2, -0.5 * s, 0), bevel=0.03)
        u.build(root)
        g = Part(f"forearm_{side}", el)
        g.tube("shell", el - X(0.11, 0, 0), el + X(0.11, 0, 0), 0.12, sides=12).tube("metal", el, wr, 0.07, 0.06)
        ax = (wr - el).normalized()
        g.slab("shell", [el + X(0.17, 0, 0) + ax * u_ + V((0, 0.6, 0.8)) * w_ for u_, w_ in
                         [(-0.18, 0.05), (0.0, 0.24), (0.45, 0.31), (0.85, 0.22), (1.25, -0.06), (0.9, -0.24), (0.4, -0.28), (0.0, -0.18)]], 0.09, X(1, 0, 0))
        g.slab("trim", [el + X(0.2, 0, 0) + ax * u_ + V((0, 0.6, 0.8)) * w_ for u_, w_ in [(0.1, 0.19), (0.45, 0.24), (0.85, 0.17), (0.75, 0.05), (0.1, 0.05)]], 0.08, X(1, 0, 0))
        ob = g.build(root)
        empty(f"lever_at_{side}", el.lerp(wr, 0.55) - X(0.08, 0, 0), ob)
        w = Part(f"claw_{side}", wr)
        w.tube("shell", wr - X(0.09, 0, 0), wr + X(0.09, 0, 0), 0.09, sides=12)
        for dx, up in ((-0.06, 0.1), (0.06, 0.1), (0, -0.09)):
            m0 = wr + ax * 0.18 + V((dx, 0.6 * up, 0.8 * up))
            w.tube("metal", wr, m0, 0.04, sides=6).tube("metal", m0, wr + ax * 0.36 + V((dx * 0.8, 0.2 * up, 0.27 * up)), 0.035, 0.018, 6)
        w.build(root)

        # Pilot limbs.
        ph, pa = X(0.15, 0.04, 2.36), stir + V((0, 0, 0.1))
        pk = two_bone(ph, pa, (0.15 * s, 1, 0), 0.72, 0.72)
        Part(f"pilot_thigh_{side}", ph).limb("suit", ph, pk, 0.13, 0.085).build(root)
        ps = Part(f"pilot_shin_{side}", pk).limb("suit", pk, pa, 0.085, 0.05, 1.3)
        ps.lathe("stripe", pk + V((0, 0.05, 0.05)), pk + V((0, 0.12, 0.02)), [(0, 0.075), (0.6, 0.06), (1, 0)], 10).build(root)
        Part(f"pilot_foot_{side}", pa).box("suit", pa + V((0, 0.08, -0.055)), (0.12, 0.34, 0.09), taper=0.75).build(root)
        psh, grip = X(0.3, 0.01, 3.27), X(0.7, 0.36, 2.86)
        pe = two_bone(psh, grip, (0.5 * s, -0.7, -0.6), 0.5, 0.47)
        Part(f"pilot_upperarm_{side}", psh).limb("suit", psh, pe, 0.085, 0.06).build(root)
        Part(f"pilot_forearm_{side}", pe).limb("suit", pe, grip, 0.06, 0.045, 1.2).build(root)
        Part(f"pilot_hand_{side}", grip).box("stripe", grip, (0.11, 0.13, 0.13), bevel=0.03).tube("dark", grip - V((0, 0, 0.12)), grip + V((0, 0, 0.12)), 0.025, sides=8).build(root)
        # Control link from the pilot's grip to the machine's forearm, stretched to fit.
        lev = el.lerp(wr, 0.55) - X(0.08, 0, 0)
        Part(f"link_{side}", grip).tube("metal", grip, lev, 0.025, sides=6).build(root)


# ---------------------------------------------------------------- B: Heavy
def thruster_box(root, name, nozzle, at, k):
    """B's square booster at scale k. Hinged a little ahead of its middle."""
    at = V(at)
    W = lambda y, z=0.0: at + V((0, y * k, z * k))
    S = lambda *v: tuple(c * k for c in v)
    d = Part(name, W(0.12))
    d.box("shell", at, S(0.74, 0.86, 0.6), bevel=0.07 * k)
    d.box("trim", W(-0.44), S(0.8, 0.1, 0.66), bevel=0.04 * k)
    d.box("dark", W(-0.47), S(0.62, 0.08, 0.48), bevel=0)
    for z in (-0.16, -0.05, 0.06, 0.17):
        d.box("metal", W(-0.52, z), S(0.6, 0.07, 0.035), rot=(0.5, 0, 0), bevel=0)
    d.box("dark", W(0.45), S(0.5, 0.06, 0.36), bevel=0)
    empty(nozzle, W(-0.5), d.build(root))


def build_b():
    """Low, wide, armoured. No overhead engine: thrust comes from two boxes at the hips."""
    root = start("frame_b", COLORS_B)
    face_back = Matrix.Rotation(math.pi / 2, 4, "X")

    p = Part("pelvis", (0, 0, 2.2))
    p.box("metal", (0, -0.22, 2.2), (0.9, 0.26, 0.26)).tube("metal", (-0.52, -0.06, 2.2), (0.52, -0.06, 2.2), 0.14)
    p.box("shell", (0, -0.42, 2.26), (0.66, 0.16, 0.56), bevel=0.06)
    p.number("dark", "44", Matrix.Translation((0, -0.505, 2.26)) @ face_back, 0.42)
    p.lathe("suit", (0, 0.05, 1.98), (0, 0.05, 2.36), [(0, 0), (0.1, 0.14), (0.45, 0.24), (1, 0.18)], 12)
    for s in (-1, 1):
        p.box("shell", (0.52 * s, -0.28, 2.32), (0.36, 0.34, 0.26), rot=(0, 0.3 * s, 0), bevel=0.06)
        p.tube("metal", (0.45 * s, -0.32, 2.2), (1.24 * s, -0.5, 1.78), 0.08)
    p.build(root)

    c = Part("chest", (0, 0, 2.36))
    c.box("metal", (0, -0.34, 2.75), (0.34, 0.16, 0.85)).box("dark", (0, -0.36, 3.1), (0.75, 0.24, 0.3))
    c.box("metal", (0, -0.28, 3.42), (1.7, 0.26, 0.22))
    # Armoured hunch over the pilot's head.
    c.box("metal", (0, -0.12, 3.86), (0.66, 0.62, 0.16), taper=0.8).tube("dark", (-0.3, -0.2, 3.9), (0.3, -0.2, 3.9), 0.17)
    for s in (-1, 1):
        c.box("shell", (0.47 * s, -0.06, 3.84), (0.42, 0.72, 0.34), rot=(0, 0.28 * s, 0), bevel=0.09, taper=0.8)
        c.box("shell", (0.84 * s, -0.14, 3.64), (0.4, 0.66, 0.36), rot=(0, 0.5 * s, 0), bevel=0.09, taper=0.8)
        c.box("metal", (0.42 * s, 0.1, 3.6), (0.12, 0.3, 0.34)).tube("metal", (0.8 * s, -0.2, 3.32), (1.08 * s, -0.2, 3.32), 0.19, sides=14)
        c.box("metal", (1.1 * s, 0.02, 3.44), (0.1, 0.44, 0.16))
    # Pilot's body. Yellow armour on the FRONT only.
    c.lathe("suit", (0, 0.05, 2.3), (0, 0.03, 3.2), [(0, 0.165), (0.12, 0.17), (0.45, 0.25), (0.68, 0.3), (0.82, 0.27), (0.93, 0.13), (1, 0.1)], 14)
    c.tube("suit", (-0.34, 0.03, 2.99), (0.34, 0.03, 2.99), 0.125)
    for s in (-1, 1):
        c.box("shell", (0.12 * s, 0.29, 2.93), (0.21, 0.1, 0.2), rot=(-0.1, 0, 0.25 * -s), bevel=0.03)
        c.box("shell", (0.075 * s, 0.29, 2.75), (0.13, 0.08, 0.11), rot=(0, 0, 0.15 * -s), bevel=0.02)
        c.box("shell", (0.065 * s, 0.265, 2.62), (0.11, 0.08, 0.1), rot=(0, 0, 0.15 * -s), bevel=0.02)
    c.build(root)

    m = Part("booster_mount", (0, -0.4, 3.5))
    m.box("metal", (0, -0.46, 3.55), (0.9, 0.16, 0.12), bevel=0.02).box("metal", (0, -0.6, 3.62), (0.05, 0.42, 0.2), bevel=0.01)
    m.tube("dark", (-0.5, -0.69, 3.7), (0.5, -0.69, 3.7), 0.06, sides=8)
    ob = m.build(root)
    ob.parent = bpy.data.objects["chest"]
    ob.location = m.pivot - ob.parent.location

    # Blocky helmet with a lit visor.
    h = Part("pilot_head", (0, 0.03, 3.16))
    h.box("suit", (0, 0.03, 3.42), (0.4, 0.46, 0.42), bevel=0.09, taper=0.85).box("dark", (0, 0.2, 3.25), (0.26, 0.2, 0.16), bevel=0.04)
    h.box("glow", (0, 0.26, 3.42), (0.32, 0.05, 0.07), bevel=0).box("suit", (0, 0.24, 3.52), (0.36, 0.12, 0.08), bevel=0.02)
    h.build(root)

    for side, s in (("L", -1), ("R", 1)):
        X = lambda x, y, z: V((x * s, y, z))
        out = Matrix(((0, 0, s, 0), (s, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))   # text facing outward

        # Shoulder plate: hinged at its front edge, swings open as an airbrake.
        f = Part(f"fin_{side}", X(1.2, 0.24, 3.4))
        f.box("trim", X(1.25, -0.16, 3.36), (0.12, 0.84, 0.84), bevel=0.04)
        for y in (-0.48, 0.16):
            for z in (3.04, 3.68):
                f.tube("dark", X(1.3, y, z), X(1.33, y, z), 0.035, sides=6)
        f.build(root)

        # Thrusters stay level and tilt to steer thrust: a big one at each hip, and a
        # smaller pair side by side behind the pilot's neck.
        thruster_box(root, f"pod_{side}", f"nozzle_{side}", X(1.32, -0.62, 1.74), 1.0)
        thruster_box(root, f"booster_{side}", f"booster_nozzle_{side}", X(0.31, -0.78, 3.7), 0.74)

        hip, knee, ankle = X(0.52, -0.06, 2.2), X(0.88, 0.32, 1.36), X(1.05, -0.02, 0.5)
        t = Part(f"thigh_{side}", hip)
        t.tube("metal", hip - X(0.04, 0, 0), hip + X(0.2, 0, 0), 0.19, sides=14)
        t.box("metal", hip.lerp(knee, 0.5) + X(0.05, 0, 0), (0.17, 0.2, 0.86), rot=(-0.42, -0.4 * s, 0), bevel=0.03)
        t.box("shell", hip.lerp(knee, 0.5) + X(0.15, 0.12, 0), (0.2, 0.34, 0.62), rot=(-0.42, -0.4 * s, 0), bevel=0.06, taper=0.85)
        top = hip.lerp(knee, 0.4) + X(0.08, -0.2, 0)
        t.box("metal", hip.lerp(knee, 0.4) + X(0.06, -0.1, 0), (0.12, 0.26, 0.12))
        ob = t.build(root)
        empty(f"shock_top_{side}", top, ob)

        k = Part(f"shin_{side}", knee)
        k.tube("metal", knee - X(0.16, 0, 0), knee + X(0.18, 0, 0), 0.18, sides=14)
        k.box("metal", knee.lerp(ankle, 0.5), (0.18, 0.18, 0.84), rot=(0.37, -0.19 * s, 0), bevel=0.03)
        k.box("shell", knee.lerp(ankle, 0.5) + X(0.12, 0.13, -0.02), (0.44, 0.24, 0.66), rot=(0.37, -0.19 * s, 0), bevel=0.07, taper=0.82)
        k.box("shell", knee.lerp(ankle, 0.56) + X(0.2, -0.17, 0), (0.16, 0.3, 0.52), rot=(0.37, -0.19 * s, 0), bevel=0.05, taper=0.9)
        sm = knee.lerp(ankle, 0.66)
        stir = V((0.68 * s, sm.y + 0.02, sm.z))
        ob = k.build(root)
        empty(f"stirrup_at_{side}", stir, ob)
        empty(f"strut_at_{side}", sm, ob)
        Part(f"strut_{side}", sm).tube("metal", sm, stir, 0.045, sides=8).build(root)
        Part(f"stirrup_{side}", stir).box("metal", stir + V((0, 0.05, -0.03)), (0.26, 0.46, 0.06), bevel=0.015).build(root)

        a = Part(f"skate_{side}", ankle)
        a.tube("metal", ankle - X(0.17, 0, 0), ankle + X(0.17, 0, 0), 0.12, sides=12).box("metal", ankle + V((0, -0.02, -0.1)), (0.34, 0.5, 0.16))
        ax_, ay = 1.05 * s, 0.03
        a.box("shell", (ax_, ay, 0.29), (0.9, 1.3, 0.2), taper=0.7, bevel=0.04).box("shell", (ax_, ay, 0.17), (1.0, 1.42, 0.08), bevel=0.025)
        a.box("dark", (ax_, ay, 0.085), (0.78, 1.2, 0.11), bevel=0.03).box("glow", (ax_, ay - 0.66, 0.27), (0.46, 0.05, 0.1), bevel=0)
        bot = ankle + X(0.08, -0.26, 0.0)
        a.box("metal", ankle + X(0.06, -0.18, -0.03), (0.12, 0.26, 0.12))
        ob = a.build(root)
        empty(f"shock_bottom_{side}", bot, ob)
        empty(f"heel_{side}", (ax_, ay - 0.69, 0.25), ob)
        L, n = (bot - top).length, (bot - top).normalized()
        Part(f"shock_body_{side}", top).tube("dark", top, top + n * L * 0.62, 0.085).tube("metal", top + n * L * 0.55, top + n * L * 0.62, 0.105).build(root)
        Part(f"shock_rod_{side}", bot).tube("metal", bot, bot - n * L * 0.62, 0.045, sides=8).build(root)

        # Arm with the slab shield. Hazard stripes low, number high.
        sh, el, wr = X(1.0, -0.2, 3.32), X(1.42, -0.36, 2.68), X(1.46, 0.3, 2.2)
        u = Part(f"upperarm_{side}", sh)
        u.tube("metal", sh - X(0, 0.17, 0), sh + X(0, 0.17, 0), 0.16, sides=12).box("metal", sh.lerp(el, 0.5), (0.17, 0.2, 0.68), rot=(-0.2, -0.56 * s, 0), bevel=0.03)
        u.build(root)
        g = Part(f"forearm_{side}", el)
        g.tube("metal", el - X(0.13, 0, 0), el + X(0.13, 0, 0), 0.15, sides=12).box("metal", el.lerp(wr, 0.5), (0.18, 0.18, 0.74), rot=(-0.94, 0, 0), bevel=0.03)
        ax = (wr - el).normalized()
        wd = V((0, 0.588, 0.809))
        P = lambda u_, w_, o: V((el.x + o * s, 0, 0)) + V((0, el.y, el.z)) + ax * u_ + wd * w_
        g.slab("shell", [P(a_, b_, 0.28) for a_, b_ in [(-0.4, 0.05), (-0.2, 0.34), (0.35, 0.46), (0.85, 0.4), (1.2, 0.12), (1.15, -0.2), (0.8, -0.38), (0.1, -0.42), (-0.25, -0.3)]], 0.16, X(1, 0, 0))
        g.slab("shell", [P(a_, b_, 0.38) for a_, b_ in [(-0.24, 0.05), (-0.1, 0.24), (0.32, 0.34), (0.8, 0.29), (1.05, 0.08), (1.0, -0.14), (0.72, -0.27), (0.1, -0.3), (-0.14, -0.21)]], 0.06, X(1, 0, 0))
        for q in range(3):
            u0 = 0.56 + q * 0.15
            g.slab("dark", [P(u0, -0.24, 0.415), P(u0 + 0.075, -0.24, 0.415), P(u0 + 0.215, 0.24, 0.415), P(u0 + 0.14, 0.24, 0.415)], 0.02, X(1, 0, 0))
        g.number("dark", "44", Matrix.Translation(P(0.17, 0.02, 0.415)) @ out, 0.4)
        lev = el.lerp(wr, 0.55) - X(0.12, 0, 0)
        ob = g.build(root)
        empty(f"lever_at_{side}", lev, ob)
        w = Part(f"claw_{side}", wr)
        w.box("dark", wr + ax * 0.1, (0.26, 0.24, 0.24), rot=(-0.63, 0, 0), bevel=0.05)
        for dx in (-0.08, 0.08):
            w.box("metal", wr + ax * 0.27 + V((dx, 0, 0)), (0.1, 0.22, 0.2), rot=(-0.63, 0, 0), bevel=0.03)
        w.build(root)

        ph, pa = X(0.16, 0.06, 2.1), stir + V((0, 0, 0.11))
        pk = two_bone(ph, pa, (0.15 * s, 1, 0), 0.76, 0.76)
        Part(f"pilot_thigh_{side}", ph).limb("suit", ph, pk, 0.155, 0.105).build(root)
        ps = Part(f"pilot_shin_{side}", pk).limb("suit", pk, pa, 0.105, 0.065, 1.3)
        ps.lathe("shell", pk + V((0, 0.07, 0.04)), pk + V((0, 0.16, 0.01)), [(0, 0.1), (0.6, 0.08), (1, 0)], 10).build(root)
        Part(f"pilot_foot_{side}", pa).box("suit", pa + V((0, 0.08, -0.06)), (0.15, 0.38, 0.11), taper=0.75).build(root)
        psh, grip = X(0.35, 0.03, 2.99), X(0.8, 0.42, 2.6)
        pe = two_bone(psh, grip, (0.5 * s, -0.7, -0.6), 0.54, 0.5)
        Part(f"pilot_upperarm_{side}", psh).limb("suit", psh, pe, 0.115, 0.08).build(root)
        Part(f"pilot_forearm_{side}", pe).limb("suit", pe, grip, 0.08, 0.06, 1.2).build(root)
        Part(f"pilot_hand_{side}", grip).box("shell", grip, (0.14, 0.16, 0.16), bevel=0.04).tube("dark", grip - V((0, 0, 0.14)), grip + V((0, 0, 0.14)), 0.03, sides=8).build(root)
        Part(f"link_{side}", grip).tube("metal", grip, lev, 0.035, sides=6).build(root)


# ---------------------------------------------------------------- A: Medium
def build_a():
    """Between the other two in height. Twin engines either side of the head, claw shields."""
    root = start("frame_a", COLORS_A)
    face_back = Matrix.Rotation(math.pi / 2, 4, "X")

    p = Part("pelvis", (0, 0, 2.35))
    p.box("metal", (0, -0.21, 2.35), (0.8, 0.2, 0.18)).tube("metal", (-0.5, -0.06, 2.35), (0.5, -0.06, 2.35), 0.12)
    p.box("shell", (0, -0.37, 2.38), (0.5, 0.18, 0.4), bevel=0.04)
    p.number("trim", "07", Matrix.Translation((0, -0.465, 2.38)) @ face_back, 0.36)
    p.lathe("dark", (0, 0.04, 2.08), (0, 0.04, 2.24), [(0, 0), (0.3, 0.14), (1, 0.2)], 12)
    p.lathe("suit", (0, 0.04, 2.2), (0, 0.04, 2.5), [(0, 0.19), (0.35, 0.222), (1, 0.155)], 12)
    p.build(root)

    c = Part("chest", (0, 0, 2.5))
    c.box("metal", (0, -0.3, 2.9), (0.2, 0.12, 0.8)).box("dark", (0, -0.3, 3.24), (0.42, 0.2, 0.24))
    c.box("metal", (0, -0.29, 3.45), (1.5, 0.2, 0.17), bevel=0.05)
    for s in (-1, 1):
        c.tube("metal", (0.08 * s, -0.3, 2.62), (0.5 * s, -0.27, 3.4), 0.045)
        c.box("metal", (0.6 * s, -0.3, 3.55), (0.2, 0.36, 0.16)).tube("metal", (0.7 * s, -0.2, 3.36), (1.0 * s, -0.2, 3.36), 0.16, sides=14)
        c.box("shell", (0.97 * s, -0.2, 3.5), (0.34, 0.5, 0.17), rot=(0, 0.32 * s, 0), bevel=0.06, taper=0.8)
        c.box("shell", (1.13 * s, -0.2, 3.38), (0.08, 0.44, 0.22), rot=(0, 0.3 * s, 0), bevel=0.03)
    # Pilot's body: cream suit, dark flanks, red shoulder flashes.
    c.lathe("suit", (0, 0.04, 2.42), (0, 0.02, 3.28), [(0, 0.15), (0.12, 0.15), (0.45, 0.215), (0.68, 0.255), (0.82, 0.23), (0.93, 0.095), (1, 0.07)], 14)
    c.tube("suit", (-0.29, 0.02, 3.09), (0.29, 0.02, 3.09), 0.1)
    for s in (-1, 1):
        c.box("dark", (0.2 * s, 0.05, 2.76), (0.07, 0.2, 0.34), rot=(0, 0.12 * s, 0), bevel=0.02)
        c.box("stripe", (0.27 * s, 0.03, 3.19), (0.16, 0.13, 0.04), rot=(0, 0.45 * s, 0), bevel=0.015)
    c.build(root)

    # Smooth helmet, dark face, pointed chin guard, one red stripe over the top.
    h = Part("pilot_head", (0, 0.02, 3.26))
    h.lathe("suit", (0, -0.01, 3.24), (0, -0.01, 3.72), [(0, 0), (0.1, 0.1), (0.4, 0.185), (0.72, 0.18), (0.92, 0.1), (1, 0)], 14)
    h.slab("dark", [(-0.14, 0.15, 3.56), (0.14, 0.15, 3.56), (0.1, 0.21, 3.42), (0, 0.25, 3.34), (-0.1, 0.21, 3.42)], 0.06, (0, 0.9, 0.35))
    for s in (-1, 1):
        h.slab("suit", [(0.15 * s, 0.1, 3.5), (0.13 * s, 0.2, 3.4), (0.015 * s, 0.31, 3.27), (0.09 * s, 0.12, 3.3)], 0.04, (0.8 * s, 0.6, 0))
        h.tube("stripe", (0.17 * s, -0.02, 3.5), (0.205 * s, -0.02, 3.5), 0.06, sides=10)
    h.slab("stripe", [(0, 0.19, 3.58), (0, 0.13, 3.69), (0, 0.0, 3.745), (0, -0.12, 3.7), (0, -0.2, 3.56), (0, -0.16, 3.54), (0, 0.15, 3.55)], 0.07, (1, 0, 0))
    h.build(root)

    for side, s in (("L", -1), ("R", 1)):
        X = lambda x, y, z: V((x * s, y, z))
        out = Matrix(((0, 0, s, 0), (s, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))   # text facing outward

        # Engine: each has its own gimbal, so they can tilt against each other in a turn.
        e = Part(f"engine_{side}", X(0.62, -0.3, 3.66))
        a0, b0 = X(0.62, 0.9, 3.99), X(0.62, -1.7, 3.99)
        e.lathe("trim", a0, b0, [(0.02, 0.25), (0, 0.29), (0.015, 0.325), (0.13, 0.375), (0.13, 0.3)], 18)
        e.lathe("dark", a0, b0, [(0.012, 0.0), (0.012, 0.275)], 18)
        e.lathe("shell", a0, b0, [(0.125, 0.34), (0.13, 0.385), (0.3, 0.415), (0.52, 0.41), (0.52, 0.35)], 18)
        e.lathe("trim", a0, b0, [(0.52, 0.35), (0.52, 0.405), (0.61, 0.395), (0.61, 0.34)], 18)
        e.lathe("shell", a0, b0, [(0.61, 0.34), (0.61, 0.4), (0.82, 0.355), (0.82, 0.3)], 18)
        e.lathe("metal", a0, b0, [(0.82, 0.3), (0.82, 0.335), (0.9, 0.35), (1, 0.33), (1, 0.29), (0.94, 0.27)], 18)
        e.lathe("dark", a0, b0, [(0.95, 0.0), (0.952, 0.28)], 18)
        e.box("metal", X(0.62, -0.3, 3.62), (0.2, 0.3, 0.12)).box("trim", X(1.02, -0.1, 3.99), (0.04, 1.2, 0.09), bevel=0.01)
        ob = e.build(root)
        empty(f"nozzle_{side}", b0, ob)

        # Swept tail fin on top of its engine. Turns broadside as an airbrake.
        f = Part(f"fin_{side}", X(0.66, -1.0, 4.3))
        L = lambda y, z: X(0.66 + (z - 4.3) * 0.3, y, z)
        nrm = X(0.96, 0, -0.29)
        f.slab("trim", [L(-1.0, 4.28), L(-1.55, 4.28), L(-1.8, 4.58), L(-1.3, 4.58)], 0.05, nrm)
        f.slab("shell", [L(-1.3, 4.58), L(-1.8, 4.58), L(-2.0, 4.82), L(-1.54, 4.82)], 0.05, nrm)
        f.build(root)

        hip, knee, ankle = X(0.5, -0.06, 2.35), X(0.82, 0.36, 1.5), X(1.0, -0.02, 0.45)
        t = Part(f"thigh_{side}", hip)
        t.tube("metal", hip - X(0.03, 0, 0), hip + X(0.17, 0, 0), 0.15, sides=14)
        for dx in (-0.055, 0.065):
            t.tube("metal", hip + X(dx + 0.06, 0, 0), knee + X(dx, 0, 0), 0.055, 0.05, 8)
        t.box("shell", hip.lerp(knee, 0.48) + X(0.08, 0.12, 0), (0.17, 0.12, 0.66), rot=(-0.46, -0.36 * s, 0), bevel=0.035, taper=0.8)
        top = hip.lerp(knee, 0.62) + X(0.17, -0.2, 0)
        t.box("metal", hip.lerp(knee, 0.62) + X(0.12, -0.1, 0), (0.14, 0.26, 0.1))
        ob = t.build(root)
        empty(f"shock_top_{side}", top, ob)

        k = Part(f"shin_{side}", knee)
        k.tube("trim", knee - X(0.14, 0, 0), knee + X(0.16, 0, 0), 0.17, sides=16).tube("metal", knee + X(0.16, 0, 0), knee + X(0.18, 0, 0), 0.1, sides=14)
        for dx in (-0.055, 0.055):
            k.tube("metal", knee + X(dx, 0, 0), ankle + X(dx, 0, 0), 0.06, 0.05, 8)
        k.box("metal", knee.lerp(ankle, 0.35) + X(0.03, 0.06, 0), (0.2, 0.1, 0.5), rot=(0.35, -0.17 * s, 0), bevel=0.035, taper=1.2)
        sm = knee.lerp(ankle, 0.68)
        stir = V((0.62 * s, sm.y, sm.z))
        ob = k.build(root)
        empty(f"stirrup_at_{side}", stir, ob)
        empty(f"strut_at_{side}", sm, ob)
        Part(f"strut_{side}", sm).tube("metal", sm, stir, 0.038, sides=8).build(root)
        Part(f"stirrup_{side}", stir).box("metal", stir + V((0, 0.05, -0.03)), (0.22, 0.42, 0.05), bevel=0.015).build(root)

        # Skate: eight-sided pad, wider than it is tall.
        a = Part(f"skate_{side}", ankle)
        a.tube("metal", ankle - X(0.15, 0, 0), ankle + X(0.15, 0, 0), 0.1, sides=12).box("metal", ankle + V((0, -0.02, -0.1)), (0.26, 0.44, 0.14))
        oct_ = lambda kx, ky, z: [V((1.0 * s + x * kx, 0.04 + y * ky, z)) for x, y in ((0.55, 1), (1, 0.5), (1, -0.5), (0.55, -1), (-0.55, -1), (-1, -0.5), (-1, 0.5), (-0.55, 1))]
        a.loft("trim", [oct_(0.38, 0.6, 0.12), oct_(0.42, 0.64, 0.15), oct_(0.42, 0.64, 0.19), oct_(0.24, 0.42, 0.33)])
        a.loft("dark", [oct_(0.28, 0.46, 0.04), oct_(0.35, 0.55, 0.13)]).box("glow", (1.0 * s, -0.56, 0.215), (0.3, 0.07, 0.07), bevel=0)
        bot = ankle + X(0.17, -0.24, 0.0)
        a.box("metal", ankle + X(0.13, -0.16, -0.04), (0.16, 0.26, 0.1))
        ob = a.build(root)
        empty(f"shock_bottom_{side}", bot, ob)
        empty(f"heel_{side}", (1.0 * s, -0.62, 0.2), ob)
        # Shock with red ribbed bellows instead of a wire coil.
        D, d = (bot - top).length, (bot - top).normalized()
        Part(f"shock_body_{side}", top).tube("metal", top, top + d * D * 0.62, 0.05).tube("metal", top - d * 0.03, top + d * 0.07, 0.1, sides=12).build(root)
        Part(f"shock_rod_{side}", bot).tube("metal", bot, bot - d * D * 0.62, 0.035, sides=8).tube("metal", bot - d * 0.07, bot + d * 0.03, 0.08, sides=10).build(root)
        ribs = [(0.0, 0.06)]
        for q in range(5):
            ribs += [(0.2 * q + 0.02, 0.115), (0.2 * q + 0.14, 0.115), (0.2 * q + 0.2, 0.065)]
        Part(f"shock_coil_{side}", top).lathe("stripe", top + d * D * 0.1, top + d * D * 0.72, ribs, 12).build(root)

        # Arm. The shield ends in three claws.
        sh, el, wr = X(0.95, -0.2, 3.36), X(1.3, -0.34, 2.72), X(1.34, 0.3, 2.24)
        u = Part(f"upperarm_{side}", sh)
        u.tube("metal", sh - X(0, 0.14, 0), sh + X(0, 0.14, 0), 0.13, sides=12).box("metal", sh.lerp(el, 0.5), (0.14, 0.17, 0.62), rot=(-0.2, -0.5 * s, 0), bevel=0.03)
        u.build(root)
        g = Part(f"forearm_{side}", el)
        g.tube("metal", el - X(0.11, 0, 0), el + X(0.11, 0, 0), 0.13, sides=12).tube("dark", el, wr, 0.085, 0.07)
        ax = (wr - el).normalized()
        P = lambda u_, w_, o: V((el.x + o * s, el.y, el.z)) + ax * u_ + V((0, 0.6, 0.8)) * w_
        claws = [(-0.36, 0.02), (-0.2, 0.28), (0.2, 0.42), (0.7, 0.42), (1.32, 0.26), (1.02, 0.15), (1.42, -0.02), (1.02, -0.1), (1.26, -0.32), (0.75, -0.36), (0.2, -0.36), (-0.2, -0.22)]
        inner = [(-0.2, 0.02), (-0.1, 0.18), (0.2, 0.29), (0.66, 0.29), (0.92, 0.1), (0.9, -0.08), (0.7, -0.24), (0.2, -0.25), (-0.1, -0.15)]
        g.slab("shell", [P(a_, b_, 0.24) for a_, b_ in claws], 0.09, X(1, 0, 0)).slab("shell", [P(a_, b_, 0.31) for a_, b_ in inner], 0.06, X(1, 0, 0))
        g.number("trim", "07", Matrix.Translation(P(0.42, 0.02, 0.345)) @ out, 0.4)
        lev = el.lerp(wr, 0.55) - X(0.09, 0, 0)
        ob = g.build(root)
        empty(f"lever_at_{side}", lev, ob)
        w = Part(f"claw_{side}", wr)
        w.box("dark", wr + ax * 0.08, (0.18, 0.18, 0.2), rot=(-0.63, 0, 0), bevel=0.04)
        for dx in (-0.06, 0.0, 0.06):
            w.tube("metal", wr + ax * 0.15 + V((dx, 0.04, 0.05)), wr + ax * 0.36 + V((dx * 1.3, 0, 0)), 0.03, 0.018, 6)
        w.build(root)

        ph, pa = X(0.15, 0.05, 2.16), stir + V((0, 0, 0.1))
        pk = two_bone(ph, pa, (0.15 * s, 1, 0), 0.74, 0.74)
        q = Part(f"pilot_thigh_{side}", ph).limb("suit", ph, pk, 0.13, 0.085)
        side_n = X(1, 0, 0)
        q.slab("stripe", [ph.lerp(pk, 0.1) + side_n * 0.128 + V((0, 0.03, 0)), ph.lerp(pk, 0.1) + side_n * 0.128 - V((0, 0.03, 0)), ph.lerp(pk, 0.9) + side_n * 0.088 - V((0, 0.025, 0)), ph.lerp(pk, 0.9) + side_n * 0.088 + V((0, 0.025, 0))], 0.03, side_n).build(root)
        ps = Part(f"pilot_shin_{side}", pk).limb("suit", pk, pa, 0.085, 0.052, 1.3)
        ps.lathe("suit", pk + V((0, 0.05, 0.04)), pk + V((0, 0.13, 0.01)), [(0, 0.085), (0.6, 0.068), (1, 0)], 10)
        ps.tube("dark", pk.lerp(pa, 0.09), pk.lerp(pa, 0.2), 0.099, 0.103, 10).build(root)
        Part(f"pilot_foot_{side}", pa).box("suit", pa + V((0, 0.08, -0.055)), (0.12, 0.34, 0.09), taper=0.75).build(root)
        psh, grip = X(0.29, 0.02, 3.09), X(0.74, 0.38, 2.7)
        pe = two_bone(psh, grip, (0.5 * s, -0.7, -0.6), 0.5, 0.48)
        Part(f"pilot_upperarm_{side}", psh).limb("suit", psh, pe, 0.085, 0.06).build(root)
        Part(f"pilot_forearm_{side}", pe).limb("suit", pe, grip, 0.06, 0.045, 1.2).tube("stripe", pe.lerp(grip, 0.6), pe.lerp(grip, 0.85), 0.062, 0.056, 10).build(root)
        Part(f"pilot_hand_{side}", grip).box("suit", grip, (0.11, 0.13, 0.13), bevel=0.03).tube("dark", grip - V((0, 0, 0.12)), grip + V((0, 0, 0.12)), 0.025, sides=8).build(root)
        Part(f"link_{side}", grip).tube("metal", grip, lev, 0.028, sides=6).build(root)


def export(art, name):
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(art, "source", name + ".blend"))
    bpy.ops.export_scene.gltf(filepath=os.path.join(art, name + ".glb"), export_format="GLB", export_yup=True,
                              export_apply=True, export_animations=False, export_skins=False)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    os.makedirs(os.path.join(OUT, "source"), exist_ok=True)
    for key in [a for a in args if a in ("a", "b", "c")] or ["a", "b", "c"]:
        name = "frame_" + key
        if os.path.exists(os.path.join(OUT, "source", name + ".blend")) and "--force" not in args:
            print(f"SKIPPED {name}: the .blend exists. Add --force to throw it away and start over.")
            continue
        {"a": build_a, "b": build_b, "c": build_c}[key]()
        export(os.path.abspath(OUT), name)
        tris = {"pilot": 0, "machine": 0}
        for ob in bpy.data.objects:
            if ob.type == "MESH":
                ob.data.calc_loop_triangles()
                tris["pilot" if ob.name.startswith("pilot") else "machine"] += len(ob.data.loop_triangles)
        print("BUILT", name, len(bpy.data.objects), "objects, triangles", tris)
