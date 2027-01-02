extends "res://tests/probe_base.gd"
func _run() -> void:
	await _frames(4)
	var c:=race.course as AuthoredCourse
	check("banked descent session loads",c!=null and c.data.version==2 and race.section_test)
	if c==null:
		get_tree().quit(1)
		return
	var samples:=0
	var worst:=0.0
	var min_normal:=1.0
	for s in range(20,int(c.length)-20,7):
		for u in [-0.8,0.0,0.8]:
			var lateral:float=c.road_width(s)*0.5*u
			var point:=c.surface_at(s,lateral)
			var normal:=c.surface_normal(s,lateral)
			var query:=PhysicsRayQueryParameters3D.create(point+normal*2,point-normal*2,Game.LAYER_WORLD)
			var hit:=c.get_world_3d().direct_space_state.intersect_ray(query)
			if not hit.is_empty():
				samples+=1
				worst=maxf(worst,point.distance_to(hit.position))
				min_normal=minf(min_normal,normal.dot(hit.normal))
	check("banked descent collision coverage",samples==range(20,int(c.length)-20,7).size()*3,str(samples))
	check("banked descent collision tracks intended surface",worst<0.12,"max %.3f m"%worst)
	check("collision normals track intended normal",min_normal>0.98,"dot %.4f"%min_normal)
	get_tree().quit(1 if fails else 0)
