@tool
class_name TrackLayout
extends Node3D
## Save this scene under res://courses/. Children are the editable source; preview is transient.
@export var display_name := "New experiment"
@export_range(60.0,250.0,5.0) var checkpoint_spacing := 120.0
@export var section_on_f6 := false
var geometry: TrackGeometry
var _preview: Node3D
var _last := ""
var _wait := 0.0

func _ready() -> void:
	if Engine.is_editor_hint():
		refresh()
	else:
		set_process(false)
		_launch.call_deferred()

func _launch() -> void:
	var id := TrackCatalog.id_for(scene_file_path)
	if id.is_empty():
		push_error("Save the track as a .tscn scene directly inside res://courses/ before F6.")
		get_tree().quit(1)
		return
	Game.course_id=id
	Game.section_test=section_on_f6
	var cfg := ConfigFile.new()
	if cfg.load("user://track_lab_launch.cfg")==OK:
		if cfg.get_value("launch","course","")==id:
			Game.section_test=bool(cfg.get_value("launch","section",false))
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://track_lab_launch.cfg"))
	if Game.section_test: Game.race_mode="trial"
	get_tree().change_scene_to_file("res://scenes/race.tscn")

func _process(dt: float) -> void:
	if not Engine.is_editor_hint(): return
	_wait += dt
	if _wait < 0.35: return
	_wait=0.0
	var signature := str([checkpoint_spacing,global_transform])
	for c in get_children():
		if c is TrackPoint: signature+=str([c.name,c.position,c.road_width,c.bank_deg,c.left_wall,c.right_wall])
		elif c is TrackBlocker: signature+=str([c.name,c.transform,c.shape,c.size])
		elif c is TrackMarker: signature+=str([c.name,c.position,c.kind])
	if signature != _last:
		_last=signature
		refresh()

func refresh() -> void:
	if is_instance_valid(_preview):
		remove_child(_preview)
		_preview.queue_free()
	geometry=TrackGeometry.new()
	geometry.compile(self)
	if not transform.is_equal_approx(Transform3D.IDENTITY):
		geometry.errors.append("Keep the layout root at identity; move child points instead.")
	if Engine.is_editor_hint():
		_preview=Node3D.new()
		_preview.name="_GeneratedPreview"
		add_child(_preview)
		# Invalid layouts still show source handles; no invalid road collision/mesh.
		if geometry.n>0 and geometry.right.size()==geometry.n:
			var mats := [Color(0.25,0.30,0.36),Color(0.39,0.42,0.44),Color(0.9,0.86,0.55)]
			for chunk in geometry.mesh_chunks():
				for i in 3:
					_show_mesh(chunk[i],mats[i])
			for b in geometry.blockers:
				var mi := _show_mesh(TrackGeometry.blocker_mesh(b),Color(1,0.48,0.13))
				mi.transform=Transform3D(b.basis,b.position+Vector3.UP*b.size.y*0.5)
			_gate(geometry.start_s,Color(0.25,1,0.48),"START")
			for i in geometry.checkpoints.size(): _gate(geometry.checkpoints[i],Color(0.35,0.8,1),"CP %d" % (i+1))
			if geometry.section_start>=0: _gate(geometry.section_start,Color(0.9,0.4,1),"TEST START")
			if geometry.section_end>=0: _gate(geometry.section_end,Color(0.9,0.4,1),"TEST END")
		for child in get_children():
			if child is TrackPoint or child is TrackBlocker or child is TrackMarker:
				var m := SphereMesh.new()
				m.radius=2.0
				m.height=4.0
				var mi := _show_mesh(m,Color(0.2,0.85,1) if child is TrackPoint else Color(1,0.55,0.2))
				mi.position=child.position+Vector3.UP*3
				_label(child.name,child.position+Vector3.UP*7,Color.WHITE)
		update_configuration_warnings()

func _show_mesh(mesh: Mesh, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh=mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color=color
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override=mat
	_preview.add_child(mi)
	return mi

func _label(title: String,p: Vector3,color: Color) -> void:
	var l := Label3D.new()
	l.text=title
	l.font_size=48
	l.pixel_size=0.12
	l.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate=color
	_preview.add_child(l)
	l.position=p

func _gate(s: float,color: Color,title: String) -> void:
	var i := geometry.idx(s)
	var m := BoxMesh.new()
	m.size=Vector3(geometry.widths[i],0.18,0.8)
	var mi := _show_mesh(m,color)
	mi.transform=Transform3D(Basis.looking_at(geometry.tan[i],geometry.up[i]),geometry.pos[i]+geometry.up[i]*0.3)
	_label(title,geometry.pos[i]+geometry.up[i]*12,color)

func _get_configuration_warnings() -> PackedStringArray:
	if geometry==null: return PackedStringArray()
	return PackedStringArray(geometry.errors+geometry.warnings)
