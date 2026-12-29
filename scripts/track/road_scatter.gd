@tool
extends Node3D
const Profile = preload("res://scripts/track/road_profile.gd")
## A saved layer stores the selected meshes and road poses. Folder changes never
## reshuffle a race. Re-evaluate mesh bounds on load so pivot fixes are harmless.
@export_storage var recipe: Dictionary
@export_storage var placements: Array[Dictionary]
@export_storage var finish: Material


func _ready() -> void:
	build_scatter()


# Also called before entering the tree by TrackGeometry for rival navigation.
func build_scatter() -> void:
	if get_child_count() > 0: return
	for item in placements:
		if item.has("frames"):
			var run := MeshInstance3D.new()
			run.mesh = Profile.build(item.frames,recipe)
			run.material_override = finish
			add_child(run)
			continue
		var mesh := item.mesh as Mesh
		if mesh == null: continue
		var bounds := mesh.get_aabb()
		var base := bounds.get_center()
		base.y = bounds.position.y
		var visual := MeshInstance3D.new()
		visual.mesh = mesh
		visual.material_override = finish
		visual.transform = item.pose.translated_local(-base)
		if not recipe.solid:
			add_child(visual)
			continue
		var piece := KitPiece.new()
		piece.name = "%s_%03d" % [name, get_child_count()+1]
		piece.obstacle = true
		piece.transform = Transform3D(item.pose.basis.orthonormalized(), item.pose.origin)
		var local := piece.transform.affine_inverse() * visual.transform
		visual.transform = local
		piece.footprint = local * bounds
		piece.add_child(visual)
		var body := StaticBody3D.new()
		body.collision_layer = Game.LAYER_WORLD
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = piece.footprint.size
		shape.shape = box
		shape.position = piece.footprint.get_center()
		body.add_child(shape)
		piece.add_child(body)
		add_child(piece)
