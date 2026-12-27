@tool
extends EditorScenePostImport
## Runs when Godot imports a kit .glb. Gives it in-game materials by name, tidies collision,
## and makes the root a KitPiece. Nothing to do by hand.

const LIT_RANGE := 420.0     ## small dressing stops drawing past this

## Big set pieces you can drive on. One convex block cannot follow a deck, so they collide with
## exactly what you see. Fine for scenery that never moves. After adding a name here, reimport that
## .glb in Godot (select it, Import dock, Reimport): a changed script alone does not trigger it.
const EXACT := ["hulk"]


func _post_import(scene: Node) -> Object:
	scene.set_script(preload("res://scripts/level/kit_piece.gd"))
	scene.name = get_source_file().get_file().get_basename().to_pascal_case()
	var extras := {}
	var solid := AABB()
	var seen := AABB()
	var has_solid := false
	var has_mesh := false
	var todo: Array[Node] = [scene]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		todo.append_array(n.get_children())
		if n.has_meta("extras"):
			extras.merge(n.get_meta("extras"))
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var src := mi.mesh.surface_get_material(0)
			var path := "res://materials/kit_%s.tres" % (src.resource_name if src != null else "steel")
			if ResourceLoader.exists(path):
				mi.material_override = load(path)
			else:
				push_warning("%s: no material called %s" % [get_source_file(), path])
			var box := _to_root(mi, scene) * mi.get_aabb()
			seen = seen.merge(box) if has_mesh else box
			has_mesh = true
		elif n is StaticBody3D:
			(n as StaticBody3D).collision_layer = 1     # Game.LAYER_WORLD
			(n as StaticBody3D).collision_mask = 0
		elif n is CollisionShape3D:
			var shape := (n as CollisionShape3D).shape
			if shape is ConvexPolygonShape3D:
				for p: Vector3 in (shape as ConvexPolygonShape3D).points:
					var q := _to_root(n, scene) * p
					solid = solid.expand(q) if has_solid else AABB(q, Vector3.ZERO)
					has_solid = true
	if get_source_file().get_file().get_basename() in EXACT: _exact_collision(scene)
	scene.set("obstacle", bool(extras.get("obstacle", false)))
	scene.set("footprint", solid if has_solid else seen)
	if bool(extras.get("detail", false)):
		for mi in scene.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).visibility_range_end = LIT_RANGE
			(mi as MeshInstance3D).visibility_range_end_margin = 20.0
	return scene


func _to_root(n: Node, root: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	while n != null and n != root:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


func _exact_collision(scene: Node) -> void:
	for old in scene.find_children("*", "StaticBody3D", true, false):
		old.get_parent().remove_child(old)
		old.free()
	var body := StaticBody3D.new()
	body.name = "Exact"
	body.collision_layer = 1     # Game.LAYER_WORLD
	body.collision_mask = 0
	scene.add_child(body)
	body.owner = scene
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var shape := CollisionShape3D.new()
		shape.shape = mi.mesh.create_trimesh_shape()
		shape.name = mi.name
		body.add_child(shape)
		shape.transform = _to_root(mi, scene)
		shape.owner = scene
