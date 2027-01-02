@tool
extends RefCounted

const Layer = preload("res://scripts/track/road_scatter.gd")
const RULES := ["Left edge", "Right edge", "Both edges", "Centre", "Random across road", "Joined left", "Joined right"]
const SURFACES := ["Built road","Road + open ground","Open ground only"]
const LIMIT := 256
const FINISHES := ["Original", "structural_steel", "painted_steel", "rusty_steel", "damaged_steel", "scratched_steel", "concrete", "stained_concrete", "stone_ground", "dirt", "safety_paint", "machinery"]
const PROFILES := ["Mesh / kit","Highway barrier","Three-rail fence","Chevron boards"]
const DEFAULTS := {"surface":0,"interval":30.0,"arrow":0,"profile":0,"edge":2,"height":2.0,"thickness":0.65,"pitch":6.0,"outset":0.0,"path":"res://kits/dry_dock/small_post.obj", "filter":"", "rule":2, "spacing":30.0, "density":100.0,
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
	var front := g.tangents[i].lerp(g.tangents[j],f-i).normalized()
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


# The guide chooses the search height. Keep the same search window and grade
# limit as LaneFloor, but query the exact site instead of an interpolated grid.
class FloorProbe:
	var space: PhysicsDirectSpaceState3D
	var ray := PhysicsRayQueryParameters3D.new()
	var root: TrackLayout

	func _init(layout: TrackLayout, old: Node3D) -> void:
		root = layout
		space = layout.get_world_3d().direct_space_state
		ray.collision_mask = Game.LAYER_WORLD
		if old != null:
			var ignore: Array[RID] = []
			for body: CollisionObject3D in old.find_children("*","CollisionObject3D",true,false):
				ignore.append(body.get_rid())
			ray.exclude = ignore

	func floor_at(site: Vector3) -> Dictionary:
		ray.from = site + Vector3.UP * LaneFloor.ABOVE
		ray.to = site + Vector3.DOWN * LaneFloor.BELOW
		var hit := space.intersect_ray(ray)
		if hit.is_empty(): return {}
		var normal: Vector3 = hit.normal
		if normal.y <= 0 or Vector2(normal.x,normal.z).length() > LaneFloor.STEEPEST*normal.y: return {}
		var node := hit.collider as Node
		if not node is StaticBody3D or not root.is_ancestor_of(node) or Mover.moves(node,root): return {}
		while node != root:
			if node is Layer or (node is KitPiece and node.obstacle): return {}
			node = node.get_parent()
		return hit

	func snap(guide: Transform3D, size: Vector3, lift: float) -> Variant:
		var hit := floor_at(guide.origin)
		if hit.is_empty(): return null
		var forward := (-guide.basis.z).slide(hit.normal)
		if forward.is_zero_approx(): return null
		var surface := Transform3D(Basis.looking_at(forward.normalized(),hit.normal),hit.position)
		# Test the yaw-adjusted footprint before applying intentional vertical offset.
		for x: float in [-0.5,0.5]:
			for z: float in [-0.5,0.5]:
				var corner := surface * Vector3(x*size.x,0,z*size.z)
				var support := floor_at(corner)
				if support.is_empty() or absf(support.position.y-corner.y)>LaneFloor.STEP_UP: return null
		return surface.translated_local(Vector3.UP*lift)


static func _inside_open(g: TrackGeometry, s: float, half_length: float) -> bool:
	var at := fposmod(s,g.length) if g.closed else s
	for run in g.open_stretches:
		if at-half_length >= run.s0 and at+half_length <= run.s1: return true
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
	var profile := int(opts.get("profile",0))
	var joined: bool = profile==0 and opts.rule >= 5
	var layer := Layer.new()
	layer.name = old.name if old else "Scatter_" + str(point.name)
	layer.recipe = opts.duplicate()
	layer.recipe.point = str(point.name)
	layer.recipe.erase("target")
	if opts.finish > 0:
		layer.finish = load("res://materials/illustrated/"+FINISHES[opts.finish]+".tres")
	var rng := RandomNumberGenerator.new()
	rng.seed = opts.seed
	var meshes: Array[Mesh] = []
	if profile:
		layer.recipe.solid = false
		layer.recipe.path = ""
		if layer.finish == null: layer.finish=load("res://materials/illustrated/structural_steel.tres")
		_profiles(g,start,end if end>start else end+g.n,layer)
	else:
		meshes = sources(opts.path,opts.filter)
		if meshes.is_empty() or (joined and (meshes.size()!=1 or opts.solid)):
			layer.free()
			return TrackEdit.fail("Joined runs need one mesh and Decoration collision." if joined else "Choose an imported mesh or check the folder filter.")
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
	elif not profile:
		var sides: Array = [[-1.0],[1.0],[-1.0,1.0],[0.0],[0.0]][opts.rule]
		var slots := maxi(1,floori((b-a)/opts.spacing))
		var total := slots*sides.size()
		var target := maxi(1,roundi(total*float(opts.density)/100.0))
		# Sample without replacement. Retry unsuitable sites until the requested
		# count is met or all candidates have been considered.
		var order := range(total)
		var occupied: Array[Vector3] = []
		var surface := int(opts.get("surface",0))
		var probe: FloorProbe
		if surface != 0 and not g.open_stretches.is_empty():
			if not layout.is_inside_tree():
				layer.free()
				return TrackEdit.fail("Open the course in the editor to scan collision for open ground.")
			probe = FloorProbe.new(layout,old)
		var rejected := {"gap or excluded surface":0,"without supported floor":0,"too wide":0,"near gate":0,"passing width":0,"overlap":0}
		for k in total:
			if layer.placements.size()>=target: break
			var j := rng.randi_range(k,total-1)
			var site: int = order[j]
			order[j] = order[k]
			var side: float = sides[site%sides.size()]
			var s := lerpf(a,b,(floorf(float(site)/sides.size())+0.5)/slots)
			var mesh := meshes[rng.randi_range(0,meshes.size()-1)]
			var size := mesh.get_aabb().size * float(opts.scale)
			if opts.yaw%2: size = Vector3(size.z,size.y,size.x)
			var radius := Vector2(size.x,size.z).length()*0.5
			var half := g.widths[g.idx(s)]*0.5
			var lateral := half*side + float(opts.offset)
			if opts.rule==4:
				var room := half-size.x*0.5-1.0
				if room<=0:
					rejected["too wide"]+=1
					continue
				lateral = rng.randf_range(-room,room)
			var pose := frame(g,s).translated_local(Vector3(lateral,0,0))
			if probe != null and _inside_open(g,s,size.z*0.5):
				var snapped: Variant = probe.snap(pose,size,opts.lift)
				if snapped == null:
					rejected["without supported floor"]+=1
					continue
				pose = snapped
			elif surface != 2 and _road(g,s-size.z*0.5,s+size.z*0.5):
				pose = frame(g,s).translated_local(Vector3(lateral,opts.lift,0))
			else:
				rejected["gap or excluded surface"]+=1
				continue
			if opts.solid:
				if protected(g,s,radius):
					rejected["near gate"]+=1
					continue
				if half+absf(lateral)-radius < 9.0 or (opts.rule==2 and (absf(lateral)-radius < 4.5 or lateral*side<=0)):
					rejected["passing width"]+=1
					continue
				var overlaps := false
				for other in occupied:
					if Vector2(g.delta(s,other.x),lateral-other.y).length() < radius+other.z+2.0:
						overlaps=true
						break
				if overlaps:
					rejected["overlap"]+=1
					continue
				occupied.append(Vector3(s,lateral,radius))
			if layer.placements.size()>=LIMIT:
				layer.free()
				return TrackEdit.fail("More than 256 objects fit. Lower density, increase spacing or split the layer.")
			pose.basis = pose.basis * Basis(Vector3.UP,opts.yaw*PI/2) * float(opts.scale)
			layer.placements.append({"mesh":mesh,"pose":pose})
		layer.recipe.target = target
		if layer.placements.is_empty():
			var reasons := PackedStringArray()
			for reason in rejected:
				if rejected[reason]>0: reasons.append("%d %s" % [rejected[reason],reason])
			layer.free()
			var hint := ". Check static collision and guide height (+3 m / −15 m)." if rejected["without supported floor"] else ""
			return TrackEdit.fail("No usable sites. " + ", ".join(reasons) + hint)
	if layer.placements.is_empty():
		layer.free()
		return TrackEdit.fail("No continuous built road here. Check for gaps or open ground.")
	var change := TrackEdit.Change.new("Generate road scatter")
	if old != null: change.removed.append(old)
	change.add(layer,old.get_index() if old else -1)
	change.select.append(layer)
	return change


# Share the road renderer's adaptive rings. Clip the runs to the requested
# point span, including selections across the circuit seam.
static func _profiles(g: TrackGeometry, start: int, end: int, layer: Layer) -> void:
	var recipe := layer.recipe
	var sides: Array = [[-1.0],[1.0],[-1.0,1.0]][recipe.edge]
	for rings in TrackRoadMesh.ring_runs(g):
		for shift: int in ([-g.n,0,g.n] if g.closed else [0]):
			var lo := maxi(start,rings[0]+shift)
			var hi := mini(end,rings[-1]+shift)
			if hi<=lo: continue
			var indices := PackedInt32Array([lo])
			for r in rings:
				if lo<r+shift and r+shift<hi: indices.append(r+shift)
			indices.append(hi)
			for side: float in sides:
				var frames: Array[Transform3D] = []
				for r in indices:
					var i := r%g.n
					var axis := g.right[i]*side
					var up := g.up[i]
					var base := g.edge(i,side)+axis*float(recipe.outset)+up*float(recipe.lift)
					frames.append(Transform3D(Basis(axis,up,axis.cross(up)).orthonormalized(),base))
				layer.placements.append({"frames":frames,"side":side})


static func _road(g: TrackGeometry, a: float, b: float) -> bool:
	if not g.closed and (a<0 or b>g.length): return false
	var steps := maxi(1,ceili((b-a)*g.n/g.length))
	for i in steps:
		if g.has_no_road(g.idx(lerpf(a,b,(i+0.5)/steps))): return false
	return true
