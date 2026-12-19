extends "res://tests/probe.gd"
## THE CUTTER's big attacks and the mouth, beauty shots.
##   godot --path . --fixed-fps 60 --resolution 1280x720 res://scenes/cutter_main.tscn -- --test=res://tests/attack_shots.gd

var cam: Camera3D


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/atk_%s.png" % name)
	print("shot ", name)


func _look(c: Cutter, seg: int, local_from: Vector3, local_to: Vector3) -> void:
	var xf := c.segs[seg].global_transform
	var p := xf * local_from
	cam.global_transform = Transform3D(Basis.looking_at(xf * local_to - p, Vector3.UP), p)
	cam.current = true


func _still(c: Cutter, n: int) -> void:
	for i in n:
		c.speed = 0.0
		await get_tree().physics_frame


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
	DevMenu.visible = false
	player.set_physics_process(false)
	player.visible = false
	cm._open_wall(0)
	c.break_through()
	c.s_head = 2600.0
	await _still(c, 30)
	# the mouth, shut then open
	_look(c, 0, Vector3(14, 8, -75), Vector3(0, 0, -10))
	await _frames(2)
	await _shot("mouth_shut")
	c.mouth = true
	c.mouth_t = Cutter.MOUTH_TIME
	await _still(c, 60)
	c.mouth_t = Cutter.MOUTH_TIME
	_look(c, 0, Vector3(14, 8, -75), Vector3(0, 0, -10))
	await _frames(2)
	await _shot("mouth_open")
	c.mouth = false
	c.chomp_warned = false
	await _still(c, 60)
	# the burst
	for st in c.stacks:
		(st["part"] as CutterPart).revive()
	c.big_name = "burst"
	c.big_t = 0.0
	await _still(c, 60)
	_look(c, 2, Vector3(150, 50, 60), Vector3(0, 30, 0))
	await _frames(2)
	await _shot("burst_tell")
	await _still(c, 60)
	_look(c, 2, Vector3(150, 50, 60), Vector3(0, 30, 0))
	await _frames(2)
	await _shot("burst")
	await _still(c, 60)
	# the blast
	c.big_name = "blast"
	c.big_t = 0.0
	c.blast_dir = (c.segs[3].global_basis.z * 1.0 + c.segs[3].global_basis.x * 0.4 - Vector3.UP * 0.1).normalized()
	await _still(c, 70)
	_look(c, 3, Vector3(-120, 40, 160), Vector3(30, -10, 90))
	await _frames(1)
	await _shot("blast_tell")
	await _still(c, 40)
	_look(c, 3, Vector3(-120, 40, 160), Vector3(30, -10, 90))
	await _frames(1)
	await _shot("blast")
	await _still(c, 60)
	# the arms, thicker, mid-slam
	var b: Dictionary = c.booms[1]
	b["yaw"] = PI * 0.5 * -float(b["side"])
	b["state"] = "raise"
	b["st_t"] = 0.0
	await _still(c, 100)
	_look(c, 2, Vector3(-150, 60, 120), Vector3(10, 40, -8))
	await _frames(2)
	await _shot("arm")
	print("=== DONE: 0 failures ===")
	get_tree().quit()
