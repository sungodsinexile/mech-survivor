extends "res://tests/probe_base.gd"
## Repeated failures: help only from behind the player.
## godot --headless --fixed-fps 60 --path . -- "--course=custom_Shipyard%20(1st%20level)" --pack --racers=3 --shared-tuning --test=res://tests/rival_rejoin_probe.gd

func _run() -> void:
	await _frames(4)
	var c := race.course
	var m: RacerMech = race.pack.rivals[0]
	var rec: Dictionary = race.pack.records[m]
	race.count_t = 0.05
	await _frames(6)
	race.next_cp = 11
	rec["cp"] = 11
	rec["last_s"] = c.checkpoints[10]
	var gate := float(rec["last_s"])
	# The player is level with the rival: no gate, no rolling start.
	player.place_at(c.respawn_xform(gate+20.0))
	await _frames(1)
	for i in 2: race.pack._respawn(m,"test")
	check("visible rival gets no gate", int(rec["cp"])==11 and is_equal_approx(rec["last_s"],gate))
	check("visible rival restarts at a standstill", m.speed()<1.0)
	# The player is far ahead.
	rec["fails"] = 1
	race.next_cp = 20
	player.place_at(c.respawn_xform(c.checkpoints[19]+20.0))
	await _frames(1)
	race.pack._respawn(m,"test")
	check("rival out of sight behind rejoins at the next gate", int(rec["cp"])==12 and is_equal_approx(rec["last_s"],c.checkpoints[11]))
	check("already rolling", m.speed()>30.0, str(m.speed()))
	check("still behind the player", race.pack._distance(m,rec["laps"],rec["cp"])<race.pack._distance(player,race.laps_done,race.next_cp)-100.0)
	get_tree().quit(1 if fails else 0)
