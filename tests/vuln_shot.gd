extends "res://tests/probe.gd"
## The "it's open now" tell, from the player's own camera, HUD on.
func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/vuln_%s.png" % name)
	print("shot ", name)

func _run() -> void:
	await _frames(10)
	var cm := main.get_node("CutterMission")
	var c: Cutter = cm.cutter
	c.drone_t = 999.0
	c.big_cd = 999.0
	for d in get_tree().get_nodes_in_group("enemy"):
		if not d.has_meta("carrier"):
			d.queue_free()
	if is_instance_valid(cm.briefing):
		cm.briefing.queue_free()
	cm._open_wall(0)
	c.break_through()
	c.s_head = 2600.0
	await _secs(1.0)
	c.mouth = true
	c.mouth_t = Cutter.MOUTH_TIME
	for i in 50:
		c.speed = 0.0
		c.mouth_t = Cutter.MOUTH_TIME - 1.5
		await get_tree().physics_frame
	# in front, eye on screen
	var front: Vector3 = c.segs[0].global_transform * Vector3(10, 6, -90)
	player.place_at(Transform3D(Basis.looking_at(c.eye.global_position - front, Vector3.UP), front))
	player.velocity = Vector3.ZERO
	await _frames(20)
	await _shot("front")
	# behind it, the eye off screen: the arrow
	var back: Vector3 = c.segs[4].global_transform * Vector3(0, 40, 140)
	player.place_at(Transform3D(Basis.looking_at(c.segs[2].global_position - back + Vector3(0, -20, 0), Vector3.UP), back))
	for i in 20:
		c.speed = 0.0
		c.mouth_t = Cutter.MOUTH_TIME - 1.5
		await get_tree().physics_frame
	await _shot("behind")
	print("=== DONE: 0 failures ===")
	get_tree().quit()
