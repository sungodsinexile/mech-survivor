"""Greybox scrapyard kit. Every piece lives in ONE file: art/source/scrapyard_kit.blend.

    blender --background --python tools/blender/build_scrapyard.py

Will not overwrite an existing .blend unless you add  -- --force. To export your own edits
use export_kit.py instead. Rules for pieces are in docs/SCRAPYARD_KIT.md.

Axes here: +X right, +Y forward, +Z up. Game metres, where a person is about 2.9 m tall, so
real objects are scaled up by about 1.6. Grid 4 m.
"""
import math
import os
import random
import sys
import bpy
import bmesh
from mathutils import Matrix, Vector as V, noise

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from build_frames import Part, two_bone, start   # noqa: E402  shared shape helpers

ART = os.path.abspath(os.path.join(HERE, "..", "..", "art"))
COLORS = {
    "steel": (0.20, 0.22, 0.25), "rust": (0.26, 0.10, 0.05), "hull": (0.16, 0.30, 0.32), "paint": (0.75, 0.68, 0.45),
    "dark": (0.03, 0.03, 0.035), "concrete": (0.42, 0.41, 0.39), "wood": (0.30, 0.20, 0.12), "cloth": (0.55, 0.45, 0.35),
    "mark": (0.85, 0.12, 0.25), "lamp": (1.0, 0.85, 0.6), "leaf": (0.12, 0.26, 0.10), "bark": (0.32, 0.30, 0.26),
}
R = random.Random(219)


class Piece(Part):
    """A Part whose materials all hang from one named empty, plus simple collision shapes.
    obstacle: rivals steer round it when it stands on a road."""
    shelf = [0.0, 0.0, 0.0]     # where the next piece goes in the .blend, for looking at

    def __init__(self, name, obstacle=False, detail=False):
        super().__init__(name, (0, 0, 0))
        self.obstacle, self.detail, self.cols = obstacle, detail, []

    def bar(self, mat, a, b, t=0.2, t2=None):
        a, b = V(a), V(b)
        q = (b - a).to_track_quat("Z", "Y").to_matrix().to_4x4()
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bm.transform(Matrix.Translation((a + b) / 2) @ q @ Matrix.Diagonal((t, t2 or t, (b - a).length, 1)))
        return self._add(mat, bm)

    def block(self, mat, c, s, rot=(0, 0, 0)):
        return self.box(mat, c, s, rot, bevel=0)

    def ribbed(self, mat, a, along, up, out, length, height, pitch=0.8, depth=0.12):
        """Corrugated sheet from corner a."""
        a, along, up, out = V(a), V(along), V(up), V(out)
        bm, n = bmesh.new(), max(1, round(length / pitch))
        p, prof = length / n, []
        for i in range(n):
            prof += [(i * p, 0), (i * p + p * 0.32, 0), (i * p + p * 0.5, 1), (i * p + p * 0.82, 1)]
        prof.append((length, 0))
        lo = [bm.verts.new(a + along * x - out * depth * d) for x, d in prof]
        hi = [bm.verts.new(a + along * x - out * depth * d + up * height) for x, d in prof]
        for i in range(len(prof) - 1):
            f = bm.faces.new((lo[i], lo[i + 1], hi[i + 1], hi[i]))
            f.normal_update()
            if f.normal.dot(out) < 0:
                f.normal_flip()
        return self._add(mat, bm)

    def mesh(self, mat, verts, faces, solid=True):
        bm = bmesh.new()
        vs = [bm.verts.new(V(v)) for v in verts]
        for f in faces:
            bm.faces.new([vs[i] for i in f])
        if solid:
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return self._add(mat, bm)

    # collision: always convex, so it is cheap and never catches a skate on detail
    def col(self, c, s, rot=(0, 0, 0)):
        m = Matrix.Translation(V(c)) @ (Matrix.Rotation(rot[2], 4, "Z") @ Matrix.Rotation(rot[1], 4, "Y") @ Matrix.Rotation(rot[0], 4, "X"))
        self.cols.append([m @ V((x * s[0] / 2, y * s[1] / 2, z * s[2] / 2)) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)])
        return self

    def col_points(self, pts):
        self.cols.append([V(p) for p in pts])
        return self

    def done(self):
        root = bpy.data.objects.new(self.name, None)
        root.empty_display_type, root.empty_display_size = "PLAIN_AXES", 2.0
        root["obstacle"], root["detail"] = self.obstacle, self.detail
        bpy.context.scene.collection.objects.link(root)
        lo, hi, tris = V((1e9,) * 3), V((-1e9,) * 3), 0
        for mat, bm in self.bms.items():
            bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
            me = bpy.data.meshes.new(f"{self.name}_{mat}")
            bm.to_mesh(me)
            bm.free()
            me.materials.append(bpy.data.materials[mat])
            me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
            me.set_sharp_from_angle(angle=math.radians(35))
            ob = bpy.data.objects.new(me.name, me)
            bpy.context.scene.collection.objects.link(ob)
            ob.parent = root
            for v in me.vertices:
                lo, hi = V(map(min, lo, v.co)), V(map(max, hi, v.co))
            me.calc_loop_triangles()
            tris += len(me.loop_triangles)
        for i, pts in enumerate(self.cols):
            bm = bmesh.new()
            for p in pts:
                bm.verts.new(p)
            hull = bmesh.ops.convex_hull(bm, input=bm.verts)
            junk = list({g for g in hull["geom_interior"] + hull["geom_unused"] if isinstance(g, bmesh.types.BMVert)})
            bmesh.ops.delete(bm, geom=junk, context="VERTS")
            me = bpy.data.meshes.new(f"{self.name}_c{i}-convcolonly")
            bm.to_mesh(me)
            bm.free()
            ob = bpy.data.objects.new(me.name, me)
            ob.display_type = "WIRE"
            bpy.context.scene.collection.objects.link(ob)
            ob.parent = root
        # lay pieces out on a shelf so they can all be seen
        w, d = hi.x - lo.x, hi.y - lo.y
        s = Piece.shelf
        if s[0] + w > 150:
            s[0], s[1], s[2] = 0.0, s[1] + s[2] + 8, 0.0
        root.location = (s[0] - lo.x, -s[1] - hi.y, 0)
        s[0] += w + 6
        s[2] = max(s[2], d)
        print(f"PIECE {self.name:16s} {w:5.1f} x {d:5.1f} x {hi.z - lo.z:5.1f} m  {tris:5d} tris  {len(self.cols)} col")


