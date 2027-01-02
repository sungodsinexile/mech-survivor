@tool
class_name TrackPresets
extends RefCounted
## Presets expand into ordinary editable nodes, never special runtime track logic.
const NAMES := ["Insert road point","Sweeper","Chicane","Crest","3-cone slalom","Chicago box","Blocker","Start / finish","Checkpoint + reset","Section start","Section end"]

static func make(a: TrackPoint,b: TrackPoint,kind: int,offset: float,height: float,block_size: float) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var direction := b.position-a.position
	var lateral := direction.cross(Vector3.UP).normalized()
	var points := []
	match kind:
		0: points=[[0.5,0.0,0.0]]
		1: points=[[0.30,offset,0.0],[0.70,offset,0.0]]
		2: points=[[0.25,offset,0.0],[0.50,0.0,0.0],[0.75,-offset,0.0]]
		3: points=[[0.25,0.0,0.0],[0.50,0.0,height],[0.75,0.0,0.0]]
	for v in points:
		var t: float=v[0]
		var p := TrackPoint.new()
		p.name="RoadPoint"
		p.position=a.position.lerp(b.position,t)+lateral*float(v[1])+Vector3.UP*float(v[2])
		p.road_width=lerpf(a.road_width,b.road_width,t)
		p.bank_deg=lerpf(a.bank_deg,b.bank_deg,t)
		p.left_wall=lerpf(a.left_wall,b.left_wall,t)
		p.right_wall=lerpf(a.right_wall,b.right_wall,t)
		result.append(p)
	var blocks := []
	match kind:
		4: blocks=[[0.25,offset],[0.5,-offset],[0.75,offset]]
		5: blocks=[[0.22,offset-9.0],[0.22,offset+9.0],[0.50,0.0],[0.78,-offset-9.0],[0.78,-offset+9.0]]
		6: blocks=[[0.50,offset]]
	for v in blocks:
		var p := TrackBlocker.new()
		p.name="Cone" if kind==4 else "Blocker"
		p.position=a.position.lerp(b.position,float(v[0]))+lateral*float(v[1])
		p.size=Vector3(block_size,3.0,block_size)
		p.shape=1 if kind==4 else 0
		if kind==5:
			# Offset entry/exit gates around a central box; outer routes stay physical.
			if is_equal_approx(float(v[0]),0.5): p.size=Vector3(block_size*2.0,3.0,block_size*3.0)
			p.basis=Basis.looking_at(direction.normalized(),Vector3.UP)
		result.append(p)
	if kind>=7:
		var p := TrackMarker.new()
		p.name=["Start","Checkpoint","SectionStart","SectionEnd"][kind-7]
		p.kind=kind-7
		p.position=a.position.lerp(b.position,0.5)
		result.append(p)
	return result

## V2 blocker/marker presets follow the compiled banked surface, not the
## straight endpoint chord. Source transforms remain ordinary editable nodes.
static func place_on_surface(nodes: Array[Node3D], a: TrackPoint, b: TrackPoint, g: TrackGeometry) -> void:
	var id:=g.source_names.find(str(a.name))
	if id<0: return
	var first:=-1
	var last:=-1
	for i in g.n:
		if g.source_segments[i]==id:
			if first<0: first=i
			last=i
	if first<0: return
	var chord:=b.position-a.position
	var flat:=TrackPathV2.flat(chord)
	if flat.length_squared()<0.01: return
	var lateral:=flat.normalized().cross(Vector3.UP)
	for node in nodes:
		var fraction:=clampf(TrackPathV2.flat(node.position-a.position).dot(flat)/flat.length_squared(),0,1)
		var offset:=(node.position-a.position.lerp(b.position,fraction)).dot(lateral)
		var k:=roundi(lerpf(first,last,fraction))
		node.position=g.pos[k]+g.right[k]*offset
