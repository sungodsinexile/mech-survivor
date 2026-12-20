extends "res://tests/probe.gd"
## Look test: the classic and hard-surface models from the same cameras, in the duel
## crater with the HAZE INK look.
##   godot --path . --resolution 1280x720 res://scenes/duel_main.tscn -- --test=res://tests/look_shots.gd

var cam: Camera3D


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/look_%s.png" % name)
	print("shot ", name)


func _view(target: Vector3, from_dir: Vector3, dist: float) -> void:
	cam.global_position = target + from_dir.normalized() * dist
	cam.look_at(target, Vector3.UP)


func _run() -> void:
	await _frames(20)
	var dm := main.get_node_or_null("DuelMission")
	await _secs(0.5)
	if dm != null and dm.get("ace") != null:
		var ace: Node3D = dm.ace
		ace.set_physics_process(false)
		ace.global_position = Vector3(0, -500, 0)
	player.set_physics_process(false)
	player.rig.process_mode = Node.PROCESS_MODE_DISABLED
	for ch in main.get_children():
		if ch is CanvasLayer:
			ch.visible = false
	var at := Vector3(0, 70, 120)
	player.global_position = at
	player.global_basis = Basis.looking_at(Vector3(0, 0, 1), Vector3.UP)   # faces +Z
	cam = Camera3D.new()
	cam.fov = 38.0
	cam.far = 5000.0
	main.add_child(cam)
	cam.current = true
	var f := Vector3(0, 0, 1)
	var r := Vector3(-1, 0, 0)
	for look in [0, 1]:
		player.set_look(look)
		var tag := "hs" if look == 1 else "classic"
		var c := at + Vector3.UP * 0.4
		player.velocity = Vector3.ZERO
		player.boosting = false
		await _secs(1.2)
		_view(c, f + r * 0.8 + Vector3.UP * 0.3, 10.0)
		await _frames(3)
		await _shot(tag + "_1_front34")
		_view(c, -f + r * 0.6 + Vector3.UP * 0.35, 10.0)
		await _frames(3)
		await _shot(tag + "_2_back34")
		_view(at + Vector3.UP * 1.3, f + r * 0.5 + Vector3.UP * 0.1, 4.2)
		await _frames(3)
		await _shot(tag + "_3_close")
		# Full speed, from the chase camera's angle.
		player.velocity = f * 95.0
		player.boosting = true
		await _secs(1.2)
		_view(at, -f * 1.0 + Vector3.UP * 0.32 + r * 0.15, 11.0)
		await _frames(3)
		await _shot(tag + "_4_speed_chase")
		# A strike pose.
		player.velocity = Vector3.ZERO
		player.boosting = false
		await _secs(0.8)
		player.model.play("slash")
		await _secs(0.3 * 0.4)
		_view(c, f + r * 0.9 + Vector3.UP * 0.25, 10.0)
		await _frames(2)
		await _shot(tag + "_5_slash")
		await _secs(0.5)
	get_tree().quit()
