extends "res://tests/probe_base.gd"
## Run on descent with --shared-tuning. Test the exact reported lockout.

const DT := 1.0 / 60.0

class Throttle:
	var boost := false
	func drive(_m: RacerMech) -> Dictionary:
		return {"throttle": 1.0, "boost": boost}

func _run() -> void:
	await _frames(4)
	check("descent course selected", race.course is DescentCourse)
	if fails:
		get_tree().quit(1)
		return
	race.set_physics_process(false)
	Game.boost_input_mode = "hybrid"
	var m := player
	m.set_physics_process(false)
	var xf := race.course.respawn_xform(440.0)
	var n := Vector3.UP.rotated(Vector3.RIGHT, deg_to_rad(-20.0))
	var down := Vector3.FORWARD.slide(n).normalized()
	if down.y > 0.0: down = -down
	for id in ["light", "medium", "heavy"]:
		m.tuning = TuningStore.runtime_preset(id)
		var t := m.tuning
		var flat_cap := t.top_speed * t.sustain_speed_factor
		var cap := t.boost_speed_ceiling(down, n)
		check(id + " slope cap above flat", cap > flat_cap + 1.0)
		check(id + " uphill and level ceiling unchanged", is_equal_approx(t.boost_speed_ceiling(-down,n),flat_cap) and is_equal_approx(t.boost_speed_ceiling(down,Vector3.UP),flat_cap))
		var disabled := t.duplicate() as FrameStats
		disabled.slope_gravity_scale = 0.0
		check(id + " slope-off ceiling unchanged", is_equal_approx(disabled.boost_speed_ceiling(down,n),flat_cap))
		var entry := (flat_cap+cap)*0.5
		m.reset_lab_state(xf,entry,true)
		m.floor_n = n
		m.heading = down
		m.velocity = down*entry
		m.locked = false
		m.vector_in = Vector2.UP
		m._hybrid_input(DT)
		m._apply_hybrid(DT)
		check(id + " ignition and paid sustain above old cap", m.side_count==1 and m.hybrid_sustain_spent>0.0 and m.speed()>entry)
		check(id + " lateral correction available above old cap", t.hybrid_speed_room(down*entry,down.cross(n),n)>0.0)
		m.reset_lab_state(xf,cap,true)
		m.floor_n = n
		m.heading = down
		m.velocity = down*cap
		m.vector_in = Vector2.UP
		m._hybrid_input(DT)
		m._apply_hybrid(DT)
		check(id + " no phantom burn at new ceiling", m.side_count==0 and m.hybrid_sustain_spent==0.0)
		check(id + " reverse correction above ceiling", t.hybrid_speed_room(down*(cap+5.0),-down,n)>0.0)
		m.reset_lab_state(xf,entry,true)
		m.floor_n = n
		m.heading = down
		m.velocity = down*entry
		m.fuel = 0.0
		m.armor_charge = 0.0
		m.vector_in = Vector2.UP
		m._hybrid_input(DT)
		m._apply_hybrid(DT)
		check(id + " no free thrust without resources", m.side_count==0 and m.hybrid_sustain_spent==0.0 and is_equal_approx(m.speed(),entry))
		m.reset_lab_state(xf,entry,true)
		m.floor_n = n
		m.heading = down
		m.velocity = down*entry
		m._sustain_boost(DT)
		check(id + " conventional boost also works above old cap", m.boosting and m.speed()>entry)
	# Reproduce the exact live lockout on the actual mountain mesh.
	m.tuning = TuningStore.runtime_preset("light")
	m.reset_lab_state(xf,m.tuning.top_speed,true)
	var bot := Throttle.new()
	m.bot = bot
	m.locked = false
	m.set_physics_process(true)
	var old_cap := m.tuning.top_speed*m.tuning.sustain_speed_factor
	for i in 250:
		await _frames(1)
		if m.grounded and m.speed()>old_cap+1.0: break
	var before := m.speed()
	check("real descent exceeds original boost ceiling",m.grounded and before>old_cap+1.0)
	bot.boost = true
	await _frames(30)
	print("[descent boost] old cap=",old_cap*3.6," before=",before*3.6," after=",m.kmh()," ignition=",m.side_count," sustain paid=",m.hybrid_sustain_spent)
	check("live hybrid ignites and sustains at downhill overspeed",m.side_count==1 and m.hybrid_sustain_spent>0.0 and m.speed()>before)
	check("still grounded without impact",m.grounded and m.crashes==0 and m.hard_landings==0)
	get_tree().quit(1 if fails else 0)
