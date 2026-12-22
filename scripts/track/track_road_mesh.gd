@tool
class_name TrackRoadMesh
extends RefCounted
## V2 indexed road surface with adaptive longitudinal strips and cross-width
## subdivisions. One continuous collision mesh avoids independent chunk seams.
const MAX_SPAN := 12.0
const CHORD_ERROR := 0.025
const MAX_NORMAL_ANGLE := 0.035
const ACROSS_STEP := 3.0
const MAX_VERTICES := 1500000

static func ring_indices(g: TrackGeometry) -> PackedInt32Array:
	var rings := PackedInt32Array([0])
	var last := g.n if g.closed else g.n-1
	var i := 0
	while i<last:
		var end := mini(last,i+maxi(1,int(MAX_SPAN/(g.length/float(last)))))
		while end>i+1 and not _span_ok(g,i,end): end=i+maxi(1,(end-i)/2)
		rings.append(end)
		i=end
	return rings

static func _span_ok(g: TrackGeometry,a: int,b: int) -> bool:
	var q := b%g.n
	for side in [-1.0,0.0,1.0]:
		var start := g.edge(a,side)
		var finish := g.edge(q,side)
		for j in range(a+1,b):
			if g.edge(j%g.n,side).distance_to(start.lerp(finish,float(j-a)/(b-a)))>CHORD_ERROR: return false
	return g.up[a].angle_to(g.up[q])<=MAX_NORMAL_ANGLE and g.tan[a].angle_to(g.tan[q])<=MAX_NORMAL_ANGLE

static func column_count(g: TrackGeometry) -> int:
	var max_width := 0.0
	for w in g.widths: max_width=maxf(max_width,w)
	return maxi(2,ceili(max_width/ACROSS_STEP))

static func within_budget(g: TrackGeometry) -> bool:
	return ring_indices(g).size()*(column_count(g)+1)<=MAX_VERTICES

static func build(g: TrackGeometry) -> Array:
	var rings:=ring_indices(g)
	var columns:=column_count(g)
	if rings.size()*(columns+1)>MAX_VERTICES:
		g.errors.append("Road mesh exceeds vertex budget; split the experiment.")
		return []
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var walls := KitMesh.new()
	var strip := KitMesh.new()
	for row in rings.size():
		var i := rings[row]%g.n
		var prev := posmod(i-1,g.n) if g.closed else maxi(0,i-1)
		var next := (i+1)%g.n if g.closed else mini(g.n-1,i+1)
		for col in range(columns+1):
			var side := 2.0*float(col)/columns-1.0
			vertices.append(g.edge(i,side))
			var along := g.edge(next,side)-g.edge(prev,side)
			normals.append(g.right[i].cross(along).normalized())
		if row==0: continue
		var a := (row-1)*(columns+1)
		var b := row*(columns+1)
		for col in columns:
			# Clockwise front-face winding; do not orient by reference points.
			indices.append_array(PackedInt32Array([a+col,b+col,a+col+1,a+col+1,b+col,b+col+1]))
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
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=vertices
	arr[Mesh.ARRAY_NORMAL]=normals
	arr[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return [[mesh,walls.commit(),strip.commit()]]
