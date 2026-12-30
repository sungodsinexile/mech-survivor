@tool
extends FreeformTerrain
## A movable blockout region. The order is base + noise + heightmap, stamps, then road.
## Keep upright, use Size instead of scaling. Mesh and collider use the same grid.
@export_group("Landform")
@export var heightmap: Texture2D
## Local elevation added at white. Black adds zero.
@export var height_range := 200.0
@export_group("Fit to road")
## Cut only preserves valleys beneath bridges. Cut and fill also builds embankments.
@export_enum("Independent","Cut only","Cut and fill") var fit := 1
@export_range(0.0,100.0,0.5,"or_greater") var shoulder := 6.0
@export_range(1.0,250.0,1.0,"or_greater") var falloff := 30.0
@export_range(0.1,100.0,0.1,"or_greater") var clearance := 2.0
var _image: Image


func _road() -> TrackGeometry:
	var root := get_parent()
	if root is TrackLayout: return root.geometry
	if root is AuthoredCourse: return root.data
	return null


func _source_signature() -> String:
	var g := _road()
	return super() + str([transform, heightmap, height_range, fit, shoulder, falloff, clearance,
		g.get_instance_id() if g != null and fit != 0 else 0])


func rebuild() -> void:
	_image = heightmap.get_image() if heightmap != null else null
	if _image != null and _image.is_compressed() and _image.decompress() != OK:
		push_warning("Cannot read terrain texture. Use a lossless grayscale heightmap.")
		_image = null
	super()
	_image = null


func _base_at(xz: Vector2) -> float:
	var h := super(xz)
	if _image == null or _image.is_empty(): return h
	var uv := xz / size.max(Vector2.ONE) + Vector2(0.5,0.5)
	var q := uv.clamp(Vector2.ZERO,Vector2.ONE) * Vector2(_image.get_size()-Vector2i.ONE)
	var a := Vector2i(q)
	var b := (a+Vector2i.ONE).min(_image.get_size()-Vector2i.ONE)
	var top := lerpf(_image.get_pixel(a.x,a.y).r,_image.get_pixel(b.x,a.y).r,q.x-a.x)
	var bottom := lerpf(_image.get_pixel(a.x,b.y).r,_image.get_pixel(b.x,b.y).r,q.x-a.x)
	return h + height_range * lerpf(top,bottom,q.y-a.y)


func _shape_grid(vertices: PackedVector3Array, nx: int, nz: int, extent: Vector2) -> void:
	var g := _road()
	if fit == 0 or g == null or g.n < 2 or g.right.size() != g.n or g.widths.size() != g.n: return
	if not basis.is_equal_approx(basis.orthonormalized()) or not basis.y.is_equal_approx(Vector3.UP): return
	var cell := extent / Vector2(nx,nz)
	var pad := maxf(shoulder,cell.length())
	var best := PackedFloat32Array()
	best.resize(vertices.size())
	best.fill(INF)
	var heights := PackedFloat32Array()
	heights.resize(vertices.size())
	var inv := transform.affine_inverse()
	# Visit only grid cells near each rendered span. Use the closest centreline
	# for grade and bank, then blend once so results don't depend on sample density.
	for rings in TrackRoadMesh.ring_runs(g):
		for k in range(1,rings.size()):
			var i: int = rings[k-1]%g.n
			var j: int = rings[k]%g.n
			var a := inv * g.pos[i]
			var b := inv * g.pos[j]
			var start := Vector2(a.x,a.z)
			var end := Vector2(b.x,b.z)
			var run := end-start
			var length_sq := run.length_squared()
			if length_sq < 0.001: continue
			var radius := maxf(g.widths[i],g.widths[j])*0.5 + pad + falloff
			var lo := Vector2i(((start.min(end)+extent*0.5-Vector2.ONE*radius)/cell).ceil()).max(Vector2i.ZERO)
			var hi := Vector2i(((start.max(end)+extent*0.5+Vector2.ONE*radius)/cell).floor()).min(Vector2i(nx,nz))
			if hi.x < lo.x or hi.y < lo.y: continue
			var right_a := inv.basis * g.right[i]
			var right_b := inv.basis * g.right[j]
			for z in range(lo.y,hi.y+1):
				for x in range(lo.x,hi.x+1):
					var id := z*(nx+1)+x
					var p := Vector2(vertices[id].x,vertices[id].z)
					var t := (p-start).dot(run)/length_sq
					var beyond := (k == 1 and t < -0.0001) or (k == rings.size()-1 and t > 1.0001)
					t = clampf(t,0,1)
					var diff := p-(start+run*t)
					var d := diff.length()
					if d >= best[id]: continue
					# Reserve the endpoint Voronoi region so earlier spans cannot
					# round the end of an embankment into a jump or open lane.
					if beyond:
						best[id] = d
						heights[id] = vertices[id].y
						continue
					var across := right_a.lerp(right_b,t).normalized()
					var flat := Vector2(across.x,across.z)
					var width := lerpf(g.widths[i],g.widths[j],t)*0.5
					var edge := d - width*flat.length() - pad
					if edge >= falloff: continue
					var lateral := clampf(diff.dot(flat)/maxf(0.001,flat.length_squared()),-width,width)
					var target := lerpf(a.y,b.y,t)+across.y*lateral-clearance
					var original := vertices[id].y
					if fit == 1: target = minf(original,target)
					best[id] = d
					heights[id] = lerpf(target,original,smoothstep(0.0,falloff,edge))
	for id in vertices.size():
		if best[id] < INF: vertices[id].y = heights[id]