def rnd(a, b):
    return R.uniform(a, b)


# ------------------------------------------------------------------ containers and scrap
def container(name, length):
    p, h = Piece(name, obstacle=True), length / 2
    for s in (-1, 1):
        p.ribbed("hull", (1.9 * s, -h + 0.2, 0.35), (0, 1, 0), (0, 0, 1), (s, 0, 0), length - 0.4, 3.35)
        p.block("steel", (1.85 * s, 0, 0.2), (0.3, length, 0.4)).block("steel", (1.88 * s, 0, 3.85), (0.24, length, 0.3))
        for e in (-1, 1):
            p.block("steel", (1.85 * s, (h - 0.15) * e, 2), (0.3, 0.3, 4))
    p.ribbed("hull", (-1.75, h - 0.1, 0.35), (1, 0, 0), (0, 0, 1), (0, 1, 0), 3.5, 3.35)
    p.block("rust", (0, 0, 3.9), (3.6, length - 0.2, 0.14))
    p.block("hull", (0, -h + 0.14, 2), (3.5, 0.12, 3.4)).block("dark", (0, -h + 0.07, 2), (0.06, 0.03, 3.4))
    for x in (-1.15, -0.45, 0.45, 1.15):
        p.bar("steel", (x, -h + 0.03, 0.4), (x, -h + 0.03, 3.6), 0.09)
    p.block("steel", (0, h - 0.15, 3.85), (3.6, 0.24, 0.3)).block("steel", (0, h - 0.15, 0.2), (3.6, 0.24, 0.4)).block("steel", (0, -h + 0.15, 3.85), (3.6, 0.24, 0.3)).block("steel", (0, -h + 0.15, 0.2), (3.6, 0.24, 0.4))
    p.col((0, 0, 2), (4, length, 4)).done()


def bale():
    p = Piece("bale", obstacle=True)
    n, vs, fs = 5, [], []
    idx = {}
    for a in range(3):
        for sgn in (-1, 1):
            for i in range(n):
                for j in range(n):
                    q = []
                    for di, dj in ((0, 0), (1, 0), (1, 1), (0, 1)):
                        c = [0, 0, 0]
                        c[a], c[(a + 1) % 3], c[(a + 2) % 3] = sgn * 1.95, ((i + di) / n - 0.5) * 3.9, ((j + dj) / n - 0.5) * 3.9
                        k = tuple(round(x, 3) for x in c)
                        if k not in idx:
                            idx[k] = len(vs)
                            vs.append(V(c) * (1 + noise.noise(V(c) * 1.7) * 0.09) + V((0, 0, 2)))
                        q.append(idx[k])
                    fs.append(q)
    p.mesh("rust", vs, fs)
    for i in range(16):
        a, s = R.choice((0, 1)), R.choice((-1, 1))
        c = [rnd(-1.4, 1.4), rnd(-1.4, 1.4), rnd(0.5, 3.5)]
        c[a] = 1.96 * s
        size = [rnd(0.5, 1.5), rnd(0.5, 1.5), rnd(0.2, 0.7)]
        size[a] = 0.14
        p.block(R.choice(("hull", "steel", "paint", "steel")), c, size, (rnd(-0.3, 0.3) if a == 0 else 0, rnd(-0.3, 0.3) if a else 0, 0))
    for z in (1.0, 3.0):
        for s in (-1, 1):
            p.block("dark", (2.03 * s, 0, z), (0.05, 4.1, 0.1)).block("dark", (0, 2.03 * s, z), (4.1, 0.05, 0.1))
    p.col((0, 0, 2), (4, 4, 4)).done()


