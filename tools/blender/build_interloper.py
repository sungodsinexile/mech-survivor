"""Interloper (the Construction Manager's clearance machine), step 1: joints and proportions.

    blender --background --python tools/blender/build_interloper.py -- --force

Writes art/source/interloper.blend and art/interloper.glb. It will not overwrite an existing
.blend without --force, so hand edits are safe. After editing by hand, run
tools/blender/export_interloper.py instead of this. Rules are in docs/INTERLOPER_MODEL.md.
Coordinates below are in sketch units. Everything is scaled by SIZE on the way out.
"""
import math, os, sys
import bpy, bmesh
from mathutils import Vector as V, Matrix as M
SIZE = 1.5
HERE = os.path.dirname(os.path.abspath(__file__))
ART = os.environ.get("INTERLOPER_ART", os.path.join(HERE, "..", "..", "art"))
SRC = os.path.join(ART, "source", "interloper.blend")
if os.path.exists(SRC) and "--force" not in sys.argv:
    sys.exit("art/source/interloper.blend exists. Pass --force to replace it.")
bpy.ops.wm.read_factory_settings(use_empty=True)
COL = dict(shell="e6e9ea", shade="565c76", hull="3b3f56", dark="2b2a3d", steel="757887", sig="e5462a",
           hot="ff8a3a", glass="0d0c16", amber="ffb43d", track="1c1a28", throat="ff7a2a", eye="ffe9b8", iris="ff7a1e")
MATS = {}
for k, h in COL.items():
    m = MATS[k] = bpy.data.materials.new(k)
    c = [(int(h[i:i+2], 16) / 255) ** 2.2 for i in (0, 2, 4)] + [1]
    m.diffuse_color = c; m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = c
PARTS = {}
DZ = 2.35   # everything above the hips was drawn this much lower
class Part:
    def __init__(s,name,piv=(0,0,0),parent=None,up=True):
        s.n=name; s.up=up; s.p=V(piv)+V((0,0,DZ if up else 0)); s.g={}; s.par=parent; PARTS[name]=s
    def put(s,bm,mat,bev=0.0):
        if s.up: bm.transform(M.Translation((0,0,DZ)))
        bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
        if bev>0:
            es=[e for e in bm.edges if len(e.link_faces)==2 and e.calc_face_angle(0)>0.5]
            bmesh.ops.bevel(bm,geom=es,offset=bev,segments=1,affect='EDGES',clamp_overlap=True)
        s.g.setdefault(mat,[]).append(bm)
    def box(s,c,d,mat,rot=(0,0,0),bev=.08):
        bm=bmesh.new(); bmesh.ops.create_cube(bm,size=1)
        m=M.Translation(V(c))@M.Rotation(rot[2],4,'Z')@M.Rotation(rot[1],4,'Y')@M.Rotation(rot[0],4,'X')@M.Diagonal((*d,1))
        bm.transform(m); s.put(bm,mat,bev)
    def poly(s,pts,x0,x1,mat,ax='x',bev=.1):
        # side profile (a,b) extruded along an axis
        bm=bmesh.new()
        f={'x':lambda a,b,t:(t,a,b),'y':lambda a,b,t:(a,t,b),'z':lambda a,b,t:(a,b,t)}[ax]
        lo=[bm.verts.new(f(a,b,x0)) for a,b in pts]; hi=[bm.verts.new(f(a,b,x1)) for a,b in pts]
        bm.faces.new(lo); bm.faces.new(hi[::-1]); n=len(pts)
        for i in range(n): bm.faces.new((lo[i],lo[(i+1)%n],hi[(i+1)%n],hi[i]))
        s.put(bm,mat,bev)
    def lathe(s,o,d,prof,mat,seg=20,close=True):
        bm=bmesh.new(); d=V(d).normalized(); q=V((0,0,1)).rotation_difference(d).to_matrix(); R=[]
        for t,r in prof: R.append([bm.verts.new(V(o)+q@V((r*math.cos(2*math.pi*i/seg),r*math.sin(2*math.pi*i/seg),t))) for i in range(seg)])
        for a,b in zip(R,R[1:]):
            for i in range(seg): bm.faces.new((a[i],a[(i+1)%seg],b[(i+1)%seg],b[i]))
        if close: bm.faces.new(R[0]); bm.faces.new(R[-1])
        s.put(bm,mat,0)
    def rod(s,a,b,r,mat,seg=10):
        a,b=V(a),V(b); s.lathe(a,b-a,[(0,r),((b-a).length,r)],mat,seg)

