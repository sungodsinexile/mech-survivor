extends "res://tests/probe.gd"
## The fox x wasp ace model, in the duel arena: turntable, the sting tell, firing,
## flight pose, and its size next to you.
##   godot --path . --resolution 1280x720 res://scenes/duel_main.tscn -- --test=res://tests/fox_shots.gd

var cam: Camera3D
var ace: Node3D

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/fox_%s.png" % name)
	print("shot ", name)


func _view(target: Vector3, from_dir: Vector3, dist: float) -> void:
	cam.global_position = target + from_dir.normalized() * dist
	cam.look_at(target, Vector3.UP)


func _run() -> void:
	await _frames(20)
	var dm := main.get_node("DuelMission")
	await _secs(0.5)
	ace = dm.ace
	ace.set_physics_process(false)
	player.set_physics_process(false)
	player.rig.process_mode = Node.PROCESS_MODE_DISABLED
	for ch in main.get_children():
		if ch is CanvasLayer:
			ch.visible = false
	var at := Vector3(0, 120, 200)
	ace.global_position = at
	(ace.get("body_root") as Node3D).global_basis = Basis.looking_at(Vector3(0, 0, 1), Vector3.UP)   # faces +Z
	ace.velocity = Vector3.ZERO
	player.global_position = at + Vector3(9, 0, 4)
	player.velocity = Vector3.ZERO
	cam = Camera3D.new()
	cam.fov = 38.0
	cam.far = 5000.0
	main.add_child(cam)
	cam.current = true
	var mdl: FoxAceModel = ace.get("model")
	var c := at + Vector3.UP * 1.2
	player.visible = false
	await _secs(1.2)
	_view(c, Vector3(0.75, 0.25, 1.0), 16.0)
	await _frames(3)
	await _shot("1_front34")
	_view(c, Vector3(1, 0.1, 0), 17.0)
	await _frames(3)
	await _shot("2_side")
	_view(c, Vector3(-0.8, 0.35, -1.0), 16.0)
	await _frames(3)
	await _shot("3_back34")
	_view(at + Vector3.UP * 2.2, Vector3(0.15, 0.05, 1.0), 5.5)
	await _frames(3)
	await _shot("4_head")
	# The sting tell: the ace is winding up a lunge.
	ace.set("state", ace.S.WINDUP)
	ace.set("threat", 1.0)
	await _secs(0.8)
	_view(c + Vector3.UP, Vector3(1, 0.15, -0.15), 19.0)
	await _frames(2)
	await _shot("5_tell")
	ace.set("state", ace.S.ORBIT)
	ace.set("threat", 0.0)
	await _secs(0.6)
	for i in 12:
		mdl.gun_recoil()
		await _frames(1)
	_view(c, Vector3(-0.6, 0.15, 1.0), 18.0)
	await _frames(1)
	mdl.gun_recoil()
	await _shot("6_rifle")
	ace.velocity = Vector3(0, 0, 1) * 100.0
	await _secs(1.2)
	_view(c, Vector3(1, 0.3, 0.2), 20.0)
	await _frames(2)
	await _shot("7_speed")
	ace.velocity = Vector3.ZERO
	player.visible = true
	player.global_basis = Basis.looking_at(Vector3(-1, 0, 0), Vector3.UP)
	await _secs(1.2)
	_view((at + player.global_position) * 0.5 + Vector3.UP, Vector3(0.1, 0.15, 1.0), 26.0)
	await _frames(3)
	await _shot("8_scale")
	print("=== DONE: 0 failures ===")
	get_tree().quit()
