class_name FreeformCourse
extends Course
## Compatibility adapter for guided A-to-B races. Guide samples are only
## progress/direction metadata: all physical contact uses the world scene.
## The AI workstream can consume layout, world_root and explicit gates.
const GROUND_LAYER := 4 # additional traversable surface bit; normal world bit stays on
const CELL := 1.5
const BODY_HEIGHT := 4.2
const MAX_GRADE := 0.80
const MAX_CACHE := 200000
var _ground_cache := {}
var _clear_cache := {}
var query_count := 0
var cache_hits := 0
var link_count := 0
var blocked_count := 0
var _shape := CylinderShape3D.new()
var world_id: String:
	get: return layout.world.resource_path
var layout_id: String:
	get: return layout.scene_file_path
var playable_bounds: AABB:
	get: return layout.playable_bounds

var layout: FreeformLayout
var world_root: Node3D
var grind_rails: Array[GrindRail] = []
var gates: Array[FreeformGate] = []
var resets: Array[Transform3D] = []
var revision := ""
var start_transform: Transform3D
## First transform is player Start; optional Grid markers are additional slots.
var grid_transforms: Array[Transform3D] = []
var errors := PackedStringArray()

func configure(source: FreeformLayout, id: String) -> bool:
	layout = source
	errors = layout.issues()
	if not errors.is_empty(): return false
	revision = FreeformCatalog.revision(id)
	var world_node := layout.world.instantiate()
	if not world_node is Node3D:
		world_node.free()
		errors.append("World root must be Node3D.")
		return false
	world_root = world_node
	# Source nodes are detached until _ready. Layout identity is validated.
	_sample()
	if length<2.0:
		errors.append("Guidance needs a nonzero route.")
		return false
	_features()
	var previous := start_s
	for s in checkpoints:
		if s<=previous+0.1: errors.append("Checkpoint order must follow the guide.")
		previous = s
	if finish_s<=previous+0.1: errors.append("Finish must follow the last checkpoint.")
	return errors.is_empty()

func dispose_unattached() -> void:
	if is_instance_valid(world_root) and world_root.get_parent()==null: world_root.free()
	if is_instance_valid(layout) and layout.get_parent()==null: layout.free()

func _ready() -> void:
	# Deliberately bypass legacy Course._ready: no generated road, walls or
	# scenery. These are ordinary owned world and layout nodes.
	add_child(world_root)
	_collect_rails(world_root)
	add_child(layout)
	layout.name = "RaceLayout"

## One scene traversal at load, including nested kit instances. No per-frame
## discovery and no rails inferred from physical scenery.
func _collect_rails(node: Node) -> void:
	if node is GrindRail:
		var rail := node as GrindRail
		if rail.usable():
			grind_rails.append(rail)
		else:
			push_warning("Ignoring invalid GrindRail: " + str(world_root.get_path_to(rail)))
	for child in node.get_children():
		_collect_rails(child)

func _sample() -> void:
	pos.clear()
	s_of.clear()
	tan.clear()
	right.clear()
	upv.clear()
	width.clear()
	top_l.clear()
	top_r.clear()
	var points := PackedVector3Array()
	var cumulative := PackedFloat32Array([0.0])
	var guide := layout.get_node("Guidance") as Node3D
	for child in guide.get_children():
		var p := guide.transform * (child as Marker3D).position
		if points.is_empty():
			points.append(p)
		elif points[-1].distance_to(p)>0.01:
			cumulative.append(cumulative[-1]+points[-1].distance_to(p))
			points.append(p)
	length = cumulative[-1]
	if points.size()<2: return
	n = maxi(2,ceili(length/4.0)+1)
	var seg := 0
	for i in n:
		var s := length*float(i)/(n-1)
		while seg<cumulative.size()-2 and s>cumulative[seg+1]: seg+=1
		var t := (s-cumulative[seg])/maxf(cumulative[seg+1]-cumulative[seg],0.001)
		pos.append(points[seg].lerp(points[seg+1],t))
		s_of.append(s)
	for i in n:
		var direction := (pos[mini(i+1,n-1)]-pos[maxi(i-1,0)]).normalized()
		var lateral := direction.cross(Vector3.UP).normalized()
		if lateral.length_squared()<0.01: lateral = Vector3.RIGHT
		tan.append(direction)
		right.append(lateral)
		upv.append(lateral.cross(direction).normalized())
		width.append(maxf(layout.guide_width,1.0))
		top_l.append(0.0)
		top_r.append(0.0)

