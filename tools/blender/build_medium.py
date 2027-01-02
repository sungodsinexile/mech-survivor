"""Medium (frame_a), second pass: the machine closes around the pilot.

    blender --background --python tools/blender/build_medium.py -- --force

Writes art/source/frame_a.blend and art/frame_a.glb. Like build_frames.py it refuses to
overwrite an existing .blend without --force. Same rig rules and part names as the greybox.

Joint origins match the greybox except four, which bring the pilot in close to the machine:
the stirrup (x 0.62 -> 0.71 and a little higher), the pilot's grip (x 0.74 -> 0.90), and the
pilot's knee and elbow, which follow from those.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import bmesh
from mathutils import Matrix, Vector as V
import build_frames as bf
from build_frames import Part, empty, two_bone, start, COLORS_A

TAU = math.tau


# ---------------------------------------------------------------- shapes
def val(x, t):
    return x(t) if callable(x) else x


def lerp(a, b, t):
    return a + (b - a) * t


class Surf:
    """A smooth body around a line. u goes round in turns: 0 front, 0.25 outward, 0.5 back.
    v runs 0..1 along the line. Rows: (v, half width, half depth front, half depth back, shift front)."""

    def __init__(self, a, b, out, front, rows, power=2.0):
        self.a, self.b, self.rows, self.p = V(a), V(b), rows, power
        ax = (self.b - self.a).normalized()
        f = V(front)
        self.front = (f - ax * f.dot(ax)).normalized()
        o = V(out)
        o = o - ax * o.dot(ax)
        self.out = (o - self.front * o.dot(self.front)).normalized()

    def row(self, v):
        R = self.rows
        if v <= R[0][0]:
            return R[0][1:]
        for i in range(len(R) - 1):
            if v <= R[i + 1][0]:
                r0, r1 = R[i], R[i + 1]
                h = r1[0] - r0[0]
                t = (v - r0[0]) / h
                out = []
                for k in range(1, 5):
                    m0 = (r1[k] - R[i - 1][k]) / (r1[0] - R[i - 1][0]) if i > 0 else (r1[k] - r0[k]) / h
                    m1 = (R[i + 2][k] - r0[k]) / (R[i + 2][0] - r0[0]) if i + 2 < len(R) else (r1[k] - r0[k]) / h
                    t2, t3 = t * t, t * t * t
                    out.append((2 * t3 - 3 * t2 + 1) * r0[k] + (t3 - 2 * t2 + t) * h * m0 + (3 * t2 - 2 * t3) * r1[k] + (t3 - t2) * h * m1)
                return out
        return R[-1][1:]

    def mid(self, v):
        return self.a.lerp(self.b, v) + self.front * self.row(v)[3]

    def __call__(self, u, v):
        w, df, db, _ = self.row(v)
        c, s = math.cos(u * TAU), math.sin(u * TAU)
        e = 2.0 / self.p
        x = math.copysign(abs(s) ** e, s) * w
        y = math.copysign(abs(c) ** e, c) * (df if c > 0 else db)
        return self.mid(v) + self.out * x + self.front * y


class P(Part):
    def grid(self, mat, fn, away, nr, ns, h=0.0, th=0.04, bevel=0.012, back=False):
        """A panel. fn(r, s) gives the surface, away(point, r, s) which way is out. It stands h
        proud of the surface, th thick, with a chamfered border. back=True closes the inside."""
        plain = bevel < .009            # small detail: no chamfer, a third of the triangles
        def cuts(n, size):
            if plain:
                return [i / n for i in range(n + 1)]
            e = min(bevel / max(size, 1e-4), 0.3 / n)
            return [0.0] + [e + (1 - 2 * e) * i / n for i in range(n + 1)] + [1.0]
        R = cuts(nr, (fn(1, .5) - fn(0, .5)).length + 1e-4)
        S = cuts(ns, (fn(.5, 1) - fn(.5, 0)).length + 1e-4)
        def nrm(r, s):
            d = 0.004
            a = fn(min(r + d, 1), s) - fn(max(r - d, 0), s)
            b = fn(r, min(s + d, 1)) - fn(r, max(s - d, 0))
            n = a.cross(b)
            if n.length < 1e-10:
                return V(away(fn(r, s), r, s)).normalized()
            n.normalize()
            return n if n.dot(V(away(fn(r, s), r, s))) > 0 else -n
        bm = bmesh.new()
        top, low = [], []
        for i, r in enumerate(R):
            ta, lo = [], []
            for j, s in enumerate(S):
                p, n = fn(r, s), nrm(r, s)
                edge = i in (0, len(R) - 1) or j in (0, len(S) - 1)
                ta.append((bm.verts.new(p + n * (h - (bevel if edge and not plain else 0))), n))
                if edge or back:
                    lo.append((bm.verts.new(p + n * (h - th)), n))
                else:
                    lo.append(None)
            top.append(ta)
            low.append(lo)

        def quad(q, want):
            vs = [x[0] for x in q]
            c = (vs[2].co - vs[0].co).cross(vs[3].co - vs[1].co)
            if c.length < 1e-12:
                return
            bm.faces.new(vs if c.dot(want) > 0 else vs[::-1])
        nI, nJ = len(R) - 1, len(S) - 1
        for i in range(nI):
            for j in range(nJ):
                quad((top[i][j], top[i + 1][j], top[i + 1][j + 1], top[i][j + 1]), top[i][j][1])
                if back:
                    quad((low[i][j], low[i + 1][j], low[i + 1][j + 1], low[i][j + 1]), -top[i][j][1])
        def wall(p0, p1, q0, q1, inside):
            m = (p0[0].co + p1[0].co) * .5
            quad((p0, p1, q1, q0), m - inside[0].co)
        for i in range(nI):
            wall(top[i][0], top[i + 1][0], low[i][0], low[i + 1][0], top[i][1])
            wall(top[i][nJ], top[i + 1][nJ], low[i][nJ], low[i + 1][nJ], top[i][nJ - 1])
        for j in range(nJ):
            wall(top[0][j], top[0][j + 1], low[0][j], low[0][j + 1], top[1][j])
            wall(top[nI][j], top[nI][j + 1], low[nI][j], low[nI][j + 1], top[nI - 1][j])
        return self._add(mat, bm)

    def panel(self, mat, sf, u0, u1, v0, v1, nu=5, nv=4, h=0.02, th=0.04, bevel=0.012, skew=0.0, back=False):
        """A panel on a Surf. u0/u1 may be functions of the position along v."""
        def uv(r, s):
            return lerp(val(u0, s), val(u1, s), r), lerp(v0, v1, s) + skew * (r - .5)
        return self.grid(mat, lambda r, s: sf(*uv(r, s)), lambda p, r, s: p - sf.mid(uv(r, s)[1]), nu, nv, h, th, bevel, back)

    def body(self, mat, sf, sides=12, rings=6, v0=0.0, v1=1.0):
        """A whole closed Surf."""
        bm = bmesh.new()
        vs = [[bm.verts.new(sf(i / sides, lerp(v0, v1, k / rings))) for i in range(sides)] for k in range(rings + 1)]
        for r0, r1 in zip(vs, vs[1:]):
            for i in range(sides):
                j = (i + 1) % sides
                bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
        bm.faces.new(vs[0]); bm.faces.new(vs[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return self._add(mat, bm)

    def hoop(self, mat, a, b, profile, sides=16):
        """A ring with a hole: the (t, radius) profile is a closed loop."""
        a, b = V(a), V(b)
        q = (b - a).to_track_quat("Z", "Y").to_matrix()
        bm = bmesh.new()
        vs = [[bm.verts.new(a.lerp(b, t) + q @ V((math.cos(i * TAU / sides) * r, math.sin(i * TAU / sides) * r, 0))) for i in range(sides)] for t, r in profile]
        for k in range(len(vs)):
            r0, r1 = vs[k], vs[(k + 1) % len(vs)]
            for i in range(sides):
                j = (i + 1) % sides
                bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return self._add(mat, bm)

    def pipe(self, mat, pts, r, sides=6, steps=4):
        """A cable through points."""
        pts = [V(p) for p in pts]
        path = []
        for i in range(len(pts) - 1):
            p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
            for k in range(steps):
                t = k / steps
                path.append(0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
        path.append(pts[-1])
        bm, rings, side = bmesh.new(), [], None
        for i, p in enumerate(path):
            d = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
            if side is None:
                side = d.orthogonal().normalized()
            side = (side - d * side.dot(d)).normalized()
            up = d.cross(side)
            rings.append([bm.verts.new(p + (side * math.cos(k * TAU / sides) + up * math.sin(k * TAU / sides)) * r) for k in range(sides)])
        for r0, r1 in zip(rings, rings[1:]):
            for k in range(sides):
                bm.faces.new((r0[k], r0[(k + 1) % sides], r1[(k + 1) % sides], r1[k]))
        bm.faces.new(rings[0]); bm.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return self._add(mat, bm)

    def drum(self, c, axis, r, w, face="metal", rim="trim", hub="dark"):
        """A sealed joint motor: rim, recessed face, hub."""
        c, n = V(c), V(axis).normalized() * w * .5
        self.lathe(face, c - n, c + n, [(0, r * .82), (0.06, r), (.94, r), (1, r * .82)], 12)
        for k in (-1, 1):
            e = c + n * k
            self.hoop(rim, e - n * .12 * k, e + n * .22 * k, [(0, r * .9), (1, r * .84), (1, r * .62), (0, r * .62)], 12)
            self.lathe(hub, e, e + n * .14 * k, [(0, r * .42), (1, r * .34)], 8)
        return self


def limb_surf(a, b, out, front, r0, r1, swell=1.0, power=2.0):
    m = (r0 + r1) * .5 * swell
    return Surf(a, b, out, front, [(0, r0, r0, r0, 0), (.4, m, m, m, 0), (1, r1, r1, r1, 0)], power)


# ---------------------------------------------------------------- the machine
def build():
    root = start("frame_a", COLORS_A)
    face_back = Matrix.Rotation(math.pi / 2, 4, "X")
    OUT, FWD, UP = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))

    # ------------------------------------------------ pelvis: the saddle
    p = P("pelvis", (0, 0, 2.35))
    hips = Surf((0, .04, 2.0), (0, .04, 2.52), OUT, FWD, [(0, .07, .08, .08, 0), (.16, .19, .15, .15, 0), (.45, .245, .165, .175, 0), (.75, .22, .155, .15, 0), (1, .19, .145, .135, 0)])
    p.body("suit", hips, 12, 5)
    # Saddle: wraps the pilot's hips from behind and latches in front.
    p.panel("dark", hips, .2, .8, .52, .9, 10, 1, h=.05, th=.045)
    for s in (-1, 1):
        p.panel("shell", hips, .1 * s, .29 * s, .56, .86, 3, 1, h=.085, th=.05, skew=-.06)
        p.panel("metal", hips, .3 * s, .4 * s, .62, .8, 2, 1, h=.085, th=.05)
        # Arms from the saddle out to the hip motors.
        arm = Surf((.16 * s, -.24, 2.36), (.46 * s, -.08, 2.35), UP, FWD, [(0, .1, .07, .07, 0), (.5, .085, .065, .075, 0), (1, .1, .09, .09, 0)], 3)
        p.body("metal", arm, 10, 3)
        p.pipe("dark", [(.1 * s, -.33, 2.52), (.26 * s, -.32, 2.5), (.4 * s, -.22, 2.44)], .022, 5, 3)
    # Lap latch.
    p.panel("dark", hips, -.07, .07, .6, .82, 2, 1, h=.05, th=.05)
    p.panel("glow", hips, -.025, .025, .68, .74, 1, 1, h=.06, th=.02, bevel=.003)
    # Tail block carries the number.
    p.box("dark", (0, -.27, 2.37), (.3, .16, .26), bevel=.03)
    tail = Surf((0, -.4, 2.12), (0, -.4, 2.62), OUT, -FWD, [(0, .13, .05, .06, .02), (.22, .23, .1, .1, .02), (.75, .26, .12, .1, .02), (1, .17, .05, .08, -.02)], 4)
    p.body("shell", tail, 12, 4)
    p.panel("trim", tail, .17, .33, .15, .85, 2, 3, h=.018, th=.03).panel("trim", tail, -.33, -.17, .15, .85, 2, 3, h=.018, th=.03)
    p.number("trim", "07", Matrix.Translation((0, -.545, 2.4)) @ face_back, .34)
    p.box("dark", (0, -.44, 2.12), (.2, .1, .05), bevel=.01).box("glow", (0, -.497, 2.125), (.14, .015, .022), bevel=0)
    p.build(root)

    # ------------------------------------------------ chest: cradle, spine dock, yoke
    c = P("chest", (0, 0, 2.5))
    torso = Surf((0, .04, 2.46), (0, .02, 3.36), OUT, FWD, [(0, .19, .14, .13, 0), (.18, .182, .13, .12, 0), (.4, .225, .16, .14, 0), (.6, .262, .185, .155, 0), (.74, .25, .15, .14, 0), (.83, .16, .105, .11, 0), (.9, .098, .092, .1, 0), (1, .085, .085, .09, .02)])
    c.body("suit", torso, 12, 9)
    c.tube("suit", (-.28, .02, 3.09), (.28, .02, 3.09), .105, sides=12)
    # Flexible belly: overlapping bands, so it can bend.
    for i in range(3):
        c.panel("dark", torso, -.21, .21, .045 + i * .085, .115 + i * .085, 8, 1, h=.022, th=.03, bevel=.008)
    # Carapace: two shells that swing shut over the ribs.
    cara = Surf((0, .04, 2.66), (0, .03, 3.2), OUT, FWD, [(0, .2, .17, .16, 0), (.3, .25, .205, .17, 0), (.62, .3, .235, .185, .0), (.84, .285, .225, .18, 0), (1, .22, .175, .15, 0)], 2.9)
    for s in (-1, 1):
        c.panel("shell", cara, lambda t: s * lerp(.02, .062, t), lambda t: s * lerp(.235, .14, max(0, t - .35) / .65), .16, .97, 4, 4, h=.05, th=.05, bevel=.016, back=True)
        c.panel("dark", cara, .085 * s, .19 * s, .3, .38, 2, 1, h=.06, th=.02, bevel=.006)
        # Scapula plate: closes round behind the arm and meets the core.
        c.panel("shell", cara, lambda t: s * lerp(.33, .29, t), .435 * s, .5, 1.04, 4, 3, h=.075, th=.05, bevel=.016, back=True)
        # Two ribs a side carry the shells back to the spine.
        for v0, v1 in ((.1, .22), (.32, .44)):
            c.panel("metal", cara, .215 * s, .46 * s, v0, v1, 5, 1, h=.045, th=.045, bevel=.008)
            q = cara(.232 * s, (v0 + v1) / 2)
            c.lathe("dark", q + V((.02 * s, 0, 0)), q + V((.075 * s, 0, 0)), [(0, .034), (.8, .034), (1, .022)], 8)
        # Gorget: guards the throat and leaves the helmet free to tip back.
        gor = Surf((0, .02, 3.12), (0, .03, 3.28), OUT, FWD, [(0, .2, .19, .2, 0), (1, .185, .205, .2, .02)])
        c.panel("trim", gor, .035 * s, .27 * s, 0, 1, 5, 1, h=.02, th=.03, bevel=.01)
    # Breastbone latch, lit while the pilot is locked in.
    c.panel("dark", cara, lambda t: -lerp(.03, .07, t), lambda t: lerp(.03, .07, t), .1, .98, 2, 5, h=.035, th=.05, bevel=.008)
    c.panel("trim", cara, lambda t: -lerp(.022, .052, t), lambda t: lerp(.022, .052, t), .58, .99, 2, 3, h=.075, th=.045, bevel=.014)
    c.panel("glow", cara, -.008, .008, .34, .5, 1, 1, h=.045, th=.02, bevel=.002)
    # Lumbar pads: the small of the back rests on the machine.
    for i in range(3):
        c.panel("dark", torso, .27, .73, .03 + i * .1, .115 + i * .1, 6, 1, h=.04, th=.05, bevel=.008)
    # Spine dock: one connector per vertebra, clipped to the machine's own spine.
    for i in range(5):
        z = 2.62 + i * .13
        y = torso(.5, (z - 2.46) / .9).y
        c.box("dark", (0, y - .02, z), (.15 - .008 * i, .07, .066), bevel=.014)
        c.box("trim" if i % 2 else "metal", (0, y - .065, z), (.1, .04, .046), bevel=.01)
    # Power core on the back: what the chase camera sees between the engines and the number.
    core = Surf((0, -.31, 2.6), (0, -.33, 3.42), OUT, -FWD, [(0, .1, .06, .07, 0), (.2, .18, .1, .09, 0), (.6, .24, .14, .1, 0), (.85, .25, .13, .1, 0), (1, .19, .08, .08, 0)], 3)
    c.body("dark", core, 12, 5)
    for s in (-1, 1):
        c.panel("shell", core, .045 * s, .27 * s, .12, .5, 5, 3, h=.025, th=.04, skew=.05)
        c.panel("trim", core, .045 * s, .27 * s, .55, .93, 5, 3, h=.025, th=.04, skew=.05)
        for k in range(3):
            c.panel("metal", core, .1 * s, .19 * s, .62 + k * .085, .66 + k * .085, 2, 1, h=.045, th=.03, bevel=.006)
        # Umbilicals: core to collar.
        c.pipe("dark", [(.13 * s, -.33, 3.36), (.2 * s, -.31, 3.46), (.235 * s, -.18, 3.36), (.2 * s, -.06, 3.2)], .026, 5, 3)
        c.hoop("metal", (.205 * s, -.075, 3.22), (.198 * s, -.052, 3.185), [(0, .04), (1, .04), (1, .02), (0, .02)], 8)
    c.panel("metal", core, -.03, .03, .1, .92, 1, 5, h=.02, th=.03)
    for v in (.24, .72):
        c.panel("glow", core, -.013, .013, v, v + .07, 1, 1, h=.027, th=.02, bevel=.002)
    # Headrest: a fairing the helmet drops into at speed.
    rest = Surf((0, -.36, 3.4), (0, -.5, 3.62), OUT, FWD, [(0, .17, .07, .12, 0), (.5, .165, .06, .13, 0), (1, .1, .03, .1, 0)], 3)
    c.body("shell", rest, 10, 3)
    c.panel("dark", rest, -.13, .13, .15, .85, 3, 2, h=.02, th=.03)
    for s in (-1, 1):
        # Yoke arm, shoulder motor, engine trunnion, pauldron.
        yoke = Surf((.16 * s, -.31, 3.3), (.86 * s, -.2, 3.36), FWD, UP, [(0, .11, .13, .12, 0), (.4, .1, .1, .09, 0), (.75, .11, .1, .1, 0), (1, .12, .12, .12, 0)], 3)
        c.body("metal", yoke, 10, 4)
        c.panel("dark", yoke, -.3, .3, .3, .42, 6, 1, h=.012, th=.02)
        c.drum((.93 * s, -.2, 3.36), (s, 0, 0), .165, .24, "dark", "metal", "trim")
        c.box("metal", (.62 * s, -.3, 3.5), (.16, .3, .14), bevel=.035, taper=.8)
        c.tube("dark", (.5 * s, -.3, 3.6), (.74 * s, -.3, 3.6), .055, sides=10)
        pad = Surf((.72 * s, -.2, 3.36), (1.2 * s, -.2, 3.31), FWD, UP, [(0, .22, .2, .2, 0), (.45, .27, .25, .2, 0), (.85, .25, .2, .2, 0), (1, .2, .12, .15, 0)], 2.6)
        c.panel("shell", pad, -.27, .27, .0, .66, 6, 2, h=.0, th=.045, bevel=.016, back=True)
        c.panel("trim", pad, -.24, .24, .72, .95, 6, 1, h=-.005, th=.045, bevel=.012, back=True)
        c.panel("dark", pad, .1, .2, .12, .5, 2, 1, h=.01, th=.02, bevel=.006)
    c.build(root)

    # ------------------------------------------------ pilot's helmet
    h = P("pilot_head", (0, .02, 3.26))
    helm = Surf((0, 0, 3.24), (0, 0, 3.745), OUT, FWD, [(0, .085, .09, .09, .01), (.12, .135, .165, .14, .02), (.3, .172, .215, .185, .02), (.52, .188, .205, .21, 0), (.74, .172, .165, .2, -.01), (.9, .115, .1, .14, -.03), (1, .02, .02, .02, -.045)], 2.15)
    h.body("trim", helm, 14, 8)
    h.panel("dark", helm, lambda t: -lerp(.15, .215, t), lambda t: lerp(.15, .215, t), .37, .64, 10, 3, h=.014, th=.03, bevel=.012)
    for s in (-1, 1):
        # Jaw guard, sensor ear, brow.
        h.panel("trim", helm, .02 * s, lambda t: s * lerp(.15, .23, t), .1, .34, 4, 2, h=.034, th=.04, bevel=.012)
        h.panel("dark", helm, .045 * s, .105 * s, .17, .25, 2, 1, h=.042, th=.02, bevel=.005)
        ear = helm(.27 * s, .5)
        h.lathe("metal", ear - V((.01 * s, 0, 0)), ear + V((.04 * s, 0, 0)), [(0, .075), (.6, .075), (1, .058)], 12)
        h.lathe("dark", ear + V((.038 * s, 0, 0)), ear + V((.05 * s, 0, 0)), [(0, .036), (1, .03)], 8)
        h.panel("trim", helm, .02 * s, .24 * s, .655, .715, 6, 1, h=.028, th=.04, bevel=.01)
    h.panel("stripe", helm, -.035, .035, .73, .965, 2, 3, h=.016, th=.03, bevel=.006)
    h.panel("stripe", helm, lambda t: .5 - .035, lambda t: .5 + .035, .5, .93, 2, 4, h=.016, th=.03, bevel=.006)
    h.lathe("dark", (0, .02, 3.2), (0, .035, 3.36), [(0, .1), (1, .13)], 10)          # neck seal
    # Neural jack at the nape.
    nape = helm(.5, .26)
    h.box("dark", nape + V((0, -.015, 0)), (.13, .07, .1), bevel=.018).box("metal", nape + V((0, -.055, 0)), (.07, .025, .055), bevel=.008)
    h.build(root)

    for side, s in (("L", -1), ("R", 1)):
        X = lambda x, y, z: V((x * s, y, z))
        out = Matrix(((0, 0, s, 0), (s, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
        ox = X(1, 0, 0)

        # -------------------------------------------- engine
        e = P(f"engine_{side}", X(.62, -.3, 3.66))
        a0, b0 = X(.62, .9, 3.99), X(.62, -1.7, 3.99)
        T = lambda t: a0.lerp(b0, t)
        eng = Surf(a0, b0, ox, UP, [(0, .3, .3, .3, 0), (.12, .375, .375, .375, 0), (.35, .4, .4, .4, 0), (.6, .385, .385, .385, 0), (.84, .325, .325, .325, 0), (1, .3, .3, .3, 0)])
        e.hoop("trim", a0, b0, [(.012, .29), (0, .312), (.012, .335), (.115, .392), (.125, .37), (.125, .34), (.04, .3)], 20)
        e.hoop("dark", a0, b0, [(.012, .288), (.012, .3), (.11, .3), (.11, .27)], 20)
        e.lathe("dark", a0, b0, [(.085, .0), (.085, .29), (.125, .36), (.35, .383), (.6, .368), (.84, .31), (.87, .3), (.87, 0)], 16)
        # Compressor: blades and a spinner, set back in the duct.
        for k in range(9):
            m = Matrix.Rotation(k * TAU / 9, 3, FWD)
            f_ = lambda v: T(.062) + m @ V(v)
            e.slab("metal", [f_((-.018, .02, .05)), f_((.018, -.02, .05)), f_((.045, -.025, .275)), f_((-.045, .025, .275))], .01, m @ V((.8, .6, 0)))
        e.lathe("trim", T(.022), T(.075), [(0, 0), (.35, .05), (1, .085)], 10)
        # Cowl panels with real gaps between them.
        for k in range(5):
            u0 = -.1 + k * .2 + .006
            e.panel("shell", eng, u0, u0 + .188, .135, .47, 3, 2, h=.012, th=.04, bevel=.01)
            e.panel("trim" if k == 0 else "shell", eng, u0, u0 + .188, .535, .8, 3, 1, h=.012, th=.04, bevel=.01)
        e.hoop("trim", a0, b0, [(.482, .37), (.482, .41), (.488, .417), (.518, .413), (.523, .405), (.523, .37)], 20)
        e.panel("trim", eng, .205, .235, .16, .455, 1, 3, h=.03, th=.03, bevel=.007)      # flash on the outer flank
        # Bleed louvres, outer flank.
        e.panel("dark", eng, .18, .3, .6, .74, 3, 1, h=.018, th=.02, bevel=.005)
        for k in range(4):
            e.panel("metal", eng, .19, .29, .612 + k * .032, .628 + k * .032, 3, 1, h=.036, th=.03, bevel=.005)
        # Pylon and keel.
        keel = Surf(X(.62, .35, 3.62), X(.62, -.9, 3.64), ox, UP, [(0, .03, .05, .02, 0), (.25, .1, .08, .05, 0), (.65, .12, .08, .06, 0), (1, .04, .06, .02, 0)], 3)
        e.body("metal", keel, 10, 5)
        e.tube("dark", X(.55, -.95, 3.7), X(.55, -1.2, 3.72), .03, sides=6)
        # Nozzle: ten petals, hot ring inside.
        noz = Surf(T(.82), T(1.0), ox, UP, [(0, .322, .322, .322, 0), (.5, .335, .335, .335, 0), (1, .3, .3, .3, 0)])
        e.hoop("dark", T(.83), T(.985), [(0, .295), (1, .278), (1, .255), (.3, .245)], 16)
        for k in range(10):
            e.panel("metal", noz, k * .1 + .008, k * .1 + .092, .06, 1.0, 1, 1, h=.012, th=.03, bevel=.006)
        e.hoop("glow", T(.905), T(.92), [(0, .24), (1, .235), (1, .185), (0, .19)], 16)
        e.lathe("metal", T(.87), T(.955), [(0, .14), (.4, .12), (1, 0)], 12)
        ob = e.build(root)
        empty(f"nozzle_{side}", b0, ob)

        # -------------------------------------------- tail fin / airbrake
        f = P(f"fin_{side}", X(.66, -1.0, 4.3))
        L = lambda y, z: X(.66 + (z - 4.3) * .3, y, z)
        nrm = X(.96, 0, -.29).normalized()
        def blade(mat, y0, y1, z0, y2, y3, z1, t0, t1):
            sec = lambda ya, yb, z, t: [L(ya, z), L(lerp(ya, yb, .3), z) + nrm * t, L(lerp(ya, yb, .75), z) + nrm * t * .7, L(yb, z), L(lerp(ya, yb, .75), z) - nrm * t * .7, L(lerp(ya, yb, .3), z) - nrm * t]
            f.loft(mat, [sec(y0, y1, z0, t0), sec(y2, y3, z1, t1)])
        blade("trim", -.96, -1.56, 4.28, -1.28, -1.8, 4.57, .045, .035)
        blade("shell", -1.31, -1.82, 4.585, -1.56, -2.02, 4.83, .034, .018)
        f.tube("trim", L(-1.0, 4.3), L(-1.38, 4.3), .045, sides=8)
        f.build(root)

        # -------------------------------------------- leg: thigh
        hip, knee, ankle = X(.5, -.06, 2.35), X(.82, .36, 1.5), X(1.0, -.02, .45)
        t = P(f"thigh_{side}", hip)
        t.drum(hip + X(.06, 0, 0), ox, .175, .22, "dark", "metal", "trim")
        t.body("dark", limb_surf(hip.lerp(knee, .05), knee, ox, FWD, .105, .09), 10, 4)
        th = Surf(hip, knee, ox, FWD, [(0, .17, .17, .15, 0), (.3, .19, .2, .17, .0), (.7, .165, .185, .15, 0), (1, .13, .15, .12, 0)], 2.6)
        t.panel("shell", th, lambda q: lerp(-.1, -.03, q), .3, .2, .84, 6, 3, h=.0, th=.045, bevel=.016, back=True)
        t.panel("trim", th, .09, .22, .5, .78, 3, 2, h=.018, th=.03, skew=.08)
        t.panel("metal", th, .32, .43, .3, .72, 2, 2, h=-.01, th=.04)
        t.pipe("dark", [hip + X(.02, -.15, -.05), hip.lerp(knee, .3) + X(-.05, -.17, 0), hip.lerp(knee, .7) + X(-.05, -.14, 0), knee + X(-.06, -.12, .06)], .024, 5, 3)
        top = hip.lerp(knee, .62) + X(.17, -.2, 0)
        t.box("metal", hip.lerp(knee, .62) + X(.12, -.11, 0), (.12, .26, .11), bevel=.025)
        ob = t.build(root)
        empty(f"shock_top_{side}", top, ob)

        # -------------------------------------------- leg: shin, with the boot dock on its inner face
        k = P(f"shin_{side}", knee)
        k.drum(knee + X(.02, 0, 0), ox, .17, .27, "dark", "metal", "shell")
        k.body("dark", limb_surf(knee.lerp(ankle, .04), ankle, ox, FWD, .1, .075), 10, 4)
        sh_ = Surf(knee, ankle, ox, FWD, [(0, .15, .2, .15, 0), (.22, .185, .215, .2, 0), (.55, .165, .18, .19, 0), (.85, .12, .13, .12, 0), (1, .1, .11, .1, 0)], 2.7)
        k.panel("trim", sh_, -.13, .16, -.13, .15, 4, 2, h=.03, th=.045, bevel=.016)       # knee guard
        k.panel("shell", sh_, -.1, .17, .19, .82, 4, 3, h=.02, th=.045, bevel=.016)
        k.panel("shell", sh_, .185, .42, .14, .72, 4, 3, h=.02, th=.045, bevel=.016, skew=-.06)
        k.panel("dark", sh_, .24, .36, .26, .5, 2, 2, h=.03, th=.02, bevel=.006)
        for q in range(3):
            k.panel("metal", sh_, .25, .35, .29 + q * .07, .32 + q * .07, 2, 1, h=.045, th=.03, bevel=.005)
        sm = knee.lerp(ankle, .6)
        stir = V((.71 * s, sm.y, sm.z))
        # Dock: rails and a socket ring the boot's strut runs through.
        k.panel("metal", sh_, .66, .7, .36, .84, 1, 2, h=-.02, th=.05).panel("metal", sh_, .8, .84, .36, .84, 1, 2, h=-.02, th=.05)
        k.hoop("trim", sm - X(.06, 0, 0), sm - X(.15, 0, 0), [(0, .135), (.8, .135), (1, .115), (1, .085), (0, .085)], 12)
        ob = k.build(root)
        empty(f"stirrup_at_{side}", stir, ob)
        empty(f"strut_at_{side}", sm, ob)
        d_ = stir - sm
        P(f"strut_{side}", sm).lathe("metal", sm, stir, [(0, .068), (.12, .08), (.3, .068), (.42, .08), (.6, .068), (.72, .08), (.9, .068), (1, .08)], 10).build(root)

        # Power boot: a closed shell the pilot steps into.
        b = P(f"stirrup_{side}", stir)
        sole = Surf(stir + V((0, -.2, -.05)), stir + V((0, .36, -.05)), ox, UP, [(0, .085, .02, .035, 0), (.25, .11, .03, .035, 0), (.65, .125, .03, .035, 0), (1, .07, .02, .015, 0)], 4)
        b.body("dark", sole, 12, 5)
        toe = Surf(stir + V((0, .02, -.03)), stir + V((0, .345, -.03)), ox, UP, [(0, .105, .17, .01, 0), (.45, .115, .12, .01, 0), (.8, .1, .075, .01, 0), (1, .06, .03, .01, 0)], 2.6)
        b.panel("shell", toe, -.26, .26, .0, 1.0, 6, 3, h=.0, th=.03, bevel=.01)
        b.panel("trim", toe, -.2, .2, .5, .72, 6, 1, h=.014, th=.02, bevel=.006)
        cup = Surf(stir + V((0, 0, -.03)), stir + V((0, -.02, .25)), ox, FWD, [(0, .1, .1, .15, 0), (.5, .115, .125, .15, 0), (1, .135, .145, .165, 0)], 2.3)
        b.panel("shell", cup, .09, .91, 0, .74, 10, 2, h=.0, th=.03, bevel=.01, back=True)
        b.panel("trim", cup, .07, .93, .78, 1.0, 10, 1, h=.006, th=.034, bevel=.01, back=True)
        b.panel("dark", cup, -.075, .075, .2, .85, 2, 3, h=-.005, th=.03)
        b.lathe("dark", stir + X(.1, 0, .02), stir + X(.16, 0, .02), [(0, .1), (.7, .1), (1, .08)], 12)
        b.hoop("glow", stir + X(.128, 0, .02), stir + X(.142, 0, .02), [(0, .108), (1, .108), (1, .09), (0, .09)], 12)
        b.build(root)

        # -------------------------------------------- hover skate
        a = P(f"skate_{side}", ankle)
        cx = 1.0 * s
        def ring(kx, ky, z, nose=0.0, n=14):
            pts = []
            for i in range(n):
                g = i * TAU / n
                cc, ss = math.cos(g), math.sin(g)
                y = math.copysign(abs(cc) ** .75, cc) * ky + (nose if cc > .9 else 0)
                x = math.copysign(abs(ss) ** .55, ss) * kx * (1.0 - .32 * max(cc, 0) ** 2)
                pts.append(V((cx + x, .04 + y, z)))
            return pts
        a.loft("dark", [ring(.27, .46, .045), ring(.35, .55, .13)])
        a.loft("trim", [ring(.36, .59, .12, .06), ring(.415, .63, .155, .1), ring(.405, .62, .2, .08), ring(.33, .54, .235, .03)])
        a.loft("shell", [ring(.31, .5, .235, .02), ring(.3, .49, .265, .02), ring(.2, .36, .345)])
        # Lift emitters, lit against the road.
        for dy in (-.24, .24):
            a.box("glow", (cx, .04 + dy, .04), (.3, .2, .02), bevel=0)
        for q in (-1, 1):
            a.box("metal", (cx + .3 * q, -.18, .235), (.06, .42, .05), bevel=.015)
            a.box("dark", (cx + .13 * q, .33, .285), (.1, .16, .03), rot=(-.28, 0, 0), bevel=.008)
            # Ankle fork.
            a.box("metal", ankle + V((.13 * q, 0, -.09)), (.05, .24, .26), bevel=.03, taper=.7)
        a.lathe("dark", ankle - X(.17, 0, 0), ankle + X(.17, 0, 0), [(0, .06), (.04, .085), (.96, .085), (1, .06)], 12)
        a.box("metal", (cx, -.5, .215), (.38, .16, .13), bevel=.03).box("dark", (cx, -.575, .215), (.32, .03, .09), bevel=.005)
        a.box("glow", (cx, -.59, .215), (.27, .02, .05), bevel=0)
        bot = ankle + X(.17, -.24, 0)
        a.box("metal", ankle + X(.14, -.2, -.06), (.14, .2, .1), bevel=.025)
        ob = a.build(root)
        empty(f"shock_bottom_{side}", bot, ob)
        empty(f"heel_{side}", (cx, -.62, .2), ob)

        # Active damper: sealed body, polished rod, field rings.
        D, d = (bot - top).length, (bot - top).normalized()
        P(f"shock_body_{side}", top).lathe("dark", top - d * .04, top + d * D * .6, [(0, .05), (.06, .07), (.9, .07), (1, .055)], 12).build(root)
        P(f"shock_rod_{side}", bot).tube("metal", bot, bot - d * D * .62, .034, sides=8).lathe("metal", bot + d * .03, bot - d * .1, [(0, .05), (.3, .075), (1, .06)], 10).build(root)
        co = P(f"shock_coil_{side}", top)
        for q in range(3):
            co.hoop("stripe", top + d * D * (.1 + q * .16), top + d * D * (.2 + q * .16), [(0, .098), (1, .098), (1, .06), (0, .06)], 12)
        co.build(root)

        # -------------------------------------------- machine arm
        sh, el, wr = X(.95, -.2, 3.36), X(1.3, -.34, 2.72), X(1.34, .3, 2.24)
        u = P(f"upperarm_{side}", sh)
        u.body("dark", limb_surf(sh, el, ox, FWD, .1, .08), 10, 3)
        ua = Surf(sh, el, ox, FWD, [(0, .14, .15, .14, 0), (.4, .145, .155, .15, 0), (1, .105, .12, .12, 0)], 2.7)
        u.panel("shell", ua, .02, .46, .28, .82, 5, 1, h=.0, th=.04, bevel=.014, back=True)
        u.panel("trim", ua, .15, .33, .4, .5, 3, 1, h=.014, th=.02, bevel=.006)
        u.tube("dark", sh.lerp(el, .2) + X(-.1, .06, -.03), sh.lerp(el, .55) + X(-.09, .05, -.02), .04, sides=8)
        u.tube("dark", sh.lerp(el, .5) + X(-.09, .05, -.02), el + X(-.08, .04, .02), .024, sides=6)
        u.build(root)

        g = P(f"forearm_{side}", el)
        ax = (wr - el).normalized()
        wd = V((0, .6, .8))
        g.drum(el, ox, .135, .24, "dark", "metal", "trim")
        fa = Surf(el, wr, ox, wd, [(0, .1, .1, .1, 0), (.3, .12, .13, .13, 0), (.7, .11, .115, .115, 0), (1, .085, .085, .085, 0)], 2.8)
        g.body("dark", fa, 12, 4)
        g.panel("trim", fa, -.2, .02, .2, .62, 4, 2, h=.022, th=.04)
        g.panel("metal", fa, .5, .7, .2, .85, 3, 2, h=.02, th=.04)
        for q in (.18, .72):                                                               # shield mounts
            g.box("metal", el + ax * q * .8 + X(.17, 0, 0), (.14, .1, .1), rot=(-.93, 0, 0), bevel=.02)
        # Shield: a curved plate, three separate claws set into its leading edge.
        rows = [(-.38, -.05, .1), (-.24, -.2, .27), (.0, -.3, .37), (.35, -.37, .43), (.7, -.38, .43), (.96, -.33, .36)]
        def shield(r, w_, lift=0.0):
            j = min(int(r * 5), 4)
            q = r * 5 - j
            u_, lo, hi = (lerp(rows[j][m_], rows[j + 1][m_], q) for m_ in range(3))
            w0 = lerp(lo, hi, w_)
            bulge = .13 * (1 - ((w0 - .03) / .46) ** 2) * (1 - .35 * max(0, (u_ - .5)))
            return V((el.x + (.19 + bulge + lift) * s, el.y, el.z)) + ax * u_ + wd * w0
        away = lambda p_, r, w_: ox
        g.grid("shell", lambda r, w_: shield(r, w_), away, 5, 6, h=0, th=.05, bevel=.018, back=True)
        g.grid("trim", lambda r, w_: shield(lerp(.3, .37, r) + .0, lerp(.03, .97, w_)), away, 1, 6, h=.016, th=.03, bevel=.006)
        g.grid("shell", lambda r, w_: shield(lerp(.42, .92, r), lerp(.2, .8, w_)), away, 4, 4, h=.035, th=.05, bevel=.016)
        g.grid("dark", lambda r, w_: shield(lerp(.5, .88, r), lerp(.86, .93, w_)), away, 3, 1, h=.01, th=.02, bevel=.004)
        for w0, w1, tip_w, tip_u in ((.675, 1.0, .27, 1.36), (.345, .655, .0, 1.44), (.0, .325, -.29, 1.3)):
            q0, q1 = shield(.97, w0, -.025), shield(.97, w1, -.025)
            m0, m1 = shield(1.0, lerp(w0, w1, .04), 0), shield(1.0, lerp(w0, w1, .96), 0)
            tip = V((el.x + .2 * s, el.y, el.z)) + ax * tip_u + wd * tip_w
            sec = lambda A, B, th_: [A, A.lerp(B, .5) + ox * th_, B, A.lerp(B, .5) - ox * th_]
            n0, n1 = m0.lerp(tip, .5) - wd * .03, m1.lerp(tip, .45) + wd * .05
            g.loft("metal", [sec(q0, q1, .018), sec(m0, m1, .035), sec(n0, n1, .025), sec(tip - wd * .014, tip + wd * .014, .008)])
        num = V((el.x + .372 * s, el.y, el.z)) + ax * .47 + wd * .03
        g.number("trim", "07", Matrix.Translation(num) @ out, .36)
        lev = el.lerp(wr, .55) - X(.1, 0, 0)
        g.lathe("metal", lev + X(.05, 0, 0), lev - X(.035, 0, 0), [(0, .075), (.6, .075), (1, .05)], 12)
        ob = g.build(root)
        empty(f"lever_at_{side}", lev, ob)

        w = P(f"claw_{side}", wr)
        w.lathe("metal", wr - ax * .02, wr + ax * .14, [(0, .07), (.3, .1), (1, .085)], 12)
        w.box("metal", wr + ax * .13, (.2, .13, .08), rot=(-.93 + math.pi / 2, 0, 0), bevel=.025)
        for dx in (-.065, 0, .065):
            r0 = wr + ax * .16 + V((dx, .02, .03))
            r1 = r0 + ax * .13 + wd * .035 + V((dx * .3, 0, 0))
            r2 = r1 + ax * .12 - wd * .05
            w.tube("metal", r0, r1, .034, .03, 7).tube("metal", r1, r2, .029, .012, 7)
        r0 = wr + ax * .1 - X(.09, 0, 0) - wd * .03
        w.tube("metal", r0, r0 + ax * .12 - wd * .05, .034, .028, 7).tube("metal", r0 + ax * .12 - wd * .05, r0 + ax * .21, .028, .012, 7)
        w.build(root)

        # -------------------------------------------- pilot's legs
        ph, pa = X(.15, .05, 2.16), stir + V((0, 0, .1))
        pk = two_bone(ph, pa, (.15 * s, 1, 0), .74, .74)
        q = P(f"pilot_thigh_{side}", ph).limb("suit", ph, pk, .138, .092, 1.16, 12)
        ts = limb_surf(ph, pk, ox, FWD, .138, .092, 1.12)
        q.panel("dark", ts, .17, .33, .1, .95, 2, 3, h=.014, th=.03, bevel=.008)          # outer rail
        q.panel("shell", ts, -.12, .36, .4, .7, 6, 1, h=.034, th=.04, bevel=.012)   # thigh clamp
        q.panel("dark", ts, .37, .87, .42, .68, 5, 1, h=.024, th=.03, bevel=.008)     # strap round the back
        q.build(root)
        ps = P(f"pilot_shin_{side}", pk).limb("suit", pk, pa, .09, .056, 1.35, 10)
        ss_ = Surf(pk, pa, ox, FWD, [(0, .09, .095, .09, 0), (.3, .1, .095, .105, 0), (1, .062, .065, .062, 0)])
        ps.panel("shell", ss_, -.2, .2, -.09, .12, 4, 2, h=.028, th=.04, bevel=.014)     # kneecap
        ps.panel("trim", ss_, -.17, .17, .17, .74, 4, 3, h=.018, th=.03, bevel=.01)                 # greave
        ps.panel("dark", ss_, .2, .8, .3, .4, 8, 1, h=.014, th=.03, bevel=.006)
        ps.lathe("dark", pk + ox * .06, pk + ox * .115, [(0, .062), (.7, .062), (1, .045)], 10)
        ps.build(root)
        P(f"pilot_foot_{side}", pa).box("suit", pa + V((0, .06, -.06)), (.11, .26, .08), taper=.8).build(root)

        # -------------------------------------------- pilot's arms, in drive sleeves
        psh, grip = X(.29, .02, 3.09), X(.9, .36, 2.72)
        pe = two_bone(psh, grip, (.5 * s, -.7, -.6), .5, .48)
        q = P(f"pilot_upperarm_{side}", psh).limb("suit", psh, pe, .095, .066, 1.12, 10)
        us = limb_surf(psh, pe, ox, FWD, .095, .066, 1.08)
        q.panel("shell", us, 0, .5, -.02, .42, 5, 2, h=.022, th=.035, bevel=.012)
        q.panel("dark", us, .2, .32, .46, .98, 2, 2, h=.012, th=.03, bevel=.006)
        q.build(root)
        q = P(f"pilot_forearm_{side}", pe).limb("suit", pe, grip, .068, .05, 1.2, 10)
        fs = Surf(pe, grip, ox, UP, [(0, .085, .085, .085, 0), (.3, .1, .1, .1, 0), (.75, .115, .115, .115, 0), (1, .11, .11, .11, 0)], 2.6)
        q.panel("shell", fs, .04, .46, .24, .86, 5, 2, h=.01, th=.035, bevel=.012)
        q.panel("trim", fs, .54, .96, .24, .86, 5, 2, h=.01, th=.035, bevel=.012)
        pdir = (grip - pe).normalized()
        q.hoop("dark", pe.lerp(grip, .16), pe.lerp(grip, .25), [(0, .1), (.3, .115), (1, .115), (1, .07), (0, .07)], 12)
        q.hoop("dark", pe.lerp(grip, .86), pe.lerp(grip, .95), [(0, .12), (.8, .12), (1, .108), (1, .075), (0, .075)], 12)
        q.hoop("trim", pe.lerp(grip, .885), pe.lerp(grip, .915), [(0, .126), (1, .126), (1, .11), (0, .11)], 12)
        q.lathe("dark", pe - ox * .07, pe + ox * .07, [(0, .055), (.15, .075), (.85, .075), (1, .055)], 10)
        q.build(root)
        # Hand on a yoke that is part of the sleeve, with a guard round the knuckles.
        q = P(f"pilot_hand_{side}", grip)
        up_ = (UP - pdir * UP.dot(pdir)).normalized()
        sd = pdir.cross(up_).normalized()
        q.box("suit", grip + pdir * .03, (.1, .1, .13), bevel=.03)
        for i in range(4):
            q.box("suit", grip + pdir * .085 + up_ * (.048 - i * .032), (.085, .055, .028), rot=(math.asin(max(-1, min(1, pdir.z))), 0, math.atan2(-pdir.x, pdir.y)), bevel=.01)
        q.tube("dark", grip + pdir * .06 - up_ * .11, grip + pdir * .06 + up_ * .11, .024, sides=8)
        q.pipe("dark", [grip - pdir * .02 + up_ * .11, grip + pdir * .09 + up_ * .125, grip + pdir * .165 + up_ * .05, grip + pdir * .165 - up_ * .05, grip + pdir * .09 - up_ * .125, grip - pdir * .02 - up_ * .11], .021, 5, 2)
        q.build(root)
        # Drive link, sleeve to machine forearm. It is stretched to fit.
        q = P(f"link_{side}", grip)
        beam = Surf(grip - (lev - grip) * .12, lev, UP, FWD, [(0, .055, .04, .04, 0), (.2, .1, .055, .055, 0), (.7, .085, .05, .05, 0), (1, .06, .05, .05, 0)], 3)
        q.body("dark", beam, 10, 4)
        q.panel("trim", beam, .04, .46, .3, .72, 3, 1, h=.014, th=.03, bevel=.006).panel("trim", beam, .54, .96, .3, .72, 3, 1, h=.014, th=.03, bevel=.006)
        q.build(root)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    art = os.path.abspath(next((a[6:] for a in args if a.startswith("--out=")), os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "art")))
    if os.path.exists(os.path.join(art, "source", "frame_a.blend")) and "--force" not in args:
        sys.exit("SKIPPED: frame_a.blend exists. Add --force to throw it away and start over.")
    os.makedirs(os.path.join(art, "source"), exist_ok=True)
    build()
    bf.export(art, "frame_a")
    tris, meshes, rows = 0, 0, []
    for ob in bpy.data.objects:
        if ob.type == "MESH":
            ob.data.calc_loop_triangles()
            n = len(ob.data.loop_triangles)
            tris, meshes = tris + n, meshes + 1
            rows.append((n, ob.name))
    print("BUILT frame_a:", tris, "triangles in", meshes, "meshes. Largest:", sorted(rows)[-8:])