SIDES = ((-1, "L"), (1, "R"))
H = 1 / SIZE      # multiply real metres by this, for things sized for people
# ------------------------------------------------------------ hips and slew ring
Q=Part('pelvis',(0,-.2,6.9),None,False)
Q.poly([(-1.5,6.3),(1.1,6.3),(1.7,6.9),(1.2,7.15),(-1.5,7.15),(-1.9,6.8)],-.95,.95,'dark')
Q.box((0,-.2,6.85),(2.9,1.5,.9),'hull',bev=.12)
Q.lathe((0,-.2,7.1),(0,0,1),[(0,1.5),(.42,1.5)],'dark',24); Q.lathe((0,-.2,7.5),(0,0,1),[(0,1.75),(.16,1.75)],'steel',28)
for i in range(14):
    g=math.tau*i/14; Q.lathe((1.58*math.cos(g),-.2+1.58*math.sin(g),7.66),(0,0,1),[(0,.07),(.05,.07)],'dark',6)
# ------------------------------------------------------------ turntable body
B=Part('torso',(0,-.2,7.7),None,False); B.up=True
B.lathe((0,-.2,5.38),(0,0,1),[(0,1.5),(.2,1.9),(.34,1.9)],'dark',28)
B.poly([(-1.9,5.62),(.8,5.62),(2.6,6.5),(-2.2,6.5)],-.95,.95,'dark')
B.poly([(-2.4,6.4),(2.5,6.4),(3.1,6.7),(3.3,7.2),(2.5,7.5),(1.0,7.6),(.6,8.55),(-2.0,8.55),(-2.6,7.8)],-1.85,1.85,'hull')
B.poly([(2.3,6.35),(3.3,6.6),(3.65,7.05),(3.2,7.42),(2.4,7.5),(2.8,6.95)],-1.9,1.9,'shade','x',.1)
for i in (0,1,2): B.poly([(2.6,6.5),(3.7,5.7),(4.5,5.0),(4.65,5.12),(4.35,6.2),(3.4,7.1)],-.95+i*.95-.24,-.95+i*.95+.24,'steel','x',.05)
for x,_ in SIDES:
    B.box((x*2.05,-.9,6.8),(.2,1.9,1.5),'shade',bev=.04)
    B.lathe((x*1.9,1.0,7.0),(x,0,0),[(0,1.0),(.45,1.0),(.5,.8)],'dark',16)
# the spine that carries boom, crates and neck. The engines close up on either side of it
B.poly([(-2.1,8.4),(.3,8.4),(.1,10.3),(-.4,10.75),(-1.5,10.75),(-2.1,10.2)],-.78,.78,'hull')
B.box((0,-.9,10.8),(1.1,1.0,.25),'shell',bev=.06)
# gantry rail: the engine carriages run along it
B.box((0,-.9,8.3),(11.6,1.0,.62),'dark',bev=.06)
for z in (8.66,7.94): B.box((0,-.9,z),(11.6,1.3,.13),'steel',bev=.03)
for x,_ in SIDES: B.box((x*5.8,-.9,8.3),(.25,1.45,1.0),'sig',bev=.05)
# counterweight and launch motors
def slab(P,w,z,h,y0,y1,m): P.poly([(-w,z),(w,z),(w+.12,z+.15),(w+.12,z+h-.2),(w-.1,z+h),(-w+.1,z+h),(-w-.12,z+h-.2),(-w-.12,z+.15)],y0,y1,m,'y',.06)
slab(B,2.6,4.5,.8,-3.9,-2.5,'shell'); slab(B,2.7,7.95,.5,-3.8,-2.2,'shell')
B.box((0,-2.75,6.75),(5.6,.9,2.5),'dark',bev=.05)
for i in range(3):
    for j in range(2):
        o=(-1.9+1.9*i,-3.0,6.05+1.25*j)
        B.lathe(o,(0,-1,0),[(0,.42),(.3,.46),(.75,.6),(.78,.54),(.35,.36)],'steel',14,False); B.lathe((o[0],o[1]-.32,o[2]),(0,-1,0),[(0,.38),(.03,.38)],'hot',12)
