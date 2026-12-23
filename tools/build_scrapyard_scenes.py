"""Writes the example assemblies (kits/scrapyard/*.tscn) and the test yard course.
Plain scene files: open and change them in Godot like any other. Only run this again if you
want to throw those changes away:  python3 tools/build_scrapyard_scenes.py --force
"""
import math
import os
import random
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PIECE = "res://art/kits/scrapyard/%s.glb"
KIT = "res://kits/scrapyard/%s.tscn"


class Scene:
    def __init__(self, name, root_type="Node3D"):
        self.name, self.root_type, self.res, self.nodes, self.used, self.head = name, root_type, {}, [], {}, []

    def ext(self, path, kind="PackedScene"):
        if path not in self.res:
            self.res[path] = (f"{len(self.res) + 1}", kind)
        return self.res[path][0]

    def unique(self, base):
        self.used[base] = self.used.get(base, 0) + 1
        return base if self.used[base] == 1 else f"{base}{self.used[base]}"

    @staticmethod
    def xf(x, y, z, yaw, scale=1.0):
        c, s = math.cos(math.radians(yaw)) * scale, math.sin(math.radians(yaw)) * scale
        return "Transform3D(%g, 0, %g, 0, %g, 0, %g, 0, %g, %g, %g, %g)" % (round(c, 5), round(s, 5), scale, round(-s, 5), round(c, 5), x, y, z)

    def group(self, name):
        name = self.unique(name)
        self.nodes.append(f'[node name="{name}" type="Node3D" parent="."]\n')
        return name

    def put(self, what, x=0, y=0, z=0, yaw=0, parent=".", scale=1.0, **props):
        path = (KIT if what.startswith("@") else PIECE) % what.lstrip("@")
        name = self.unique("".join(w.title() for w in what.lstrip("@").split("_")))
        extra = "".join(f"{k} = {v}\n" for k, v in props.items())
        self.nodes.append(f'[node name="{name}" parent="{parent}" instance=ExtResource("{self.ext(path)}")]\ntransform = {self.xf(x, y, z, yaw, scale)}\n{extra}')

    def script(self, name, script, x, y, z, **props):
        extra = "".join(f"{k} = {v}\n" for k, v in props.items())
        self.nodes.append(f'[node name="{name}" type="Marker3D" parent="."]\ntransform = {self.xf(x, y, z, 0)}\nscript = ExtResource("{self.ext(script, "Script")}")\n{extra}')

    def save(self, path):
        path = os.path.join(ROOT, path)
        if os.path.exists(path) and "--force" not in sys.argv:
            print("SKIPPED, exists:", os.path.relpath(path, ROOT))
            return
        os.makedirs(os.path.dirname(path), exist_ok=True)
        out = "[gd_scene format=3]\n\n" + "".join(f'[ext_resource type="{k}" path="{p}" id="{i}"]\n' for p, (i, k) in self.res.items())
        out += f'\n[node name="{self.name}" type="Node3D"]\n' + "".join(self.head) + "\n" + "\n".join(self.nodes)
        open(path, "w").write(out)
        print("WROTE", os.path.relpath(path, ROOT), len(self.nodes), "nodes")


