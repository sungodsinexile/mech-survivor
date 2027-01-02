extends "res://tests/probe_base.gd"
## Run on Shipyard with --pack --racers=5 --shared-tuning.
const Driver := preload("res://scripts/race/predictive_driver.gd")

func _run() -> void:
	await _frames(5)
	if race.pack==null:
		check("pack available",false)
		get_tree().quit(1)
		return
	Game.boost_input_mode="hybrid"
	Game.race_recovery_delay=2.0
	var m: RacerMech = race.pack.rivals[0]
	var d: Driver = m.bot
	var c := race.course
	var dr := Driver.new(c)
	dr.configure(race.pack.shared_line)
	player.bot=dr
	race.count_t=0.05
	await _secs(5.0)
	check("NPC uses actual paid hybrid sustain",m.hybrid_sustain_spent>0.0, str(m.hybrid_sustain_spent))
	check("armor reserve is policy budget",is_equal_approx(d._budget(m,0.0,m.tuning.armor_max),m.tuning.armor_max*(1.0-d.settings.armor_reserve)))
	if c is AuthoredCourse:
		var drums: Dictionary = {}
		for b in c.data.blockers:
			if str(b.name)=="Drums2": drums=b
		check("Shipyard drums imported as obstacle",not drums.is_empty(), str(c.data.blockers.size()))
		if not drums.is_empty():
			var station: float = drums.s
			var hint := d.corridor.preview(station-450.0,0.0,620.0)
			var close_hint := d.corridor.preview(station-450.0,0.0,190.0)
			print("[preview] near=",close_hint," far=",hint," drums=",drums)
			check("distant static hazard has cached lane options",not hint.is_empty() and not hint.name.is_empty())
			check("shared hazard cache",d.line==dr.line and d.line.hazard_cache.size()>0)
			var old_s := m.progress_s
			var old_position := m.global_position
			var old_velocity := m.velocity
			m.progress_s=station-450.0
			m.global_position=c.center(m.progress_s)
			m.velocity=c.forward(m.progress_s)*120.0
			d.completed_laps=0
			d._preview_timer=0.0
			d._update_preview(m,0.1)
			check("lap one does not see distant drums",str(d.corridor.preview_hint.get("name",""))!="Drums2")
			d.completed_laps=1
			d._preview_timer=0.0
			d._update_preview(m,0.1)
			check("familiar pilot anticipates drums",str(d.corridor.preview_hint.get("name",""))=="Drums2")
			d.completed_laps=0
			m.progress_s=old_s
			m.global_position=old_position
			m.velocity=old_velocity
			d.reset_plan()
	# Isolate these checks from movement; exercise actual race handlers.
	Game.ui_open=true
	await _frames(2)
	var rec: Dictionary = race.pack.records[m]
	if c is AuthoredCourse:
		var gate: float = c.checkpoints[int(rec.cp)]
		rec.previous_s=gate-4.0
		m.progress_s=gate+4.0
		m.global_position=c.center(gate)-Vector3.UP*20.0+c.lateral_dir(gate)*(c.road_width(gate)+30.0)
		m.grounded=false
		var cp: int=rec.cp
		var resets: int=rec.resets
		race.pack.tick(1.0/60.0)
		check("invalid airborne pass is not awarded",rec.cp==cp and rec.missed_gate)
		m.progress_s=gate+30.0
		m.grounded=true
		race.pack.tick(1.0/60.0)
		check("missed checkpoint returns to last valid gate",rec.cp==cp and rec.resets==resets+1 and not rec.missed_gate)
	var layer := m.collision_layer
	m._pay_impact(m.armor_charge+1.0)
	m._finish_destruction()
	check("rival destruction enters dead interval",m.race_recovering and m.collision_layer==0 and not m.is_alive())
	var remaining := m.race_recovery_remaining
	await _secs(0.5)
	check("pause freezes destruction timer",is_equal_approx(remaining,m.race_recovery_remaining))
	race.pack.tick(1.0)
	check("cannot revive early or refill",m.race_recovering and m.armor_charge==0.0)
	race.pack.tick(1.1)
	check("rival revived at checkpoint with collision and pools",not m.race_recovering and m.is_alive() and m.collision_layer==layer and is_equal_approx(m.armor_charge,m.tuning.armor_max))
	player._pay_impact(player.armor_charge+1.0)
	player._finish_destruction()
	check("player uses identical destruction timer",player.race_recovering and is_equal_approx(player.race_recovery_remaining,2.0))
	Game.ui_open=false
	await _secs(2.2)
	check("player revives after race time",not player.race_recovering and player.is_alive())
	get_tree().quit(1 if fails else 0)