func _features() -> void:
	checkpoints.clear()
	gates.clear()
	resets.clear()
	var start := layout.get_node("Start") as Marker3D
	start_transform = start.transform
	grid_transforms.assign([start_transform])
	var grid := layout.get_node_or_null("Grid") as Node3D
	if grid != null:
		for slot in grid.get_children():
			if slot is Marker3D: grid_transforms.append(grid.transform*slot.transform)
	start_s = nearest_s(start.position)
	var group := layout.get_node_or_null("Checkpoints") as Node3D
	if group != null:
		for child in group.get_children():
			var gate := child as FreeformGate
			gates.append(gate)
			checkpoints.append(nearest_s(group.transform*gate.position))
			var reset := gate.get_node("Reset") as Marker3D
			resets.append(group.transform*gate.transform*reset.transform)
	var finish := layout.get_node("Finish") as FreeformGate
	gates.append(finish)
	finish_s = nearest_s(finish.position)

func idx(s: float) -> int:
	return clampi(roundi(clampf(s/length,0.0,1.0)*(n-1)),0,n-1)

func nearest_s(p: Vector3, hint_s := -1.0) -> float:
	# Ground-independent progress. Explicit gate crossing remains authoritative.
	var best := INF
	var station := 0.0
	for attempt in 2:
		var first := 0
		var last := n-2
		if attempt==0 and hint_s>=0.0:
			first = maxi(0,idx(hint_s)-40)
			last = mini(n-2,idx(hint_s)+40)
		for i in range(first,last+1):
			var a := pos[i]
			var b := pos[i+1]
			var d := Vector2(b.x-a.x,b.z-a.z)
			var offset := Vector2(p.x-a.x,p.z-a.z)
			var f := clampf(offset.dot(d)/maxf(d.length_squared(),0.001),0.0,1.0)
			var distance := (offset-d*f).length_squared()
			if distance<best:
				best=distance
				station=lerpf(s_of[i],s_of[i+1],f)
		if hint_s<0.0 or best<1600.0: break
	return station

func delta_s(a: float,b: float) -> float:
	return b-a

func ignores_height() -> bool:
	return true

func off_course(p: Vector3,_s: float) -> bool:
	return not layout.playable_bounds.has_point(p)

func kill_y(_s: float) -> float:
	return layout.playable_bounds.position.y

func respawn_xform(s: float) -> Transform3D:
	for i in checkpoints.size():
		if absf(s-checkpoints[i])<0.1: return resets[i]
	return start_transform

func crossed_gate_volume(index: int, from: Vector3, to: Vector3) -> bool:
	return index>=0 and index<gates.size() and gates[index].crossed(from,to)

func _cell(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x/CELL),roundi(p.z/CELL))

func _ground(key: Vector2i) -> Dictionary:
	if _ground_cache.has(key):
		cache_hits+=1
		return _ground_cache[key]
	if _ground_cache.size()>=MAX_CACHE: return {}
	var p := Vector3(key.x*CELL,playable_bounds.end.y,key.y*CELL)
	if p.x<playable_bounds.position.x or p.x>playable_bounds.end.x or p.z<playable_bounds.position.z or p.z>playable_bounds.end.z: return {}
	var q := PhysicsRayQueryParameters3D.create(p,Vector3(p.x,playable_bounds.position.y,p.z),GROUND_LAYER)
	query_count+=1
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if _ground_cache.size()<MAX_CACHE: _ground_cache[key]=hit
	return hit

func surface_sample(p: Vector3) -> Dictionary:
	var hit := _ground(_cell(p))
	if hit.is_empty(): return {}
	var normal: Vector3=hit.normal
	if normal.y<0.67: return {}
	var at: Vector3=hit.position
	# Local tangent interpolation avoids feeding stair-stepped cache height to
	# the existing predictor. Steep/discontinuous links are checked separately.
	p.y=at.y-(normal.x*(p.x-at.x)+normal.z*(p.z-at.z))/normal.y
	return {"position":p,"normal":normal,"rid":hit.rid}

func _collider_name(collider: Node) -> String:
	if collider==null: return "unknown"
	if world_root.is_ancestor_of(collider): return str(world_root.get_path_to(collider))
	return str(collider.get_path())

