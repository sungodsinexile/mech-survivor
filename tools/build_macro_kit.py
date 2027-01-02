#!/usr/bin/env python3
"""Generate original, editable Godot macro-kit scenes. No Blender or outside assets.

Godot coordinates/metres. -Z is forward. Static bodies use world bit 1; intended
driving surfaces additionally use bit 4, as specified in FREEFORM_PHASE1.md.
Only --force replaces generated scenes. Never run on hand-edited copies.
"""
from pathlib import Path
import argparse
import math
import itertools

ROOT = Path(__file__).resolve().parents[1]
DEST = ROOT / "kits/macro"
MATERIALS = {
    "concrete": "kit_concrete", "steel": "kit_steel", "dark": "kit_dark",
    "hull": "kit_hull", "red": "kit_hull_red", "ochre": "kit_hull_ochre",
    "bone": "kit_hull_bone", "rust": "kit_rust", "rock": "rock",
    "mark": "kit_mark", "lamp": "kit_lamp",
}

def number(x):
    return f"{float(x):.6f}".rstrip("0").rstrip(".") or "0"

def vec(p):
    return "Vector3(" + ", ".join(number(x) for x in p) + ")"

class Scene:
    def __init__(self, name):
        self.name = name
        self.resources = {}
        self.subs = {}
        self.nodes = []
        self.names = set()

    def external(self, path, kind):
        if path not in self.resources:
            self.resources[path] = (kind, f"ext_{len(self.resources)+1}")
        return self.resources[path][1]

    def resource(self, key, kind, lines):
        if key not in self.subs:
            self.subs[key] = (kind, f"sub_{len(self.subs)+1}", lines)
        return self.subs[key][1]

    def name_for(self, name):
        assert name not in self.names, (self.name, name)
        self.names.add(name)
        return name

    def box(self, name, pos, size, material="concrete", collision=1, rot=(0,0,0)):
        self.name_for(name)
        mat = self.external(f"res://materials/{MATERIALS[material]}.tres", "Material")
        mesh = self.resource(("mesh", size, material), "BoxMesh",
                             [f'material = ExtResource("{mat}")', f"size = {vec(size)}"])
        xform = [f"position = {vec(pos)}"]
        if rot != (0,0,0): xform.append(f"rotation = {vec(rot)}")
        if collision:
            shape = self.resource(("shape", size), "BoxShape3D", [f"size = {vec(size)}"])
            self.nodes.extend([f'[node name="{name}" type="StaticBody3D" parent="."]',
                               *xform, f"collision_layer = {collision}", "collision_mask = 0", "",
                               f'[node name="Mesh" type="MeshInstance3D" parent="{name}"]',
                               f'mesh = SubResource("{mesh}")', "",
                               f'[node name="Shape" type="CollisionShape3D" parent="{name}"]',
                               f'shape = SubResource("{shape}")', ""])
        else:
            self.nodes.extend([f'[node name="{name}" type="MeshInstance3D" parent="."]',
                               *xform, f'mesh = SubResource("{mesh}")', ""])

    def kit(self, name, part, pos, yaw=0, paint=0):
        self.name_for(name)
        ext = self.external(f"res://art/kits/scrapyard/{part}.glb", "PackedScene")
        self.nodes.extend([f'[node name="{name}" parent="." instance=ExtResource("{ext}")]',
                           f"position = {vec(pos)}", f"rotation = {vec((0,yaw,0))}",
                           f"hull_paint = {paint}", ""])

    def instance(self, name, file, pos, yaw=0):
        self.name_for(name)
        ext=self.external(f"res://kits/macro/{file}.tscn","PackedScene")
        self.nodes.extend([f'[node name="{name}" parent="." instance=ExtResource("{ext}")]',
                           f"position = {vec(pos)}", f"rotation = {vec((0,yaw,0))}", ""])

    def beam(self, name, a, b, thickness, material="steel", collision=1):
        # Endpoints in the XY plane; Godot rotation about +Z.
        dx, dy = b[0]-a[0], b[1]-a[1]
        assert a[2] == b[2]
        self.box(name, tuple((x+y)/2 for x,y in zip(a,b)),
                 (math.hypot(dx,dy), thickness, thickness), material, collision,
                 (0,0,math.atan2(dy,dx)))

    def ramp(self, name, width, length, rise, origin=(0,0,0)):
        # Top surface runs from (0,0,+length/2) to (0,rise,-length/2).
        # Offset center by half slab thickness along the surface normal.
        angle=math.atan2(rise,length)
        thickness=2
        center=(origin[0],origin[1]+rise/2-thickness/2*math.cos(angle),
                origin[2]-thickness/2*math.sin(angle))
        self.box(name,center,(width,thickness,math.hypot(length,rise)),"concrete",5,(angle,0,0))
        # Painted contrasting side edges. Flush, non-colliding and readable at speed.
        for side in [-1,1]:
            p=(origin[0]+side*(width/2-1.2),origin[1]+rise/2+0.02,origin[2]+0.02*math.sin(angle))
            self.box(f"{name}Edge{side+2}",p,(1.2,0.04,math.hypot(length,rise)),"ochre",0,(angle,0,0))

    def text(self):
        lines=["[gd_scene format=3]", ""]
        for path,(kind,rid) in self.resources.items():
            lines.append(f'[ext_resource type="{kind}" path="{path}" id="{rid}"]')
        lines.append("")
        for kind,rid,props in self.subs.values():
            lines.extend([f'[sub_resource type="{kind}" id="{rid}"]', *props, ""])
        lines.extend([f'[node name="{self.name}" type="Node3D"]', "", *self.nodes])
        return "\n".join(lines).rstrip()+"\n"