for x,n in SIDES:
    d=Part('door_'+n,(x*3.05,-3.9,6.65),'torso')
    d.poly([(0,5.4),(x*3.0,5.4),(x*3.12,5.55),(x*3.12,7.75),(x*3.0,7.9),(0,7.9)],-4.3,-3.85,'shell','y',.06)
    d.poly([(0,5.5),(x*3.05,5.5),(x*3.05,6.2),(0,6.2)],-4.36,-4.3,'dark','y',0)
    for i in range(4):
        u=.08+i*.76; d.poly([(x*u,5.56),(x*(u+.36),5.56),(x*(u+.66),6.14),(x*(u+.3),6.14)],-4.4,-4.35,'shell','y',0)
# human-sized: ladder up the right side, drum of cable on the left
LX=2.75
for yy in(-2.0,-2.0+.45*H): B.rod((LX,yy,4.9),(LX,yy,8.3),.03*H,'steel',6)
for k in range(17): B.rod((LX,-2.0,5.0+k*.3*H),(LX,-2.0+.45*H,5.0+k*.3*H),.02*H,'steel',5)
B.lathe((-3.0,-1.5,6.3),(1,0,0),[(0,.8),(.1,.8),(.12,.5),(.6,.5),(.62,.8),(.72,.8)],'steel',16)
# the sign on the lower counterweight
S_=Part('sign',(0,-3.95,5.05),'torso')
S_.box((0,-3.98,4.95),(4.6,.12,.78),'amber',bev=.03); S_.box((1.55,-4.05,4.95),(1.1,.08,.6),'glass',bev=.02)
# ------------------------------------------------------------ mast, folds straight back between the jets
T=Part('mast',(0,-4.3,8.25),'torso')
mx,my=-.3,-4.6
for dx,dy in((0,0),(.6,0),(0,.6),(.6,.6)): T.rod((mx+dx,my+dy,8.2),(mx+dx,my+dy,14.6),.07,'dark',6)
for k in range(8):
    z=8.3+k*.78
    for p,q in(((0,0),(.6,0)),((.6,.6),(0,.6)),((0,.6),(0,0)),((.6,0),(.6,.6))): T.rod((mx+p[0],my+p[1],z),(mx+q[0],my+q[1],z+.78),.045,'dark',5)
T.box((0,-4.3,14.8),(1.5,.9,.4),'shell',bev=.05); T.box((0,-3.8,14.75),(1.2,.15,.3),'hot',bev=0)
# ------------------------------------------------------------ missile crates on the spine
for x,n in SIDES:
    c=Part('crate_'+n,(x*.47,-2.5,8.9),'torso')
    c.box((x*.47,-2.9,9.8),(.86,1.5,1.9),'dark',bev=.07)
    for j in range(3): c.lathe((x*.47,-2.9-.45+.45*j,10.68),(0,0,1),[(0,.2),(.16,.2)],'sig',8)
    l=Part('lid_'+n,(x*.93,-2.9,10.8),'crate_'+n); l.box((x*.47,-2.9,10.88),(.9,1.62,.2),'shell',bev=.05); l.box((x*.47,-2.9,10.99),(.6,.5,.06),'sig',bev=0)
# ------------------------------------------------------------ cab: the face
HX,HY,HZ=0,2.5,10.15
F=1.22                      # the face was judged at this size
N_=Part('neck',(0,.6,8.3),'torso')
N_.poly([(.2,8.1),(1.1,8.0),(1.5,9.4),(1.3,10.2),(.5,10.2),(.2,9.4)],-.55,.55,'dark'); N_.lathe((-.75,.8,8.4),(1,0,0),[(0,.45),(1.5,.45)],'steel',12)
C=Part('cab',(HX,1.2,9.7),None)
def front(P,pts,y0,y1,m,bev=.05,both=True):
    for x in ((1,-1) if both else (1,)): P.poly([(HX+x*a,HZ+b) for a,b in pts],HY+y0,HY+y1,m,'y',bev)