def pile(name, radius, height, junk):
    p = Piece(name, obstacle=True)
    rings, sides, vs, fs = 5, 16, [V((0, 0, height))], []
    prof = lambda t: height * (1 - t) ** 1.15
    for r in range(1, rings + 1):
        for k in range(sides):
            t, a = r / rings, math.tau * k / sides + r * 0.2
            wob = 1 + 0.16 * noise.noise(V((math.cos(a) * 2, math.sin(a) * 2, r * 0.7 + radius)))
            vs.append(V((math.cos(a) * radius * t * wob, math.sin(a) * radius * t * wob, 0 if r == rings else max(prof(t) * (1 + 0.25 * noise.noise(V((a * 2, r, radius)))), 0.2))))
    for k in range(sides):
        fs.append((0, 1 + k, 1 + (k + 1) % sides))
        for r in range(rings - 1):
            a, b = 1 + r * sides + k, 1 + r * sides + (k + 1) % sides
            fs.append((a, a + sides, b + sides, b))
    p.mesh("rust", vs, fs, solid=False)
    for i in range(junk):
        t, a = rnd(0.1, 0.92), rnd(0, math.tau)
        c = V((math.cos(a) * radius * t, math.sin(a) * radius * t, prof(t)))
        rot, k = (rnd(-0.9, 0.9), rnd(-0.9, 0.9), a), rnd(0.7, 1.5) * (radius / 14) ** 0.4
        m = R.choice(("steel", "steel", "hull", "rust", "paint", "dark"))
        if i % 3 == 0:
            d = V((math.cos(a + rnd(-1, 1)), math.sin(a + rnd(-1, 1)), rnd(0.1, 1.2))).normalized()
            p.bar("steel", c - d * k, c + d * k * 2.2, 0.22 * k, 0.4 * k)
        elif i % 3 == 1:
            p.block(m, c, (2.2 * k, 1.5 * k, 0.16), rot)
        else:
            p.block(m, c, (1.5 * k, 1.2 * k, 0.9 * k), rot)
    # low enough to skate up and jump off
    p.col_points([v * 1.0 for v in vs]).done()


def wall():
    p = Piece("wall")
    for x in (-3.8, 0, 3.8):
        p.block("steel", (x, 0, 2), (0.4, 0.6, 4))
    x = -3.7
    for w in (1.9, 1.5, 2.2, 1.8):
        m = R.choice(("rust", "hull", "steel"))
        h = rnd(3.3, 3.9)
        p.block(m, (x + w / 2, 0.28 + rnd(0, 0.12), h / 2 + 0.05), (w, 0.1, h), (0, rnd(-0.03, 0.03), 0))
        p.block(R.choice(("rust", "steel")), (x + w / 2, -0.28 - rnd(0, 0.12), h / 2 + 0.05), (w * 0.96, 0.1, h * rnd(0.85, 1)), (0, rnd(-0.03, 0.03), 0))
        x += w
    for s in (-1, 1):
        p.block("steel", (0, 0.42 * s, 1.0), (8, 0.14, 0.4)).block("steel", (0, 0.42 * s, 2.9), (8, 0.14, 0.4))
    p.col((0, 0, 2), (8, 1.0, 4)).done()


# ------------------------------------------------------------------ levels: ramp, deck, supports
def deck():
    p = Piece("deck")                       # the driving surface is at height 0
    for i in range(4):
        for j in range(4):
            p.block("steel" if (i + j) % 3 else "rust", (-6 + i * 4, -6 + j * 4, -0.1), (3.94, 3.94, 0.2))
    for i in range(5):
        p.block("rust", (-7.8 + i * 3.9, 0, -0.55), (0.3, 16, 0.7))
    for s in (-1, 1):
        p.block("steel", (0, 7.85 * s, -0.55), (16, 0.3, 0.8)).block("mark", (7.7 * s, 0, 0.015), (0.35, 15.8, 0.03))
    p.col((0, 0, -0.5), (16, 16, 1)).done()


def ramp():
    p = Piece("ramp")                       # 24 long, climbs one 4 m level toward +Y
    slope = math.atan2(4, 24)
    at = lambda t, x=0, dz=0: (x, -12 + 24 * t, 4 * t + dz)
    for i in range(6):
        for x in (-6, -2, 2, 6):
            p.block("steel" if (i + x) % 3 else "rust", at((i + 0.5) / 6, x, -0.1), (3.94, 24 / 6 / math.cos(slope) - 0.05, 0.2), (slope, 0, 0))
    for x in (-7.6, 0, 7.6):
        p.mesh("rust", [(x - 0.15, -11, 0), (x - 0.15, 12, 0), (x - 0.15, 12, 3.7), (x + 0.15, -11, 0), (x + 0.15, 12, 0), (x + 0.15, 12, 3.7)],
               [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (0, 2, 5, 3)])
    for t in (0.35, 0.65):
        for s in (-1, 1):                   # chevrons say "this way up"
            p.block("mark", (2.2 * s, -12 + 24 * t, 4 * t + 0.03), (5.0, 0.7, 0.05), (slope, 0, -0.5 * s))
    p.col_points([(x, y, z) for x in (-8, 8) for y, z in ((-12, 0), (12, 0), (12, 4), (-12, -0.4))]).done()


def trestle():
    p = Piece("trestle")
    for s in (-1, 1):
        for x in (-7.4, 7.4):
            p.bar("steel", (x, 0.8 * s, 0), (x, 0.8 * s, 3.9), 0.4)
        p.bar("rust", (-7.4, 0.8 * s, 0.3), (0, 0.8 * s, 3.5), 0.24).bar("rust", (7.4, 0.8 * s, 0.3), (0, 0.8 * s, 3.5), 0.24)
        p.block("steel", (0, 0.8 * s, 3.65), (15.2, 0.35, 0.5))
    for x in (-7.4, 7.4):
        p.block("steel", (x, 0, 0.12), (1.2, 2.4, 0.24)).bar("rust", (x, -0.8, 0.5), (x, 0.8, 3.4), 0.18)
        p.col((x, 0, 2), (1.0, 2.0, 4))
    p.done()