def warehouse():
    s=Scene("WarehouseShell")
    # 120 x 80. Huge unobstructed center, open gables and side loading bays.
    for side in [-1,1]:
        x=side*58
        for i,z in enumerate([-36,-12,12,36]):
            s.box(f"Pier{side+2}_{i}",(x,11,z),(4,22,4),"concrete")
        s.box(f"Eave{side+2}",(x,22,0),(4,4,80),"steel")
        for i,z in enumerate([-24,24]):
            s.box(f"Wall{side+2}_{i}",(x,12,z),(2,16,18),"hull")
        # Sloping roof meets at the ridge. All roof pieces are non-navigable
        # overhead collision (not a ground candidate for Phase 1 AI).
        angle=-side*math.atan2(12,60)
        s.box(f"Roof{side+2}",(side*30,28,0),(math.hypot(60,12)+0.4,2,82),"dark",1,(0,0,angle))
        s.box(f"Fascia{side+2}",(side*59,22,0),(2,4,82),"ochre")
    for i,z in enumerate([-38,0,38]):
        s.box(f"Crossbeam{i}",(0,20,z),(116,3,3),"steel")
        s.beam(f"TrussL{i}",(-52,22,z),(0,33,z),2)
        s.beam(f"TrussR{i}",(0,33,z),(52,22,z),2)
    return s

def skeleton():
    s=Scene("IndustrialSkeleton")
    # 160 x 100, central passage 64 m wide; alternating wings at height 16.
    for side in [-1,1]:
        for row,x in enumerate([side*34,side*76]):
            for i,z in enumerate([-48,-24,0,24,48]):
                s.box(f"Column{side+2}_{row}_{i}",(x,18,z),(4,36,4),"steel")
            s.box(f"LongBeam{side+2}_{row}",(x,35,0),(4,4,100),"steel")
        s.box(f"Wing{side+2}",(side*55,15,0),(46,2,100),"concrete",5)
        s.box(f"OuterFascia{side+2}",(side*77,14,0),(2,4,100),"red")
    for i,z in enumerate([-48,0,48]):
        s.box(f"Overhead{i}",(0,36,z),(156,4,4),"steel")
    s.box("Tower",(-66,42,36),(20,20,20),"dark")
    s.box("TowerCrown",(-66,53,36),(24,2,24),"ochre")
    return s

def deck():
    s=Scene("ElevatedDeck")
    s.box("DrivingDeck",(0,15,0),(48,2,152),"concrete",5)
    for i,z in enumerate([-60,0,60]):
        for side in [-1,1]:
            s.box(f"Support{side+2}_{i}",(side*20,7,z),(4,14,8),"concrete")
        s.box(f"Beam{i}",(0,13,z),(48,2,5),"steel")
    for side in [-1,1]:
        s.box(f"Edge{side+2}",(side*23,16.03,0),(1.2,0.06,152),"ochre",0)
        s.box(f"Fascia{side+2}",(side*23,13,0),(2,2,152),"steel")
    return s

def bridge():
    s=Scene("PortalBridge")
    s.box("DrivingDeck",(0,15,0),(40,2,200),"concrete",5)
    for i,z in enumerate([-84,-28,28,84]):
        for side in [-1,1]:
            s.box(f"Leg{side+2}_{i}",(side*18,7,z),(4,14,6),"concrete")
        s.box(f"Crosshead{i}",(0,13,z),(40,2,8),"steel")
    for side in [-1,1]:
        x=side*21
        s.box(f"LowerChord{side+2}",(x,16,0),(2,2,200),"steel")
        s.box(f"UpperChord{side+2}",(x,31,0),(2,2,200),"steel")
        for i,z in enumerate([-100,-60,-20,20,60,100]):
            s.box(f"TrussPost{side+2}_{i}",(x,24,z),(2,16,2),"steel")
        for i,z in enumerate([-80,-40,0,40,80]):
            # A single diagonal in each bay, lies beside the road.
            a=math.atan2(14,40)*(1 if i%2==0 else -1)
            s.box(f"Diagonal{side+2}_{i}",(x,24,z),(2,2,math.hypot(40,14)),"red",1,(a,0,0))
    return s

