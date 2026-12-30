@tool
class_name TrackRoadMesh
extends RefCounted
## V2 indexed road surface with adaptive longitudinal strips and cross-width
## subdivisions. One continuous collision mesh avoids independent chunk seams.
const MAX_SPAN := 12.0
const CHORD_ERROR := 0.025
const MAX_NORMAL_ANGLE := 0.035
const ACROSS_STEP := 3.0
const EDGE_FACE_HEIGHT := 25.0
const MAX_VERTICES := 1500000

## Cross-sections to build, one list for each unbroken stretch of road. Indices can pass n on a
## circuit and wrap.
static func ring_runs(g: TrackGeometry) -> Array[PackedInt32Array]:
	var result: Array[PackedInt32Array] = []
	var longest := maxi(1,int(MAX_SPAN/(g.length/float(g.n if g.closed else g.n-1))))
	for run in g.road_runs():
		var rings := PackedInt32Array([run.x])
		var i := run.x
		while i<run.y:
			var end := mini(run.y,i+longest)
			# A cross-section exactly where one surface gives way to another.
			for k in range(i+1,end):
				if g.surface_of(k%g.n)!=g.surface_of(i%g.n):
					end=k
					break
			while end>i+1 and not _span_ok(g,i,end): end=i+maxi(1,(end-i) >> 1)
			rings.append(end)
			i=end
		result.append(rings)
	return result

static func ring_count(g: TrackGeometry) -> int:
	var count := 0
	for rings in ring_runs(g): count+=rings.size()
	return count

static func _span_ok(g: TrackGeometry,a: int,b: int) -> bool:
	var q := b%g.n
	var p := a%g.n
	for side in [-1.0,0.0,1.0]:
		var start := g.edge(p,side)
		var finish := g.edge(q,side)
		for j in range(a+1,b):
			if g.edge(j%g.n,side).distance_to(start.lerp(finish,float(j-a)/(b-a)))>CHORD_ERROR: return false
	return g.up[p].angle_to(g.up[q])<=MAX_NORMAL_ANGLE and g.tangents[p].angle_to(g.tangents[q])<=MAX_NORMAL_ANGLE

static func column_count(g: TrackGeometry) -> int:
	var max_width := 0.0
	for w in g.widths: max_width=maxf(max_width,w)
	return maxi(2,ceili(max_width/ACROSS_STEP))

static func within_budget(g: TrackGeometry) -> bool:
	return ring_count(g)*(column_count(g)+1)<=MAX_VERTICES

