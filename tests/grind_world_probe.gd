extends "res://tests/probe_base.gd"
## Real freeform race: no rail-position or velocity writes during the run.
## --ground-line begins on the alternate ground lane for a separate control.
## --course=freeform_grinding_works --test=res://tests/grind_world_probe.gd --shared-tuning

class Cruise:
	func drive(_m: RacerMech) -> Dictionary:
		return {"throttle":1.0}

func _run() -> void:
	await _frames(5)
	check("Grinding Works loads and catalog discovers layout", race.course is FreeformCourse and FreeformCatalog.ids().has("freeform_grinding_works"))
	if not race.course is FreeformCourse:
		get_tree().quit(1)
		return
	var c := race.course as FreeformCourse
	check("three nested authored rails registered", c.grind_rails.size()==3 and player.grind_rails==c.grind_rails, str(c.grind_rails.size()))
	check("grid and resets clear", race.state!="finished", race.state)
	check("rail world transforms preserve curve", c.grind_rails.size()==3 and c.grind_rails[0].point_at(0).distance_to(Vector3(0,0.23,-110))<0.02)
	for rail in c.grind_rails:
		var beam := rail.get_node_or_null("_GeneratedBeam") as MeshInstance3D
		check("generated beam for "+rail.name, beam!=null and beam.mesh.get_surface_count()==3 and beam.owner==null and rail.usable())
	if race.pack!=null:
		check("rivals share the same rail registrations", race.pack.rivals.size()>0 and race.pack.rivals.all(func(m): return m.grind_rails==c.grind_rails))
		get_tree().quit(1 if fails else 0)
		return
	# Verify resource-local curves and deferred visual rebuild in a real scene.
	var prefab := preload("res://kits/macro/grind_rail.tscn")
	var a := prefab.instantiate() as GrindRail
	var b := prefab.instantiate() as GrindRail
	add_child(a)
	add_child(b)
	var original := b.length_m()
	a.curve.set_point_position(1,Vector3(0,0.23,-140))
	await _frames(2)
	check("instance curve edits rebuild contact and beam independently", absf(a.length_m()-140.0)<0.1 and absf(b.length_m()-original)<0.1 and a.get_node("_GeneratedBeam").mesh.get_aabb().size.z>139.0)
	a.scale=Vector3(2,1,1)
	check("scaled path cannot register", not a.usable())
	a.queue_free()
	b.queue_free()
	# Run the actual level from its authored start. The first rail sweeps right
	# to the ramp; the second starts at the deck and crosses above containers.
	var ground_line := "--ground-line" in OS.get_cmdline_user_args()
	if ground_line:
		var xf := c.start_transform
		xf.origin.x = -32.0
		player.place_at(xf)
		race._previous_position = player.global_position
	player.bot=Cruise.new()
	var visited := {}
	var last_rail := ""
	for i in 2100:
		await _frames(1)
		if player.grinding():
			var id := str(player.grind_rail.name)
			visited[id]=true
			if id!=last_rail:
				print("[world grind] mounted ",id," at ",player.global_position," speed ",player.speed())
				last_rail=id
		if race.state in ["arrived","finished"]:
			break
	if ground_line:
		check("alternate ground lane completes without rail", visited.is_empty() and player.grind_mounts==0 and player.falls==0 and player.crashes==0, str(visited))
	else:
		check("real run mounts low approach", visited.has("Approach"), str(visited))
		check("real run mounts elevated route", visited.has("Descending"), str([player.global_position,player.grind_mounts,player.grind_exit, player.crashes,player.falls]))
	check("real run passes gates and finishes", race.state in ["arrived","finished"] and race.next_cp==3, str([race.state,race.next_cp,player.global_position,player.falls]))
	check("telemetry records rail states", race.telemetry.metadata.get("schema_version")==9 and race.telemetry.metadata.get("grind_rails",[]).size()==3 and race.telemetry.racers[0].samples[-1].size()==race.telemetry.COLUMNS.size())
	var column: int = race.telemetry.COLUMNS.find("grinding")
	check("telemetry correctly records rail usage", race.telemetry.racers[0].samples.any(func(row):return row[column]) != ground_line)
	print("[world grind] result ", race.run_t, "s mounts ", player.grind_mounts, " distance ", player.grind_distance, " falls ", player.falls)
	get_tree().quit(1 if fails else 0)
