extends "res://tests/probe_base.gd"
## Use --course=custom_Dry%20Dock --pack --racers=6 --shared-tuning
func _run() -> void:
	await _frames(8)
	race.set_physics_process(false)
	race.state="run"
	var pack := race.pack
	var field = race.director.field
	var c := race.course as AuthoredCourse
	var m := pack.rivals[0]
	var rec: Dictionary = pack.records[m]
	pack.set_running(true,true)
	var original := Vector2i(m.collision_layer,m.collision_mask)
	m.place_at(c.respawn_xform(9000),80)
	m.progress_s=9000
	_lead(9500)
	Game.rival_detail_mode=0
	field.prepare(pack)
	check("full detail override",not field.update(pack,m,rec,0.016) and not m.model.reduced_presentation)
	Game.rival_detail_mode=1
	field.prepare(pack)
	check("hidden rig keeps physics",not field.update(pack,m,rec,0.016) and m.model.reduced_presentation and m.is_physics_processing())
	player.rig.cam.look_at(m.global_position)
	Game.rival_detail_mode=2
	field.prepare(pack)
	check("visible rival stays physical",not field.update(pack,m,rec,0.016) and not m.model.reduced_presentation)
	_lead(9500)
	field.prepare(pack)
	field.update(pack,m,rec,1.0/60)
	pack.set_running(false,false)
	pack.set_running(true,true)
	check("route survives pause",rec.has("route_only") and not m.is_physics_processing() and not m.model.visible and m.collision_layer==0 and m.collision_mask==0)
	var valid := true
	for tick in 900:
		_lead(9502+tick*2)
		field.prepare(pack)
		field.update(pack,m,rec,1.0/60)
		valid = valid and m.progress_s<player.progress_s and rec.cp<=race.next_cp and rec.finish<0
		if field.returns>0: break
	check("catchup bounded by player and gates",valid and rec.cp>0)
	check("rejoin behind and outside camera",field.returns==1 and field._outside(m.global_position,8) and player.progress_s-m.progress_s>=50 and player.progress_s-m.progress_s<105,str(player.progress_s-m.progress_s))
	check("collision and rig restored",m.is_physics_processing() and m.model.visible and not m.model.reduced_presentation and Vector2i(m.collision_layer,m.collision_mask)==original)
	_lead(11500)
	field.prepare(pack)
	field.update(pack,m,rec,1.0/60)
	check("second handoff",rec.has("route_only"))
	race.next_cp=0
	_lead(9400)
	field.prepare(pack)
	field.update(pack,m,rec,1.0/60)
	check("retry cannot leave a hidden rival ahead",m.progress_s<player.progress_s and rec.cp<=race.next_cp)
	Game.rival_detail_mode=0
	for i in 150:
		_lead(9402+2*i)
		field.prepare(pack)
		field.update(pack,m,rec,1.0/60)
		if not rec.has("route_only"): break
	check("full mode restores physical driving",m.is_physics_processing() and m.model.visible and not rec.has("route_only"))
	Game.rival_detail_mode=2
	m.place_at(c.respawn_xform(c.finish_s-410),80)
	m.progress_s=c.finish_s-410
	_lead(c.finish_s-220)
	field.prepare(pack)
	field.update(pack,m,rec,1.0/60)
	check("distant rival still approaches invisibly",rec.has("route_only"))
	for tick in 108:
		_lead(c.finish_s-218+2*tick)
		field.prepare(pack)
		field.update(pack,m,rec,1.0/60)
		if not rec.has("route_only"): break
	check("finish approach releases early",m.is_physics_processing() and player.progress_s-m.progress_s<=120 and rec.finish<0)
	print("[direction] failures ",fails)
	get_tree().quit(int(fails>0))

func _lead(s: float) -> void:
	var c:=race.course
	player.global_position=c.center(s)
	player.progress_s=s
	player.velocity=c.forward(s)*120
	player.rig.cam.make_current()
	player.rig.cam.global_transform=Transform3D(Basis.looking_at(c.forward(s)),c.center(s)-c.forward(s)*12+Vector3.UP*6)
	while race.next_cp<c.checkpoints.size() and c.checkpoints[race.next_cp]<s: race.next_cp+=1