def scaffold():
    p = Piece("scaffold")
    for x in (-3.8, 0, 3.8):
        for y in (-1.8, 1.8):
            p.bar("steel", (x, y, 0), (x, y, 4), 0.14)
        p.bar("steel", (x, -1.8, 1.9), (x, 1.8, 1.9), 0.1)
    for y in (-1.8, 1.8):
        for z in (1.9, 3.8):
            p.bar("steel", (-3.8, y, z), (3.8, y, z), 0.1)
    p.bar("rust", (-3.8, 1.8, 0.1), (0, 1.8, 3.8), 0.09).bar("rust", (3.8, 1.8, 0.1), (0, 1.8, 3.8), 0.09)
    for i in range(6):
        p.block("wood", (rnd(-0.1, 0.1), -1.65 + i * 0.66, 3.93), (8.0, 0.6, 0.12))
    p.col((0, 0, 2), (8, 4, 4)).done()


# ------------------------------------------------------------------ crane
def crane():
    p = Piece("gantry_leg")
    for s in (-1, 1):
        p.bar("paint", (0, 4.5 * s, 1.4), (0, 1.0 * s, 28), 1.1, 0.9)
        p.block("steel", (0, 4.5 * s, 0.7), (2.0, 3.2, 1.4)).block("mark", (0, 4.5 * s, 0.7), (2.04, 1.0, 0.5))
        p.col_points([(x, 4.5 * s + y, 0) for x in (-1, 1) for y in (-1.6, 1.6)] + [(x, 1.0 * s + y, 28) for x in (-0.6, 0.6) for y in (-0.6, 0.6)])
    for z, y in ((8, 3.7), (15, 2.7), (22, 1.8)):
        p.bar("paint", (0, -y, z), (0, y, z), 0.6)
    p.bar("rust", (0, -3.7, 8), (0, 2.7, 15), 0.35).bar("rust", (0, 2.7, 15), (0, -1.8, 22), 0.35)
    p.block("steel", (0, 0, 28), (2.4, 4.0, 0.8)).done()

    p = Piece("gantry_beam")                # 16 long across X, sits on top of the legs
    for y in (-1.3, 1.3):
        p.block("paint", (0, y, 0.3), (16, 0.5, 0.6)).block("paint", (0, y, 2.7), (16, 0.5, 0.6))
        for i in range(4):
            x = -8 + i * 4
            p.bar("rust", (x, y, 0.4), (x + 2, y, 2.6), 0.26).bar("rust", (x + 2, y, 2.6), (x + 4, y, 0.4), 0.26)
    for x in (-7.8, -2.6, 2.6, 7.8):
        p.block("steel", (x, 0, 0.3), (0.3, 2.4, 0.3)).block("steel", (x, 0, 2.7), (0.3, 2.4, 0.3))
    p.col((0, 0, 1.5), (16, 3, 3)).done()

    p = Piece("gantry_magnet")              # hangs down from height 0
    p.block("steel", (0, 0, 0.4), (3.2, 3.4, 1.2)).block("dark", (0, 0, 0.4), (1.6, 3.6, 0.7))
    for x, y in ((-0.7, 0), (0.7, 0)):
        p.bar("dark", (x, y, 0), (x * 0.8, y, -10.6), 0.1)
    p.block("steel", (0, 0, -10.8), (1.8, 0.9, 0.7)).tube("rust", (0, 0, -11.2), (0, 0, -12.0), 2.0, 2.2, 16).tube("mark", (0, 0, -11.95), (0, 0, -12.1), 2.25, 2.25, 16)
    for i in range(7):
        a = i * 0.9
        p.block(R.choice(("hull", "rust", "steel")), (math.cos(a) * 1.2, math.sin(a) * 1.2, -12.5), (1.4, 0.8, 0.5), (rnd(-0.6, 0.6), rnd(-0.6, 0.6), a))
    p.col((0, 0, -11.9), (4, 4, 2)).done()


