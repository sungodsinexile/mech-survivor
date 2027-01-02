extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 -- --course=speedway --pack --racers=2 --test=res://tests/rival_rig_probe.gd
## Isolate presentation scheduling from the camera/route controller.
func _run() -> void:
	await _frames(5)
	if race.pack == null:
		check("pack available",false,race._course_error)
		get_tree().quit(1)
		return
	race.set_physics_process(false)
	var m: RacerMech = race.pack.rivals[0]
	var rig := m.model
	rig.set_physics_process(false)
	m.set_physics_process(true)
	var dt := 1.0/60.0
	rig.reduced_presentation = true
	var initial := rig.targets
	rig._foot_at["L"] = [Vector3.ZERO, Vector3.ZERO]
	rig._physics_process(dt)
	check("idle rig skipped including stance and ground effects",rig.presentation_asleep and rig.ik_solves==0 and rig.targets==initial and rig._foot_at.is_empty())
	var strikes := []
	rig.moves.struck.connect(func(move, _side, _pos): strikes.append([move, rig.moves.t]))
	check("start shove from sleep",rig.do_move("shove",null,"L"))
	rig._physics_process(dt)
	check("strike wakes full rig",not rig.presentation_asleep and not rig.ik_pose_skipped and rig.targets!=initial)
	m.set_physics_process(false)
	var paused := rig.moves.t
	for i in 15: rig._physics_process(dt)
	check("paused attacks hold",strikes.is_empty() and rig.moves.t==paused)
	m.set_physics_process(true)
	for i in 60: rig._physics_process(dt)
	check("one strike at authored time",strikes.size()==1 and strikes[0][0]=="shove" and absf(strikes[0][1]-0.15)<=dt/rig.moves.time_scale+0.001)
	check("sleeps again after strike",rig.presentation_asleep)
	rig.reduced_presentation = false
	m.grounded = false
	m.velocity = Vector3(25,0,-50)
	Game.rig_pose_cache = true
	rig._physics_process(dt)
	check("wakes at current velocity and stance",not rig.presentation_asleep and rig.cur=="air" and rig._prev_v==m.velocity and not rig.ik_pose_skipped)
	player.model.reduced_presentation = true
	player.model._physics_process(dt)
	check("player never sleeps",not player.model.presentation_asleep)
	print("RIVAL RIG: %d failures" % fails)
	get_tree().quit(fails)
