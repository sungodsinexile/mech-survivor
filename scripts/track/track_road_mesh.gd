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
				if g.look_of(k%g.n)!=g.look_of(i%g.n):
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
	var by_look := {}
	var slabs := {}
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
			var old := rings[row-1]%g.n
			var look := g.look_of(old)
			if not by_look.has(look): by_look[look]=PackedInt32Array()
			by_look[look].append_array(indices.slice(first))
			if g.thickness>0.0:
				if not slabs.has(look): slabs[look]=Slab.new()
				slabs[look].span(g,old,i,metres[a].y,metres[b].y)
				if not whole_lap and row==1: slabs[look].cap(g,old,-1.0)
				if not whole_lap and row==rings.size()-1: slabs[look].cap(g,i,1.0)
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
	var plain := [null,Color(0,0,0,0)]
	if by_look.size()>1 or not by_look.has(plain):
		arr[Mesh.ARRAY_TEX_UV]=metres
		arr[Mesh.ARRAY_TEX_UV2]=halves
		arr[Mesh.ARRAY_TANGENT]=tangents
		for look: Array in by_look:
			var part := _only(arr,by_look[look],by_look.size()>1)
			if look!=plain and slabs.has(look): slabs[look].add_to(part)
			looks.append([part,look[0],look[1]])
	# Standard road has no shader for its underside, so its slab is drawn in plain steel.
	var steel: ArrayMesh = null
	if slabs.has(plain):
		steel=ArrayMesh.new()
		slabs[plain].add_to(steel)
	return [[mesh,walls.commit(),strip.commit(),looks,steel]]

## A mesh of just these triangles, without the vertices the rest of the road uses.
static func _only(arr: Array,indices: PackedInt32Array,trim: bool) -> ArrayMesh:
	var part := ArrayMesh.new()
	var out := arr.duplicate()
	out[Mesh.ARRAY_INDEX]=indices
	if trim:
		var moved := {}
		var fresh := PackedInt32Array()
		fresh.resize(indices.size())
		var v := PackedVector3Array()
		var normal := PackedVector3Array()
		var uv := PackedVector2Array()
		var uv2 := PackedVector2Array()
		var tangent := PackedFloat32Array()
		for k in indices.size():
			var from := indices[k]
			if not moved.has(from):
				moved[from]=v.size()
				v.append(arr[Mesh.ARRAY_VERTEX][from])
				normal.append(arr[Mesh.ARRAY_NORMAL][from])
				uv.append(arr[Mesh.ARRAY_TEX_UV][from])
				uv2.append(arr[Mesh.ARRAY_TEX_UV2][from])
				for c in 4: tangent.append(arr[Mesh.ARRAY_TANGENT][from*4+c])
			fresh[k]=moved[from]
		out[Mesh.ARRAY_VERTEX]=v
		out[Mesh.ARRAY_NORMAL]=normal
		out[Mesh.ARRAY_TEX_UV]=uv
		out[Mesh.ARRAY_TEX_UV2]=uv2
		out[Mesh.ARRAY_TANGENT]=tangent
		out[Mesh.ARRAY_INDEX]=fresh
	part.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,out)
	return part

## The body under the road: upright sides, a beveled flank, a flat bottom and closed ends.
## Never collides. What its UVs mean is at the top of track_deck.gdshader.
class Slab:
	const SIDE := 0.4      # share of the depth that is upright
	const FLANK := 1.6     # metres the bevel runs inwards for each metre it drops
	var v := PackedVector3Array()
	var normal := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var tangent := PackedFloat32Array()
	var index := PackedInt32Array()

	## Points from the top edge down and in to the middle of the bottom.
	static func outline(g: TrackGeometry,i: int,side: float) -> PackedVector3Array:
		var edge := g.edge(i,side)
		var upright := g.thickness*SIDE
		var drop := g.thickness-upright
		var inset := minf(drop*FLANK,g.widths[i]*0.25)
		var low := edge-g.up[i]*g.thickness-g.right[i]*side*inset
		return PackedVector3Array([edge,edge-g.up[i]*upright,low,g.pos[i]-g.up[i]*g.thickness])

	func _corner(at: Vector3,out: Vector3,along: Vector3,hand: float,where: Vector2,zones: Vector2) -> void:
		v.append(at)
		normal.append(out)
		uv.append(where)
		uv2.append(zones)
		tangent.append_array([along.x,along.y,along.z,hand])

	func _quad(base: int,flip: bool) -> void:
		index.append_array([base,base+1,base+2,base+2,base+1,base+3] if not flip else [base,base+2,base+1,base+2,base+3,base+1])

	func span(g: TrackGeometry,i: int,j: int,from_s: float,to_s: float) -> void:
		for side: float in [-1.0,1.0]:
			var a := outline(g,i,side)
			var b := outline(g,j,side)
			var da := 0.0
			var db := 0.0
			for k in 3:
				var na := a[k].distance_to(a[k+1])
				var nb := b[k].distance_to(b[k+1])
				var ta := (a[k+1]-a[k]).normalized()
				var tb := (b[k+1]-b[k]).normalized()
				var oa := ta.cross(g.tangents[i]).normalized()*side
				var ob := tb.cross(g.tangents[j]).normalized()*side
				var za := Vector2(-(a[0].distance_to(a[1])+a[1].distance_to(a[2])),g.thickness*SIDE)
				var zb := Vector2(-(b[0].distance_to(b[1])+b[1].distance_to(b[2])),g.thickness*SIDE)
				var base := v.size()
				_corner(a[k],oa,ta,side,Vector2(da,from_s),za)
				_corner(b[k],ob,tb,side,Vector2(db,to_s),zb)
				_corner(a[k+1],oa,ta,side,Vector2(da+na,from_s),za)
				_corner(b[k+1],ob,tb,side,Vector2(db+nb,to_s),zb)
				_quad(base,side<0.0)
				da+=na
				db+=nb

	## Close the end. `way` is 1 where the road stops and -1 where it starts.
	func cap(g: TrackGeometry,i: int,way: float) -> void:
		var left := outline(g,i,-1.0)
		var right := outline(g,i,1.0)
		var out := g.tangents[i]*way
		var nudge := out*0.05    # clear of the solid face at the lip of a gap
		var zones := Vector2(-g.thickness,g.thickness)
		for k in 2:
			var base := v.size()
			for row: int in [k,k+1]:
				var deep: float = [0.0,SIDE,1.0][row]*g.thickness
				for p: Vector3 in [left[row],right[row]]:
					_corner(p+nudge,out,-g.up[i],-way,Vector2(deep,(p-g.pos[i]).dot(g.right[i])),zones)
			_quad(base,way>0.0)

	func add_to(mesh: ArrayMesh) -> void:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX]=v
		arr[Mesh.ARRAY_NORMAL]=normal
		arr[Mesh.ARRAY_TANGENT]=tangent
		arr[Mesh.ARRAY_TEX_UV]=uv
		arr[Mesh.ARRAY_TEX_UV2]=uv2
		arr[Mesh.ARRAY_INDEX]=index
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)

## Draw the road in its own surfaces. `whole` keeps the first one, the rest go beside it.
static func dress(whole: MeshInstance3D,looks: Array,standard: Material) -> void:
	for i in looks.size():
		var mi := whole if i==0 else MeshInstance3D.new()
		mi.mesh=looks[i][0]
		mi.material_override=looks[i][1] if looks[i][1]!=null else standard
		if looks[i][1]!=null and looks[i][2].a>0.0: mi.set_instance_shader_parameter("road_paint",looks[i][2])
		if i>0: whole.get_parent().add_child(mi)