C.poly([(HX-1.35,HZ+1.3),(HX+1.35,HZ+1.3),(HX+1.75,HZ+.55),(HX+1.15,HZ-1.35),(HX-1.15,HZ-1.35),(HX-1.75,HZ+.55)],HY-2.0,HY+.1,'hull','y',.12)
front(C,[(0,.3),(1.0,.62),(2.3,1.45),(2.0,1.75),(.9,1.35),(0,1.2)],-.2,1.7,'shell',.07)         # brow, pulled down to the middle
front(C,[(0,.2),(1.0,.52),(2.1,1.25),(2.1,1.4),(0,.34)],-.2,1.5,'dark',0)
front(C,[(.62,-1.9),(.95,-1.95),(1.62,-.2),(1.72,.95),(1.3,.7),(1.12,-.35)],.0,1.0,'hull',.06)  # cheek guards
for k in range(3): C.box((HX,HY+.55,HZ-1.0-.27*k),(1.9-.2*k,.5,.12),'steel',bev=.02)
C.box((HX,HY+.2,HZ-1.25),(1.9,.5,.95),'glass',bev=0)
C.box((HX,HY+.05,HZ-.05),(2.7,.3,1.7),'glass',bev=0)
C.lathe((HX,HY+.1,HZ-.08),(0,1,0),[(0,1.0),(.42,.94),(.5,.84),(.2,.8)],'steel',20,False)
E_=Part('eye',(HX,HY+.3,HZ-.08),'cab')
E_.lathe((HX,HY+.2,HZ-.08),(0,1,0),[(0,.8),(.12,.78),(.2,.66)],'glass',20); E_.lathe((HX,HY+.34,HZ-.08),(0,1,0),[(0,.66),(.1,.6),(.12,.4)],'iris',20,False); E_.lathe((HX,HY+.36,HZ-.08),(0,1,0),[(0,.3),(.16,.26),(.2,.08)],'eye',16)
U=Part('lid_up',(HX,HY+.5,HZ+.9),'cab'); W=Part('lid_dn',(HX,HY+.5,HZ-1.0),'cab')
for k in range(3):
    U.box((HX,HY+.62,HZ+.95+.26*k-.13),(2.3,.14,.29),'steel',(-.25,0,0),.02); W.box((HX,HY+.62,HZ-1.05-.26*k+.13),(2.0,.14,.29),'steel',(.25,0,0),.02)
for x in(-1,1):                                              # mirror arms, the nearest thing to ears
    C.rod((HX+x*1.5,HY-.2,HZ+.9),(HX+x*1.95,HY+.1,HZ+.75),.07,'dark',6); C.box((HX+x*2.0,HY+.1,HZ+.35),(.16,.5,1.15),'dark',bev=.04)
    C.lathe((HX+x*.95,HY-1.5,HZ+1.3),(0,0,1),[(0,.2),(.1,.26),(.4,.24),(.5,.1)],'amber',10)
O=Part('driver',(HX,HY,HZ),'cab')
O.box((HX,HY+.22,HZ-.08),(1.5,.04,1.5),'amber',bev=0); O.box((HX,HY+.36,HZ-.55),(.72,.2,.45),'glass',bev=.08)
O.lathe((HX,HY+.38,HZ-.34),(0,0,1),[(0,.12),(.08,.18),(.28,.2),(.4,.09)],'glass',12)

for z in(0,-.5): C.lathe((1.3,HY+.3,HZ+1.75+z*.0-.0),(0,1,0),[(0,.08),(.2,.12),(.6,.34)],'steel',10) if z==0 else None
# ------------------------------------------------------------ engines on carriages
for x,n in SIDES:
    g=Part('slide_'+n,(x*4.9,-.9,8.3),None)
    g.box((x*4.9,-.9,8.35),(1.7,1.75,1.15),'shade',bev=.08)
    for yy in(-1.6,-.2): g.poly([(x*4.9-.75,8.8),(x*4.9+.75,8.8),(x*4.9+.5,10.4),(x*4.9+.3,10.9),(x*4.9-.3,10.9),(x*4.9-.5,10.4)],yy-.1,yy+.1,'steel','y',.03)
