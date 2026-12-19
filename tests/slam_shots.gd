extends "res://tests/probe.gd"
## THE CUTTER, step 2 beauty shots: snaking through the trench, the arm reared
## for the slam (tell), the slam down across its back, shut vs open valves.
##   godot --path . --fixed-fps 60 --resolution 1280x720 res://scenes/cutter_main.tscn -- --test=res://tests/slam_shots.gd

var cam: Camera3D


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/slam_%s.png" % name)
	print("shot ", name)


func _look(c: Cutter, seg: int, local_from: Vector3, local_to: Vector3) -> void:
	var xf := c.segs[seg].global_transform
	var p := xf * local_from
	cam.global_transform = Transform3D(Basis.looking_at(xf * local_to - p, Vector3.UP), p)
	cam.current = true


func _run() -> void:
	await _frames(10)
	var cm := main.get_node("CutterMission")
	var c: Cutter = cm.cutter
	c.drone_t = 999.0
	c.big_cd = 999.0
	for d in get_tree().get_nodes_in_group("enemy"):
		if not d.has_meta("carrier"):
			d.queue_free()
	cam = Camera3D.new()
	cam.fov = 64.0
	cam.far = 6000.0
	main.add_child(cam)
	for ch in main.get_children():
		if ch is CanvasLayer:
			ch.visible = false
	player.set_physics_process(false)
	player.visible = false
	# out on the chase, snaking
	cm._open_wall(0)
	c.break_through()
	c.s_head = 2200.0
	await _secs(1.0)
	c.speed = 0.0
	c.s_head = 2200.0
	await _frames(3)
	_look(c, 2, Vector3(-150, 70, -40), Vector3(0, 0, 0))
	await _frames(3)
	await _shot("snake")
	# the deck: lit valves (open)
	for st in c.stacks:
		st["offset"] = -c.t
	await _frames(3)
	_look(c, 1, Vector3(40, 30, 40), Vector3(0, 14, -10))
	await _frames(3)
	await _shot("open")
	# the arm reared, the whole body red
	var b: Dictionary = c.booms[0]
	b["yaw"] = PI * 0.5 * -float(b["side"])
	b["state"] = "raise"
	b["st_t"] = 0.0
	for i in 70:
		await get_tree().physics_frame
		c.speed = 0.0
	_look(c, 2, Vector3(150, 40, 110), Vector3(-20, 40, -10))
	await _frames(2)
	await _shot("raised")
	_look(c, 2, Vector3(10, 75, 230), Vector3(0, 35, -8))
	await _frames(2)
	await _shot("raised_axis")
	while String(b["state"]) != "slam":
		await get_tree().physics_frame
		c.speed = 0.0
	for i in 8:
		await get_tree().physics_frame
	_look(c, 2, Vector3(10, 75, 230), Vector3(0, 35, -8))
	await _frames(1)
	await _shot("mid_axis")
	for i in 60:
		await get_tree().physics_frame
		c.speed = 0.0
	_look(c, 2, Vector3(120, 50, 100), Vector3(0, 10, 0))
	await _frames(2)
	await _shot("down")
	_look(c, 2, Vector3(10, 75, 230), Vector3(0, 35, -8))
	await _frames(2)
	await _shot("down_axis")
	# drilling: everything shut and dark
	c.drilling = true
	await _frames(3)
	_look(c, 1, Vector3(40, 30, 40), Vector3(0, 14, -10))
	await _frames(3)
	await _shot("shut")
	print("=== DONE: 0 failures ===")
	get_tree().quit()
