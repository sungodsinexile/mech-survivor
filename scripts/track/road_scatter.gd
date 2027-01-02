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
		if item.has("frames") and recipe.profile == 3:
			_boards(item.frames, item.side)
			continue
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


## Two batched meshes per run. The sign's local +Z faces approaching traffic.
func _boards(frames: Array, side: float) -> void:
	var backs := KitMesh.new()
	var marks := KitMesh.new()
	var h := float(recipe.height)
	var w := float(recipe.thickness)
	var direction := -1.0 if recipe.arrow == 0 else 1.0
	var spacing := maxf(h*1.6,recipe.interval)
	var next := 0.0
	for i in range(1,frames.size()):
		var a: Transform3D = frames[i-1]
		var b: Transform3D = frames[i]
		var length := a.origin.distance_to(b.origin)
		while next < length:
			var frame := a.interpolate_with(b,next/length)
			var axes := frame.basis * Basis(Vector3.UP, PI if side < 0 else 0.0)
			var center := frame.origin + frame.basis.x*h*0.8 + axes.y*h
			backs.box(center,Vector3(h*1.5,h,w),axes)
			backs.box(center-axes.y*h*0.75,Vector3(h*0.08,h*0.5,w),axes)
			for y: float in [-1.0,1.0]:
				var pos := center + axes * Vector3(0,y*h*0.18,w*0.5)
				marks.box(pos,Vector3(h*0.71,h*0.19,0.06),axes * Basis(Vector3.BACK,-y*direction*0.65))
			next += spacing
		next -= length
	for batch in [backs,marks]:
		var piece := MeshInstance3D.new()
		piece.mesh = batch.commit()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color("14102c") if batch == backs else Color("ffe740")
		piece.material_override = mat
		add_child(piece)