# engines: bare turbine cores with a cowl at each end
for x,n in SIDES:
    e=Part('engine_'+n,(x*4.9,-.5,10.95),None); o=(x*4.9,-.5,10.95); K=1.2
    f=lambda a,b,m,seg=22,cl=True:e.lathe(o,(0,1,0),[(t*K,r*K) for t,r in zip(a,b)],m,seg,cl)
    # armored intake: a canted box with shutters, no round mouths facing the player
    def scoop(pts,y0,y1,m,rake=.42,bev=.1):
        bm=bmesh.new(); lo=[bm.verts.new((o[0]+x*p,o[1]+y0,o[2]+q)) for p,q in pts]; hi=[bm.verts.new((o[0]+x*p,o[1]+y1-rake*(q+.2),o[2]+q)) for p,q in pts]; n=len(pts)
        bm.faces.new(lo); bm.faces.new(hi[::-1])
        for i in range(n): bm.faces.new((lo[i],lo[(i+1)%n],hi[(i+1)%n],hi[i]))
        e.put(bm,m,bev)
    out=[(-1.5,-1.75),(1.2,-2.0),(2.15,-.7),(2.3,1.3),(1.3,2.15),(-1.2,1.55),(-1.95,.3)]
    scoop(out,1.4,3.5,'shell')
    scoop([(p*.8,q*.8) for p,q in out],3.0,3.53,'glass',.42,0)
    for k in range(5):
        z=-1.25+.62*k; w=1.45-.12*abs(k-2)
        e.box((o[0]+x*.12,o[1]+3.62-.42*(z+.2),o[2]+z),(w*2.05,.5,.2),'dark',(-.5,0,0),.03)
    # shoulder slab, rising outward
    bm=bmesh.new(); q0=[(-2.6,2.0),(3.0,1.5),(2.2,2.4),(-3.9,3.3),(-4.7,2.9)]
    A=[bm.verts.new((o[0]+x*1.15,o[1]+p,o[2]+q)) for p,q in q0]; B_=[bm.verts.new((o[0]+x*(2.35+.16*max(0,q-1.5)),o[1]+p-.2,o[2]+q-.55)) for p,q in q0]
    bm.faces.new(A); bm.faces.new(B_[::-1])
    for i in range(5): bm.faces.new((A[i],A[(i+1)%5],B_[(i+1)%5],B_[i]))
    e.put(bm,'shell',.08)
    f([-1.6,1.4],[1.18,1.42],'dark',18)
    for t,r in((-1.25,1.34),(-.55,1.42),(.2,1.48),(.95,1.56)): f([t,t+.2],[r,r],'steel',18)
    for i in range(7):
        a=2*math.pi*i/7+.2; q=V((math.cos(a),0,math.sin(a)))
        e.rod(V(o)+q*1.7+V((0,-1.8,0)),V(o)+q*1.95+V((0,1.6,0)),.13,'steel',6)
    f([-1.5,-1.7,-3.1,-3.4,-3.3,-2.3],[1.5,1.86,1.94,1.7,1.58,1.3],'shell',22,False)
    f([-2.5,-2.25],[1.98,1.98],'dark'); f([-2.35,-2.3],[1.34,1.34],'hot')
    e.lathe((o[0],o[1]-3.5,o[2]),(0,1,0),[(0,.1),(.55,.6),(.75,.58)],'dark',12)
    for k in range(4):
        q=math.pi/4+k*math.pi/2; e.box((o[0]+.95*math.cos(q),o[1]-3.1,o[2]+.95*math.sin(q)),(1.5,.4,.12),'dark',(0,-q,0),0)
    e.box((o[0],-.5,o[2]+1.95),(1.0,2.8,.4),'dark',bev=.05)
    for yy in(-1.7,-.9,-.1,.7): e.rod((o[0]-.55,yy,o[2]+2.1),(o[0]-.55,yy,o[2]+2.1+1.1*H),.025*H,'steel',5)
    for zz in(.55,1.1): e.rod((o[0]-.55,-1.7,o[2]+2.1+zz*H),(o[0]-.55,.7,o[2]+2.1+zz*H),.025*H,'steel',5)
    e.lathe((o[0],o[1]-3.1,o[2]),(0,1,0),[(0,1.45),(.05,1.45)],'throat',20)
    Part('nozzle_'+n,(o[0],o[1]-3.3,o[2]),'engine_'+n)