# ------------------------------------------------------------------ ship
def hull():
    """8 m slices of a ship's side. Origin is the foot of the INNER face, the wall goes
    outward along +X. Turn one 180 degrees for the opposite side: any road width works."""
    prof = [(0.4, 0), (0.15, 4), (0.0, 9), (0.1, 13.5), (-0.7, 16.5), (-3.2, 19), (-6.8, 20.2)]
    for name, torn in (("hull_side", False), ("hull_torn", True)):
        p = Piece(name)
        for i, ((x0, z0), (x1, z1)) in enumerate(zip(prof, prof[1:])):
            d = V((x1 - x0, 0, z1 - z0))
            n = V((d.z, 0, -d.x)).normalized()
            for j in range(2):
                if torn and (i * 2 + j) in (3, 6, 7, 9, 10):
                    continue
                y0, y1 = -4 + j * 4 + 0.02, j * 4 - 0.02
                o, t = n * 1.0, n * 0.12
                a, b = V((x0, 0, z0)) + o, V((x1, 0, z1)) + o
                q = [a + V((0, y0, 0)), a + V((0, y1, 0)), b + V((0, y1, 0)), b + V((0, y0, 0))]
                m = "rust" if i == 0 or (i == 1 and j == 0 and torn) else ("mark" if False else "hull")
                p.mesh(m, q + [v + t for v in q], [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)])
            for y in (-3.8, 0.0):          # ribs
                a, b = V((x0, y, z0)), V((x1, y, z1))
                p.mesh("steel", [a, b, b + n * 1.0, a + n * 1.0] + [v + V((0, 0.3, 0)) for v in (a, b, b + n * 1.0, a + n * 1.0)],
                       [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)])
            if i % 2:
                p.bar("rust", V((x0, -4, z0)) + n * 0.8, V((x0, 4, z0)) + n * 0.8, 0.3)
            if not (torn and i in (3, 4)):
                p.col_points([V((x, y, z)) + n * k for x, z in ((x0, z0), (x1, z1)) for y in (-4, 4) for k in (0, 1.2)])
        if not torn:
            p.tube("steel", (0.9, -4, 6.5), (0.9, 4, 6.5), 0.3, sides=8)
        p.done()

    p = Piece("bow", obstacle=True)         # splits a route in two. Points toward -Y.
    secs = [(-15, 0.25, 2.0, 18), (-11, 1.6, 0, 17), (-5, 4.6, 0, 16), (2, 6.9, 0, 15.5), (9, 7.9, 0, 15.5), (14, 8.0, 0, 15.5)]
    rings = []
    for y, w, z0, z1 in secs:
        k = 0.45 if y < 0 else 0.8
        rings.append([V((w * k * -1, y + (3.2 if y < -14 else 0), z0)), V((-w * 0.82, y + (1.2 if y < -14 else 0), 5)), V((-w * 0.95, y, 10)), V((-w, y, z1)), V((w, y, z1)), V((w * 0.95, y, 10)), V((w * 0.82, y + (1.2 if y < -14 else 0), 5)), V((w * k, y + (3.2 if y < -14 else 0), z0))])
    vs = [v for r in rings for v in r]
    lower, upper = [], []
    for i in range(len(rings) - 1):
        for k in range(8):
            f = (i * 8 + k, i * 8 + (k + 1) % 8, i * 8 + 8 + (k + 1) % 8, i * 8 + 8 + k)
            (lower if k in (0, 6, 7) else upper).append(f)
    lower.append(tuple(range(7, -1, -1)))
    upper.append(tuple(range(40, 48)))
    centre = V((0, 2, 8))
    for m, fs in (("rust", lower), ("hull", upper)):
        bm = bmesh.new()
        bv = [bm.verts.new(v) for v in vs]
        for f in fs:
            face = bm.faces.new([bv[i] for i in f])
            face.normal_update()
            if face.normal.dot(face.calc_center_median() - centre) < 0:
                face.normal_flip()
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        p._add(m, bm)
    for (y0, w0, _, z0), (y1, w1, _, z1) in zip(secs, secs[1:]):
        for s in (-1, 1):
            p.bar("steel", (w0 * s, y0, z0 + 1.6), (w1 * s, y1, z1 + 1.6), 0.16).bar("steel", (w0 * s, y0, z0), (w0 * s, y0, z0 + 1.6), 0.16)
            p.bar("paint", (w0 * 0.965 * s, y0, 11.0 if y0 > -14 else 11.4), (w1 * 0.965 * s, y1, 11.0), 0.5, 0.25)
    for s in (-1, 1):                       # painted eyes: the racers' joke, and a hazard mark
        p.block("mark", (4.05 * s, -5.6, 7.2), (0.2, 3.2, 1.5), (0, 0.1 * s, 0.46 * -s))
        p.block("dark", (4.1 * s, -5.9, 7.2), (0.26, 0.9, 0.9), (0, 0.1 * s, 0.46 * -s))
        p.block("steel", (1.9 * s, -10.6, 12.5), (0.8, 1.0, 1.0), (0, 0, 0.35 * -s))
    p.block("steel", (0, 6, 17.5), (6, 6, 4)).block("dark", (0, 2.95, 18.2), (5, 0.1, 1.2))
    p.col_points([v for r in rings[:3] for v in r]).col_points([v for r in rings[2:] for v in r]).done()


# ------------------------------------------------------------------ dead machines, built from the racers' own parts
def seg_turn(rest, now, axis):
    def fr(d):
        y = d.normalized()
        x = (axis - y * axis.dot(y)).normalized()
        return Matrix((x, y, x.cross(y))).transposed()
    return fr(now) @ fr(rest).transposed()


def load_parts(blend):
    with bpy.data.libraries.load(os.path.join(ART, "source", blend)) as (src, dst):
        dst.objects = src.objects
    parts = {}
    for ob in [o for o in dst.objects if o]:
        if ob.type == "MESH" and ob.data.materials:
            top = ob
            while top.parent and top.parent.type == "MESH":
                top = top.parent
            base = V(top.location) + (V(ob.location) if ob is not top else V((0, 0, 0)))
            parts.setdefault(top.name.split(".")[0], []).append((ob.data.materials[0].name.split(".")[0], ob.data, base, V(top.location)))
    return parts


def put(p, parts, key, m, mats, skip=()):
    for mat, me, base, _ in parts.get(key, []):
        if mat in mats and mat not in skip:
            bm = bmesh.new()
            bm.from_mesh(me)
            bm.transform(m @ Matrix.Translation(base))
            p._add(mats[mat], bm)


