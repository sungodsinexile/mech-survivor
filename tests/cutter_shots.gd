extends "res://tests/probe.gd"
## THE CUTTER beauty shots:
##   godot --path . --fixed-fps 60 --resolution 1280x720 res://scenes/cutter_main.tscn -- --test=res://tests/cutter_shots.gd

var cam: Camera3D


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/cutter_%s.png" % name)
	print("shot ", name)


func _look(c: Cutter, seg: int, local_from: Vector3, local_to: Vector3) -> void:
	var xf := c.segs[seg].global_transform
	var p := xf * local_from
	cam.global_transform = Transform3D(Basis.looking_at(xf * local_to - p, Vector3.UP), p)
	cam.current = true


func _run() -> void:
	await _frames(10)
	var c: Cutter = main.get_node("CutterMission").cutter
	for d in get_tree().get_nodes_in_group("enemy"):
		if not d.has_meta("carrier"):
			d.queue_free()
	c.drone_t = 999.0
	cam = Camera3D.new()
	cam.fov = 62.0
	cam.far = 5000.0
	main.add_child(cam)
	for ch in main.get_children():
		if ch is CanvasLayer:
			ch.visible = false
	player.set_physics_process(false)
	player.visible = false
	await _secs(1.5)
	# 1) the chase: from behind and above, as you'd first see it
	_look(c, 4, Vector3(14, 30, 90), Vector3(0, 0, -120))
	await _frames(3)
	await _shot("chase")
	# 2) the refinery deck with a stack venting, the tells red
	c.t = -float(c.stacks[0]["offset"]) + float(c.stacks[0]["period"]) - 1.0
	await _frames(2)
	_look(c, 1, Vector3(34, 26, 30), Vector3(0, 14, -6))
	await _frames(3)
	await _shot("deck")
	# 3) the arms out in a basin
	c.s_head = CanyonPath.NODES[1][0] + 2.0 * Cutter.SEG_GAP + 140.0
	for b in c.booms:
		b["out"] = 1.0
	c.speed = 0.0
	await _frames(4)
	_look(c, 2, Vector3(-60, 45, -90), Vector3(0, 0, 10))
	await _frames(3)
	await _shot("arms")
	# 4) the tentacles and the fins
	_look(c, 4, Vector3(-26, 6, 70), Vector3(0, 0, 10))
	await _frames(3)
	await _shot("tail")
	# 5) the last stand: the face, eye open
	c.s_head = Cutter.FINAL_S
	c.phase = "D"
	c.eye_cycle = 6.0
	await _frames(30)
	_look(c, 0, Vector3(16, 6, -70), Vector3(0, 0, -10))
	await _frames(3)
	await _shot("face")
	# 6) the gameplay camera chasing it
	c.s_head = 900.0
	c.eye_cycle = 0.0
	c.phase = "B"
	for b in c.booms:
		b["out"] = 0.0
	await _frames(3)
	player.visible = true
	player.set_physics_process(true)
	var tail := c.segs[4].global_transform
	player.place_at(Transform3D(tail.basis, tail * Vector3(6, 22, 60)))
	player.velocity = c.carrier_velocity
	player.rig.cam.current = true
	cam.current = false
	Input.action_press("move_forward", 1.0)
	await _secs(0.8)
	Input.action_release("move_forward")
	await _shot("play")
	print("=== DONE: 0 failures ===")
	get_tree().quit()