# ------------------------------------------------------------ blade arms: shoulder, elbow, wrist, two pistons each
UPPER,FORE=3.7,3.6
for x,n in SIDES:
    SH=V((x*2.75,1.0,7.0))
    u=Part('upperarm_'+n,SH,None); O=V((SH.x,SH.y,SH.z))
    u.lathe(O-V((.42,0,0)),(1,0,0),[(0,.8),(.84,.8)],'steel',14)
    u.poly([(O.y-.5,O.z-.5),(O.y-.3,O.z+.62),(O.y+2.2,O.z+.55),(O.y+UPPER+.2,O.z+.42),(O.y+UPPER+.35,O.z-.35),(O.y+1.6,O.z-.5)],O.x-.36,O.x+.36,'shade','x',.07)
    u.lathe(O+V((-.5,UPPER,0)),(1,0,0),[(0,.5),(1.0,.5)],'dark',12)
    f=Part('forearm_'+n,O+V((0,UPPER,0)),None); E0=O+V((0,UPPER,0))
    for xx in(-.55,.55): f.poly([(E0.y-.35,E0.z-.4),(E0.y-.35,E0.z+.4),(E0.y+2.4,E0.z+.5),(E0.y+FORE,E0.z+.35),(E0.y+FORE,E0.z-.35),(E0.y+2.0,E0.z-.45)],E0.x+xx-.13,E0.x+xx+.13,'hull','x',.04)
    f.box(E0+V((0,2.3,0)),(1.0,.9,.6),'dark',bev=.06)
    W0=E0+V((0,FORE,0)); f.lathe(W0+V((-.75,0,0)),(1,0,0),[(0,.36),(1.5,.36)],'steel',12)
    def piston(name,pa,pb,A_,B_,l1,l2,r):
        c=Part(name+'_cyl_'+n,A_,pa); c.rod(A_,A_+V((0,l1,0)),r,'dark',10); c.lathe(A_+V((0,l1-.18,0)),(0,1,0),[(0,r*1.2),(.18,r*1.2)],'steel',10); c.lathe(A_-V((r*1.1,0,0)),(1,0,0),[(0,r*.9),(r*2.2,r*.9)],'steel',8)
        d=Part(name+'_rod_'+n,B_,pb); d.rod(B_,B_-V((0,l2,0)),r*.55,'shell',10); d.lathe(B_-V((r*1.1,0,0)),(1,0,0),[(0,r*.8),(r*2.2,r*.8)],'steel',8)
    piston('arm','upperarm_'+n,'forearm_'+n,O+V((0,.55,-.95)),E0+V((0,1.45,-.6)),2.3,2.5,.3)
    u.box(O+V((0,.55,-.7)),(.5,.6,.6),'dark',bev=.04)
    b=Part('blade_'+n,W0,None); bo=W0+V((0,1.4,0))
    w=4.9; h=4.1
    class Shift:
        def __getattr__(s_,k): return getattr(b,k)
        def poly(s_,pts,x0,x1,m,ax='x',bev=.1): b.poly([(p+bo.y,q+bo.z) for p,q in pts],x0+bo.x,x1+bo.x,m,ax,bev)
        def box(s_,c,d,m,rot=(0,0,0),bev=.08): b.box(V(c)+bo,d,m,rot,bev)
    bb=Shift()
    arc=[(.85,-h),(.25,-h*.72),(0,-h*.3),(0,h*.15),(.2,h*.6),(.62,h)]
    prof=arc+[(a_-.42,z) for a_,z in arc[::-1]]
    bb.poly(prof,-w/2,w/2,'steel','x',.05)
    bb.poly([(.02,-.2),(.02,h*.15),(.22,h*.6),(.34,h*.58),(.12,-.2)],-w/2+.02,w/2-.02,'shell','x',0)
    bb.poly([(.2,h*.6),(.62,h),(.72,h-.04),(.33,h*.58)],-w/2+.02,w/2-.02,'dark','x',0)
    for i in range(5): bb.poly([(.26,h*.62),(.58,h*.97),(.76,h*.97),(.4,h*.6)],-w/2+.2+i*.98,-w/2+.68+i*.98,'shell','x',0)
    for i in range(5): bb.poly([(.3,-h+.3),(1.15,-h-1.0),(1.3,-h-.95),(.9,-h+.4)],-w/2+.1+i*.98,-w/2+.72+i*.98,'steel','x',.03)
    for i in (0,2): bb.poly([(-.42,-h*.9),(-.42,h*.85),(-.85,h*.35),(-.95,-h*.45)],-1.7+i*1.7-.16,-1.7+i*1.7+.16,'dark','x',.03)
    bb.box((0,-.75,1.9),(3.6,.4,.4),'dark',bev=.05); bb.box((0,-.75,-1.7),(3.6,.4,.5),'dark',bev=.05)
    for xx in(-.3,.3): bb.poly([(-.35,-.8),(-.35,.9),(-1.2,.45),(-1.75,.25),(-1.75,-.3),(-1.2,-.45)],xx-.1,xx+.1,'steel','x',.03)
    piston('tilt','forearm_'+n,'blade_'+n,E0+V((0,.9,.75)),W0+V((0,.75,1.75)),1.75,1.9,.22)
    f.box(E0+V((0,.9,.5)),(.9,.5,.4),'dark',bev=.04)