def wrecks():
    parts = load_parts("frame_b.blend")
    at = {k: v[0][3] for k, v in parts.items()}
    mats = {"shell": "rust", "metal": "steel", "dark": "dark", "trim": "hull"}
    about = lambda c, r, to: Matrix.Translation(to) @ r.to_4x4() @ Matrix.Translation(-c)
    p = Piece("wreck_walker", obstacle=True)     # slumped on its knees, head bowed, nobody inside
    hips = V((0, -0.5, 1.15))
    put(p, parts, "pelvis", about(at["pelvis"], Matrix.Rotation(-0.25, 3, "X"), hips), mats, ("dark",))
    waist = hips + Matrix.Rotation(-0.25, 3, "X") @ (at["chest"] - at["pelvis"])
    cr = Matrix.Rotation(-0.75, 3, "X") @ Matrix.Rotation(0.14, 3, "Y")
    for k in ("chest", "booster_mount", "booster_L", "booster_R", "fin_L", "fin_R"):
        put(p, parts, k, about(at["chest"], cr, waist), mats)
    for s, side in ((-1, "L"), (1, "R")):
        for (a, b, c), start_, end, pole in (
            ((f"thigh_{side}", f"shin_{side}", f"skate_{side}"), hips + V((0.52 * s, 0, 0)), V((1.0 * s, -1.0 if s > 0 else 0.7, 0.42)), V((0.4 * s, 1, 0.6))),
            ((f"upperarm_{side}", f"forearm_{side}", f"claw_{side}"), waist + cr @ (at[f"upperarm_{side}"] - at["chest"]), V((1.5 * s, 1.75, 0.35)), V((0.8 * s, -0.4, 0.3)))):
            la, lb = (at[b] - at[a]).length, (at[c] - at[b]).length
            end = start_ + (end - start_).normalized() * min((end - start_).length, (la + lb) * 0.98)
            mid = two_bone(start_, end, pole, la, lb)
            r0 = (at[c] - at[a]).cross(at[b] - at[a]).normalized()
            r1 = (end - start_).cross(mid - start_).normalized()
            def turn(rest, now):
                f = lambda d, x: Matrix((x, d.normalized(), x.cross(d.normalized()))).transposed()
                return f(now, r1) @ f(rest, r0).transposed()
            put(p, parts, a, about(at[a], turn(at[b] - at[a], mid - start_), start_), mats)
            put(p, parts, b, about(at[b], turn(at[c] - at[b], end - mid), mid), mats, ("dark",))
            put(p, parts, c, about(at[c], Matrix.Identity(3), end), mats)
    p.box("steel", waist + cr @ V((0, 0.12, 1.15)), (0.5, 0.5, 0.42), rot=(-0.75, 0, 0), bevel=0.08).block("dark", waist + cr @ V((0, 0.4, 1.12)), (0.3, 0.06, 0.12), (-0.75, 0, 0))
    p.col((0, 0.3, 1.2), (3.6, 4.0, 2.4)).done()

    parts = load_parts("frame_a.blend")
    at = {k: v[0][3] for k, v in parts.items()}
    p = Piece("wreck_engine", obstacle=True)
    put(p, parts, "engine_R", Matrix.Translation((0, 0.6, 1.9)) @ Matrix.Rotation(0.12, 4, "Y") @ Matrix.Scale(1.9, 4) @ Matrix.Translation(-at["engine_R"] - V((0, 0, 0.33))), {"shell": "hull", "trim": "paint", "metal": "rust", "dark": "dark"})
    for y in (-1.4, 1.4):
        p.block("wood", (0, y, 0.25), (3.2, 0.5, 0.5))
        for s in (-1, 1):
            p.bar("steel", (1.4 * s, y, 0.4), (0.75 * s, y, 1.5), 0.24)
    p.col((0, 0, 1.4), (2.6, 5.2, 2.8)).done()