func _clear_cell(key: Vector2i,pad: float,describe := false) -> String:
	var radius := ceilf(pad*4.0)*0.25+CELL*0.707107
	var cache_key := Vector3i(key.x,key.y,ceili(pad*4.0))
	if not describe and _clear_cache.has(cache_key):
		cache_hits+=1
		return _clear_cache[cache_key]
	if not describe and _clear_cache.size()>=MAX_CACHE: return "clearance cache limit"
	var p := Vector3(key.x*CELL,0,key.y*CELL)
	var ground := surface_sample(p)
	var result := ""
	if ground.is_empty():
		result="missing ground / steep surface"
	else:
		p=ground.position
		if not playable_bounds.has_point(p-Vector3(radius,0,radius)) or not playable_bounds.has_point(p+Vector3(radius,BODY_HEIGHT,radius)):
			result="playable bounds"
			if describe: result+=" (clearance footprint extends outside layout Playable Bounds)"
		else:
			# Ground support must extend around the whole inflated body.
			for angle in range(8):
				var side := p+Vector3(cos(angle*TAU/8),0,sin(angle*TAU/8))*radius
				var support := surface_sample(side)
				if support.is_empty() or absf(support.position.y-p.y)>radius*MAX_GRADE+0.35:
					result="edge / discontinuity"
					if describe: result+=" near "+str(side)
					break
			if result.is_empty():
				_shape.radius=radius
				_shape.height=BODY_HEIGHT+0.2
				var q := PhysicsShapeQueryParameters3D.new()
				q.shape=_shape
				q.transform=Transform3D(Basis.IDENTITY,p+Vector3.UP*(_shape.height*0.5+0.15))
				q.collision_mask=Game.LAYER_WORLD
				# Only the supporting terrain body is excluded. All other world
				# collision, including unflagged containers, blocks this cell.
				q.exclude=[ground.rid]
				query_count+=1
				var collisions := get_world_3d().direct_space_state.intersect_shape(q,8 if describe else 1)
				if not collisions.is_empty():
					result="world collision / headroom"
					if describe:
						var names := PackedStringArray()
						for collision in collisions:
							var collider := collision.collider as Node
							if collider!=null:
								var name_ := _collider_name(collider)
								if not names.has(name_): names.append(name_)
						if not names.is_empty(): result+=" — collider(s): "+", ".join(names)
	if not describe and _clear_cache.size()<MAX_CACHE: _clear_cache[cache_key]=result
	return result

## Conservative local segment traversal. Cached grid queries are shared by
## every rival and the predictive rollout. Sampling at half-cell spacing
## with inflated clearance covers between-cell gaps without scene scans.
func link_blocked(a: Vector3,b: Vector3,pad: float) -> String:
	link_count+=1
	var steps := maxi(1,ceili(Vector2(b.x-a.x,b.z-a.z).length()/(CELL*0.5)))
	if steps>160: return "link exceeds local query budget"
	var previous := {}
	var last_key := Vector2i(2147483647,2147483647)
	for i in range(steps+1):
		var p := a.lerp(b,float(i)/steps)
		var key := _cell(p)
		if key==last_key: continue
		last_key=key
		var result := _clear_cell(key,pad)
		var ground := _ground(key)
		if result.is_empty() and not previous.is_empty():
			var d: Vector3=ground.position-previous.position
			if absf(d.y)>Vector2(d.x,d.z).length()*MAX_GRADE+0.40:
				result="ground discontinuity"
		if not result.is_empty():
			blocked_count+=1
			return result
		previous=ground
	return ""

var _debug_mesh: MeshInstance3D
var _debug_timer := 0.0