def assemblies():
    # A tunnel through a ship, 48 m long and 48 m wide inside. Nothing crosses the road.
    s = Scene("HullTunnel")
    for i in range(6):
        z = -20 + i * 8
        s.put("hull_torn" if i in (1, 4) else "hull_side", 24, 0, z, 0)
        s.put("hull_torn" if i in (2, 4) else "hull_side", -24, 0, z, 180)
    s.save("kits/scrapyard/hull_tunnel.tscn")

    # A gantry crane over a road up to 56 m wide.
    s = Scene("Gantry")
    for x in (-31, 31):
        s.put("gantry_leg", x, 0, 0)
    for x in (-24, -8, 8, 24):
        s.put("gantry_beam", x, 28.4, 0)
    s.put("gantry_magnet", 14, 28.4, 0)
    s.save("kits/scrapyard/gantry.tscn")

    # 40 m of stacked containers. Row runs along Z.
    r = random.Random(4)
    s = Scene("ContainerWall")
    for level, count in enumerate((2, 2, 1)):
        for i in range(count):
            s.put("container", r.choice((0, 0, 0.6)), level * 4, -10 + i * 20 + (6 if level == 2 else 0), r.choice((0, 180)) + r.uniform(-1.5, 1.5) * (level > 0), hull_paint=r.choice((0, 1, 1, 2, 3)))
    for z in (-15, -3, 9):
        s.put("creeper", 2.0, 8, z, 90)
        s.put("creeper", -2.0, 8, z + 4, -90)
    s.save("kits/scrapyard/container_wall.tscn")

    # Up two levels, along, and off the end: 8 m up, with room to race underneath the deck.
    s = Scene("Overpass")
    s.put("ramp", 0, 0, 36, obstacle="true")
    s.put("ramp", 0, 4, 12, obstacle="true")
    for z in (22, 2):
        s.put("trestle", 0, 0, z, obstacle="true")
    for i in range(3):
        s.put("deck", 0, 8, -8 - i * 16)
        for lv in (0, 4):
            s.put("trestle", 0, lv, -15.5 - i * 16)
    for z in (-6, -22, -38):
        s.put("tyre_wall", 7.6, 8, z, 90)
    s.save("kits/scrapyard/overpass.tscn")

    # Somewhere to watch from. Not in the road.
    s = Scene("CrowdStand")
    for x, lv in ((-8, 0), (0, 0), (0, 4), (8, 0)):
        s.put("scaffold", x, lv, 0)
    s.put("tarp", 0, 8, 0)
    s.put("container_half", 14, 0, 1, 90)
    s.put("light_tower", -15, 0, 1, 180)
    s.put("drums", -9, 0, 4, 40)
    s.save("kits/scrapyard/crowd_stand.tscn")

    # Poles and pennants, 64 m along Z.
    s = Scene("PennantRun")
    for i in range(5):
        s.put("pole", 0, 0, -32 + i * 16, 0)
    for i in range(4):
        s.put("cable", 0, 0, -24 + i * 16, 0)
    s.save("kits/scrapyard/pennant_run.tscn")