# ------------------------------------------------------------------ what the racers brought
def trackside():
    p = Piece("light_tower")
    for x in (-1.3, 1.3):
        for y in (-1.3, 1.3):
            p.bar("steel", (x, y, 0), (x * 0.45, y * 0.45, 15), 0.2)
    for i in range(5):
        z0, z1 = i * 3, i * 3 + 3
        k0, k1 = 1.3 * (1 - 0.55 * z0 / 15), 1.3 * (1 - 0.55 * z1 / 15)
        for s in (-1, 1):
            p.bar("rust", (-k0, k0 * s, z0), (k1, k1 * s, z1), 0.11).bar("rust", (k0 * s, -k0, z0), (k1 * s, k1, z1), 0.11)
    p.block("steel", (0, -0.7, 16), (5.2, 0.3, 2.8), (0.35, 0, 0))
    for x in (-1.8, -0.6, 0.6, 1.8):
        for z in (15.45, 16.6):
            p.block("lamp", (x, -0.92 - (16 - z) * 0.35, z), (0.95, 0.12, 0.95), (0.35, 0, 0))
    p.block("concrete", (0, 0, 0.3), (3.6, 3.6, 0.6)).col((0, 0, 7.5), (2.8, 2.8, 15)).done()

    p = Piece("tyre_wall")
    ring = [(0.0, 0.42), (0.0, 0.7), (0.2, 0.8), (0.8, 0.8), (1.0, 0.7), (1.0, 0.42)]
    for i in range(5):
        for k in range(3):
            c = V((-3.2 + i * 1.6 + rnd(-0.05, 0.05), rnd(-0.08, 0.08), 0.03 + k * 0.56))
            p.lathe("mark" if (i + k) % 4 == 0 else ("paint" if (i + k) % 4 == 2 else "dark"), c, c + V((0, 0, 0.54)), ring, 10)
    p.col((0, 0, 0.9), (8, 1.6, 1.8)).done()

    p = Piece("drums", obstacle=True)
    for x, y, tip in ((-0.9, 0.3, 0), (0.25, 0.7, 0), (0.1, -0.6, 0), (1.5, -0.2, 1)):
        a, b = (V((x, y, 0)), V((x, y, 1.45))) if not tip else (V((x, y - 0.7, 0.48)), V((x, y + 0.75, 0.48)))
        p.lathe(R.choice(("hull", "rust", "mark")), a, b, [(0, 0.44), (0.02, 0.48), (0.32, 0.48), (0.34, 0.51), (0.37, 0.48), (0.64, 0.48), (0.66, 0.51), (0.69, 0.48), (0.98, 0.48), (1, 0.44)], 12)
    p.col((0.2, 0, 0.75), (3.2, 2.4, 1.5)).done()

    p = Piece("pole", detail=True)
    p.bar("wood", (0, 0, 0), (0, 0, 10), 0.32).bar("steel", (-0.9, 0, 9.6), (0.9, 0, 9.6), 0.14).block("mark", (0, 0, 2.6), (0.36, 0.36, 1.2)).block("concrete", (0, 0, 0.2), (1.1, 1.1, 0.4)).done()

    p = Piece("cable", detail=True)         # 16 m along Y, hangs between two poles
    sag = lambda t: 9.5 - 1.5 * (1 - (2 * t - 1) ** 2)
    for x in (-0.8, 0.8):
        for i in range(8):
            p.bar("dark", (x, -8 + i * 2, sag(i / 8)), (x, -6 + i * 2, sag((i + 1) / 8)), 0.06)
    for i in range(15):
        t = (i + 0.5) / 15
        y, z = -8 + 16 * t, sag(t)
        p.mesh(("mark", "paint", "cloth")[i % 3], [(0.8, y - 0.42, z), (0.8, y + 0.42, z), (0.8, y, z - 1.15), (0.84, y - 0.42, z), (0.84, y + 0.42, z), (0.84, y, z - 1.15)], [(0, 1, 2), (5, 4, 3)], solid=False)
    p.done()

    for name, s in (("sign_right", 1), ("sign_left", -1)):
        p = Piece(name, detail=True)
        for x in (-3, 3):
            p.bar("wood", (x, 0.2, 0), (x, 0.2, 6), 0.3).bar("wood", (x, 1.6, 0), (x, 0.3, 3.6), 0.2)
        for i, z in enumerate((2.6, 3.5, 4.4, 5.3)):
            p.block("wood" if i % 2 else "cloth", (rnd(-0.15, 0.15), 0, z), (8 + rnd(-0.4, 0.4), 0.14, 0.84), (0, rnd(-0.015, 0.015), 0))
        y = -0.1
        pts = [(-3.0, 3.5), (0.6, 3.5), (0.6, 2.6), (3.2, 4.0), (0.6, 5.4), (0.6, 4.5), (-3.0, 4.5)]
        p.slab("mark", [(px * s, y, pz) for px, pz in pts], 0.06, (0, 1, 0)).done()

    p = Piece("tarp", detail=True)
    n, vs, fs = 6, [], []
    for i in range(n + 1):
        for j in range(n + 1):
            u, w = i / n, j / n
            vs.append((-4 + 8 * u, -4 + 8 * w, 5.6 - 1.1 * w - 0.55 * math.sin(math.pi * u) * math.sin(math.pi * w)))
    for i in range(n):
        for j in range(n):
            a = i * (n + 1) + j
            fs.append((a, a + n + 1, a + n + 2, a + 1))
    p.mesh("cloth", vs, fs, solid=False).mesh("cloth", [(x, y, z - 0.05) for x, y, z in vs], [f[::-1] for f in fs], solid=False)
    for x, y, z in ((-4, -4, 5.7), (4, -4, 5.7), (-4, 4, 4.6), (4, 4, 4.6)):
        p.bar("wood", (x, y, 0), (x, y, z), 0.2)
    p.done()


