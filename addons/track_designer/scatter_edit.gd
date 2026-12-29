@tool
extends RefCounted

const Layer = preload("res://scripts/track/road_scatter.gd")
const RULES := ["Left edge", "Right edge", "Both edges", "Centre", "Random across road", "Joined left", "Joined right"]
const LIMIT := 256
const FINISHES := ["Original", "structural_steel", "painted_steel", "rusty_steel", "damaged_steel", "scratched_steel", "concrete", "stained_concrete", "stone_ground", "dirt", "safety_paint", "machinery"]
const DEFAULTS := {"path":"res://kits/dry_dock/small_post.obj", "filter":"", "rule":2, "spacing":30.0, "density":100.0,
	"scale":1.0, "offset":0.0, "lift":0.0, "yaw":0, "seed":1, "solid":false, "finish":1, "segments":1}


static func sources(path: String, match_text := "") -> Array[Mesh]:
	var meshes: Array[Mesh] = []
	var files := PackedStringArray()
	if DirAccess.dir_exists_absolute(path):
		for file in DirAccess.get_files_at(path):
			if file.get_extension().to_lower() in ["obj","mesh","res","tres"]:
				if match_text.is_empty() or Array(match_text.split(",",false)).any(func(term: String) -> bool: return file.to_lower().contains(term.strip_edges().to_lower())):
					files.append(path.path_join(file))
	else:
		files.append(path)
	files.sort()
	for file in files:
		if ResourceLoader.exists(file, "Mesh"):
			var mesh := load(file) as Mesh
			if mesh != null and mesh.get_aabb().has_volume(): meshes.append(mesh)
	return meshes


# Use interpolated road frames, including bank, rather than snapping props to samples.
static func frame(g: TrackGeometry, s: float) -> Transform3D:
	var f := (fposmod(s,g.length) * g.n if g.closed else clampf(s,0,g.length) * (g.n-1)) / g.length
	var i := mini(floori(f),g.n-1)
	var j := (i+1) % g.n
	var up := g.up[i].lerp(g.up[j],f-i).normalized()
	var front := g.tan[i].lerp(g.tan[j],f-i).normalized()
	return Transform3D(Basis.looking_at(front,up),g.pos[i].lerp(g.pos[j],f-i))


static func anchor(g: TrackGeometry, s: float, side: float, offset: float, lift: float) -> Vector3:
	var t := frame(g,s)
	return t * Vector3(side*g.widths[g.idx(s)]*0.5 + offset,lift,0)


static func protected(g: TrackGeometry, s: float, radius: float) -> bool:
	if absf(g.delta(s,g.start_s)) < 35+radius: return true
	if g.finish_s >= 0 and absf(g.delta(s,g.finish_s)) < 20+radius: return true
	for cp in g.checkpoints:
		if absf(g.delta(s,cp)) < 14+radius: return true
	return false