# ------------------------------------------------------------ boom and cannon, folds down between the engines
b1=Part('boom1',(0,-1.0,10.9),'torso')
b1.poly([(-1.4,10.7),(-.6,10.7),(-.75,12.4),(-.95,13.0),(-1.45,13.0),(-1.6,12.3)],-.36,.36,'shell','x',.06); b1.rod((0,-.55,11.0),(0,-.7,12.4),.15,'steel',8)
b1.lathe((-.5,-1.0,10.95),(1,0,0),[(0,.34),(1.0,.34)],'dark',12)
b2=Part('boom2',(0,-1.2,12.8),'boom1')
b2.poly([(-1.6,12.5),(-.9,12.4),(1.5,12.9),(1.5,13.35),(-.9,13.3),(-1.6,13.15)],-.3,.3,'shell','x',.05); b2.lathe((-.45,-1.2,12.8),(1,0,0),[(0,.3),(.9,.3)],'dark',12); b2.box((0,.3,13.28),(.5,1.0,.2),'sig',bev=.03)
g=Part('gun',(0,1.5,13.1),'boom2')
g.box((0,1.6,13.05),(1.1,1.7,1.05),'dark',bev=.09); g.lathe((-.5,.55,13.15),(1,0,0),[(0,.58),(1.0,.58)],'shade',14); g.box((0,2.5,13.05),(.8,.4,.8),'steel',bev=.05)
r_=Part('barrels',(0,2.6,13.05),'gun')
for i in range(6):
    q=math.pi/3*i; r_.rod((.26*math.cos(q),2.6,13.05+.26*math.sin(q)),(.26*math.cos(q),5.2,13.05+.26*math.sin(q)),.1,'steel',6)
for y in(3.3,4.7): r_.lathe((0,y,13.05),(0,1,0),[(0,.44),(.2,.44)],'dark',12)
Part('muzzle',(0,5.3,13.05),'gun')
# ------------------------------------------------------------ legs: crawler frames standing on end
for x,n in SIDES:
    X=x*2.1; G=1.3
    t=Part('thigh_'+n,(X,-.2,6.9),None,False)
    t.lathe((x*1.3,-.2,6.9),(x,0,0),[(0,.9),(1.75,.9)],'steel',14)
    t.poly([(-1.0,7.1),(.9,7.3),(1.9,4.7),(1.3,3.9),(-.2,4.2)],X-.7*G,X+.7*G,'hull','x',.1)
    t.poly([(.7,7.35),(1.1,7.2),(2.1,4.9),(1.7,4.75)],X-.8*G,X+.8*G,'shell','x',.06)
    s=Part('shin_'+n,(X,.9,4.3),None,False)
    s.lathe((X-.95,.9,4.3),(1,0,0),[(0,.78),(1.9,.78)],'dark',12)
    s.poly([(.3,4.8),(1.6,4.6),(1.5,3.4),(.35,1.2),(-1.1,1.1),(-.9,3.3)],X-.72*G,X+.72*G,'hull','x',.1)
    s.poly([(1.5,5.1),(1.95,4.6),(1.85,3.3),(.9,1.5),(.55,1.6),(1.4,3.4)],X-.85*G,X+.85*G,'shell','x',.06)
    for xx in(-.48,.48):
        s.box((X+xx,-1.15,3.0),(.8,.9,1.7),'dark',bev=.08)
        s.lathe((X+xx,-1.35,2.5),(0,-.62,-.78),[(0,.3),(.3,.34),(.7,.44),(.72,.38),(.3,.26)],'steel',12,False)
    f=Part('shoe_'+n,(X,-.3,1.0),None,False)
    f.poly([(-2.6,.3),(-2.2,0),(1.7,0),(2.3,.5),(2.1,1.05),(1.4,1.3),(-1.9,1.2),(-2.6,.8)],X-.95*G,X+.95*G,'track','x',.05)
    f.poly([(-1.8,.4),(1.3,.4),(1.0,1.6),(-1.2,1.5)],X-1.0*G,X+1.0*G,'hull','x',.06)
    for i in range(9): f.box((X,-2.1+i*.47,.09),(2.5,.16,.18),'track',bev=0)
    for k,(pa,pb,A_,B_) in {'knee':('thigh_'+n,'shin_'+n,V((X+x*1.05,.35,6.3)),V((X+x*1.05,-.55,3.3)))}.items():
        for nm,o_,sg,L_,r,m in((k+'_cyl_',A_,1,1.75,.24,'dark'),(k+'_rod_',B_,-1,1.95,.13,'shell')):
            z=Part(nm+n,o_,pa if sg>0 else pb,False); z.rod(o_,o_+V((0,sg*L_,0)),r,m,10); z.lathe(o_-V((.26,0,0)),(1,0,0),[(0,.22),(.52,.22)],'steel',8)