def ramp():
    s=Scene("LongRamp")
    s.ramp("Slope",48,120,16)
    # Supports clear of the center of the under-ramp passage; don't fill it
    # with an invisible whole-ramp bounding box.
    for i,z in enumerate([-48,-16]):
        top=(60-z)/120*16-2.5
        for side in [-1,1]:
            s.box(f"Leg{side+2}_{i}",(side*21,top/2,z),(4,top,6),"concrete")
    return s

def loading():
    s=Scene("LoadingPlatform")
    # 100 x 80 and raised 8 m, a broad flat deck with one ramp.
    s.box("Deck",(0,7,0),(100,2,80),"concrete",5)
    for i,z in enumerate([-30,0,30]):
        for side in [-1,1]:
            s.box(f"Support{side+2}_{i}",(side*44,3,z),(6,6,8),"concrete")
        s.box(f"Crossbar{i}",(0,5.5,z),(96,1,4),"steel")
    s.ramp("FrontRamp",40,64,8,(-27,0,72))
    # Reverse-facing second ramp on other end, using rotated whole ramp via boxes.
    # Leave the opposite deck edge open for a drop/jump, or attach LongRamp.
    s.box("DockFascia",(0,6,-40),(100,3,2),"ochre")
    return s

def retaining():
    s=Scene("RetainingWall")
    # 100m straight wall run (X axis), open ends; buttresses at intervals.
    s.box("Wall",(0,8,0),(100,16,4),"concrete")
    s.box("TopCap",(0,16,0),(100,1,6),"dark")
    for i,x in enumerate([-40,-20,0,20,40]):
        s.box(f"Buttress{i}",(x,6,4),(4,12,8),"concrete")
    s.box("Band",(0,12,-2.02),(100,2,0.04),"ochre",0)
    return s

def dock():
    s=Scene("DryDock")
    # 248 x 100 lower basin, open ends; raised surrounding terrain is optional.
    # Long axis Z. Bridges/promenades sit at +16 m.
    for side in [-1,1]:
        s.box(f"Quay{side+2}",(side*46,7,0),(8,14,248),"concrete")
        s.box(f"Walkway{side+2}",(side*46,15,0),(12,2,248),"concrete",5)
        s.box(f"Edge{side+2}",(side*41,16.04,0),(1,0.08,248),"ochre",0)
        for i,z in enumerate([-100,-60,-20,20,60,100]):
            s.box(f"Bollard{side+2}_{i}",(side*49,17.5,z),(2,3,2),"dark")
    for side in [-1,1]:
        s.box(f"Gatehouse{side+2}",(side*44,21,-106),(12,10,24),"red")
    return s

def yard():
    s=Scene("ContainerYard")
    # A few long rows of individual containers form useful macro silhouettes
    # while the center remains entirely open. Duplicate this assembly, not
    # hundreds of tiny objects. Avoid continuous fake collision across gaps.
    for side in [-1,1]:
        for block,z in enumerate([-60,0,60]):
            for i in range(3):
                x=side*(28+8*i)
                for row in [-1,1]:
                    p=(x,0,z+row*12)
                    s.kit(f"Row{side+2}_{block}_{i}_{row+2}","container",p,0,(i+block)%4)
                    if i==2 and block!=1:
                        s.kit(f"Stack{side+2}_{block}_{row+2}","container",(x,4,p[2]),0,(block+1)%4)
    return s

def rock_hull():
    # Convex triangular hull, deterministic noncoplanar upper points.
    # Bottom is flat, triangulated separately so the outcrop sits on ground.
    bottom=[(-0.89,0,-0.6),(-0.25,0,-0.94),(0.75,0,-0.69),(1,0,0.19),
            (0.5,0,0.85),(-0.52,0,0.91),(-0.98,0,0.21)]
    points=bottom+[(-0.96,0.28,-0.43),(-0.35,0.71,-0.62),(0.64,0.55,-0.49),
                   (0.84,0.34,0.29),(0.41,0.63,0.69),(-0.7,0.46,0.57),
                   (-0.49,1,-0.05),(0.27,0.86,0.19)]
    def sub(a,b): return tuple(x-y for x,y in zip(a,b))
    def dot(a,b): return sum(x*y for x,y in zip(a,b))
    def cross(a,b): return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
    faces=[]
    for i,j,k in itertools.combinations(range(len(points)),3):
        if max(i,j,k)<len(bottom): continue
        n=cross(sub(points[j],points[i]),sub(points[k],points[i]))
        d=[dot(n,sub(p,points[i])) for l,p in enumerate(points) if l not in (i,j,k)]
        if max(d)<-1e-8: faces.append((i,j,k))
        elif min(d)>1e-8: faces.append((i,k,j))
    for j in range(1,len(bottom)-1):
        # ring ordering in XZ gives a downward facing bottom.
        faces.append((0,j,j+1))
    obj=["# Original low-poly convex macro outcrop","o RockChunk","s off"]
    obj += ["v "+" ".join(number(x) for x in p) for p in points]
    obj += ["f "+" ".join(str(x+1) for x in f) for f in faces]
    return points,"\n".join(obj)+"\n"

