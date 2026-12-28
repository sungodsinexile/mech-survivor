extends "res://tests/probe_base.gd"
## Controlled approach with the real policy and physics, no direct attachment.
## --course=speedway --shared-tuning --test=res://tests/pilot_rail_probe.gd
const Line := preload("res://scripts/race/racing_line.gd")
const Route := preload("res://scripts/race/fast_route.gd")
const Fast := preload("res://scripts/race/fast_driver.gd")
const Predictor := preload("res://scripts/race/predictive_driver.gd")
const Corridor := preload("res://scripts/race/pilot_corridor.gd")

func _run() -> void:
	await _frames(3)
	await _trial("momentum",false,0.0)
	await _trial("momentum",false,6.0)
	await _trial("fast",true,3.0)
	await _trial("predictive",true,3.0)
	_set_frame("medium")
	await _trial("momentum",true,3.0)
	_set_frame("heavy")
	await _trial("predictive",false,6.0)
	get_tree().quit(1 if fails else 0)

func _trial(kind: String,hop: bool,lateral: float) -> void:
	var c := race.course
	var helper := Corridor.new(c,null)
	var rail := GrindRail.new()
	rail.name="PilotProbeRail"
	var height := 0.12 if not hop else minf(1.15,player.tuning.jump_speed*player.tuning.jump_speed/(2.0*player.tuning.gravity)*0.60)
	rail.curve=Curve3D.new()
	rail.capture_radius=1.0
	var entry := 220.0
	var length := 72.0
	rail.curve.add_point(helper.point(entry,lateral)+Vector3.UP*height)
	rail.curve.add_point(helper.point(entry+length,lateral)+Vector3.UP*height)
	c.add_child(rail)
	c.register_grind_rails()
	player.grind_rails.assign(c.grind_rails)
	var shared := Line.new(c)
	var bot: RefCounted
	if kind=="predictive":
		bot=Predictor.new(c)
		bot.configure(shared)
	else:
		bot=Fast.new(c)
		bot.driver_kind=kind
		bot.configure(Route.new(c,shared),player.tuning)
	player.bot=bot
	var options := shared.environment.rail_options(helper)
	check(kind+" catalogue finds forward rail "+str(hop),options.size()==1,str(options.size()))
	# Spawn well before the entry, rather than placing the racer in the
	# capture window or setting its velocity after launch.
	player.place_at(c.respawn_xform(entry-75.0),40.0)
	player.locked=false
	player.grounded=true
	race._previous_s=player.progress_s
	race._previous_position=player.global_position
	race.count_t=0.001
	var jumped := false
	var approach_ticks := 0
	for i in 300:
		await _frames(1)
		if bot.rail_control.state=="hop": jumped=true
		if bot.rail_control.state=="approach": approach_ticks+=1
		if player.grind_mounts>0 and not player.grinding(): break
	check(kind+" explicitly chooses rail",bot.rail_control.attempts>0 and approach_ticks>0,str([bot.rail_control.attempts,approach_ticks,bot.rail_control.last_reason]))
	check(kind+" correctly chooses jump "+str(hop),jumped==hop,str(jumped))
	check(kind+" mounts through normal capture",player.grind_mounts>0 and bot.rail_control.successes>0,str([player.global_position,bot.rail_control.last_reason,player.grind_mounts]))
	check(kind+" traverses and releases at end",player.grind_exit=="end" and player.grind_distance>length-5.0,str([player.grind_exit,player.grind_distance]))
	check(kind+" no crashes or falls",player.falls==0 and player.crashes==0,str([player.falls,player.crashes]))
	await _frames(2)
	check(kind+" returns to ordinary driver after exit",bot.rail_control.state.is_empty(),bot.rail_control.last_reason)
	player.bot=null
	rail.free()
	c.register_grind_rails()
	player.grind_rails.assign(c.grind_rails)