static func build(g: TrackGeometry) -> Array:
	var runs:=ring_runs(g)
	var columns:=column_count(g)
	if ring_count(g)*(columns+1)>MAX_VERTICES:
		g.errors.append("Road mesh exceeds vertex budget; split the experiment.")
		return []
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	# For surfaces: metres right of the centre line and along the road, then half the road's width
	# and metres to where the built road stops.
	var metres := PackedVector2Array()
	var halves := PackedVector2Array()
	var tangents := PackedFloat32Array()
	var by_surface := {}
	var walls := KitMesh.new()
	var strip := KitMesh.new()
	for rings in runs:
		var base := vertices.size()
		var whole_lap := g.closed and rings[-1]-rings[0]>=g.n
		var from_s := g.distances[rings[0]%g.n]
		var to_s := g.distances[rings[-1]%g.n]+(g.length if rings[-1]>=g.n else 0.0)
		for row in rings.size():
			var i := rings[row]%g.n
			var prev := posmod(i-1,g.n) if g.closed else maxi(0,i-1)
			var next := (i+1)%g.n if g.closed else mini(g.n-1,i+1)
			if g.has_no_road(prev): prev=i
			if g.has_no_road(next): next=i
			for col in range(columns+1):
				var side := 2.0*float(col)/columns-1.0
				vertices.append(g.edge(i,side))
				var along := g.edge(next,side)-g.edge(prev,side)
				normals.append(g.right[i].cross(along).normalized())
				var half := g.widths[i]*0.5
				var at_s := g.distances[i]+(g.length if rings[row]>=g.n else 0.0)
				metres.append(Vector2(side*half,at_s))
				halves.append(Vector2(half,1000.0 if whole_lap else minf(at_s-from_s,to_s-at_s)))
				tangents.append_array([g.right[i].x,g.right[i].y,g.right[i].z,1.0])
			if row==0: continue
			var a := base+(row-1)*(columns+1)
			var b := base+row*(columns+1)
			var first := indices.size()
			for col in columns:
				# Clockwise front-face winding; do not orient by reference points.
				indices.append_array(PackedInt32Array([a+col,b+col,a+col+1,a+col+1,b+col,b+col+1]))
			var look := g.surface_of(rings[row-1]%g.n)
			if not by_surface.has(look): by_surface[look]=PackedInt32Array()
			by_surface[look].append_array(indices.slice(first))
			var old := rings[row-1]%g.n
			for side in [-1.0,1.0]:
				var ei := g.edge(old,side)
				var ej := g.edge(i,side)
				var hi := g.left_walls[old] if side<0 else g.right_walls[old]
				var hj := g.left_walls[i] if side<0 else g.right_walls[i]
				if hi>0.001 or hj>0.001:
					walls.quad(ei,ej,ej+Vector3.UP*hj,ei+Vector3.UP*hi,g.pos[old]-g.right[old]*side*10)
					walls.quad(ei,ej,ej+Vector3.UP*hj,ei+Vector3.UP*hi,g.pos[old]+g.right[old]*side*100)
				var ri: Vector3 = g.right[old]*side
				var rj: Vector3 = g.right[i]*side
				strip.quad(ei-ri*0.2+g.up[old]*0.06,ej-rj*0.2+g.up[i]*0.06,ej-rj*0.6+g.up[i]*0.06,ei-ri*0.6+g.up[old]*0.06,g.pos[old]-g.up[old]*5)
	# Solid faces at both edges of every hole. Without one, a machine that falls just short slides
	# under the paper-thin road and hangs there.
	if not (g.gaps.is_empty() and g.open_stretches.is_empty()):
		for rings in runs:
			for edge: int in [rings[0],rings[-1]]:
				var i := edge%g.n
				var beyond := edge-1 if edge==rings[0] else edge+1
				if not g.closed and (beyond<0 or beyond>=g.n): continue
				var left := g.edge(i,-1.0)
				var right := g.edge(i,1.0)
				var down := Vector3.DOWN*EDGE_FACE_HEIGHT
				for side in [-10.0,10.0]: walls.quad(left,right,right+down,left+down,g.pos[i]+down*0.5+g.tangents[i]*side)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=vertices
	arr[Mesh.ARRAY_NORMAL]=normals
	arr[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	# The first mesh is still the whole road, and the only one with collision.
	var looks := []
	if by_surface.size()>1 or not by_surface.has(null):
		arr[Mesh.ARRAY_TEX_UV]=metres
		arr[Mesh.ARRAY_TEX_UV2]=halves
		arr[Mesh.ARRAY_TANGENT]=tangents
		for look: ShaderMaterial in by_surface:
			arr[Mesh.ARRAY_INDEX]=by_surface[look]
			var part := ArrayMesh.new()
			part.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
			looks.append([part,look])
	return [[mesh,walls.commit(),strip.commit(),looks]]

## Draw the road in its own surfaces. `whole` keeps the first one, the rest go beside it.
static func dress(whole: MeshInstance3D,looks: Array,standard: Material) -> void:
	for i in looks.size():
		var mi := whole if i==0 else MeshInstance3D.new()
		mi.mesh=looks[i][0]
		mi.material_override=looks[i][1] if looks[i][1]!=null else standard
		if i>0: whole.get_parent().add_child(mi)
