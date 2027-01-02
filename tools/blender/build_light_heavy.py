"""Light (frame_c) and Heavy (frame_b), second pass. Shapes and helpers come from build_medium.py.

    blender --background --python tools/blender/build_light_heavy.py -- light heavy --force

Light is worn like a harness: open frame, restraint bars, clip-in boots.
Heavy is climbed into like a vault: armoured tub, hood, closed gauntlets, sunken boots.

Same rig rules, part names and joint origins as the greyboxes, except the pilot's grips and
stirrups, which sit closer to the machine (elbows and knees follow from those).
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Matrix, Vector as V
import build_frames as bf
from build_frames import empty, two_bone, start, COLORS_B, COLORS_C
from build_medium import P, Surf, limb_surf, lerp, TAU

OUT, FWD, UP = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
FACE_BACK = Matrix.Rotation(math.pi / 2, 4, "X")


def round_rows(*rows):
    """(v, r) rows for a round body."""
    return [(v, r, r, r, 0) for v, r in rows]


def shield_fn(el, ax, wd, s, rows, off, bulge, half):
    """Curved plate from (u, low, high) rows. Returns fn(r, w, lift)."""
    n = len(rows) - 1
    def fn(r, w, lift=0.0):
        j = min(int(r * n), n - 1)
        q = r * n - j
        u_, lo, hi = (lerp(rows[j][m], rows[j + 1][m], q) for m in range(3))
        w0 = lerp(lo, hi, w)
        return V((el.x + (off + bulge * (1 - (w0 / half) ** 2) + lift) * s, el.y, el.z)) + ax * u_ + wd * w0
    return fn


def blade(part, mat, at, n, sections):
    """An aerofoil: sections of (front, back, height, half thickness)."""
    def sec(y0, y1, z, t):
        return [at(y0, z), at(lerp(y0, y1, .3), z) + n * t, at(lerp(y0, y1, .75), z) + n * t * .7,
                at(y1, z), at(lerp(y0, y1, .75), z) - n * t * .7, at(lerp(y0, y1, .3), z) - n * t]
    return part.loft(mat, [sec(*q) for q in sections])


def outline(cx, cy, kx, ky, z, nose=0.0, n=14, sq=.55, pinch=.32):
    pts = []
    for i in range(n):
        g = i * TAU / n
        c, s = math.cos(g), math.sin(g)
        y = math.copysign(abs(c) ** .75, c) * ky + (nose if c > .9 else 0)
        x = math.copysign(abs(s) ** sq, s) * kx * (1 - pinch * max(c, 0) ** 2)
        pts.append(V((cx + x, cy + y, z)))
    return pts


def fan(e, T, t, r, blades, mat="metal"):
    for k in range(blades):
        m = Matrix.Rotation(k * TAU / blades, 3, FWD)
        f = lambda v: T(t) + m @ V(v)
        e.slab(mat, [f((-.018, .02, r * .2)), f((.018, -.02, r * .2)), f((r * .16, -.025, r)), f((-r * .16, .025, r))], .01, m @ V((.8, .6, 0)))


# ================================================================ LIGHT
def build_light():
    root = start("frame_c", COLORS_C)

    # ------------------------------------------------ pelvis: a sling, not a seat
    p = P("pelvis", (0, 0, 2.6))
    hips = Surf((0, .03, 2.24), (0, .03, 2.76), OUT, FWD, [(0, .07, .08, .08, 0), (.16, .18, .145, .145, 0), (.45, .23, .155, .165, 0), (.75, .2, .145, .14, 0), (1, .172, .13, .12, 0)])
    p.body("suit", hips, 12, 5)
    p.panel("dark", hips, .22, .78, .6, .84, 8, 1, h=.04, th=.035)
    p.panel("dark", hips, -.22, .22, .67, .79, 8, 1, h=.022, th=.03, bevel=.006)
    p.panel("glow", hips, -.022, .022, .7, .76, 1, 1, h=.034, th=.02, bevel=.002)
    for s in (-1, 1):
        p.panel("shell", hips, .13 * s, .31 * s, .6, .86, 3, 1, h=.05, th=.035, skew=-.03 * s)
        arm = Surf((.12 * s, -.2, 2.6), (.5 * s, -.09, 2.6), UP, FWD, [(0, .075, .05, .05, 0), (.5, .055, .04, .05, 0), (1, .08, .07, .07, 0)], 2.4)
        p.body("metal", arm, 8, 3)
        p.tube("dark", (.08 * s, -.24, 2.72), (.4 * s, -.13, 2.63), .022, sides=6)
        p.tube("metal", (.12 * s, -.2, 2.62), (.15 * s, -.38, 2.7), .025, sides=6)
    # Number plate on two stays, like a dirt racer's.
    plate = Surf((0, -.28, 2.42), (0, -.3, 2.9), OUT, -FWD, [(0, .2, .1, .08, 0), (.3, .3, .125, .1, 0), (.8, .3, .125, .1, 0), (1, .24, .11, .09, 0)], 5)
    p.panel("shell", plate, -.2, .2, 0, 1, 6, 3, h=0, th=.03, bevel=.014, back=True)
    p.number("dark", "13", Matrix.Translation((0, -.428, 2.66)) @ FACE_BACK, .4)
    p.box("glow", (0, -.4, 2.405), (.16, .02, .022), bevel=0)
    p.build(root)

    # ------------------------------------------------ chest: harness and open spine
    c = P("chest", (0, -.02, 2.72))
    torso = Surf((0, .03, 2.7), (0, .01, 3.54), OUT, FWD, [(0, .17, .128, .12, 0), (.16, .165, .122, .115, 0), (.4, .21, .15, .135, 0), (.6, .25, .17, .145, 0), (.72, .24, .145, .135, 0), (.81, .15, .1, .105, 0), (.88, .092, .088, .095, 0), (1, .08, .08, .085, .02)])
    c.body("suit", torso, 12, 9)
    c.tube("suit", (-.29, .01, 3.27), (.29, .01, 3.27), .092, sides=10)
    for i in range(3):
        c.panel("dark", torso, -.19, .19, .05 + i * .085, .11 + i * .085, 6, 1, h=.016, th=.03, bevel=.006)
    # Breastplate: the pointed chest flash, now a real plate with the harness latch on it.
    c.panel("stripe", torso, lambda t: -lerp(.03, .135, t), lambda t: lerp(.03, .135, t), .34, .74, 6, 3, h=.035, th=.035, bevel=.012)
    c.panel("shell", torso, lambda t: -lerp(.02, .05, t), lambda t: lerp(.02, .05, t), .42, .72, 2, 2, h=.06, th=.04, bevel=.012)
    c.panel("glow", torso, -.014, .014, .62, .68, 1, 1, h=.068, th=.02, bevel=.002)
    for s in (-1, 1):
        # Restraint bar: swings over the shoulder from the back and locks at the sternum, then the hip.
        bar = [(.13 * s, -.27, 3.3), (.185 * s, -.2, 3.44), (.2 * s, -.02, 3.445), (.18 * s, .15, 3.36), (.1 * s, .225, 3.18), (.105 * s, .225, 3.04), (.135 * s, .178, 2.88), (.178 * s, .08, 2.76)]
        c.pipe("metal", bar, .03, 6, 3)
        c.pipe("shell", [V(b) + V((0, 0, .012)) for b in bar[1:4]], .047, 6, 2)             # shoulder pad
        c.lathe("dark", (.165 * s, .09, 2.765), (.215 * s, .085, 2.755), [(0, .042), (.8, .042), (1, .03)], 8)
        # Rib stays: two thin bows a side from the spine.
        for v in (.34, .5):
            c.panel("metal", torso, .22 * s, .455 * s, v, v + .045, 5, 1, h=.032, th=.03, bevel=.004)
        # Spine rails, bowed clear of the pilot's back.
        c.pipe("metal", [(.12 * s, -.26, 2.72), (.1 * s, -.33, 2.98), (.1 * s, -.35, 3.3), (.14 * s, -.35, 3.62)], .035, 6, 3)
    # Vertebrae in the open, each plugged into the pilot.
    for i in range(7):
        z = 2.76 + i * .098
        y = torso(.5, (z - 2.7) / .84).y
        c.box("dark", (0, y - .025, z), (.12, .07, .056), bevel=.012)
        c.box("trim" if i % 2 == 0 else "metal", (0, y - .075, z), (.076, .05, .038), bevel=.009)
        if i % 2:
            c.tube("dark", (-.1, -.33, z), (.1, -.33, z), .016, sides=5)
    pack = Surf((0, -.34, 3.06), (0, -.35, 3.5), OUT, -FWD, [(0, .06, .05, .05, 0), (.3, .13, .085, .06, 0), (.8, .15, .09, .06, 0), (1, .1, .05, .05, 0)], 3)
    c.body("dark", pack, 10, 4)
    for s in (-1, 1):
        c.panel("shell", pack, .04 * s, .25 * s, .12, .92, 4, 3, h=.018, th=.03, bevel=.01, skew=.04)
        c.panel("dark", pack, .09 * s, .2 * s, .5, .72, 2, 1, h=.026, th=.02, bevel=.004)
        c.pipe("dark", [(.09 * s, -.36, 3.45), (.14 * s, -.33, 3.53), (.12 * s, -.2, 3.5), (.075 * s, -.09, 3.42)], .018, 5, 3)
    c.panel("glow", pack, -.014, .014, .3, .75, 1, 1, h=.016, th=.02, bevel=.002)
    # Yoke: one thin wing from shoulder to shoulder.
    for s in (-1, 1):
        wing = Surf((0, -.34, 3.67), (.72 * s, -.22, 3.645), FWD, UP, [(0, .13, .085, .08, 0), (.5, .115, .055, .055, 0), (1, .11, .08, .08, 0)], 2.2)
        c.body("metal", wing, 10, 4)
        c.panel("shell", wing, -.2, .2, .22, .78, 4, 2, h=.016, th=.03, bevel=.009)
        c.drum((.79 * s, -.2, 3.64), (s, 0, 0), .14, .16, "dark", "metal", "stripe")
        cap = Surf((.66 * s, -.2, 3.64), (.98 * s, -.2, 3.6), FWD, UP, [(0, .17, .165, .15, 0), (.5, .19, .185, .15, 0), (1, .13, .1, .1, 0)], 2.2)
        c.panel("shell", cap, -.2, .2, .05, 1, 5, 3, h=0, th=.03, bevel=.012, back=True)
        # Gimbal cheeks either side of the engine pivot.
        c.box("metal", (.135 * s, -.36, 3.82), (.05, .24, .28), bevel=.03, taper=.7)
        c.lathe("dark", (.12 * s, -.36, 3.92), (.18 * s, -.36, 3.92), [(0, .07), (.8, .07), (1, .05)], 10)
    c.build(root)

    # ------------------------------------------------ helmet with its beak
    h = P("pilot_head", (0, .02, 3.44))
    helm = Surf((0, -.01, 3.42), (0, -.01, 3.915), OUT, FWD, [(0, .08, .085, .085, .01), (.13, .13, .155, .135, .02), (.32, .166, .2, .185, .02), (.55, .182, .195, .215, 0), (.76, .165, .15, .21, -.015), (.91, .108, .09, .15, -.035), (1, .02, .02, .02, -.06)], 2.1)
    h.body("trim", helm, 14, 8)
    h.lathe("dark", (0, .01, 3.37), (0, .02, 3.52), [(0, .09), (1, .12)], 10)
    h.panel("dark", helm, lambda t: -lerp(.12, .2, t), lambda t: lerp(.12, .2, t), .34, .62, 8, 3, h=.012, th=.03, bevel=.01)
    # Beak: brow and chin run out to one point, with the eye slot between them.
    h.loft("stripe", [[V((-.15, .1, 3.735)), V((.15, .1, 3.735)), V((.13, .13, 3.77)), V((-.13, .13, 3.77))], [V((-.09, .24, 3.69)), V((.09, .24, 3.69)), V((.07, .24, 3.725)), V((-.07, .24, 3.725))], [V((-.012, .36, 3.6)), V((.012, .36, 3.6)), V((.01, .365, 3.615)), V((-.01, .365, 3.615))]])
    h.loft("trim", [[V((-.13, .1, 3.5)), V((.13, .1, 3.5)), V((.145, .1, 3.58)), V((-.145, .1, 3.58))], [V((-.07, .23, 3.49)), V((.07, .23, 3.49)), V((.08, .23, 3.56)), V((-.08, .23, 3.56))], [V((-.012, .33, 3.525)), V((.012, .33, 3.525)), V((.01, .335, 3.55)), V((-.01, .335, 3.55))]])
    for s in (-1, 1):
        ear = helm(.27 * s, .5)
        h.lathe("dark", ear - V((.01 * s, 0, 0)), ear + V((.035 * s, 0, 0)), [(0, .06), (.7, .06), (1, .04)], 10)
        h.slab("shell", [ear + V((.02 * s, .03, .02)), ear + V((.02 * s, -.03, -.02)), ear + V((.05 * s, -.24, .09)), ear + V((.05 * s, -.2, .12))], .016, (s, 0, 0))
    h.panel("stripe", helm, .47, .53, .5, .93, 2, 3, h=.014, th=.03, bevel=.006)
    nape = helm(.5, .24)
    h.box("dark", nape + V((0, -.015, 0)), (.11, .06, .085), bevel=.015)
    h.build(root)

    # ------------------------------------------------ the one big engine
    e = P("engine", (0, -.36, 3.92))
    F, B, ez = .8, -1.65, 4.24
    a0, b0 = V((0, F, ez)), V((0, B, ez))
    T = lambda t: a0.lerp(b0, t)
    eng = Surf(a0, b0, OUT, UP, round_rows((0, .245), (.12, .3), (.36, .355), (.5, .365), (.62, .345), (.8, .39), (1, .45)))
    e.hoop("shell", a0, b0, [(.01, .222), (0, .24), (.012, .26), (.1, .3), (.108, .28), (.108, .25), (.04, .23)], 20)
    e.hoop("dark", a0, b0, [(.012, .22), (.012, .232), (.11, .25), (.11, .21)], 18)
    e.lathe("dark", a0, b0, [(.075, 0), (.075, .225), (.12, .28), (.36, .33), (.55, .335), (.62, .3), (.75, .33), (.8, .35), (.8, 0)], 18)
    fan(e, T, .055, .215, 7)
    e.lathe("trim", T(.012), T(.068), [(0, 0), (.4, .045), (1, .07)], 10)
    for k in range(6):                                                                     # cowl in six staves
        u0 = k / 6 + .008
        e.panel("shell", eng, u0, u0 + .15, .2, .5, 3, 2, h=.02, th=.05, bevel=.01)
        if k in (0, 1, 5, 4):
            e.panel("metal", eng, u0 + .02, u0 + .13, .115, .185, 2, 1, h=.008, th=.03, bevel=.006)
    e.hoop("trim", a0, b0, [(.515, .33), (.515, .378), (.545, .374), (.545, .33)], 20)
    # Bare hot section: manifold pipes over a dark core, because covers weigh something.
    for k in range(8):
        g = (k + .5) / 8
        q0, q1, q2 = eng(g, .55), eng(g + .03, .63), eng(g + .06, .76)
        e.pipe("metal", [q0, q1 + (q1 - T(.63)) * .06, q2], .026, 5, 2)
    e.hoop("stripe", a0, b0, [(.635, .32), (.635, .372), (.655, .376), (.655, .32)], 18)
    # Bell: overlapping petals, flared.
    e.hoop("dark", T(.77), T(.985), [(0, .33), (1, .425), (1, .4), (.2, .3)], 18)
    for k in range(12):
        e.panel("metal", eng, k / 12 + .005, k / 12 + .078, .765, 1.0, 1, 2, h=.014, th=.03, bevel=.006)
    e.hoop("glow", T(.9), T(.915), [(0, .33), (1, .325), (1, .27), (0, .275)], 18)
    e.lathe("metal", T(.84), T(.94), [(0, .19), (.4, .165), (1, 0)], 12)
    # Nose strake, keel, fin axle.
    blade(e, "trim", lambda y, z: V((0, y, z)), OUT, [(.62, -.02, 4.52, .03), (.42, -.06, 4.68, .012)])
    e.body("metal", Surf((0, .3, 3.88), (0, -.95, 3.9), OUT, UP, [(0, .03, .05, .02, 0), (.3, .085, .07, .05, 0), (.65, .1, .07, .05, 0), (1, .03, .05, .02, 0)], 3), 8, 4)
    e.tube("dark", (-.49, -.95, 4.34), (.49, -.95, 4.34), .05, sides=8)
    ob = e.build(root)
    empty("nozzle", b0, ob)

    for side, s in (("L", -1), ("R", 1)):
        X = lambda x, y, z: V((x * s, y, z))
        ox = X(1, 0, 0)

        # -------------------------------------------- fin
        f = P(f"fin_{side}", X(.48, -.95, 4.34))
        at = lambda y, z: X(.48 + (z - 4.34) * .36, y, z)
        n = X(.94, 0, -.34).normalized()
        blade(f, "trim", at, n, [(-.8, -1.44, 4.32, .045), (-1.0, -1.53, 4.64, .034)])
        blade(f, "stripe", at, n, [(-1.01, -1.535, 4.655, .034), (-1.1, -1.575, 4.8, .029)])
        blade(f, "trim", at, n, [(-1.11, -1.58, 4.815, .029), (-1.42, -1.74, 5.27, .01)])
        f.tube("stripe", at(-.86, 4.34), at(-1.2, 4.34), .055, sides=8)
        f.build(root)

        # -------------------------------------------- leg
        hip, knee, ankle = X(.56, -.08, 2.6), X(.76, .4, 1.55), X(.9, 0, .42)
        t = P(f"thigh_{side}", hip)
        t.drum(hip + X(.06, 0, 0), ox, .15, .19, "dark", "metal", "stripe")
        for dy in (-.055, .055):
            t.tube("metal", hip + X(.06, dy, 0), knee + X(.0, dy * .8, 0), .04, .036, 7)
        th = Surf(hip + X(.06, 0, 0), knee, ox, FWD, [(0, .09, .15, .13, 0), (.3, .105, .19, .13, .01), (.75, .085, .15, .1, 0), (1, .07, .11, .08, 0)], 2.0)
        t.panel("shell", th, -.09, .34, .16, .82, 6, 3, h=0, th=.03, bevel=.012, back=True)
        t.panel("dark", th, .15, .27, .34, .66, 2, 1, h=.012, th=.02, bevel=.005)
        t.pipe("dark", [hip + X(0, -.13, -.04), hip.lerp(knee, .35) + X(-.03, -.12, 0), knee + X(-.04, -.1, .07)], .018, 5, 3)
        top = hip.lerp(knee, .45) + X(.08, -.2, 0)
        t.box("metal", hip.lerp(knee, .45) + X(.06, -.11, 0), (.09, .24, .08), bevel=.02)
        ob = t.build(root)
        empty(f"shock_top_{side}", top, ob)

        k = P(f"shin_{side}", knee)
        k.drum(knee, ox, .14, .22, "dark", "metal", "stripe")
        for dy in (-.045, .045):
            k.tube("metal", knee + V((0, dy, 0)), ankle + V((0, dy * .7, 0)), .038, .034, 7)
        sh_ = Surf(knee, ankle, ox, FWD, [(0, .11, .17, .1, 0), (.25, .1, .165, .1, 0), (.6, .08, .125, .08, 0), (1, .055, .07, .06, 0)], 2.0)
        k.panel("trim", sh_, -.16, .18, -.13, .1, 5, 2, h=.022, th=.035, bevel=.012)
        k.panel("shell", sh_, -.15, .27, .14, .78, 6, 3, h=.008, th=.03, bevel=.012, back=True)
        k.panel("dark", sh_, .1, .19, .3, .6, 1, 2, h=.016, th=.02, bevel=.005)
        sm = knee.lerp(ankle, .42)
        stir = V((.6 * s, sm.y - .02, sm.z))
        k.hoop("metal", sm - X(.04, 0, 0), sm - X(.1, 0, 0), [(0, .085), (.8, .085), (1, .07), (1, .05), (0, .05)], 10)
        ob = k.build(root)
        empty(f"stirrup_at_{side}", stir, ob)
        empty(f"strut_at_{side}", sm, ob)
        P(f"strut_{side}", sm).lathe("metal", sm, stir, [(0, .046), (.5, .046), (.51, .032), (1, .032)], 8).build(root)

        # Clip-in boot plate: toe bow, heel cup, ankle strap. The pilot's own boot shows.
        b = P(f"stirrup_{side}", stir)
        sole = Surf(stir + V((0, -.17, -.045)), stir + V((0, .31, -.045)), ox, UP, [(0, .07, .016, .02, 0), (.3, .085, .018, .025, 0), (.7, .1, .018, .025, 0), (1, .055, .014, .01, 0)], 4)
        b.body("metal", sole, 10, 4)
        toe = Surf(stir + V((0, .12, -.03)), stir + V((0, .23, -.03)), ox, UP, [(0, .098, .125, .01, 0), (1, .088, .085, .01, 0)], 2.4)
        b.panel("shell", toe, -.26, .26, 0, 1, 6, 1, h=0, th=.022, bevel=.008, back=True)
        cup = Surf(stir + V((0, 0, -.03)), stir + V((0, -.02, .2)), ox, FWD, [(0, .092, .1, .135, 0), (1, .1, .105, .125, 0)], 2.2)
        b.panel("shell", cup, .27, .73, 0, .8, 6, 2, h=0, th=.024, bevel=.009, back=True)
        b.panel("dark", cup, -.26, .26, .74, .92, 6, 1, h=0, th=.02, bevel=.005)
        b.lathe("dark", stir + X(.085, 0, .0), stir + X(.13, 0, .0), [(0, .06), (.7, .06), (1, .045)], 10)
        b.build(root)

        # -------------------------------------------- skate: a blade
        a = P(f"skate_{side}", ankle)
        cx = .9 * s
        O = lambda kx, ky, z, nose=0.0: outline(cx, .05, kx, ky, z, nose, 12, .7, .45)
        a.loft("dark", [O(.2, .46, .045), O(.29, .53, .115)])
        a.loft("shell", [O(.3, .55, .11, .06), O(.35, .58, .14, .13), O(.335, .57, .18, .1), O(.2, .42, .26, .03), O(.13, .28, .3)])
        a.loft("trim", [outline(cx, .36, .17, .2, .17, .09, 10, .8, .5), outline(cx, .34, .125, .16, .262, .04, 10, .8, .5), outline(cx, .32, .08, .12, .282, .02, 10, .8, .5)])
        for dy in (-.22, .25):
            a.box("glow", (cx, .05 + dy, .04), (.2, .2, .02), bevel=0)
        for q in (-1, 1):
            a.box("metal", ankle + V((.1 * q, 0, -.08)), (.04, .19, .22), bevel=.02, taper=.7)
            a.slab("trim", [V((cx + .26 * q, -.2, .2)), V((cx + .3 * q, -.52, .18)), V((cx + .37 * q, -.66, .34)), V((cx + .34 * q, -.52, .34))], .02, (q, 0, .25))
        a.lathe("dark", ankle - X(.135, 0, 0), ankle + X(.135, 0, 0), [(0, .05), (.05, .072), (.95, .072), (1, .05)], 10)
        a.box("metal", (cx, -.46, .21), (.26, .14, .11), bevel=.025).box("dark", (cx, -.525, .21), (.22, .03, .08), bevel=.005).box("glow", (cx, -.54, .21), (.18, .02, .04), bevel=0)
        bot = ankle + X(.08, -.24, .02)
        a.box("metal", ankle + X(.07, -.17, -.02), (.08, .22, .08), bevel=.02)
        ob = a.build(root)
        empty(f"shock_bottom_{side}", bot, ob)
        empty(f"heel_{side}", (cx, -.55, .2), ob)

        # Coil-over: the long-travel leg is this machine's signature, so the spring stays.
        D, d = (bot - top).length, (bot - top).normalized()
        P(f"shock_body_{side}", top).lathe("dark", top - d * .03, top + d * D * .62, [(0, .045), (.05, .062), (.93, .062), (1, .048)], 10).lathe("metal", top + d * .02, top + d * .08, [(0, .1), (.6, .125), (1, .125)], 12).build(root)
        P(f"shock_rod_{side}", bot).tube("metal", bot, bot - d * D * .62, .03, sides=8).lathe("metal", bot - d * .02, bot - d * .08, [(0, .1), (.6, .125), (1, .125)], 12).build(root)
        P(f"shock_coil_{side}", top).coil("stripe", top + d * .08, bot - d * .08, .098, .022, 7, 8, 4).build(root)

        # -------------------------------------------- machine arm
        sh, el, wr = X(.84, -.2, 3.64), X(1.2, -.34, 2.98), X(1.24, .3, 2.5)
        u = P(f"upperarm_{side}", sh)
        u.tube("metal", sh + X(0, .045, 0), el + X(0, .04, 0), .042, .036, 7).tube("metal", sh + X(0, -.045, 0), el + X(0, -.04, 0), .042, .036, 7)
        ua = Surf(sh, el, ox, FWD, [(0, .09, .13, .11, 0), (.35, .09, .14, .12, 0), (1, .065, .09, .08, 0)], 2.0)
        u.panel("shell", ua, .02, .46, .27, .84, 5, 2, h=.0, th=.03, bevel=.011, back=True)
        u.build(root)

        g = P(f"forearm_{side}", el)
        ax, wd = (wr - el).normalized(), V((0, .6, .8))
        g.drum(el, ox, .115, .2, "dark", "metal", "stripe")
        g.body("dark", Surf(el, wr, ox, wd, round_rows((0, .07), (.3, .085), (1, .058)), 2.4), 8, 3)
        for q in (.16, .7):
            g.box("metal", el + ax * q * .8 + X(.12, 0, 0), (.13, .08, .07), rot=(-.93, 0, 0), bevel=.015)
        # Shield: a long kite, vented, swept to a point past the hand.
        sf = shield_fn(el, ax, wd, s, [(-.24, -.03, .1), (-.02, -.18, .25), (.4, -.28, .32), (.72, -.25, .26), (1.02, -.17, .12), (1.3, -.075, -.03)], .15, .1, .36)
        away = lambda p_, r, w_: ox
        g.grid("shell", lambda r, w_: sf(r, w_), away, 10, 6, 0, .036, .014, True)
        g.grid("trim", lambda r, w_: sf(lerp(.2, .62, r), lerp(.56, .9, w_)), away, 3, 2, .016, .03, .01)
        g.grid("shell", lambda r, w_: sf(lerp(.24, .86, r), lerp(.1, .48, w_)), away, 4, 2, .022, .035, .011)
        for q in range(3):
            g.grid("dark", lambda r, w_: sf(lerp(.4 + q * .1, .44 + q * .1, r), lerp(.17, .41, w_)), away, 1, 1, .028, .02, .004)
        g.grid("stripe", lambda r, w_: sf(lerp(.68, .74, r), lerp(.52, .95, w_)), away, 1, 2, .012, .02, .005)
        lev = el.lerp(wr, .55) - X(.08, 0, 0)
        g.lathe("metal", lev + X(.04, 0, 0), lev - X(.03, 0, 0), [(0, .055), (.6, .055), (1, .038)], 10)
        ob = g.build(root)
        empty(f"lever_at_{side}", lev, ob)

        w = P(f"claw_{side}", wr)
        w.lathe("metal", wr - ax * .02, wr + ax * .12, [(0, .05), (.3, .08), (1, .06)], 10)
        for dx, up in ((-.05, .045), (.05, .045), (0, -.06)):
            r0 = wr + ax * .1 + V((dx, 0, 0)) + wd * up
            r1 = r0 + ax * .13 + V((dx * .4, 0, 0)) + wd * up * .5
            w.tube("metal", r0, r1, .028, .024, 6).tube("metal", r1, r1 + ax * .15 - wd * up * .9, .024, .007, 6)
        w.build(root)

        # -------------------------------------------- pilot's legs
        ph, pa = X(.15, .04, 2.36), stir + V((0, 0, .1))
        pk = two_bone(ph, pa, (.15 * s, 1, 0), .72, .72)
        q = P(f"pilot_thigh_{side}", ph).limb("suit", ph, pk, .132, .086, 1.16, 10)
        ts = limb_surf(ph, pk, ox, FWD, .132, .086, 1.12)
        q.panel("dark", ts, .19, .3, .08, .95, 1, 3, h=.012, th=.03, bevel=.005)
        q.panel("dark", ts, .0, 1.0, .5, .57, 10, 1, h=.013, th=.02, bevel=.004)
        q.panel("shell", ts, -.1, .17, .3, .8, 4, 2, h=.032, th=.04, bevel=.01)
        q.build(root)
        ps = P(f"pilot_shin_{side}", pk).limb("suit", pk, pa, .085, .054, 1.35, 10)
        ss_ = Surf(pk, pa, ox, FWD, [(0, .085, .09, .085, 0), (.3, .095, .09, .1, 0), (1, .058, .062, .058, 0)])
        ps.panel("stripe", ss_, -.18, .18, -.08, .11, 4, 2, h=.024, th=.035, bevel=.012)
        ps.panel("trim", ss_, -.13, .13, .17, .8, 3, 3, h=.014, th=.03, bevel=.009)
        ps.panel("dark", ss_, 0, 1.0, .42, .5, 9, 1, h=.01, th=.02, bevel=.004)
        ps.build(root)
        P(f"pilot_foot_{side}", pa).body("dark", Surf(pa + V((0, -.09, -.055)), pa + V((0, .2, -.075)), ox, UP, [(0, .055, .07, .05, 0), (.35, .068, .09, .05, 0), (.75, .072, .05, .045, 0), (1, .045, .025, .03, 0)], 2.4), 10, 4).build(root)

        # -------------------------------------------- pilot's arms: half-sleeves
        psh, grip = X(.3, .01, 3.27), X(.82, .36, 2.88)
        pe = two_bone(psh, grip, (.5 * s, -.7, -.6), .5, .47)
        q = P(f"pilot_upperarm_{side}", psh).limb("suit", psh, pe, .09, .062, 1.12, 10)
        us = limb_surf(psh, pe, ox, FWD, .09, .062, 1.08)
        q.panel("shell", us, .06, .44, .0, .34, 4, 2, h=.016, th=.03, bevel=.01)
        q.panel("dark", us, .2, .3, .38, .98, 1, 2, h=.01, th=.02, bevel=.004)
        q.build(root)
        q = P(f"pilot_forearm_{side}", pe).limb("suit", pe, grip, .064, .048, 1.2, 10)
        fs = Surf(pe, grip, ox, UP, round_rows((0, .08), (.4, .092), (1, .08)), 2.2)
        q.panel("shell", fs, -.06, .42, .16, .92, 6, 3, h=0, th=.026, bevel=.01, back=True)
        for v in (.28, .72):
            q.panel("dark", fs, 0, 1, v, v + .1, 10, 1, h=.006, th=.022, bevel=.004)
        q.lathe("dark", pe - ox * .06, pe + ox * .06, [(0, .045), (.15, .064), (.85, .064), (1, .045)], 8)
        q.build(root)
        pdir = (grip - pe).normalized()
        up_ = (UP - pdir * UP.dot(pdir)).normalized()
        q = P(f"pilot_hand_{side}", grip)
        q.box("stripe", grip + pdir * .02, (.09, .1, .12), bevel=.028)
        for i in range(4):
            q.box("stripe", grip + pdir * .075 + up_ * (.045 - i * .03), (.078, .05, .026), rot=(math.asin(pdir.z), 0, math.atan2(-pdir.x, pdir.y)), bevel=.008)
        q.tube("dark", grip + pdir * .055 - up_ * .11, grip + pdir * .055 + up_ * .13, .022, sides=8)
        q.build(root)
        q = P(f"link_{side}", grip)
        q.body("dark", Surf(grip - (lev - grip) * .06, lev, UP, FWD, [(0, .035, .025, .025, 0), (.25, .06, .028, .028, 0), (.75, .045, .024, .024, 0), (1, .035, .03, .03, 0)], 2.4), 8, 3)
        q.build(root)


# ================================================================ HEAVY
def heavy_thruster(root, name, nozzle, at, k):
    """Square thruster at scale k: split armour over a dark box, deep louvred nozzle."""
    at = V(at)
    W = lambda x, y, z=0.0: at + V((x * k, y * k, z * k))
    d = P(name, W(0, .12))
    box = Surf(W(0, .43), W(0, -.4), OUT, UP, [(0, .28 * k, .22 * k, .22 * k, 0), (.12, .35 * k, .285 * k, .285 * k, 0), (.7, .37 * k, .3 * k, .3 * k, 0), (1, .36 * k, .29 * k, .29 * k, 0)], 7)
    d.body("dark", box, 12, 3)
    for u0, u1 in ((-.115, .115), (.385, .615)):                                          # top and bottom
        d.panel("shell", box, u0, u1, .1, .62, 3, 1, h=.022 * k, th=.05 * k, bevel=.018 * k + .003)
        d.panel("shell", box, u0, u1, .68, .97, 3, 1, h=.022 * k, th=.05 * k, bevel=.018 * k + .003)
    for m in (-1, 1):
        d.panel("shell", box, .135 * m, .365 * m, .1, .97, 3, 1, h=.022 * k, th=.05 * k, bevel=.018 * k + .003)
        d.panel("dark", box, .18 * m, .32 * m, .28, .66, 2, 1, h=.03 * k, th=.02, bevel=.004)
        for q in range(3):
            d.panel("metal", box, .19 * m, .31 * m, .31 + q * .115, .37 + q * .115, 2, 1, h=.046 * k, th=.03, bevel=.004)
        for z in (-1, 1):
            d.lathe("dark", W(.33 * m, -.425, .26 * z), W(.33 * m, -.5, .26 * z), [(0, .035 * k), (1, .028 * k)], 6)
    # Nozzle frame: four mitred bars round a deep box.
    for z in (-1, 1):
        d.box("trim", W(0, -.44, .29 * z), (.8 * k, .11 * k, .085 * k), bevel=.02 * k)
        d.box("trim", W(.36 * z, -.44, 0), (.085 * k, .11 * k, .52 * k), bevel=.02 * k)
    d.box("dark", W(0, -.41), (.64 * k, .05 * k, .5 * k), bevel=0)
    for z in (-.17, -.057, .057, .17):
        d.box("metal", W(0, -.455, z), (.62 * k, .085 * k, .025 * k), rot=(.5, 0, 0), bevel=0)
    d.box("glow", W(0, -.438, 0), (.6 * k, .01, .03 * k), bevel=0)
    # Intake: slatted mouth.
    d.box("dark", W(0, .43), (.5 * k, .06 * k, .36 * k), bevel=0)
    for z in (-.12, 0, .12):
        d.box("metal", W(0, .455, z), (.5 * k, .06 * k, .03 * k), rot=(-.5, 0, 0), bevel=0)
    empty(nozzle, W(0, -.5), d.build(root))


def build_heavy():
    root = start("frame_b", COLORS_B)

    # ------------------------------------------------ pelvis: the bottom of the tub
    p = P("pelvis", (0, 0, 2.2))
    hips = Surf((0, .05, 1.92), (0, .05, 2.42), OUT, FWD, [(0, .1, .1, .1, 0), (.18, .22, .18, .18, 0), (.5, .29, .2, .21, 0), (.8, .27, .19, .19, 0), (1, .24, .175, .17, 0)], 2.3)
    p.body("suit", hips, 12, 4)
    p.panel("dark", hips, .12, .88, .42, .98, 10, 1, h=.06, th=.05)
    p.panel("shell", hips, -.1, .1, .36, .92, 4, 2, h=.085, th=.06, bevel=.018, back=True)
    p.panel("dark", hips, -.05, .05, .6, .72, 1, 1, h=.095, th=.02, bevel=.005)
    p.panel("glow", hips, -.03, .03, .63, .69, 1, 1, h=.1, th=.02, bevel=.002)
    for s in (-1, 1):
        p.panel("shell", hips, .115 * s, .3 * s, .4, .95, 4, 2, h=.1, th=.06, bevel=.018, skew=-.08, back=True)
        # Hip beam, then the outrigger that carries the thruster pod.
        p.body("metal", Surf((.16 * s, -.24, 2.22), (.5 * s, -.08, 2.2), UP, FWD, [(0, .15, .11, .1, 0), (1, .14, .12, .12, 0)], 4), 10, 2)
        rig = Surf((.38 * s, -.32, 2.24), (1.2 * s, -.5, 1.8), UP, FWD, [(0, .12, .1, .1, 0), (.4, .085, .075, .075, 0), (1, .1, .085, .085, 0)], 4)
        p.body("metal", rig, 10, 3)
        p.panel("shell", rig, -.17, .17, .12, .55, 3, 1, h=.03, th=.05, bevel=.014).panel("shell", rig, .33, .67, .12, .55, 3, 1, h=.03, th=.05, bevel=.014)
        p.pipe("dark", [(.3 * s, -.4, 2.36), (.6 * s, -.46, 2.24), (.9 * s, -.52, 2.04), (1.12 * s, -.54, 1.92)], .032, 6, 3)
    tail = Surf((0, -.42, 1.96), (0, -.42, 2.56), OUT, -FWD, [(0, .22, .06, .08, .02), (.18, .33, .1, .12, .02), (.82, .34, .1, .12, .02), (1, .26, .05, .1, -.02)], 6)
    p.body("shell", tail, 12, 4)
    for s in (-1, 1):
        p.panel("dark", tail, .165 * s, .19 * s, .2, .8, 1, 1, h=.012, th=.02, bevel=.004)
        for z in (2.08, 2.44):
            p.lathe("dark", (.27 * s, -.51, z), (.27 * s, -.545, z), [(0, .026), (1, .022)], 6)
    p.number("dark", "44", Matrix.Translation((0, -.545, 2.26)) @ FACE_BACK, .4)
    p.box("dark", (0, -.44, 1.97), (.36, .12, .06), bevel=.012).box("glow", (0, -.505, 1.975), (.26, .015, .025), bevel=0)
    p.build(root)

    # ------------------------------------------------ chest: tub, collar, reactor, hood
    c = P("chest", (0, 0, 2.36))
    torso = Surf((0, .05, 2.34), (0, .03, 3.26), OUT, FWD, [(0, .23, .165, .16, 0), (.4, .27, .19, .17, 0), (.65, .31, .21, .18, 0), (.76, .28, .17, .16, 0), (.86, .15, .12, .13, 0), (1, .1, .1, .105, .02)])
    c.body("suit", torso, 12, 6)
    c.tube("suit", (-.34, .03, 2.99), (.34, .03, 2.99), .125, sides=10)
    tub = Surf((0, .05, 2.42), (0, .04, 3.16), OUT, FWD, [(0, .27, .22, .22, 0), (.3, .32, .28, .25, 0), (.62, .36, .32, .27, .01), (.84, .35, .32, .27, .01), (1, .3, .27, .25, 0)], 3)
    # Belly: three lapped plates that slide over each other.
    for i in range(3):
        c.panel("shell" if i % 2 else "dark", tub, -.17, .17, .0 + i * .115, .15 + i * .115, 4, 1, h=.0 + i * .016, th=.05, bevel=.008)
    for s in (-1, 1):
        # Glacis: thick sloped halves meeting on a keel, cut away for the arm.
        c.panel("shell", tub, .022 * s, lambda t: s * lerp(.215, .125, max(0, t - .3) / .7), .36, 1.0, 5, 4, h=.055, th=.08, bevel=.024, back=True)
        c.panel("dark", tub, .07 * s, .125 * s, .5, .72, 2, 1, h=.066, th=.02, bevel=.005)
        for q in range(2):
            c.panel("metal", tub, .075 * s, .12 * s, .53 + q * .09, .58 + q * .09, 1, 1, h=.082, th=.03, bevel=.004)
        # Tub walls: solid from under the arm round to the reactor.
        c.panel("shell", tub, .235 * s, .45 * s, .05, .56, 5, 2, h=.055, th=.07, bevel=.022)
        c.panel("metal", tub, .3 * s, .44 * s, .6, .92, 3, 1, h=.05, th=.06, bevel=.018)
        q_ = tub(.226 * s, .36)
        c.drum(q_ + V((.05 * s, 0, 0)), (s, 0, 0), .065, .08, "metal", "metal", "dark")
        # Collar: comes up to the pilot's chin and drops away behind, so the helmet can tip back.
        col = Surf((0, .04, 3.1), (0, .05, 3.36), OUT, FWD, [(0, .29, .28, .3, 0), (1, .27, .29, .32, .03)], 2.6)
        c.panel("trim", col, .028 * s, .2 * s, .0, .82, 5, 1, h=.02, th=.055, bevel=.018, back=True, skew=-.12)
        c.panel("dark", col, .22 * s, .47 * s, .0, .4, 5, 1, h=.0, th=.05, bevel=.014, back=True)
    c.panel("dark", tub, -.03, .03, .34, 1.02, 1, 4, h=.03, th=.06)
    c.panel("glow", tub, -.01, .01, .52, .72, 1, 1, h=.04, th=.02, bevel=.002)
    c.panel("dark", col, -.035, .035, -.05, .7, 1, 1, h=.0, th=.05)
    # Reactor: the pilot's back is bolted to it.
    core = Surf((0, -.4, 2.44), (0, -.4, 3.36), OUT, -FWD, [(0, .16, .08, .12, 0), (.18, .28, .13, .16, 0), (.6, .34, .16, .17, 0), (.88, .36, .15, .17, 0), (1, .28, .09, .15, 0)], 4)
    c.body("dark", core, 14, 5)
    for s in (-1, 1):
        c.panel("shell", core, .045 * s, .27 * s, .2, .56, 5, 2, h=.032, th=.05, bevel=.018, skew=.05)
        c.panel("shell", core, .045 * s, .27 * s, .62, .95, 5, 2, h=.032, th=.05, bevel=.018, skew=.05)
        for q in range(4):
            c.panel("metal", core, .075 * s, .155 * s, .66 + q * .06, .69 + q * .06, 1, 1, h=.055, th=.03, bevel=.004)
        c.pipe("dark", [(.26 * s, -.46, 2.62), (.38 * s, -.44, 2.8), (.42 * s, -.38, 3.1), (.36 * s, -.32, 3.34)], .036, 6, 3)
    c.panel("metal", core, -.032, .032, .16, .95, 1, 4, h=.02, th=.03, bevel=.006)
    for v in (.26, .44, .72):
        c.panel("glow", core, -.015, .015, v, v + .06, 1, 1, h=.028, th=.02, bevel=.002)
    for s in (-1, 1):
        # Shoulder beam and motor.
        yoke = Surf((0, -.28, 3.42), (.84 * s, -.2, 3.33), FWD, UP, [(0, .15, .13, .13, 0), (.5, .14, .12, .12, 0), (1, .17, .17, .17, 0)], 4)
        c.body("metal", yoke, 10, 3)
        c.drum((.95 * s, -.2, 3.32), (s, 0, 0), .21, .24, "dark", "metal", "shell")
        c.box("metal", (1.1 * s, .02, 3.42), (.09, .42, .14), bevel=.025)                    # airbrake hinge
        # Hunch: two lapped plates a side, stepping down from the hood.
        hu = Surf((.24 * s, -.08, 3.72), (1.06 * s, -.12, 3.5), FWD, UP, [(0, .36, .26, .16, 0), (.45, .37, .27, .16, 0), (1, .32, .22, .14, 0)], 3.4)
        c.panel("shell", hu, -.27, .27, .0, .5, 6, 1, h=.03, th=.08, bevel=.024, back=True)
        c.panel("shell", hu, -.26, .26, .46, .98, 6, 1, h=-.015, th=.08, bevel=.024, back=True)
        c.panel("dark", hu, -.09, .09, .12, .36, 3, 1, h=.036, th=.02, bevel=.005)
        c.panel("trim", hu, -.1, .1, .64, .74, 3, 1, h=-.003, th=.02, bevel=.006)
        c.lathe("dark", hu(.19, .24) + V((0, .02, 0)), hu(.19, .24) + V((0, .055, 0)), [(0, .034), (1, .026)], 6)
        # Struts holding the hood up in front of the shoulders.
        c.tube("metal", (.43 * s, -.16, 3.45), (.4 * s, .08, 3.76), .05, sides=8)
        # Hood lamps.
        c.box("dark", (.2 * s, .275, 3.86), (.13, .06, .085), bevel=.015).box("glow", (.2 * s, .306, 3.86), (.09, .012, .045), bevel=0)
    # Hood: a brow of armour over the helmet.
    hood = Surf((0, .27, 3.76), (0, -.42, 3.74), OUT, UP, [(0, .32, .17, .1, 0), (.4, .33, .22, .1, 0), (1, .33, .18, .1, 0)], 3.6)
    c.panel("shell", hood, -.26, .26, .12, .98, 6, 2, h=.0, th=.08, bevel=.024, back=True)
    c.panel("dark", hood, -.27, .27, -.0, .13, 6, 1, h=-.02, th=.09, bevel=.018, back=True)
    c.panel("metal", hood, -.07, .07, .24, .86, 2, 2, h=.04, th=.06, bevel=.014)
    for q in range(4):
        c.panel("dark", hood, -.055, .055, .32 + q * .13, .37 + q * .13, 1, 1, h=.046, th=.02, bevel=.004)
    c.build(root)

    m = P("booster_mount", (0, -.4, 3.5))
    m.box("metal", (0, -.48, 3.54), (.84, .16, .12), bevel=.02).box("metal", (0, -.6, 3.62), (.06, .42, .2), bevel=.015)
    m.lathe("dark", (-.52, -.69, 3.7), (.52, -.69, 3.7), [(0, .05), (.02, .062), (.98, .062), (1, .05)], 10)
    ob = m.build(root)
    ob.parent = bpy.data.objects["chest"]
    ob.location = m.pivot - ob.parent.location

    # ------------------------------------------------ helmet: a pressure lid
    h = P("pilot_head", (0, .03, 3.16))
    helm = Surf((0, .02, 3.16), (0, .02, 3.64), OUT, FWD, [(0, .11, .11, .11, .01), (.12, .17, .18, .165, .02), (.35, .2, .225, .205, .015), (.7, .2, .215, .22, 0), (.9, .16, .15, .175, -.01), (1, .09, .08, .1, -.02)], 3.4)
    h.body("suit", helm, 14, 7)
    h.panel("dark", helm, -.2, .2, .42, .66, 7, 2, h=.014, th=.03, bevel=.01)
    h.panel("glow", helm, -.13, .13, .5, .58, 4, 1, h=.022, th=.02, bevel=.004)
    h.panel("shell", helm, -.19, .19, .7, .82, 6, 1, h=.04, th=.05, bevel=.014)            # brow
    h.panel("shell", helm, .44, .56, .5, .95, 2, 3, h=.02, th=.04, bevel=.012)
    for s in (-1, 1):
        h.panel("shell", helm, .06 * s, .215 * s, .1, .38, 4, 2, h=.03, th=.045, bevel=.014)
        h.lathe("dark", (.085 * s, .2, 3.27), (.105 * s, .3, 3.245), [(0, .05), (.75, .05), (1, .036)], 10)      # filters
        ear = helm(.26 * s, .52)
        h.lathe("dark", ear - V((.01 * s, 0, 0)), ear + V((.045 * s, 0, 0)), [(0, .08), (.6, .08), (1, .06)], 10)
        h.pipe("dark", [(.1 * s, .21, 3.25), (.19 * s, .14, 3.2), (.2 * s, -.04, 3.22), (.11 * s, -.17, 3.26)], .02, 5, 3)
    h.box("dark", (0, -.2, 3.28), (.16, .08, .12), bevel=.02)
    h.build(root)

    for side, s in (("L", -1), ("R", 1)):
        X = lambda x, y, z: V((x * s, y, z))
        ox = X(1, 0, 0)
        out = Matrix(((0, 0, s, 0), (s, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))

        # -------------------------------------------- shoulder plate / airbrake
        f = P(f"fin_{side}", X(1.2, .24, 3.4))
        def fin(r, w_):
            y, z = lerp(.26, -.58, r), lerp(2.94, 3.78, w_)
            return X(1.25 + .05 * (1 - ((y + .16) / .42) ** 2) - .06 * max(0, (z - 3.45) / .33) ** 2, y, z)
        away = lambda p_, r, w_: ox
        f.grid("trim", fin, away, 4, 4, .03, .075, .024, True)
        f.grid("trim", lambda r, w_: fin(lerp(.16, .84, r), lerp(.34, .86, w_)), away, 3, 2, .056, .04, .014)
        f.grid("dark", lambda r, w_: fin(lerp(.16, .84, r), lerp(.14, .25, w_)), away, 3, 1, .036, .02, .005)
        for r in (.08, .92):
            for w_ in (.08, .92):
                f.lathe("dark", fin(r, w_) + ox * .025, fin(r, w_) + ox * .06, [(0, .036), (1, .028)], 6)
        f.tube("dark", X(1.19, .22, 3.1), X(1.19, .22, 3.64), .045, sides=8)
        f.build(root)

        heavy_thruster(root, f"pod_{side}", f"nozzle_{side}", X(1.32, -.62, 1.74), 1.0)
        heavy_thruster(root, f"booster_{side}", f"booster_nozzle_{side}", X(.31, -.78, 3.7), .74)

        # -------------------------------------------- leg
        hip, knee, ankle = X(.52, -.06, 2.2), X(.88, .32, 1.36), X(1.05, -.02, .5)
        t = P(f"thigh_{side}", hip)
        t.drum(hip + X(.07, 0, 0), ox, .21, .24, "dark", "metal", "shell")
        t.body("metal", limb_surf(hip.lerp(knee, .05), knee, ox, FWD, .14, .125, 1.0, 4), 8, 2)
        th = Surf(hip, knee, ox, FWD, [(0, .18, .2, .17, 0), (.35, .2, .25, .19, .01), (.75, .185, .23, .17, .01), (1, .17, .19, .14, 0)], 4)
        t.panel("shell", th, -.09, .13, .2, .9, 3, 2, h=0, th=.07, bevel=.022, back=True)
        t.panel("shell", th, .145, .36, .16, .84, 3, 2, h=0, th=.07, bevel=.022, back=True)
        t.panel("dark", th, -.07, .07, .42, .56, 2, 1, h=.01, th=.02, bevel=.005)
        t.panel("trim", th, .19, .31, .34, .46, 2, 1, h=.012, th=.02, bevel=.006)
        top = hip.lerp(knee, .4) + X(.08, -.2, 0)
        t.box("metal", hip.lerp(knee, .4) + X(.06, -.12, 0), (.15, .28, .14), bevel=.03)
        ob = t.build(root)
        empty(f"shock_top_{side}", top, ob)

        k = P(f"shin_{side}", knee)
        k.drum(knee + X(.01, 0, 0), ox, .195, .32, "dark", "metal", "shell")
        k.body("metal", limb_surf(knee.lerp(ankle, .05), ankle, ox, FWD, .13, .11, 1.0, 4), 8, 2)
        sh_ = Surf(knee, ankle, ox, FWD, [(0, .19, .24, .18, 0), (.2, .205, .27, .24, 0), (.6, .2, .25, .25, 0), (.92, .19, .2, .18, 0), (1, .18, .18, .16, 0)], 4)
        k.panel("trim", sh_, -.1, .15, -.14, .2, 4, 2, h=.03, th=.06, bevel=.02, back=True)
        k.panel("shell", sh_, -.11, .13, .24, .94, 3, 2, h=.02, th=.07, bevel=.022, back=True)
        k.panel("shell", sh_, .145, .4, .2, .9, 3, 2, h=.02, th=.07, bevel=.022, back=True)
        k.panel("dark", sh_, -.065, .065, .42, .76, 2, 1, h=.03, th=.02, bevel=.005)
        k.panel("metal", sh_, -.05, .05, .47, .53, 1, 1, h=.046, th=.03, bevel=.004).panel("metal", sh_, -.05, .05, .6, .66, 1, 1, h=.046, th=.03, bevel=.004)
        for v in (.32, .78):
            q_ = sh_(.25, v)
            k.lathe("dark", q_ + ox * .015, q_ + ox * .045, [(0, .034), (1, .026)], 6)
        sm = knee.lerp(ankle, .66)
        stir = V((.69 * s, sm.y + .02, sm.z))
        k.hoop("trim", sm - X(.08, 0, 0), sm - X(.2, 0, 0), [(0, .175), (.8, .175), (1, .15), (1, .11), (0, .11)], 14)
        ob = k.build(root)
        empty(f"stirrup_at_{side}", stir, ob)
        empty(f"strut_at_{side}", sm, ob)
        P(f"strut_{side}", sm).lathe("metal", sm, stir, [(0, .088), (.12, .104), (.3, .088), (.42, .104), (.6, .088), (.72, .104), (.9, .088), (1, .104)], 10).build(root)

        # Sunken boot: a bucket the pilot's leg disappears into.
        b = P(f"stirrup_{side}", stir)
        sole = Surf(stir + V((0, -.23, -.06)), stir + V((0, .39, -.06)), ox, UP, [(0, .12, .03, .04, 0), (.25, .14, .035, .04, 0), (.7, .155, .035, .04, 0), (1, .12, .03, .02, 0)], 6)
        b.body("dark", sole, 12, 4)
        toe = Surf(stir + V((0, .02, -.03)), stir + V((0, .375, -.03)), ox, UP, [(0, .135, .2, .01, 0), (.45, .15, .16, .01, 0), (.8, .145, .115, .01, 0), (1, .11, .06, .01, 0)], 4)
        b.panel("shell", toe, -.26, .26, 0, 1, 6, 3, h=0, th=.04, bevel=.014)
        b.panel("trim", toe, -.24, .24, .66, .98, 6, 1, h=.02, th=.03, bevel=.01)
        cup = Surf(stir + V((0, 0, -.03)), stir + V((0, -.02, .3)), ox, FWD, [(0, .13, .13, .18, 0), (.5, .145, .155, .185, 0), (1, .17, .18, .2, 0)], 3)
        b.panel("shell", cup, .02, .98, 0, .74, 10, 1, h=0, th=.04, bevel=.013, back=True)
        b.panel("trim", cup, .02, .98, .78, 1, 10, 1, h=.01, th=.05, bevel=.013, back=True)
        b.panel("dark", cup, -.028, .028, .1, .9, 1, 1, h=-.006, th=.03)
        b.lathe("dark", stir + X(.12, 0, .02), stir + X(.19, 0, .02), [(0, .125), (.7, .125), (1, .1)], 12)
        b.build(root)

        # -------------------------------------------- skate: a sled
        a = P(f"skate_{side}", ankle)
        cx, cy = 1.05 * s, .03
        O = lambda kx, ky, z, nose=0.0: outline(cx, cy, kx, ky, z, nose, 16, .3, .14)
        a.loft("dark", [O(.36, .58, .035), O(.44, .66, .13)])
        a.loft("trim", [O(.46, .68, .12), O(.5, .71, .155), O(.5, .71, .215), O(.45, .65, .25)])
        a.loft("shell", [O(.42, .62, .25), O(.41, .61, .3), O(.29, .44, .4), O(.25, .4, .4)])
        for dy in (-.27, .27):
            a.box("glow", (cx, cy + dy, .032), (.46, .26, .02), bevel=0)
        for q in (-1, 1):
            a.box("metal", (cx + .4 * q, cy - .05, .3), (.08, .62, .07), bevel=.018)
            a.box("dark", (cx + .15 * q, .48, .315), (.16, .13, .06), rot=(-.55, 0, 0), bevel=.01)
            a.box("metal", ankle + V((.165 * q, 0, -.06)), (.07, .32, .28), bevel=.035, taper=.7)
            a.lathe("dark", (cx + .4 * q, cy + .5, .2), (cx + .4 * q, cy + .5, .275), [(0, .045), (1, .036)], 6)
        a.lathe("dark", ankle - X(.22, 0, 0), ankle + X(.22, 0, 0), [(0, .08), (.04, .11), (.96, .11), (1, .08)], 12)
        a.box("metal", (cx, -.56, .275), (.56, .18, .17), bevel=.035).box("dark", (cx, -.645, .275), (.5, .03, .12), bevel=.005).box("glow", (cx, -.662, .275), (.42, .02, .06), bevel=0)
        bot = ankle + X(.08, -.26, 0)
        a.box("metal", ankle + X(.07, -.2, -.04), (.16, .24, .13), bevel=.03)
        ob = a.build(root)
        empty(f"shock_bottom_{side}", bot, ob)
        empty(f"heel_{side}", (cx, cy - .69, .25), ob)

        # Ram, not a spring.
        D, d = (bot - top).length, (bot - top).normalized()
        body = P(f"shock_body_{side}", top).lathe("dark", top - d * .04, top + d * D * .62, [(0, .07), (.05, .1), (.93, .1), (1, .08)], 12)
        for v in (.08, .3, .52):
            body.hoop("metal", top + d * D * v, top + d * D * (v + .07), [(0, .118), (1, .118), (1, .09), (0, .09)], 12)
        body.build(root)
        P(f"shock_rod_{side}", bot).tube("metal", bot, bot - d * D * .62, .052, sides=8).lathe("metal", bot + d * .03, bot - d * .12, [(0, .07), (.3, .1), (1, .08)], 10).build(root)

        # -------------------------------------------- machine arm
        sh, el, wr = X(1.0, -.2, 3.32), X(1.42, -.36, 2.68), X(1.46, .3, 2.2)
        u = P(f"upperarm_{side}", sh)
        u.body("metal", limb_surf(sh, el, ox, FWD, .14, .125, 1.0, 3), 10, 2)
        ua = Surf(sh, el, ox, FWD, [(0, .18, .19, .18, 0), (.4, .19, .2, .19, 0), (1, .15, .17, .16, 0)], 3.6)
        u.panel("shell", ua, .02, .48, .3, .84, 6, 2, h=0, th=.055, bevel=.02, back=True)
        u.panel("dark", ua, .17, .33, .42, .56, 2, 1, h=.01, th=.02, bevel=.005)
        u.tube("dark", sh.lerp(el, .15) + X(-.13, .07, -.03), el + X(-.12, .06, .03), .042, sides=8)
        u.build(root)

        g = P(f"forearm_{side}", el)
        ax, wd = (wr - el).normalized(), V((0, .588, .809))
        g.drum(el, ox, .175, .3, "dark", "metal", "shell")
        fa = Surf(el, wr, ox, wd, round_rows((0, .13), (.3, .155), (.75, .15), (1, .115)), 4)
        g.body("dark", fa, 12, 3)
        g.panel("metal", fa, -.13, .1, .2, .88, 3, 2, h=.025, th=.05).panel("metal", fa, .4, .6, .2, .88, 3, 2, h=.025, th=.05)
        for q in (.16, .72):
            g.box("metal", el + ax * q * .8 + X(.2, 0, 0), (.14, .16, .14), rot=(-.93, 0, 0), bevel=.025)
        # Slab shield: two plates thick, with the hazard band low and the number high.
        sf = shield_fn(el, ax, wd, s, [(-.4, -.12, .2), (-.18, -.32, .36), (.1, -.41, .42), (.5, -.4, .45), (.86, -.36, .39), (1.2, -.16, .14)], .27, .085, .46)
        g.grid("shell", lambda r, w_: sf(r, w_), away, 5, 6, .03, .12, .03, True)
        g.grid("shell", lambda r, w_: sf(lerp(.17, .55, r), lerp(.13, .87, w_)), away, 2, 3, .075, .06, .02)
        g.grid("trim", lambda r, w_: sf(lerp(.6, .9, r), lerp(.13, .87, w_)), away, 2, 3, .075, .06, .02)
        for q in range(3):
            g.grid("dark", lambda r, w_: sf(lerp(.625, .665, r) + q * .08 + .035 * w_, lerp(.19, .81, w_)), away, 1, 3, .083, .02, .004)
        for r, w_ in ((.1, .5), (.95, .5), (.42, .055), (.42, .945), (.75, .055), (.75, .945)):
            g.lathe("dark", sf(r, w_) + ox * .02, sf(r, w_) + ox * .062, [(0, .034), (1, .026)], 6)
        num = sf(.35, .5)
        g.number("dark", "44", Matrix.Translation(num + ox * .082) @ out, .36)
        lev = el.lerp(wr, .55) - X(.12, 0, 0)
        g.lathe("metal", lev + X(.05, 0, 0), lev - X(.07, 0, 0), [(0, .11), (.6, .11), (1, .08)], 12)
        ob = g.build(root)
        empty(f"lever_at_{side}", lev, ob)

        w = P(f"claw_{side}", wr)
        tilt = (-.63, 0, 0)
        w.lathe("metal", wr - ax * .03, wr + ax * .08, [(0, .1), (.3, .13), (1, .12)], 12)
        w.box("dark", wr + ax * .15, (.27, .18, .2), rot=tilt, bevel=.04)
        for dx in (-.095, 0, .095):
            w.box("metal", wr + ax * .29 + wd * .05 + V((dx, 0, 0)), (.08, .12, .16), rot=tilt, bevel=.02)
            w.box("metal", wr + ax * .39 - wd * .01 + V((dx, 0, 0)), (.07, .14, .1), rot=(-1.2, 0, 0), bevel=.02)
        w.box("metal", wr + ax * .24 - wd * .13, (.1, .1, .2), rot=(-.35, 0, 0), bevel=.022)
        w.build(root)

        # -------------------------------------------- pilot's legs
        ph, pa = X(.16, .06, 2.1), stir + V((0, 0, .11))
        pk = two_bone(ph, pa, (.15 * s, 1, 0), .76, .76)
        q = P(f"pilot_thigh_{side}", ph).limb("suit", ph, pk, .155, .108, 1.14, 10)
        ts = limb_surf(ph, pk, ox, FWD, .155, .108, 1.1, 2.4)
        q.panel("shell", ts, -.2, .34, .18, .72, 6, 2, h=.03, th=.05, bevel=.015, back=True)
        q.panel("dark", ts, .36, .78, .3, .68, 4, 1, h=.03, th=.04, bevel=.008)
        q.panel("dark", ts, -.12, .04, .36, .58, 2, 1, h=.038, th=.02, bevel=.005)
        q.build(root)
        ps = P(f"pilot_shin_{side}", pk).limb("suit", pk, pa, .105, .07, 1.25, 10)
        ss_ = Surf(pk, pa, ox, FWD, [(0, .11, .115, .11, 0), (.3, .12, .115, .12, 0), (1, .085, .09, .085, 0)], 2.5)
        ps.panel("shell", ss_, -.22, .22, -.12, .14, 5, 2, h=.045, th=.055, bevel=.018)
        ps.panel("shell", ss_, -.24, .24, .19, .78, 6, 2, h=.03, th=.045, bevel=.015)
        ps.panel("dark", ss_, .27, .73, .22, .76, 5, 1, h=.02, th=.04, bevel=.008)
        ps.build(root)
        P(f"pilot_foot_{side}", pa).box("suit", pa + V((0, .06, -.07)), (.14, .28, .09), taper=.8).build(root)

        # -------------------------------------------- pilot's arms: closed gauntlets
        psh, grip = X(.35, .03, 2.99), X(.96, .42, 2.62)
        pe = two_bone(psh, grip, (.5 * s, -.7, -.6), .54, .5)
        q = P(f"pilot_upperarm_{side}", psh).limb("suit", psh, pe, .118, .085, 1.1, 10)
        us = limb_surf(psh, pe, ox, FWD, .118, .085, 1.06, 2.4)
        q.panel("shell", us, -.02, .52, -.04, .4, 6, 2, h=.04, th=.05, bevel=.016, back=True)
        q.panel("shell", us, .06, .44, .46, .8, 4, 1, h=.024, th=.04, bevel=.012)
        q.build(root)
        q = P(f"pilot_forearm_{side}", pe).limb("suit", pe, grip, .085, .065, 1.1, 8)
        fs = Surf(pe, grip, ox, UP, round_rows((0, .115), (.3, .14), (.75, .155), (1, .15)), 3.4)
        for u0 in (.03, .53):
            q.panel("shell", fs, u0, u0 + .44, .18, .84, 6, 2, h=0, th=.045, bevel=.015, back=True)
        q.hoop("trim", pe.lerp(grip, .86), pe.lerp(grip, 1.0), [(0, .165), (.8, .165), (1, .15), (1, .11), (0, .11)], 12)
        q.lathe("dark", pe - ox * .1, pe + ox * .1, [(0, .075), (.15, .1), (.85, .1), (1, .075)], 10)
        q.build(root)
        pdir = (grip - pe).normalized()
        up_ = (UP - pdir * UP.dot(pdir)).normalized()
        q = P(f"pilot_hand_{side}", grip)
        rot = (math.asin(pdir.z), 0, math.atan2(-pdir.x, pdir.y))
        q.box("shell", grip + pdir * .05, (.17, .13, .19), rot=rot, bevel=.035)
        for i in range(3):
            q.box("dark", grip + pdir * .135 + up_ * (.056 - i * .056), (.15, .07, .048), rot=rot, bevel=.014)
        q.tube("dark", grip + pdir * .1 - up_ * .15, grip + pdir * .1 + up_ * .15, .03, sides=8)
        q.build(root)
        q = P(f"link_{side}", grip)
        beam = Surf(grip - (lev - grip) * .15, lev, UP, FWD, [(0, .085, .07, .07, 0), (.25, .125, .085, .085, 0), (.75, .115, .08, .08, 0), (1, .09, .08, .08, 0)], 4)
        q.body("dark", beam, 10, 3)
        q.panel("shell", beam, .04, .46, .28, .74, 3, 1, h=.018, th=.04, bevel=.01).panel("shell", beam, .54, .96, .28, .74, 3, 1, h=.018, th=.04, bevel=.01)
        q.build(root)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    art = os.path.abspath(next((a[6:] for a in args if a.startswith("--out=")), os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "art")))
    os.makedirs(os.path.join(art, "source"), exist_ok=True)
    for key, name, make in (("light", "frame_c", build_light), ("heavy", "frame_b", build_heavy)):
        if key not in args:
            continue
        if os.path.exists(os.path.join(art, "source", name + ".blend")) and "--force" not in args:
            print(f"SKIPPED {name}: the .blend exists. Add --force to throw it away and start over.")
            continue
        make()
        bf.export(art, name)
        tris, rows = 0, []
        for ob in bpy.data.objects:
            if ob.type == "MESH":
                ob.data.calc_loop_triangles()
                n = len(ob.data.loop_triangles)
                tris += n
                rows.append((n, ob.name))
        print("BUILT", key, name, tris, "triangles in", len(rows), "meshes. Largest:", sorted(rows)[-7:])
