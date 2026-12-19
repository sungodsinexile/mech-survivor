extends "res://tests/probe.gd"
## The Cutter's trench, beauty shots:
##   godot --path . --fixed-fps 60 --resolution 1280x720 res://scenes/cutter_main.tscn -- --test=res://tests/trench_shots.gd

var cam: Camera3D


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/trench_%s.png" % name)
	print("shot ", name)


func _at(fs: float, fu: float, fv: float, ts: float, tu: float, tv: float) -> void:
	var p := CanyonPath.world(fs, fu, fv)
	var q := CanyonPath.world(ts, tu, tv)
	cam.global_transform = Transform3D(Basis.looking_at(q - p, Vector3.UP), p)
	cam.current = true


func _run() -> void:
	await _frames(10)
	var cm := main.get_node("CutterMission")
	var c: Cutter = cm.cutter
	c.drone_t = 999.0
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
	await _secs(1.5)
	var w0: float = CanyonPath.DRILL_WALLS[0]
	_at(150.0, 12.0, 30.0, 420.0, 0.0, 30.0)
	await _frames(3)
	await _shot("tunnel")
	_at(560.0, -40.0, 70.0, w0, 10.0, 40.0)
	await _frames(3)
	await _shot("basin")
	_at(w0 - 120.0, 70.0, 40.0, w0, -10.0, 30.0)
	await _frames(3)
	await _shot("drilling")
	cm._open_wall(0)
	c.break_through()
	c.s_head = w0 + 600.0
	await _frames(5)
	_at(w0 - 60.0, 0.0, 40.0, w0 + 200.0, 0.0, 30.0)
	await _frames(3)
	await _shot("bore")
	_at(w0 + 900.0, -30.0, 120.0, w0 + 1500.0, 10.0, 40.0)
	await _frames(3)
	await _shot("chase")
	var L := CanyonPath.LENGTH
	_at(L - 260.0, 20.0, 60.0, L + 55.0, 0.0, 60.0)
	await _frames(3)
	await _shot("storehouse")
	print("=== DONE: 0 failures ===")
	get_tree().quit()
