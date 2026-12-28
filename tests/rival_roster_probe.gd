extends "res://tests/probe_base.gd"
## --course=speedway --pack --racers=6 --frame=medium --rival-frames=medium,light,auto,heavy,medium
func _run() -> void:
	await _frames(5)
	check("six entrant field",race.pack!=null and race.pack.rivals.size()==5)
	if race.pack==null:
		get_tree().quit(1)
		return
	var actual := race.pack.rivals.map(func(m):return m.tuning.frame_id)
	var expected := ["medium","light","light","heavy","medium"]
	check("explicit frames and auto slots resolve",actual==expected,str(actual))
	check("player frame override",player.tuning.frame_id=="medium")
	var saved := Game.rival_frames.duplicate()
	check("invalid preset rejected atomically",not Game.set_rival_frame_preset("medium,wrong") and Game.rival_frames==saved)
	DevMenu.open()
	DevMenu._set_pending_roster(2)
	check("match-player preset remains pending",Game.rival_frames==saved and DevMenu._selectors["rival_frame_0"].selected==2)
	DevMenu.close()
	DevMenu.open()
	check("resume discards pending roster",DevMenu._selectors["rival_frame_1"].selected==1)
	DevMenu.close()
	check("auto fallback after list",Game.rival_frame_choice(10)=="auto")
	get_tree().quit(1 if fails else 0)
