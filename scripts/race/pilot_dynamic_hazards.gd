extends RefCounted
## One race-local forecast of authored moving world collision. Never move a live
## body to inspect the future. Cache conservative bounds for short time bins.
const BIN := 0.125
var entries: Array[Dictionary] = []
var queries := 0
var tests := 0

func _init(movers: Array[Mover]) -> void:
	var seen := {}
	for mover in movers:
		for node in mover.target().find_children("*","CollisionShape3D",true,false):
			var shape := node as CollisionShape3D
			if seen.has(shape.get_instance_id()) or shape.disabled or shape.shape==null: continue
			if not shape.get_parent() is StaticBody3D: continue
			if not (shape.get_parent().collision_layer & Game.LAYER_WORLD): continue
			seen[shape.get_instance_id()]=true
			var parts: Array[Dictionary] = []
			var cursor: Node3D = shape
			while cursor!=null:
				var motion := Mover.on(cursor)
				parts.append({"rest":motion.rest if motion!=null else cursor.transform,"mover":motion})
				if cursor.top_level: break
				cursor=cursor.get_parent_node_3d()
			var box := shape.shape.get_debug_mesh().get_aabb()
			var sweep := box
			var radius := _radius(box)
			var velocity := 0.0
			for part in parts:
				var rest: Transform3D = part.rest
				var motion: Mover = part.mover
				var scale := _basis_bound(rest.basis)
				velocity*=scale
				radius*=scale
				if motion!=null and motion.movement==Mover.Movement.SPIN:
					velocity+=absf(deg_to_rad(motion.turn_speed))*radius
					var r := Vector3.ONE*radius
					sweep=AABB(rest.origin-r,2.0*r)
				else:
					sweep=rest*sweep
					if motion!=null:
						var a := AABB(sweep.position+motion.from_offset,sweep.size)
						var b := AABB(sweep.position+motion.to_offset,sweep.size)
						sweep=a.merge(b)
						velocity+=motion.speed if motion.distance()>0.001 else 0.0
				radius=_radius(sweep)
			entries.append({"parts":parts,"box":box,"sweep":sweep,"velocity":velocity,"cache":{},"name":str(mover.target().name)})

func _radius(box: AABB) -> float:
	return Vector3(maxf(absf(box.position.x),absf(box.end.x)),maxf(absf(box.position.y),absf(box.end.y)),maxf(absf(box.position.z),absf(box.end.z))).length()

func _basis_bound(b: Basis) -> float:
	# Exact for orthogonal scaled bases, conservative for shear.
	if absf(b.x.dot(b.y))+absf(b.x.dot(b.z))+absf(b.y.dot(b.z))<0.00001:
		return maxf(b.x.length(),maxf(b.y.length(),b.z.length()))
	return sqrt(b.x.length_squared()+b.y.length_squared()+b.z.length_squared())

func _at(entry: Dictionary, t: float) -> AABB:
	var transform := Transform3D.IDENTITY
	for part in entry.parts:
		var motion: Mover = part.mover
		var rest: Transform3D = part.rest
		transform=(motion.pose_at(t,rest) if motion!=null else rest)*transform
	return transform*entry.box

func _bound(entry: Dictionary, bin: int) -> AABB:
	var cache: Dictionary = entry.cache
	if not cache.has(bin):
		if cache.size()>=96: cache.clear()
		cache[bin]=_at(entry,(bin+0.5)*BIN).grow(float(entry.velocity)*BIN*0.5+0.02)
	return cache[bin]

func _expanded(box: AABB,pad: float) -> AABB:
	# Ground trajectory is the feet, not the centre of the capsule.
	return AABB(box.position-Vector3(pad,4.4,pad),box.size+Vector3(2.0*pad,4.65,2.0*pad))

func nearby(p: Vector3, reach: float) -> bool:
	for entry in entries:
		if entry.sweep.grow(reach).has_point(p): return true
	return false

func hit(a: Vector3,b: Vector3,pad: float,t0: float,t1: float) -> String:
	if entries.is_empty(): return ""
	queries+=1
	for entry in entries:
		if _expanded(entry.sweep,pad).intersects_segment(a,b)==null and not _expanded(entry.sweep,pad).has_point(a): continue
		var first := floori(t0/BIN)
		var last := floori(t1/BIN)
		for bin in range(first,last+1):
			var duration := maxf(t1-t0,0.000001)
			var p := a.lerp(b,clampf((bin*BIN-t0)/duration,0.0,1.0))
			var q := a.lerp(b,clampf(((bin+1)*BIN-t0)/duration,0.0,1.0))
			var box := _expanded(_bound(entry,bin),pad)
			tests+=1
			if box.has_point(p) or box.has_point(q) or box.intersects_segment(p,q)!=null:
				return "moving obstacle: "+str(entry.name)
	return ""