static func generate(layout: TrackLayout, point: TrackPoint, opts: Dictionary, old: Node3D = null) -> TrackEdit.Change:
	var g := layout.geometry
	if g == null or g.version != 2 or g.n < 2 or g.right.size()!=g.n or not g.errors.is_empty():
		return TrackEdit.fail("Fix road geometry before scattering.")
	var index := TrackEdit.points_of(layout).find(point)
	var count := g.source_names.size()
	var links := mini(opts.segments,count if g.closed else count-1-index)
	if index < 0 or links <= 0: return TrackEdit.fail("Select a point with road ahead.")
	var start := g.sample_at_point(index)
	var end := g.sample_at_point((index+links)%count)
	if start < 0 or end < 0: return TrackEdit.fail("No samples for this stretch.")
	var a := g.distances[start]
	var b := g.distances[end] + (g.length if end<=start else 0.0)
	var meshes := sources(opts.path,opts.filter)
	if meshes.is_empty(): return TrackEdit.fail("Choose a project mesh or folder of imported 3D meshes.")
	var joined: bool = opts.rule >= 5
	if joined and meshes.size()!=1: return TrackEdit.fail("Choose one wall or fence mesh to join.")
	if joined and opts.solid: return TrackEdit.fail("Joined walls are visual. Use road wall heights for collision.")
	var layer := Layer.new()
	layer.name = "Scatter_" + str(point.name)
	layer.recipe = opts.duplicate()
	layer.recipe.point = str(point.name)
	if opts.finish > 0:
		layer.finish = load("res://materials/illustrated/"+FINISHES[opts.finish]+".tres")
	var rng := RandomNumberGenerator.new()
	rng.seed = opts.seed
	if joined:
		var mesh := meshes[0]
		var size := mesh.get_aabb().size
		var along_x := size.x > size.z
		var side := -1.0 if opts.rule == 5 else 1.0
		var width := maxf(size.x,size.z)*float(opts.scale)
		var n := maxi(1,roundi((b-a)/width))
		if n > LIMIT:
			layer.free()
			return TrackEdit.fail("More than 256 panels. Shorten the selection or increase scale.")
		var last := anchor(g,a,side,opts.offset,opts.lift)
		for k in n:
			var s := lerpf(a,b,float(k)/n)
			var next := lerpf(a,b,float(k+1)/n)
			var pos := anchor(g,next,side,opts.offset,opts.lift)
			var chord := pos-last
			if chord.length()>0.01 and _road(g,s,next):
				var basis := Basis.looking_at(chord.normalized(),frame(g,(s+next)*0.5).basis.y)
				basis = basis * Basis.from_scale(Vector3(opts.scale,opts.scale,chord.length()/maxf(size.x,size.z)))
				if along_x: basis = basis * Basis(Vector3.UP, PI/2)
				if opts.get("reverse",false): basis = basis * Basis(Vector3.UP,PI)
				layer.placements.append({"mesh":mesh,"pose":Transform3D(basis,(last+pos)*0.5)})
			last = pos
	else:
		var sides := [[-1.0],[1.0],[-1.0,1.0],[0.0],[0.0]]
		var slots := maxi(1,floori((b-a)/opts.spacing))
		if slots*sides[opts.rule].size()>LIMIT:
			layer.free()
			return TrackEdit.fail("Over 256 slots. Increase spacing or shorten this layer.")
		for k in slots:
			var s := lerpf(a,b,(k+0.5)/slots)
			for side: float in sides[opts.rule]:
				if rng.randf()*100.0 > opts.density: continue
				var mesh := meshes[rng.randi_range(0,meshes.size()-1)]
				var size := mesh.get_aabb().size * float(opts.scale)
				if opts.yaw%2: size = Vector3(size.z,size.y,size.x)
				var radius := Vector2(size.x,size.z).length()*0.5
				var half := g.widths[g.idx(s)]*0.5
				var lateral := half*side + float(opts.offset)
				if opts.rule==4:
					var room := half-size.x*0.5-1.0
					if room<=0: continue
					lateral = rng.randf_range(-room,room)
				if not _road(g,s-size.z*0.5,s+size.z*0.5): continue
				if opts.solid:
					if protected(g,s,radius) or size.z+2.0 > (b-a)/slots: continue
					if half+absf(lateral)-radius < 9.0: continue
					if opts.rule==2 and (absf(lateral)-radius < 4.5 or lateral*side<=0): continue
				var pose := frame(g,s).translated_local(Vector3(lateral,opts.lift,0))
				pose.basis = pose.basis * Basis(Vector3.UP,opts.yaw*PI/2) * float(opts.scale)
				layer.placements.append({"mesh":mesh,"pose":pose})
	if layer.placements.is_empty():
		layer.free()
		return TrackEdit.fail("No sites fit. Check road, spacing, density and clearance from gates.")
	var change := TrackEdit.Change.new("Generate road scatter")
	if old != null: change.removed.append(old)
	change.add(layer)
	change.select.append(layer)
	return change


static func _road(g: TrackGeometry, a: float, b: float) -> bool:
	if not g.closed and (a<0 or b>g.length): return false
	var steps := maxi(1,ceili((b-a)*g.n/g.length))
	for i in steps:
		if g.has_no_road(g.idx(lerpf(a,b,(i+0.5)/steps))): return false
	return true