def yard():
    r = random.Random(219)
    s = Scene("ScrapyardTest")
    s.head = [f'script = ExtResource("{s.ext("res://scripts/track/track_layout.gd", "Script")}")\n', 'display_name = "Scrapyard kit test"\n', "geometry_version = 2\n"]
    pt = "res://scripts/track/track_point.gd"
    # Loop: up the west straight, round the north end, down the wide east side, round the south.
    road = [(0, 200, 44), (0, 60, 44), (0, -100, 44), (0, -200, 44), (60, -285, 44), (150, -300, 48), (230, -235, 60), (250, -130, 96), (250, 10, 96), (250, 130, 84), (225, 235, 50), (140, 300, 44), (45, 280, 44)]
    for i, (x, z, w) in enumerate(road):
        s.script(f"Road{i + 1:02d}", pt, x, 0, z, road_width=f"{w}.0", left_wall="0.0", right_wall="0.0")
    s.script("Start", "res://scripts/track/track_marker.gd", 0, 0, 150, kind=0)
    for i, (x, z) in enumerate(((0, 0), (0, -170), (150, -300), (245, -170), (250, 124), (140, 300))):
        s.script(f"Checkpoint{i + 1}", "res://scripts/track/track_marker.gd", x, 0, z, kind=1)

    g = s.group("Ground")
    for i in range(6):
        for j in range(10):
            s.put("ground", -80 + i * 80, -0.12, -360 + j * 80, parent=g)

    # 1. A plain defined track: walls, a crane, a tunnel.
    a = s.group("LinearPart")
    s.put("@gantry", 0, 0, 96, parent=a)
    for z in (60, 20):
        s.put("@container_wall", -27, 0, z, parent=a)
        s.put("@container_wall", 27, 0, z, 180, parent=a)
    s.put("@hull_tunnel", 0, 0, -50, parent=a)
    s.put("@pennant_run", -25, 0, 168, parent=a)
    s.put("@pennant_run", 25, 0, 168, parent=a)
    for z in (-100, -124, -148):
        for x in (-26, 26):
            s.put("wall", x, 0, z, 90, parent=a)
            s.put("wall", x, 0, z - 8, 90, parent=a)
    for k in range(6):
        ang = math.radians(200 - k * 26)
        s.put("tyre_wall", 72 + 116 * math.cos(ang), 0, -205 - 116 * math.sin(ang) * 1.05, math.degrees(ang) - 90, parent=a)
    s.put("sign_right", -6, 0, -262, 0, parent=a)
    s.put("sign_right", -30, 0, -236, 20, parent=a)

    # 2. A fork: the bow splits the road off centre. Wide safe lane, or a narrow one that
    #    feeds the overpass. Off centre also matters to rivals, who follow one centre line.
    b = s.group("ForkPart")
    s.put("bow", 264, 0, -96, 180, parent=b)
    for z in (-66, -45, -24):
        s.put("container", 264, 0, z, parent=b, hull_paint=abs(z) % 4)
    s.put("container", 264, 4, -56, parent=b, hull_paint=1)
    s.put("creeper", 266, 4, -40, 90, parent=b)
    s.put("sign_right", 257, 0, -115, 180, parent=b)      # seen by someone driving toward +Z
    s.put("sign_left", 271, 0, -115, 180, parent=b)

    # 3. A volume: over the deck, under it, or past it.
    c = s.group("VolumePart")
    s.put("@overpass", 285, 0, 40, 180, parent=c)
    s.put("pile_small", 236, 0, 74, parent=c)
    s.put("bale", 246, 0, 40, 12, parent=c)
    s.put("bale", 246, 0, 45, -4, parent=c)
    s.put("bale", 246, 4, 42, 30, parent=c)

    # Everything around it.
    d = s.group("Dressing")
    for x, z, k in ((62, -150, "pile_large"), (70, 60, "pile_large"), (112, 10, "pile_small"), (150, -120, "pile_large"), (150, 150, "pile_large"), (-62, -190, "pile_large"), (330, -60, "pile_large"), (60, -20, "pile_small")):
        s.put(k, x, 0, z, r.uniform(0, 360), parent=d)
    s.put("wreck_walker", 42, 0, 128, 60, parent=d)
    s.put("wreck_walker", 196, 0, -60, -70, parent=d)
    s.put("wreck_engine", 38, 0, 142, 20, parent=d)
    s.put("wreck_engine", 194, 0, 60, 100, parent=d)
    s.put("@crowd_stand", -40, 0, 138, 90, parent=d)
    s.put("@crowd_stand", 192, 0, 14, 90, parent=d)
    s.put("@gantry", 126, 0, -60, 90, parent=d)
    for x, z, yaw in ((-34, 200, 90), (34, 200, -90), (312, -150, -90), (190, -150, 90), (312, 110, -90)):
        s.put("light_tower", x, 0, z, yaw, parent=d)
    for x, z in ((-28, 124), (29, -92), (204, 96), (300, 60)):
        s.put("drums", x, 0, z, r.uniform(0, 360), parent=d)
    for x, z, yaw in ((90, 96, 15), (90, 100, 12), (110, -170, 80), (176, 100, 5), (-50, 60, 3), (-50, 84, -4), (-58, 20, 88)):
        s.put("container", x, 0, z, yaw, parent=d, hull_paint=r.randrange(4))
    # Skyline: dead ships on the old slipways.
    for x, z, yaw, col in ((130, -470, 78, 1), (470, -120, 14, 0), (-210, -60, -8, 3), (60, 460, 100, 0)):
        s.put("hulk", x, -3, z, yaw, parent=d, hull_paint=col)
    e = s.group("Growth")
    def clear(x, z):
        return all(math.dist((x, z), (px, pz)) > w / 2 + 14 for (px, pz, w) in dense)
    dense = []
    for (x0, z0, w0), (x1, z1, w1) in zip(road, road[1:] + road[:1]):
        for k in range(12):
            t = k / 12
            dense.append((x0 + (x1 - x0) * t, z0 + (z1 - z0) * t, max(w0, w1) + 16))
    n = 0
    while n < 130:
        x, z = r.uniform(-110, 350), r.uniform(-380, 380)
        patch = math.sin(x * 0.031 + 1.3) + math.cos(z * 0.027) + r.uniform(-0.5, 0.5)
        if patch > 0.5 and clear(x, z):
            s.put(r.choice(("tree_a", "tree_a", "tree_b", "thicket")), round(x, 1), -0.1, round(z, 1), r.uniform(0, 360), parent=e, scale=round(r.uniform(0.85, 1.2), 2))
            n += 1
    s.save("courses/scrapyard_test.tscn")


assemblies()
yard()
