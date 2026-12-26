extends "res://tests/probe_base.gd"
## Unit-style checks on actual player propulsion and deferred drag.
const DT := 1.0 / 60.0

class ForwardBot:
	var held := true
	func drive(_m: RacerMech) -> Dictionary:
		return {"throttle":1.0,"steer":0.0,"brake":0.0,"vector":Vector2.UP if held else Vector2.ZERO,"boost":held}

func _tick(m: RacerMech, direction: Vector2, hybrid := true) -> void:
	m.vector_in=direction
	m.boosting=false
	m._forward_boost_applied=false
	m.side_cd=maxf(0.0,m.side_cd-DT)
	if hybrid:
		m._hybrid_input(DT)
		m._apply_hybrid(DT)
	elif direction==Vector2.UP:
		m._sustain_boost(DT)
	if Game.boost_speed_mode=="resource" and m.grounded:
		m._apply_resource_overspeed_drag(DT)

func _run() -> void:
	await _frames(4)
	var m := player
	m.set_physics_process(false)
	m.locked=false
	Game.boost_input_mode="hybrid"
	Game.start_energy_empty=false
	Game.armor_active_only=false
	var t := m.tuning
	t.overspeed_drag=15.0
	var xf := Transform3D(Basis.IDENTITY,Vector3.ZERO)
	Game.boost_speed_mode="capped"
	var old_cap := t.boost_speed_ceiling(Vector3.FORWARD,Vector3.UP)
	var baseline_ghost := race._ghost_path()
	m.reset_lab_state(xf,old_cap,true)
	var fuel := m.fuel
	_tick(m,Vector2.UP)
	check("capped comparator still refuses forward thrust at its ceiling",not m.boosting and is_equal_approx(m.fuel,fuel))
	Game.boost_speed_mode="resource"
	check("resource best/ghost isolated",race._ghost_path()!=baseline_ghost)
	check("mode included in experiment snapshot",Game.experiment_snapshot().boost_speed_mode=="resource")
	m.reset_lab_state(xf,old_cap,true)
	fuel=m.fuel
	_tick(m,Vector2.UP)
	var expected := t.hybrid_kick_accel*DT*(2.0*t.hybrid_falloff-DT)/(2.0*t.hybrid_falloff)+t.hybrid_sustain_accel*DT
	check("resource boost starts at old cap and delivers paid kick plus sustain",m.boosting and m.fuel<fuel and absf(m.velocity.length()-old_cap-expected)<0.01)
	for i in 20: _tick(m,Vector2.UP)
	check("hold accelerates past old cap",m.velocity.length()>old_cap+expected)
	m.reset_lab_state(xf,old_cap,true)
	m.fuel=0.0
	m.armor_charge=0.0
	_tick(m,Vector2.UP)
	check("no reserves means no thrust and overspeed drag applies",not m.boosting and is_equal_approx(m.velocity.length(),old_cap-t.overspeed_drag*DT))
	m.reset_lab_state(xf,old_cap,true)
	_tick(m,Vector2.ZERO)
	check("release restores ordinary passive overspeed drag",is_equal_approx(m.velocity.length(),old_cap-t.overspeed_drag*DT))
	m.reset_lab_state(xf,old_cap,true)
	_tick(m,Vector2.RIGHT)
	check("lateral boost pays but cannot exempt forward overspeed drag",m.boosting and not m._forward_boost_applied)
	m.reset_lab_state(xf,old_cap,true)
	_tick(m,Vector2.UP,false)
	check("legacy held forward boost also accelerates beyond old cap",m.boosting and m.velocity.length()>old_cap)
	m.reset_lab_state(xf,old_cap,false)
	_tick(m,Vector2.UP)
	check("airborne resource boost crosses old cap",m.boosting and m.velocity.length()>old_cap)
	var cap:=t.boost_speed_ceiling(Vector3.FORWARD,Vector3.UP)
	m.reset_lab_state(xf,cap,true)
	fuel=m.fuel
	_tick(m,Vector2.UP)
	check("generous safety ceiling has no phantom forward burn",not m.boosting and is_equal_approx(m.fuel,fuel))
	check("safety ceiling does not erase earned overspeed",t.hybrid_speed_room(Vector3.FORWARD*(cap+10.0),Vector3.FORWARD,Vector3.UP)==0.0)
	print("[resource speed] old cap=",old_cap," generous ceiling=",cap)
	if Game.course_id=="speedway":
		# Full real physics tick pipeline, including ground, propulsive impulse,
		# collision and deferred drag: a flat straight from the old ceiling.
		var pilot := ForwardBot.new()
		m.bot=pilot
		m.set_physics_process(true)
		race.state="run"
		m.reset_lab_state(race.course.respawn_xform(100.0),old_cap,true)
		m.progress_s=100.0
		m.locked=false
		await _frames(30)
		var faster:=m.speed()
		check("real physics hold on Speedway accelerates beyond the old cap",faster>old_cap+5.0,"speed=%.2f" % faster)
		pilot.held=false
		await _frames(30)
		check("real physics release restores deceleration",m.speed()<faster,"speed=%.2f" % m.speed())
	get_tree().quit(1 if fails else 0)
