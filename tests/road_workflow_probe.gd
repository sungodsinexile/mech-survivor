extends "res://tests/probe_base.gd"
const Terrain = preload("res://scripts/track/road_terrain.gd")
const Scatter = preload("res://addons/track_designer/scatter_edit.gd")


func _height(region: Terrain, x: int, z: int) -> float:
	var grid: PackedVector3Array = region._preview.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	return grid[z*41+x].y


func _run() -> void:
	var layout := TrackLayout.new()
	layout.geometry_version = 2
	layout.closed_circuit = false
	for i in 5:
		var p := TrackPoint.new()
		p.position = Vector3(0,20,-100*i)
		p.road_width = 40
		p.segment_mode = TrackPoint.SHAPE_STRAIGHT
		p.open_ground = i == 2
		layout.add_child(p,true)
		p.owner = layout
	layout.refresh()
	var points := TrackEdit.points_of(layout)
	var region := Terrain.new()
	layout.add_child(region)
	region.owner = layout
	region.position = Vector3(0,10,-200)
	region.size = Vector2(400,400)
	region.cell_size = 10
	region.base_height = 50
	region.rebuild()
	check("cut below surface in local coordinates",is_equal_approx(_height(region,20,25),8.0))
	check("outside corridor unchanged",_height(region,2,25)==50)
	check("open ground unaffected",_height(region,20,15)==50)
	check("collision generated from fitted grid",region._body.get_child(0).shape.get_faces().size()==40*40*6)
	region.base_height = -40
	region.rebuild()
	check("cut preserves low ground",_height(region,20,25)==-40)
	region.fit = 2
	region.rebuild()
	check("fill raises low ground",_height(region,20,25)==8)
	var map := Image.create(2,2,false,Image.FORMAT_RGBA8)
	map.fill(Color.WHITE)
	region.heightmap = ImageTexture.create_from_image(map)
	region.height_range = 70
	region.rebuild()
	check("heightmap before fit",_height(region,2,25)==30 and _height(region,20,25)==8)
	var opts := Scatter.DEFAULTS.duplicate()
	opts.merge({"profile":3,"segments":4,"height":6.0},true)
	var signs := Scatter.generate(layout,points[0],opts)
	check("boards split around open ground",signs.problem.is_empty(),signs.problem)
	if signs.problem.is_empty():
		var layer := signs.added[0] as Scatter.Layer
		layer.build_scatter()
		check("batched two sides, two runs, contrast pair",layer.get_child_count()==8)
		layer.free()
	# The race reparents scenery out of a saved layout. It must use race data
	# rather than depending on the editor preview or serialized mesh children.
	region.heightmap = null
	region.base_height = 50
	region.name = "TerrainRegion"
	var stamp := TerrainStamp.new()
	stamp.operation = 1
	stamp.position = Vector3(150,75,50)
	region.add_child(stamp)
	stamp.owner = layout
	var scene := PackedScene.new()
	var path := "user://_road_region_probe.tscn"
	check("save terrain inputs",scene.pack(layout)==OK and ResourceSaver.save(scene,path)==OK)
	var duplicate := (ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate()
	var restored := duplicate.get_node("TerrainRegion") as Terrain
	check("reload only stamp, no generated children",restored.get_child_count()==1 and restored.get_child(0) is TerrainStamp)
	var course := AuthoredCourse.new()
	course.data = layout.geometry
	duplicate.remove_child(restored)
	restored.owner = null
	course.add_child(restored)
	restored.rebuild()
	check("race data refits the saved terrain",_height(restored,20,25)==8 and _height(restored,35,25)==75 and restored._body!=null)
	course.free()
	duplicate.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var scenery := Node3D.new()
	layout.add_child(scenery)
	scenery.position = points[2].position
	var sig := region._source_signature()
	TrackEdit.move_section(layout,points[1],points[3],Vector3(100,0,0),0,[scenery]).apply_to(layout)
	layout.refresh()
	check("range carries selected scenery only",scenery.position == points[2].position and points[4].position.x==0 and region.position.x==0)
	check("road edit invalidates terrain",sig!=region._source_signature())
	region.rebuild()
	check("terrain follows road and restores prior surface",_height(region,30,25)==8 and _height(region,20,25)==50)
	TrackEdit.move_section(layout,points[1],points[3],Vector3.ZERO,90).apply_to(layout)
	check("section pivots, rotates handles",points[2].position.is_equal_approx(Vector3(0,20,-100)) and points[2].outgoing_handle.is_equal_approx(Vector2(-30,0)))
	TrackEdit.split(layout,points[2],[0.25,0.5,0.75]).apply_to(layout)
	var split := TrackEdit.points_of(layout)
	check("insert three inside open stretch",split.size()==8 and split[6]==points[3] and split[5].open_ground)
	layout.free()
	print("ROAD WORKFLOW: ",fails," failures")
	get_tree().quit(int(fails>0))
