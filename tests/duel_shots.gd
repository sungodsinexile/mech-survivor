extends "res://tests/probe.gd"
## THE DUEL arena: from the spawn, and from above.
func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/duel_%s.png" % name)
	print("shot ", name)

func _run() -> void:
	await _frames(20)
	var dm := main.get_node("DuelMission")
	await _secs(3.5)
	await _shot("spawn")
	var cam := Camera3D.new()
	cam.far = 6000.0
	cam.fov = 70.0
	main.add_child(cam)
	for ch in main.get_children():
		if ch is CanvasLayer:
			ch.visible = false
	cam.global_transform = Transform3D(Basis.looking_at(Vector3(0, -260, -700), Vector3.UP), Vector3(0, 520, 640))
	cam.current = true
	await _frames(3)
	await _shot("above")
	var ace: Node3D = dm.ace
	if is_instance_valid(ace):
		var at := ace.global_position
		cam.global_transform = Transform3D(Basis.looking_at(at - (player.global_position + Vector3(14, 6, 18)), Vector3.UP), player.global_position + Vector3(14, 6, 18))
		cam.global_transform = Transform3D(Basis.looking_at((at + player.global_position) * 0.5 - (at + Vector3(30, 10, 40)), Vector3.UP), at + Vector3(30, 10, 40))
	await _frames(3)
	await _shot("scale")
	print("=== DONE: 0 failures ===")
	get_tree().quit()
