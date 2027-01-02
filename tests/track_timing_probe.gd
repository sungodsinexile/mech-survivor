extends "res://tests/probe_base.gd"
const Preview = preload("res://addons/track_designer/speed_preview.gd")


func _run() -> void:
	var layout := TrackLayout.new()
	layout.geometry_version = 2
	layout.closed_circuit = false
	for i in 5:
		var p := TrackPoint.new()
		p.name = "Point%d" % (i+1)
		p.position = Vector3(0,0,-200*i)
		p.segment_mode = TrackPoint.SHAPE_STRAIGHT
		p.open_ground = i==1
		layout.add_child(p)
		p.owner = layout
	layout.refresh()
	layout._preview = Node3D.new()
	layout.add_child(layout._preview)
	var g := layout.geometry
	var ruler := Preview.new()
	var box := VBoxContainer.new()
	ruler.attach(box)
	var points := TrackEdit.points_of(layout)
	var selected: Array[TrackPoint] = [points[0]]
	ruler.update(layout,selected)
	check("off by default",ruler.markers==null and not ruler.speed.visible)
	ruler.enabled.button_pressed = true
	ruler.speed.value = 360
	ruler.update(layout,selected)
	check("timing readout to next point","Point 1 → 2" in ruler.readout.text,ruler.readout.text)
	check("editor markers have no owner",ruler.markers.owner==null and ruler.markers.get_child_count()==8)
	selected.append(points[3])
	ruler.update(layout,selected)
	check("time between selected endpoints","Point 1 → 4" in ruler.readout.text)
	ruler.enabled.button_pressed = false
	check("disabling clears markers",ruler.markers==null)
	var info := Preview.measure(g,0,0,360.0)
	check("1, 2, 3, 5 s span open guide",info.ticks.size()==4 and info.ticks[2].position.is_equal_approx(Vector3(0,0,-300)) and info.ticks[3].distance==500.0)
	info = Preview.measure(g,0,0,400.0)
	check("interpolates between reference samples",absf(info.ticks[0].position.z+400/3.6)<0.01)
	check("end clips markers",Preview.measure(g,3,3,360.0).ticks.size()<3 and Preview.measure(g,4,4,360.0).ticks.is_empty())
	g.closed = true
	g.length = 1000
	# Reference samples for a 1 km loop. From the last point travel 400 m to reach the next side.
	g.n = 5
	g.pos = PackedVector3Array([Vector3.ZERO,Vector3(200,0,0),Vector3(400,0,0),Vector3(200,0,-200),Vector3(0,0,-200)])
	g.source_segments = PackedInt32Array([0,1,2,3,4])
	g.distances = PackedFloat32Array([0,200,400,600,800])
	info = Preview.measure(g,4,4,720)
	check("circuit wraps",info.ticks[0].position.is_zero_approx() and info.ticks[1].position==g.pos[1] and "Point 5 → 1" in info.text)
	check("never more than one lap",Preview.measure(g,4,4,900).ticks.size()==3)
	box.free()
	layout.free()
	print("SPEED PREVIEW: ",fails," failures")
	get_tree().quit(int(fails>0))