def rock():
    s=Scene("RockOutcrop")
    points,_=rock_hull()
    mesh=s.external("res://kits/macro/rock_chunk.obj","Mesh")
    material=s.external("res://materials/rock.tres","Material")
    for name,pos,size,yaw in [
        ("Base",(-12,0,0),(28,18,24),0.1),
        ("Peak",(-10,0,-5),(25,40,21),-0.42),
        ("SlabEast",(14,0,3),(26,28,20),0.3),
        ("Foot",(29,0,-9),(12,13,16),-0.3),
    ]:
        s.name_for(name)
        # Scale vertices (not collision nodes) for exact convex support.
        coords=[tuple(a*b for a,b in zip(p,size)) for p in points]
        flat=", ".join(number(v) for p in coords for v in p)
        shape=s.resource(("rockshape",size),"ConvexPolygonShape3D",[f"points = PackedVector3Array({flat})"])
        s.nodes.extend([f'[node name="{name}" type="StaticBody3D" parent="."]',
                        f"position = {vec(pos)}",f"rotation = {vec((0,yaw,0))}",
                        "collision_layer = 1","collision_mask = 0","",
                        f'[node name="Mesh" type="MeshInstance3D" parent="{name}"]',
                        f"scale = {vec(size)}",f'mesh = ExtResource("{mesh}")',
                        f'material_override = ExtResource("{material}")',"",
                        f'[node name="Shape" type="CollisionShape3D" parent="{name}"]',
                        f'shape = SubResource("{shape}")',""])
    return s

def gallery():
    s=Scene("MacroKitGallery")
    spec=[("warehouse_shell",-180,180),("industrial_skeleton",20,180),("portal_bridge",230,180),
          ("long_ramp",-180,-10),("elevated_deck",-180,-146),("loading_platform",30,-30),
          ("retaining_wall",255,-30),("dry_dock",30,-260),("rock_outcrop",255,-145),
          ("container_yard",255,-300)]
    for name,x,z in spec:
        s.instance(name,name,(x,0,z))
        s.nodes.extend([f'[node name="Label_{name}" type="Label3D" parent="."]',
                        f"position = {vec((x,56,z))}",f'text = "{name.replace("_"," ").title()}"',
                        "font_size = 32","pixel_size = 0.16","billboard = 1",
                        "modulate = Color(0.9, 0.95, 1, 1)","outline_size = 8",""])
    # The labels and scale references belong to the inspection gallery only.
    s.box("GalleryGround",(40,-1,-52),(660,2,740),"concrete",0)
    s.box("Reference100m",(30,0.1,330),(100,0.2,2),"ochre",0)
    s.box("ReferenceFrame3m",(30,1.5,324),(2,3,2),"red",0)
    s.nodes.extend(['[node name="ScaleLabel" type="Label3D" parent="."]',
                    "position = Vector3(30, 12, 330)",'text = "100 m bar / 3 m frame"',
                    "font_size = 32","pixel_size = 0.12","billboard = 1","outline_size = 8",""])
    return s

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--force",action="store_true")
    args=parser.parse_args()
    items={"warehouse_shell":warehouse(),"industrial_skeleton":skeleton(),"elevated_deck":deck(),
           "portal_bridge":bridge(),"long_ramp":ramp(),"loading_platform":loading(),
           "retaining_wall":retaining(),"dry_dock":dock(),"container_yard":yard(),
           "rock_outcrop":rock(),"gallery":gallery()}
    DEST.mkdir(parents=True,exist_ok=True)
    paths=[DEST/f"{k}.tscn" for k in items]+[DEST/"rock_chunk.obj"]
    if not args.force and any(p.exists() for p in paths):
        parser.error("Generated scene exists; use --force only to regenerate the stock kit.")
    for key,scene in items.items():
        (DEST/f"{key}.tscn").write_text(scene.text(),encoding="utf-8")
    (DEST/"rock_chunk.obj").write_text(rock_hull()[1],encoding="utf-8")
    print(f"Generated {len(items)} editable scenes in {DEST}")

if __name__=="__main__":
    main()
