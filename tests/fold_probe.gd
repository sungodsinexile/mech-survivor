extends "res://tests/probe_base.gd"
## Track Lab never loses the road over one tight corner, and kit set pieces collide as they look.
##   godot --headless --fixed-fps 60 --path . -- --course=speedway --test=res://tests/fold_probe.gd

const NUDGE := 10.0


func _run() -> void:
	await _frames(4)
	for path in TrackCatalog.paths():
		var layout = load(path).instantiate()
		if not ("geometry_version" in layout) or int(layout.geometry_version) != 2:
			layout.free()
			continue
		var base := TrackGeometry.new()
		base.compile(layout)
		if not base.errors.is_empty():
			layout.free()
			continue
		check(path.get_file() + " is not narrowed as saved", _narrowed(base) == 0)
		var folded := 0
		var undrawable := 0
		var tried := 0
		var points: Array = layout.get_children().filter(func(c): return c is TrackPoint)
		for i in range(0, points.size(), maxi(1, points.size() / 8)):
			var point: TrackPoint = points[i]
			var home := point.position
			for k in 2:
				point.position = home + Vector3.FORWARD.rotated(Vector3.UP, 0.4 + k * PI) * NUDGE
				var g := TrackGeometry.new()
				g.compile(layout)
				tried += 1
				if g.errors.any(func(e: String): return e.begins_with("Road folds")): folded += 1
				if g.n == 0 or g.right.size() != g.n: undrawable += 1
			point.position = home
		check(path.get_file() + " survives a nudge", folded == 0 and undrawable == 0, "%d nudges, %d folded, %d undrawable" % [tried, folded, undrawable])
		layout.free()
	await _ship()
	get_tree().quit(1 if fails else 0)


func _narrowed(g: TrackGeometry) -> int:
	return g.warnings.filter(func(w: String): return w.begins_with("Road narrowed")).size()


## Collision height against the visible height over the ship's deck.
func _ship() -> void:
	var ship: Node3D = load("res://kits/scrapyard_details/hulk.glb").instantiate()
	race.add_child(ship)
	ship.global_position = Vector3(6000, 500, 6000)
	var looks := StaticBody3D.new()
	looks.collision_layer = 1 << 20
	race.add_child(looks)
	for mi: MeshInstance3D in ship.find_children("*", "MeshInstance3D", true, false):
		var shape := CollisionShape3D.new()
		shape.shape = mi.mesh.create_trimesh_shape()
		looks.add_child(shape)
		shape.global_transform = mi.global_transform
	await _frames(3)
	var space := ship.get_world_3d().direct_space_state
	var worst := 0.0
	var hits := 0
	for x in range(-15, 16, 5):
		for z in range(-110, 118, 6):
			var from := ship.global_position + Vector3(x, 150, z)
			var seen := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 170, 1 << 20))
			var solid := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 170, Game.LAYER_WORLD))
			if seen.is_empty() or solid.is_empty(): continue
			hits += 1
			worst = maxf(worst, absf(seen.position.y - solid.position.y))
	check("ship is solid where it looks solid", hits > 100 and worst < 0.05, "%d points, worst gap %.2f m" % [hits, worst])
	check("ship keeps its footprint for rivals", (ship as KitPiece).footprint.size.x > 30.0 and (ship as KitPiece).footprint.size.z > 200.0)
	ship.queue_free()
	looks.queue_free()
