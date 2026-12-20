extends "res://tests/probe.gd"
## The new mobs, lined up with you for scale, then close-ups.
##   godot --path . --resolution 1280x720 res://scenes/duel_main.tscn -- --test=res://tests/mob_shots.gd

var cam: Camera3D

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/mob_%s.png" % name)
	print("shot ", name)


func _view(target: Vector3, from_dir: Vector3, dist: float) -> void:
	cam.global_position = target + from_dir.normalized() * dist
	cam.look_at(target, Vector3.UP)


func _add(e: Enemy, pos: Vector3) -> Enemy:
	e.frozen = true
	main.add_child(e)
	e.global_position = pos
	var br := e.get("body_root") as Node3D
	br.global_basis = Basis.looking_at(Vector3(0, 0, 1), Vector3.UP) * Basis.from_scale(br.scale)
	return e


func _run() -> void:
	await _frames(10)
	var dm := main.get_node("DuelMission")
	dm.done = true
	if is_instance_valid(dm.ace):
		dm.ace.queue_free()
	for ch in main.get_children():
		if ch is CanvasLayer:
			ch.visible = false
	player.set_physics_process(false)
	player.rig.process_mode = Node.PROCESS_MODE_DISABLED
	var o := Vector3(170, 110, 40)
	player.global_position = o + Vector3(-34, 0, 0)
	player.global_basis = Basis.looking_at(Vector3(0, 0, 1), Vector3.UP)
	player.velocity = Vector3.ZERO
	var si := Silo.new()
	si.facing = Vector3(0, 0, 1)
	var list := [[Gyre.new(), Vector3(-22, 0, 0)], [Grappler.new(), Vector3(-11, 0, 0)], [Lancer.new(), Vector3(2, 0, 0)],
		[Spotter.new(), Vector3(14, 2, 0)], [Bombard.new(), Vector3(28, 2, 0)], [si, Vector3(48, 0, -4)]]
	var es := []
	for it in list:
		es.append(_add(it[0], o + it[1]))
	await _frames(3)
	(es[4] as Bombard)._racks[0].rotation.z = -0.9
	(es[4] as Bombard)._racks[1].rotation.z = 0.9
	(es[1] as Grappler).frame.pose("reach", 50.0)
	(es[2] as Lancer).frame.pose("couch", 50.0)
	cam = Camera3D.new()
	cam.fov = 40.0
	cam.far = 5000.0
	main.add_child(cam)
	cam.current = true
	await _secs(1.0)
	_view(o + Vector3(8, 0, 0), Vector3(0.0, 0.12, 1.0), 95.0)
	await _frames(3)
	await _shot("0_lineup")
	var names := ["1_gyre", "2_grappler", "3_lancer", "4_spotter", "5_bombard", "6_silo"]
	var dists := [11.0, 17.0, 22.0, 10.0, 30.0, 26.0]
	for i in es.size():
		var e: Node3D = es[i]
		_view(e.global_position + Vector3.UP * (0.5 if i != 0 else 0.0), Vector3(0.55, 0.3 if i != 0 else 0.55, 1.0), dists[i])
		await _frames(3)
		await _shot(names[i])
	print("=== DONE: 0 failures ===")
	get_tree().quit()
