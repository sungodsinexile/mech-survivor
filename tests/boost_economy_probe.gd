extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 --path . -- --pack --course=speedway --test=res://tests/boost_economy_probe.gd

func _run() -> void:
	await _frames(2)
	Game.start_energy_empty = true
	Game.armor_active_only = true
	Game.boost_recharge_scale = 0.5
	Game.boost_input_mode = "hybrid"
	var bodies: Array = [player]
	bodies.append_array(race.pack.rivals)
	# Reproduce the exact grid initialization without writing user defaults.
	for m: RacerMech in bodies:
		m.prepare_opening_charge()
		check("empty start/full armor: " + str(m.name), m.fuel == 0.0 and m.armor_charge == m.tuning.armor_max)
		check("initial armor cannot initiate thrust: " + str(m.name), m._propulsion_available() == 0.0)
	var rival: RacerMech = race.pack.rivals[0]
	check("AI live budget refuses uncommitted armor", rival.bot._budget(rival, 0.0, rival.armor_charge) == 0.0)
	check("AI rollout distinguishes committed armor", rival.bot._budget(rival, 0.0, rival.armor_charge, 1) > 0.0)
	await _frames(30)
	check("whole pack stays uncharged during countdown", bodies.all(func(m): return m.fuel == 0.0))
	race.count_t = 0.01
	await _frames(5)
	check("whole pack has begun charging after GO", bodies.all(func(m): return m.fuel > 0.0 and not m.propulsion_committed))
	await _frames(10)
	check("race telemetry records sample widths", race.telemetry.racers.all(func(e): return e.samples.size() > 0 and e.samples[-1].size() == race.telemetry.COLUMNS.size()))
	check("race telemetry captures selected experiments", race.telemetry.settings_history[0].values.experiments.start_energy_empty and race.telemetry.settings_history[0].values.experiments.armor_active_only and race.telemetry.settings_history[0].values.experiments.boost_recharge_scale == 0.5)
	get_tree().quit(1 if fails else 0)
