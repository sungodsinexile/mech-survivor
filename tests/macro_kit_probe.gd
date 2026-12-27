extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 --path . -- --course=freeform_macro_works --shared-tuning --test=res://tests/macro_kit_probe.gd
class Cruise:
	func drive(_m: RacerMech) -> Dictionary: return {"throttle":1.0}

func _ray(x: float,z: float,top: float=80,bottom: float=-5,mask: int=4) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x,top,z),Vector3(x,bottom,z),mask)
	return player.get_world_3d().direct_space_state.intersect_ray(q)

func _floor(x: float,z: float,expected: float,label: String) -> void:
	var hit := _ray(x,z)
	check(label,not hit.is_empty() and absf(float(hit.position.y)-expected)<0.25,str(hit.get("position","miss")))

func _run() -> void:
	await _frames(10)
	check("macro playground loads",race.course is FreeformCourse and Game.course_id=="freeform_macro_works")
	if not race.course is FreeformCourse:
		get_tree().quit(1)
		return
	var world := (race.course as FreeformCourse).world_root
	var pieces := world.get_node("MacroPieces")
	check("all ten distinct macro module types instanced",pieces.get_child_count()>=10)
	check("catalog includes macro playground",FreeformCatalog.ids().has("freeform_macro_works"))
	_floor(0,-245,0.0,"warehouse open ground route")
	_floor(0,-560,0.0,"skeleton has open central passage")
	_floor(0,-850,0.0,"container yard has clear center")
	_floor(0,-1512,0.0,"dry dock basin is traversable")
	# 16 m module standard. Ground layer: top, not overhead visual roofs.
	_floor(128,-981,16.0/120.0,"ramp toe")
	_floor(128,-1040,8.0,"ramp midpoint")
	_floor(128,-1099.8,15.97,"ramp reaches deck height")
	_floor(128,-1100.2,16.0,"deck immediately after ramp")
	_floor(128,-1251.8,16.0,"deck edge")
	_floor(128,-1252.2,16.0,"bridge seamlessly meets deck")
	_floor(128,-1451.8,16.0,"bridge exit")
	_floor(128,-1452.2,15.97,"reverse ramp immediately after bridge")
	_floor(128,-1512,8.0,"reverse ramp midpoint")
	_floor(128,-1571,16.0/120.0,"reverse ramp toe")
	var under := _ray(128,-1300,10,-5,1)
	check("ground beneath bridge remains separate",not under.is_empty() and absf(float(under.position.y))<0.1,str(under.get("position","miss")))
	var wall := player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0,2,-1512),Vector3(90,2,-1512),1))
	check("dry dock wall is solid but basin is not",not wall.is_empty() and absf(float(wall.position.x)-42.0)<0.25,str(wall.get("position","miss")))
	var rock := _ray(-260,-1836,60,-1,1)
	check("faceted outcrop has solid physical collision",not rock.is_empty() and rock.position.y>15.0,str(rock.get("position","miss")))
	var box := _ray(44,-838,12,-1,1)
	check("real kit containers retain collision",not box.is_empty() and box.position.y>3.9,str(box.get("position","miss")))
	# Real drive along the upper traversal. Keep race gates out of this
	# isolated test; then restart at the actual start for the full run.
	race.state="run"
	player.locked=false
	player.bot=Cruise.new()
	player.place_at(Transform3D(Basis.IDENTITY,Vector3(128,1,-966)),45.0)
	var falls_before := player.falls
	var max_y := player.global_position.y
	for i in 720:
		await _frames(1)
		max_y=maxf(max_y,player.global_position.y)
		if player.global_position.z < -1580.0 or player.falls>falls_before: break
	check("real drive uses upper deck and exits down ramp",max_y>=15.0 and player.global_position.z < -1580.0 and player.falls==falls_before,str([max_y,player.global_position,player.falls]))
	player.place_at((race.course as FreeformCourse).start_transform)
	race.state="run"
	race.next_cp=0
	race.lap_t=0.0
	race.run_t=0.0
	race.last_cp_s=race.course.start_s
	race._previous_position=player.global_position
	race._previous_s=player.progress_s
	var before := player.falls
	for i in 3000:
		await _frames(1)
		if race.state=="arrived" or race.state=="finished": break
	check("complete central route passes ordered gates",race.state=="arrived" or race.state=="finished",str([race.state,race.next_cp,player.progress_s,player.falls]))
	check("central route has no falls",player.falls==before)
	get_tree().quit(1 if fails else 0)
