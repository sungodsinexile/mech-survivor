extends "res://tests/probe_base.gd"
## Run with --pack --course=technical; optional --racers=N --grid-only.
## Without --grid-only, exercise the actual menu signal and scene restart.

func _run() -> void:
	await _frames(4)
	var p := race.pack
	if p == null:
		check("pack available", false, race._course_error)
		get_tree().quit(1)
		return
	var count := mini(Game.racer_count, race.pack_grid.size())
	check("requested safe field spawned", p.rivals.size()+1 == count)
	var peers: Array[RacerMech] = [player]
	peers.append_array(p.rivals)
	check("one player and complete records", get_tree().get_nodes_in_group("player").size()==1 and p.records.size()==count-1)
	var names := {}
	for i in p.rivals.size():
		var m := p.rivals[i]
		names[m.name] = true
		check("rival %d roster, peers and frame" % (i+1), m.bot.peers==peers and m.tuning.frame_id==RacePack.FRAME_ROTATION[i%2] and m.rig==null)
	check("unique rival identities", names.size()==p.rivals.size())
	var safe := true
	for i in peers.size():
		for j in range(i+1, peers.size()):
			safe = safe and peers[i].global_position.distance_to(peers[j].global_position)>6.0
	check("grid has no overlapping machines",safe)
	check("rank in actual field",p.position()>=1 and p.position()<=count)
	DevMenu.open()
	var option: OptionButton = DevMenu._selectors["racer_count"]
	check("count selector enabled and synced",not option.disabled and option.selected+Game.MIN_RACERS==count)
	check("out-of-capacity counts disabled",option.is_item_disabled(option.item_count-1)==(race.pack_grid.size()<Game.MAX_RACERS))
	DevMenu.close()
	if fails:
		get_tree().quit(1)
		return
	if not "--grid-only" in OS.get_cmdline_user_args():
		if Game.racer_count==5:
			DevMenu.open()
			option.item_selected.emit(12-Game.MIN_RACERS)
			check("grid change staged without reload", Game.racer_count == 5 and DevMenu.visible)
			DevMenu._launch.pressed.emit()
			return
		elif Game.racer_count==12:
			DevMenu.open()
			option.item_selected.emit(2-Game.MIN_RACERS)
			check("grid change staged without reload", Game.racer_count == 12 and DevMenu.visible)
			DevMenu._launch.pressed.emit()
			return
	check("selected count retained across scene reloads",Game.racer_count==2 or "--grid-only" in OS.get_cmdline_user_args())
	# Validate independent bot action, not just initial construction.
	var driver := preload("res://scripts/race/predictive_driver.gd").new(race.course)
	driver.configure()
	driver.peers.assign(peers)
	player.bot=driver
	race.count_t=0.05
	await _secs(5.0)
	check("all rivals unlock and plan",p.rivals.all(func(m): return not m.locked and (m.bot.plans>0 or race.course.gap1>race.course.gap0)))
	var moving := p.rivals.filter(func(m): return m.speed()>1.0).size()
	print("[roster] moving rivals at 5 s: %d/%d" % [moving,p.rivals.size()])
	check("most rivals advance off the grid",moving>=ceili(p.rivals.size()*0.8))
	print("=== ROSTER DONE: %d racers, %d failures ===" % [count,fails])
	get_tree().quit(1 if fails else 0)
