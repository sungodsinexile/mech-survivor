extends "res://tests/probe_base.gd"

func _run() -> void:
	await _frames(4)
	var c:=race.course as AuthoredCourse
	check("open V2 scene loaded as solo section",c!=null and c.data.version==2 and not c.data.closed and race.section_test and race.pack==null)
	if c==null or c.data.version!=2:
		get_tree().quit(1)
		return
	var g:=c.data
	check("open endpoints do not wrap",c.center(-20).is_equal_approx(g.pos[0]) and c.center(c.length+20).is_equal_approx(g.pos[-1]))
	check("continuous projection between stations",absf(c.nearest_s(c.center(12.34))-12.34)<0.05)
	var chunks:=g.mesh_chunks()
	var arrays:= (chunks[0][0] as ArrayMesh).surface_get_arrays(0)
	check("indexed subdivided mesh",arrays[Mesh.ARRAY_INDEX].size()>arrays[Mesh.ARRAY_VERTEX].size() and arrays[Mesh.ARRAY_VERTEX].size()>20)
	for s in [20.0,60.0,100.0,200.0,260.0]:
		var p:=c.surface_at(s,10)
		var query:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*10,p-Vector3.UP*10,Game.LAYER_WORLD)
		var hit:=c.get_world_3d().direct_space_state.intersect_ray(query)
		check("collision aligns with surface at %.0f"%s,not hit.is_empty() and hit.position.distance_to(p)<0.05 and hit.normal.dot(Vector3.UP)>0.99)
	# Prove the height profile does not shift XZ alignment.
	var root:=TrackCatalog.layout("custom_lab_v2_descent")
	var before:=TrackGeometry.new()
	before.compile(root)
	check("banked descent validates",before.errors.is_empty(),str(before.errors))
	var pts: Array[TrackPoint]=[]
	for node in root.get_children():
		if node is TrackPoint: pts.append(node)
	var ref:=TrackPathV2.horizontal(pts,1,0.5,false)
	var r0:=TrackPathV2.horizontal(pts,1,0.0,false)
	var r1:=TrackPathV2.horizontal(pts,1,1.0,false)
	var mid_radius:=Vector3(180,0,-180)
	check("exact circular arc endpoints and radius",r0.distance_to(Vector3(0,0,-180))<0.01 and r1.distance_to(Vector3(180,0,-360))<0.01 and absf(ref.distance_to(mid_radius)-180)<0.01,str(ref))
	pts[1].position.y+=70
	check("elevation independent of XZ",TrackPathV2.horizontal(pts,1,0.5,false).is_equal_approx(ref))
	pts[1].position.y-=70
	check("V2 exceeds V1 banking limit",pts[2].bank_deg>15 and before.errors.is_empty())
	var packed:=PackedScene.new()
	check("pack V2 source",packed.pack(root)==OK)
	var path:="user://track_v2_probe.tscn"
	check("save V2 source",ResourceSaver.save(packed,path)==OK)
	var reread:=(ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	var next:=TrackGeometry.new()
	next.compile(reread)
	check("V2 source round-trip identical",before.fingerprint==next.fingerprint and before.pos==next.pos)
	root.free()
	reread.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var starter:=TrackCatalog.layout("custom_autocross_lab")
	starter.geometry_version=2
	var v2:=TrackGeometry.new()
	v2.compile(starter)
	check("starter upgrade compiles",v2.errors.is_empty(),str(v2.errors))
	for node in starter.get_children():
		if node is TrackPoint: node.road_width=12.0
	var narrow:=TrackGeometry.new()
	narrow.compile(starter)
	check("narrow circuit is geometry-valid and solo-valid but pack-incompatible",narrow.errors.is_empty() and narrow.solo_errors.is_empty() and not narrow.pack_errors.is_empty(),str([narrow.errors,narrow.solo_errors,narrow.pack_errors]))
	starter.free()
	race.count_t=0.01
	await _frames(1)
	check("rolling start and charge set",absf(player.speed()-g.section_speed)<3 and absf(player.fuel/player.tuning.fuel_max-g.section_charge)<0.02)
	# Use real physics, no bot: drive straight, away from pad's central blocker.
	player.global_position+=Vector3(20,0,0)
	player.bot=load("res://tests/track_v2_straight_driver.gd").new()
	for i in 600:
		if race.state=="finished": break
		await _frames(1)
	check("open section ends with actual movement",race.state=="finished" and race.laps_done==0 and player.falls==0,"%.2f seconds, falls %d"%[race.lap_t,player.falls])
	print("=== TRACK V2 DONE: %d failures ==="%fails)
	get_tree().quit(1 if fails else 0)