func _process(dt: float) -> void:
	if not Game.ai_debug:
		if is_instance_valid(_debug_mesh): _debug_mesh.visible=false
		return
	_debug_timer-=dt
	if _debug_timer>0.0: return
	_debug_timer=0.5
	if not is_instance_valid(_debug_mesh):
		_debug_mesh=MeshInstance3D.new()
		_debug_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_debug_mesh)
	var mesh := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo=true
	mesh.surface_begin(Mesh.PRIMITIVE_LINES,mat)
	mesh.surface_set_color(Color.GOLD)
	for i in range(pos.size()-1):
		mesh.surface_add_vertex(pos[i]+Vector3.UP*0.4)
		mesh.surface_add_vertex(pos[i+1]+Vector3.UP*0.4)
	for g in gates:
		var size := Vector2(g.gate_width,g.gate_height)
		mesh.surface_set_color(Color.YELLOW)
		var corners := [Vector3(-size.x/2,0,0),Vector3(size.x/2,0,0),Vector3(size.x/2,size.y,0),Vector3(-size.x/2,size.y,0)]
		for j in 4:
			mesh.surface_add_vertex(g.to_global(corners[j]))
			mesh.surface_add_vertex(g.to_global(corners[(j+1)%4]))
	var player := get_tree().get_first_node_in_group("player") as RacerMech
	if player!=null:
		var center_key := _cell(player.global_position)
		var current_pad := ceili((1.3+Game.pilot_settings.margin)*4.0)
		for x in range(center_key.x-30,center_key.x+31):
			for z in range(center_key.y-50,center_key.y+51):
				var key := Vector3i(x,z,current_pad)
				if not _clear_cache.has(key): continue
				var ground: Dictionary=_ground_cache.get(Vector2i(x,z),{})
				var at := Vector3(x*CELL,center(player.progress_s).y,z*CELL) if ground.is_empty() else (ground.position as Vector3)
				at+=Vector3.UP*0.3
				mesh.surface_set_color(Color.SEA_GREEN if _clear_cache[key]=="" else Color.RED)
				mesh.surface_add_vertex(at-Vector3.RIGHT*0.4)
				mesh.surface_add_vertex(at+Vector3.RIGHT*0.4)
	for reset in resets:
		mesh.surface_set_color(Color.MAGENTA)
		mesh.surface_add_vertex(reset.origin)
		mesh.surface_add_vertex(reset.origin+Vector3.UP*5)
	mesh.surface_end()
	_debug_mesh.mesh=mesh
	_debug_mesh.visible=true


func in_gap(_s: float) -> bool:
	return false

func grid_slots() -> Array[Vector2]:
	var slots: Array[Vector2]=[]
	for i in mini(Game.MAX_RACERS,grid_transforms.size()):
		var xf := grid_transforms[i]
		var s := nearest_s(xf.origin)
		slots.append(Vector2(s-start_s,(xf.origin-center(s)).dot(lateral_dir(s))))
	return slots

func grid_transform(slot: Vector2) -> Transform3D:
	var slots := grid_slots()
	var best := 0
	for i in slots.size():
		if slots[i].distance_squared_to(slot)<slots[best].distance_squared_to(slot): best=i
	return grid_transforms[best]

func crossed_gate_plane(index: int, previous: Vector3,current: Vector3) -> bool:
	if index<0 or index>=gates.size(): return false
	var gate := gates[index]
	return gate.to_local(previous).z>0.0 and gate.to_local(current).z<=0.0

## Same clearance criteria as before, but a cold descriptive query at each
## authored marker retains the exact collider instead of the AI cache's reason.
func spawn_clearance_diagnostics(grid_count: int) -> Array[Dictionary]:
	var diagnostics: Array[Dictionary]=[]
	var seen: Array[Marker3D]=[]
	var markers: Array[Marker3D]=[layout.get_node("Start") as Marker3D]
	var grid := layout.get_node_or_null("Grid")
	if grid!=null:
		for slot in grid.get_children():
			if slot is Marker3D: markers.append(slot)
	markers.resize(mini(grid_count,markers.size()))
	var count := markers.size()
	for i in resets.size(): markers.append(gates[i].get_node("Reset") as Marker3D)
	for i in markers.size():
		var marker := markers[i]
		var p := marker.global_position
		var path := str(layout.get_path_to(marker))
		var reasons := PackedStringArray()
		var hit := surface_sample(p)
		if hit.is_empty():
			reasons.append("No suitable traversable ground (check collision layer 3 and slope).")
		else:
			var above := p.y-float(hit.position.y)
			if absf(above-1.0)>2.0:
				reasons.append("Marker is %.1f m above sampled ground (Y %.1f, %s); expected about 1 m." % [above,hit.position.y,_collider_name(_ground(_cell(p)).collider as Node)])
		var blocked := _clear_cell(_cell(p),1.3,true)
		if not blocked.is_empty(): reasons.append(blocked)
		if i<count:
			for other in seen:
				if p.distance_to(other.global_position)<7.0:
					reasons.append("Too close to "+str(layout.get_path_to(other))+" (minimum 7 m).")
			seen.append(marker)
		if not reasons.is_empty():
			diagnostics.append({"marker":path,"message":"%s at (%.1f, %.1f, %.1f): %s" % [path,p.x,p.y,p.z,"; ".join(reasons)]})
	return diagnostics

func validate_spawn_clearance(grid_count: int) -> PackedStringArray:
	var errors_out := PackedStringArray()
	for diagnostic in spawn_clearance_diagnostics(grid_count): errors_out.append(diagnostic.message)
	return errors_out
