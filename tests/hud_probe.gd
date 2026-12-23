extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 --path . -- --pack --course=technical --test=res://tests/hud_probe.gd
## The armor and boost gauges: what they show, when they turn solid, when they rest.

func _run() -> void:
	await _frames(4)
	var hud := race.hud
	var cap := player.tuning.fuel_max
	var armor_cap := player.tuning.armor_max
	race.state = "run"
	player.locked = true
	player.fuel = cap
	player.armor_charge = armor_cap
	await _frames(60)
	check("full bars rest see-through", hud.armor.alert == 0.0 and hud.energy.alert == 0.0 and not hud.armor.low and not hud.energy.low)
	player._pay_impact(armor_cap * 0.3)
	await _frames(3)
	check("a hit turns armor solid and leaves boost resting", hud.armor.alert == 1.0 and hud.energy.alert == 0.0)
	check("the armor just lost is shown", is_equal_approx(hud.armor.trail, 1.0) and absf(hud.armor.value - 0.7) < 0.01, "%.2f to %.2f" % [hud.armor.value, hud.armor.trail])
	await _frames(100)
	check("armor settles and rests again", hud.armor.alert == 0.0 and is_equal_approx(hud.armor.trail, hud.armor.value))
	check("refilling does not wake a bar", player.armor_charge > armor_cap * 0.7 and hud.armor.alert == 0.0)
	player._pay_boost(player.tuning.side_cost, "TEST")
	await _frames(3)
	check("spending turns boost solid and leaves armor resting", hud.energy.alert == 1.0 and hud.armor.alert == 0.0)
	player.fuel = player.tuning.side_cost * 0.5
	player.armor_charge = player.tuning.impact_charge_cost * 0.5
	await _frames(60)
	check("low bars warn and stay solid", hud.energy.low and hud.armor.low and hud.energy.alert == 1.0 and hud.armor.alert == 1.0)
	player.fuel = cap
	player.armor_charge = armor_cap
	await _frames(120)
	check("warnings clear on recovery", not hud.energy.low and not hud.armor.low and hud.energy.alert == 0.0 and hud.armor.alert == 0.0)
	var tags := 0
	for rival in race.pack.rivals:
		tags += rival.model.find_children("*", "Label3D", true, false).size()
	check("rivals carry no name tags", tags == 0)
	print("HUD: %d failures" % fails)
	get_tree().quit(1 if fails > 0 else 0)