# ------------------------------------------------------------------ what grew
def growth():
    def clump(p, c, r, squash=0.8, fine=2):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=fine, radius=1.0)
        for v in bm.verts:
            d = 1 + 0.38 * noise.noise(v.co * 1.8 + V(c))
            v.co = V((v.co.x * r * d, v.co.y * r * d, v.co.z * r * d * squash)) + V(c)
        p._add("leaf", bm)

    for name, h, seed in (("tree_a", 15, 1), ("tree_b", 11, 2)):
        p = Piece(name, detail=True)        # all much the same age: that is the point
        rr = random.Random(seed)
        lean = V((rr.uniform(-0.8, 0.8), rr.uniform(-0.8, 0.8), 0))
        pts = [V((0, 0, -0.3)), V((0, 0, h * 0.35)) + lean * 0.35, V((0, 0, h * 0.7)) + lean, V((0, 0, h * 0.95)) + lean * 1.5]
        for a, b, r0, r1 in zip(pts, pts[1:], (0.32, 0.25, 0.17), (0.25, 0.17, 0.06)):
            p.tube("bark", a, b, r0, r1, 7)
        for i in range(6 if seed == 1 else 5):
            t = 0.45 + 0.55 * i / 5
            a = i * 2.4 + seed
            c = V((0, 0, h * t)) + lean * t * 1.4 + V((math.cos(a), math.sin(a), 0)) * (1.9 - t)
            p.tube("bark", V((0, 0, h * t * 0.86)) + lean * t, c, 0.09, 0.04, 5)
            clump(p, c, (2.1 - t * 0.7) * (1 if seed == 1 else 0.9))
        p.done()

    p = Piece("thicket", detail=True)
    for i in range(9):
        clump(p, (rnd(-3.6, 3.6), rnd(-1.5, 1.5), rnd(0.4, 1.3)), rnd(0.8, 1.5), 0.85)
    for i in range(7):
        a = rnd(0, math.tau)
        b = V((rnd(-3.6, 3.6), rnd(-1.2, 1.2), 0))
        p.bar("bark", b, b + V((math.cos(a) * 0.8, math.sin(a) * 0.8, rnd(2.4, 3.6))), 0.08)
    p.done()

    p = Piece("creeper", detail=True)       # hang on any 4 m edge: origin on the top edge, falls toward -Y
    for i in range(13):
        x = rnd(-1.9, 1.9)
        clump(p, (x, rnd(0.1, 1.2), 0.12), rnd(0.45, 0.8), 0.45, 1)
    for i in range(8):
        x, l = -1.8 + i * 0.52 + rnd(-0.15, 0.15), rnd(1.4, 3.7)
        for k in range(4):
            clump(p, (x + rnd(-0.12, 0.12), -0.16, -l * (k + 0.3) / 4), 0.5 * (1 - k * 0.15), 1.25, 1)
    p.done()


def ground():
    p = Piece("ground")                     # 80 x 80, surface at height 0
    p.block("concrete", (0, 0, -0.5), (80, 80, 1.0))
    p.col((0, 0, -1), (80, 80, 2)).done()


def hulk():
    """A whole dead ship for the skyline. Too big to race around, cheap to draw. Solid."""
    p = Piece("hulk")
    secs = [(-120, 1.0, 34), (-96, 11, 31), (-60, 17, 29), (70, 17, 29), (104, 14, 30), (116, 11, 31)]
    rings = [[V((-w * 0.75, y + (12 if y < -110 else 0), -2)), V((-w * 0.95, y, 12)), V((-w, y, z)), V((w, y, z)), V((w * 0.95, y, 12)), V((w * 0.75, y + (12 if y < -110 else 0), -2))] for y, w, z in secs]
    for (a, b) in zip(rings, rings[1:]):
        for i, m in ((0, "rust"), (4, "rust"), (1, "hull"), (3, "hull"), (2, "rust")):
            q = [a[i], a[i + 1], b[i + 1], b[i]]
            n = (q[1] - q[0]).cross(q[3] - q[0])
            c = sum(q, V()) / 4 - V((0, c0 := (a[0].y + b[0].y) / 2, 14))
            p.mesh(m, q, [(0, 1, 2, 3) if n.dot(c) > 0 else (3, 2, 1, 0)], solid=False)
    p.mesh("rust", rings[-1], [(0, 1, 2, 3, 4, 5)], solid=False)
    p.block("hull", (7, 62, 38), (14, 40, 18)).block("steel", (7, 58, 50), (10, 20, 8)).block("dark", (7, 47.9, 51), (9, 0.3, 2.5)).block("dark", (0.1, 58, 51), (0.3, 18, 2.5))
    p.bar("steel", (7, 62, 52), (9, 66, 74), 1.0).bar("steel", (3, 63, 64), (14, 65, 64), 0.5).tube("rust", (8, 76, 44), (9, 78, 58), 3.6, 3.2, 10)
    for y in (-70, -30, 10):
        p.block("steel", (0, y, 30.5), (18, 22, 3))
    p.bar("rust", (-6, -48, 30), (-14, -36, 58), 1.2).bar("rust", (-6, -8, 30), (6, -22, 60), 1.2)
    p.col_points([v for r in rings for v in r]).done()


def main():
    out = os.path.join(ART, "source", "scrapyard_kit.blend")
    if os.path.exists(out) and "--force" not in sys.argv:
        print("SKIPPED: scrapyard_kit.blend exists. Add  -- --force  to throw it away and start over.")
        return
    root = start("tmp", COLORS)
    bpy.data.objects.remove(root)
    container("container", 20)
    container("container_half", 8)
    bale()
    pile("pile_small", 6, 3.4, 14)
    pile("pile_large", 14, 8.5, 42)
    wall()
    deck()
    ramp()
    trestle()
    scaffold()
    crane()
    hull()
    wrecks()
    trackside()
    growth()
    ground()
    hulk()
    # The racers' parts were only borrowed: drop everything that is not used by the kit.
    keep = set(bpy.context.scene.objects)
    for ob in [o for o in bpy.data.objects if o not in keep]:
        bpy.data.objects.remove(ob)
    bpy.ops.outliner.orphans_purge(do_recursive=True)
    bpy.ops.wm.save_as_mainfile(filepath=out)
    import export_kit
    export_kit.export()


if __name__ == "__main__":
    main()