# ------------------------------------------------------------ lettering
def text(t,size,loc,mat,part):
    c=bpy.data.curves.new('t','FONT'); c.body=t; c.size=size; c.align_x='CENTER'; c.align_y='CENTER'; c.extrude=.03
    o=bpy.data.objects.new('t',c); bpy.context.collection.objects.link(o)
    o.matrix_world=M.Translation(V(loc))@M.Rotation(math.pi/2,4,'X')
    bpy.context.view_layer.update(); me=bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bm=bmesh.new(); bm.from_mesh(me); bm.transform(M.Translation((0,0,DZ))@o.matrix_world); part.g.setdefault(mat,[]).append(bm); bpy.data.objects.remove(o)
text('KEEP',1.05,(-1.55,-4.32,7.05),'dark',PARTS['door_L']); text('CLEAR',1.05,(1.58,-4.32,7.05),'dark',PARTS['door_R'])
text('DAYS SINCE',.36,(-.75,-4.05,5.11),'dark',S_); text('LAST ACCIDENT',.34,(-.75,-4.05,4.77),'dark',S_)
for nm,tx in(('days_before','412'),('days_after','0')):
    p_=Part(nm,(1.55,-4.05,4.95),'sign'); text(tx,.52,(1.55,-4.1,4.94),'amber',p_)

# ------------------------------------------------------------ write the files
MERGE={'arm_cyl':{'steel':'dark'},'tilt_cyl':{'steel':'dark'},'knee_cyl':{'steel':'dark'},'arm_rod':{'steel':'shell'},'tilt_rod':{'steel':'shell'},'knee_rod':{'steel':'shell'},
  'upperarm':{'shade':'hull','steel':'dark'},'forearm':{'steel':'dark'},'shin':{'steel':'dark'},'thigh':{'steel':'hull'},'shoe':{'hull':'track'},'slide':{'steel':'shade'},'boom1':{'steel':'dark'},
  'boom2':{'sig':'shell'},'gun':{'steel':'dark','shade':'dark'},'barrels':{'dark':'steel'},'crate':{'sig':'dark'},'pelvis':{'hull':'dark'},'neck':{'steel':'dark'},'mast':{'hot':'amber'},'blade':{}}
S3=M.Scale(SIZE,4); tris=0; objs={}
FACE={'cab','eye','lid_up','lid_dn','driver'}
cabo=PARTS['cab'].p.copy()
for n,p in PARTS.items():
    if n in FACE:            # grow the face about the neck joint
        k=M.Translation(cabo)@M.Scale(F,4)@M.Translation(-cabo); p.p=k@p.p
        for bms in p.g.values():
            for bm in bms: bm.transform(k)
for n,p in PARTS.items():
    e=bpy.data.objects.new(n,None); bpy.context.collection.objects.link(e); objs[n]=e; e.empty_display_size=.4
    e.location=(p.p-(PARTS[p.par].p if p.par else V()))*SIZE
    if p.par: e.parent=objs[p.par]
    for a_,b_ in MERGE.get(n.rstrip('LR').rstrip('_'),{}).items():
        if a_ in p.g: p.g.setdefault(b_,[]).extend(p.g.pop(a_))
    for mat,bms in p.g.items():
        me=bpy.data.meshes.new(n+'.'+mat); o_=bmesh.new()
        for bm in bms:
            t=bpy.data.meshes.new('x'); bm.to_mesh(t); o_.from_mesh(t); bpy.data.meshes.remove(t)
        o_.transform(S3@M.Translation(-p.p)); tris+=len(o_.calc_loop_triangles()); o_.to_mesh(me); me.materials.append(MATS[mat])
        o=bpy.data.objects.new(n+'.'+mat,me); bpy.context.collection.objects.link(o); o.parent=e
for m in list(bpy.data.meshes):
    if not m.users: bpy.data.meshes.remove(m)
print('INTERLOPER tris',tris,'meshes',sum(o.type=='MESH' for o in bpy.data.objects),'joints',len(PARTS))
os.makedirs(os.path.dirname(SRC),exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(SRC),compress=True)
bpy.ops.export_scene.gltf(filepath=os.path.abspath(os.path.join(ART,'interloper.glb')),export_format='GLB',export_yup=True,export_apply=True,export_animations=False,export_skins=False)
