@tool
class_name TrackLayout
extends Node3D
## Save this scene under res://courses/. Children are the editable source; preview is transient.
## The Track Lab dock edits everything below with plainer labels; see docs/TRACK_DESIGNER.md.

## Sent after every rebuild of the road, so the dock and its map can redraw.
signal rebuilt

## Optional V2 flyby before the grid countdown. Section runs bypass it.
@export var opening_moment: RaceMoment
## Name shown in the game's course menu. The file name is separate.
@export var display_name := "New experiment"
## Metres between automatic checkpoints. Manual checkpoints take precedence.
@export_range(60.0,250.0,5.0) var checkpoint_spacing := 120.0
## Fill in around manual gates and scan open ground on world-boundary A to B courses.
@export var hybrid_checkpoints := false
## F6 runs the test section instead of the whole track.
@export var section_on_f6 := false
## V1 keeps old tracks exactly as they were. Every Track Lab tool needs V2.
@export_enum("V1 compatibility:1", "V2 geometry:2") var geometry_version := 1
## On: the last road point joins the first, and races run in laps. Off: the road has two ends.
@export var closed_circuit := true
## Open roads only. On: an A to B race with a start, checkpoints and a finish.
## Off: a test road, which only runs as a solo section.
@export var race_to_finish := false
## Round off the road wherever two stretches meet at an angle. Without it a kink sharper than
## about 5° folds the road and the track cannot be driven. On for tracks made in Track Lab.
@export var round_sharp_joins := false
@export_group("Surface")
## Look of the whole road, such as res://materials/surfaces/drone_deck.tres. Empty keeps the
## standard road. A road point can use a different one for the stretch after it.
@export var road_surface: ShaderMaterial
## Color of the whole road. Fully transparent keeps the surface's own color.
@export var road_color := Color(0,0,0,0)
## Depth of the slab under the road in metres (V2). 0 is a thin sheet you can't see from below.
## Looks only: machines still collide with the top alone.
@export_range(0.0,10.0,0.1) var road_thickness := 1.5
@export_group("Race experiments")
@export var wall_brace := false
@export_group("World boundaries (V2)")
## Use world-space bounds instead of resetting below the reference road.
@export var world_boundaries := false
## Absolute world Y below which any racer resets (water or abyss).
@export var world_reset_y := -100.0
## Extra gate width on EACH side of the guide, not extra driveable road.
@export_range(0.0,500.0,1.0) var gate_extra_width := 20.0
@export_range(0.0,500.0,1.0) var gate_below := 80.0
@export_range(1.0,500.0,1.0) var gate_above := 80.0
@export_group("Section experiment (V2)")
## Speed the machine already has when a test section starts.
@export_range(0.0,500.0,1.0,"or_greater") var section_speed_kmh := 0.0
## Boost energy at the start of a test section: 0 is empty, 1 is full.
@export_range(0.0,1.0,0.05) var section_charge_fraction := 1.0
@export_group("Preview")
## Draw lines pointing straight out of the road surface, to check banking.
@export var show_surface_normals := false
var geometry: TrackGeometry
var _preview: Node3D
# Editor session only. Toggling this must not recompile the road or dirty the scene.
var _point_marks: Node3D
var point_marks_visible := false:
	set(value):
		point_marks_visible = value
		if is_instance_valid(_point_marks): _point_marks.visible = value
var _floor_tiles: MeshInstance3D
var _last := ""
var _wait := 0.0
var _rebuild_seconds := 0.0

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
			if cfg.get_value("launch","rivals",false): Game.race_mode="pack"
			if cfg.has_section_key("launch","preview"):
				Game.set_meta("moment_preview",cfg.get_value("launch","preview"))
			if cfg.has_section_key("launch","from_s"):
				Game.drive_from={"course":id,"s":cfg.get_value("launch","from_s"),"speed_kmh":cfg.get_value("launch","speed_kmh",0.0)}
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://track_lab_launch.cfg"))
	if Game.section_test: Game.race_mode="trial"
	get_tree().change_scene_to_file("res://scenes/race.tscn")

func _process(dt: float) -> void:
	if not Engine.is_editor_hint(): return
	_wait += dt
	# Follow edits closely on a normal track, and back off when one takes long to rebuild.
	if _wait < maxf(0.12,_rebuild_seconds*4.0): return
	_wait=0.0
	var signature := str([opening_moment,road_surface,road_color,road_thickness,checkpoint_spacing,hybrid_checkpoints,global_transform,geometry_version,closed_circuit,race_to_finish,round_sharp_joins,section_speed_kmh,section_charge_fraction,show_surface_normals,world_boundaries,world_reset_y,gate_extra_width,gate_below,gate_above])
	for c in get_children():
		if c is TrackPoint: signature+=str([c.name,c.position,c.road_width,c.bank_deg,c.left_wall,c.right_wall,c.road_surface,c.road_color,c.moment,c.v2_properties()])
		elif c is TrackBlocker: signature+=str([c.name,c.transform,c.shape,c.size])
		elif c is TrackMarker: signature+=str([c.name,c.position,c.kind,c.gate_settings()])
		elif c is TrackResetVolume: signature+=str([c.name,c.transform,c.size])
		elif c != _preview:
			for piece in KitPiece.all_under(c):
				if piece.obstacle and not Mover.moves(piece,self): signature+=str(piece.block_in(self))
	if signature != _last:
		_last=signature
		refresh()

func refresh() -> void:
	var started := Time.get_ticks_msec()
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
		# A track with a problem still draws, in red, so you can see what you are fixing. It cannot be
		# driven until the problem is gone: the race refuses any layout with errors.
		if geometry.n>0 and geometry.right.size()==geometry.n:
			var mats := [Color(0.25,0.30,0.36),Color(0.39,0.42,0.44),Color(0.9,0.86,0.55)]
			if not geometry.errors.is_empty(): mats=[Color(0.62,0.20,0.18),Color(0.45,0.22,0.20),Color(1.0,0.45,0.35)]
			for chunk in geometry.mesh_chunks():
				for i in 3:
					var shown := _show_mesh(chunk[i],mats[i])
					# Real surfaces in the editor too. A track with a problem still draws red.
					if i==0 and chunk.size()>3 and geometry.errors.is_empty(): TrackRoadMesh.dress(shown,chunk[3],shown.material_override)
				if chunk.size()>4 and chunk[4]!=null: _show_mesh(chunk[4],mats[1].darkened(0.35))
			for b in geometry.blockers:
				if b.has("kit"): continue
				var mi := _show_mesh(TrackGeometry.blocker_mesh(b),Color(1,0.48,0.13))
				mi.transform=Transform3D(b.basis,b.position+Vector3.UP*b.size.y*0.5)
			# Only road, barriers and obstacle geometry belong in cinematic previews.
			for surface in _preview.get_children(): surface.set_meta("stage_surface",true)
			for zone in geometry.reset_volumes:
				var wire := BoxMesh.new()
				wire.size=zone.size
				var marker := _show_mesh(wire,Color(1.0,0.18,0.18,0.17))
				marker.transform=zone.transform
				(marker.material_override as StandardMaterial3D).transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
				_label("RESET",zone.transform.origin,Color(1.0,0.25,0.25))
			if show_surface_normals and geometry.version==2:
				var lines:=ImmediateMesh.new()
				lines.surface_begin(Mesh.PRIMITIVE_LINES)
				for i in range(0,geometry.n,8):
					for side in [-0.75,0.0,0.75]:
						var p:=geometry.edge(i,side)
						lines.surface_add_vertex(p)
						lines.surface_add_vertex(p+geometry.up[i]*3)
				lines.surface_end()
				_show_mesh(lines,Color.CYAN)
			if geometry.closed: _gate(geometry.start_s,Color(0.25,1,0.48),"START / FINISH")
			elif geometry.finish_s>=0.0:
				_gate(geometry.start_s,Color(0.25,1,0.48),"START")
				_gate(geometry.finish_s,Color(1,0.35,0.35),"FINISH")
			for i in geometry.checkpoints.size(): _gate(geometry.checkpoints[i],Color(0.35,0.8,1),"CP %d" % (i+1),17)
			if geometry.section_start>=0: _gate(geometry.section_start,Color(0.9,0.4,1),"TEST START")
			if geometry.section_end>=0: _gate(geometry.section_end,Color(0.9,0.4,1),"TEST END")
			_direction_arrows()
			_flight_lines()
			_open_lanes()
		_point_marks = Node3D.new()
		_preview.add_child(_point_marks)
		_point_marks.visible = point_marks_visible
		var point_number := 0
		for child in get_children():
			if child is TrackPoint:
				point_number+=1
				var cue: String = child.cue_label()
				if cue.is_empty():
					_dot(child.position,Color(0.2,0.85,1),0.012,_point_marks)
					_label(str(point_number),child.position,Color.WHITE,Vector2(0,26),18,_point_marks)
				else:
					_dot(child.position,child.cue_color(),0.016,_point_marks)
					_label("%d  •  %s" % [point_number,cue],child.position,child.cue_color(),Vector2(0,32),20,_point_marks)
			elif child is TrackBlocker or child is TrackMarker:
				_dot(child.position,Color(1,0.55,0.2),0.014)
		update_configuration_warnings()
	_rebuild_seconds=(Time.get_ticks_msec()-started)/1000.0
	rebuilt.emit()

func _show_mesh(mesh: Mesh, color: Color, parent: Node3D = _preview) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh=mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color=color
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override=mat
	parent.add_child(mi)
	return mi

## Text that stays the same size on screen however far away the camera is.
func _label(title: String,p: Vector3,color: Color,offset := Vector2.ZERO,text_size := 30,parent: Node3D = _preview) -> void:
	var l := Label3D.new()
	l.text=title
	l.font_size=text_size
	l.outline_size=10
	l.pixel_size=0.0011
	l.fixed_size=true
	l.no_depth_test=true
	l.offset=offset
	l.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate=color
	parent.add_child(l)
	l.position=p

## A round marker, also the same size on screen from any distance.
func _dot(p: Vector3,color: Color,size: float,parent: Node3D = _preview) -> void:
	var quad := QuadMesh.new()
	quad.size=Vector2.ONE*size
	var mi := _show_mesh(quad,color,parent)
	var mat := mi.material_override as StandardMaterial3D
	mat.albedo_texture=_round_texture()
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	mat.fixed_size=true
	mat.no_depth_test=true
	mi.position=p
	mi.extra_cull_margin=4000.0

static var _round: GradientTexture2D
static func _round_texture() -> Texture2D:
	if _round==null:
		var g := Gradient.new()
		g.offsets=PackedFloat32Array([0.0,0.70,0.74,0.94,1.0])
		g.colors=PackedColorArray([Color.WHITE,Color.WHITE,Color(0.05,0.07,0.1),Color(0.05,0.07,0.1),Color(0.05,0.07,0.1,0)])
		_round=GradientTexture2D.new()
		_round.gradient=g
		_round.fill=GradientTexture2D.FILL_RADIAL
		_round.fill_from=Vector2(0.5,0.5)
		_round.fill_to=Vector2(1.0,0.5)
	return _round

## Where a machine flies over each gap: orange only just makes it, white leaves flat out.
func _flight_lines() -> void:
	for gap in geometry.gaps:
		for speed: float in [minf(gap.speed,TrackGeometry.JUMP_TOP_SPEED),TrackGeometry.JUMP_TOP_SPEED]:
			var path := TrackEdit.flight_path(geometry,gap,speed)
			if path.size()<2: continue
			var lines := ImmediateMesh.new()
			lines.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
			for p in path: lines.surface_add_vertex(p+Vector3.UP*0.5)
			lines.surface_end()
			var flat_out := is_equal_approx(speed,TrackGeometry.JUMP_TOP_SPEED)
			_show_mesh(lines,Color.WHITE if flat_out else Color(1.0,0.6,0.15))
		if is_finite(gap.speed): _label("%d km/h" % roundi(gap.speed*3.6),geometry.pos[geometry.idx(gap.s0-0.5)],Color(1.0,0.6,0.15),Vector2(0,80),20)

## The guide lane over open ground: both edges, and a rung across every 20 m.
func _open_lanes() -> void:
	if geometry.open_stretches.is_empty(): return
	var lines := ImmediateMesh.new()
	lines.surface_begin(Mesh.PRIMITIVE_LINES)
	var rung := maxi(1,roundi(20.0/(geometry.length/geometry.n)))
	for i in geometry.n:
		var j := (i+1)%geometry.n
		if not (geometry.is_open_sample(i) and geometry.is_open_sample(j)) or (j==0 and not geometry.closed): continue
		for side: float in [-1.0,1.0]:
			lines.surface_add_vertex(geometry.edge(i,side)+Vector3.UP*0.3)
			lines.surface_add_vertex(geometry.edge(j,side)+Vector3.UP*0.3)
		if i%rung==0:
			lines.surface_add_vertex(geometry.edge(i,-1.0)+Vector3.UP*0.3)
			lines.surface_add_vertex(geometry.edge(i,1.0)+Vector3.UP*0.3)
	lines.surface_end()
	_show_mesh(lines,Color(0.3,0.95,0.8))
	# Kept ready and only given a mesh later. Adding a node while the selection is changing makes the
	# editor jump back to whatever was selected before.
	_floor_tiles=_show_mesh(null,Color.WHITE)
	var mat := _floor_tiles.material_override as StandardMaterial3D
	mat.vertex_color_use_as_albedo=true
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED

## Tiles on the lane for what a scan found: green to drive on, amber near an edge, red blocked.
## Nothing is drawn where there is no floor. Gone again at the next rebuild.
func show_floor(ground: LaneFloor) -> void:
	hide_floor()
	if not is_instance_valid(_floor_tiles) or ground==null: return
	var tiles := ImmediateMesh.new()
	tiles.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	for grid in ground.stretches:
		for row in int(grid.rows):
			var s: float = grid.s0+row*float(grid.step)
			var i := geometry.idx(fposmod(s,geometry.length) if geometry.closed else s)
			var along := TrackPathV2.flat(geometry.tangents[i]).normalized()*float(grid.step)*0.38
			var across := TrackPathV2.flat(geometry.right[i]).normalized()*geometry.widths[i]/(int(grid.cols)-1)*0.38
			for col in int(grid.cols):
				var state: int = grid.state[row*int(grid.cols)+col]
				if state>=LaneFloor.NOTHING: continue
				any=true
				var at := geometry.edge(i,2.0*col/(int(grid.cols)-1)-1.0)
				at.y=grid.y[row*int(grid.cols)+col]+0.15
				if col==grid.route[row] and state==LaneFloor.CLEAR:
					tiles.surface_set_color(Color(0.0,0.85,1.0,0.95))
				else:
					tiles.surface_set_color([Color(0.25,0.95,0.45,0.45),Color(1.0,0.75,0.2,0.45),Color(1.0,0.25,0.2,0.55)][mini(state, 2)])
				for corner in [-along-across,along-across,along+across,-along-across,along+across,-along+across]: tiles.surface_add_vertex(at+corner)
	if not any:
		tiles.surface_add_vertex(Vector3.ZERO)
		tiles.surface_add_vertex(Vector3.ZERO)
		tiles.surface_add_vertex(Vector3.ZERO)
	tiles.surface_end()
	_floor_tiles.mesh=tiles

func hide_floor() -> void:
	if is_instance_valid(_floor_tiles) and _floor_tiles.mesh!=null: _floor_tiles.mesh=null

## Reads what is under the open stretches as they stand now. The same scan the race does.
func read_floor() -> LaneFloor:
	if geometry==null or geometry.open_stretches.is_empty() or geometry.right.size()!=geometry.n: return null
	var ground := LaneFloor.new(geometry)
	ground.scan(get_world_3d().direct_space_state)
	return ground

## Changes whenever something in the scene moves. Cheap enough to ask a few times a second.
func scenery_signature() -> int:
	var parts := []
	_collect_scenery(self,parts)
	return hash(parts)

func _collect_scenery(node: Node, parts: Array) -> void:
	for child in node.get_children():
		if child==_preview or child.owner!=self: continue
		if child is Node3D and not child is TrackMarker: parts.append(child.transform)
		if child is FreeformTerrain: parts.append(child._signature)
		_collect_scenery(child,parts)

## Chevrons on the road, pointing the way the race runs.
func _direction_arrows() -> void:
	var lines := ImmediateMesh.new()
	lines.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := maxi(1,roundi(40.0/(geometry.length/geometry.n)))
	for i in range(step >> 1,geometry.n,step):
		if geometry.is_gap_sample(i): continue
		var at := geometry.pos[i]+geometry.up[i]*0.25
		var forward := geometry.tangents[i]
		var side := geometry.right[i]
		for sign_x: float in [-1.0,1.0]:
			var tip := at+forward*3.0
			var tail := at+side*sign_x*3.5-forward*1.5
			for p in [tip,tail,tail-forward*2.0,tip,tail-forward*2.0,tip-forward*2.0]: lines.surface_add_vertex(p)
	lines.surface_end()
	var mi := _show_mesh(lines,Color(0.62,0.70,0.76))
	(mi.material_override as StandardMaterial3D).cull_mode=BaseMaterial3D.CULL_DISABLED

func _gate(s: float,color: Color,title: String,label_size := 26) -> void:
	var i := geometry.idx(s)
	if geometry.world_boundaries and not title.begins_with("TEST"):
		var custom: Dictionary = geometry.custom_gates.get(i,{}) if title.begins_with("CP ") else {}
		var front := Vector3(geometry.tangents[i].x,0,geometry.tangents[i].z).normalized()
		if front.length_squared()>0.01:
			var side := front.cross(Vector3.UP).normalized()
			var half := geometry.widths[i]*0.5+geometry.gate_extra_width
			var low := geometry.pos[i]-Vector3.UP*geometry.gate_below
			var high := geometry.pos[i]+Vector3.UP*geometry.gate_above
			if not custom.is_empty():
				side=custom.basis.x
				half=custom.half
				low=custom.origin-Vector3.UP*float(custom.below)
				high=custom.origin+Vector3.UP*float(custom.above)
			var corners := [low-side*half,low+side*half,high+side*half,high-side*half]
			var wire := ImmediateMesh.new()
			wire.surface_begin(Mesh.PRIMITIVE_LINES)
			for k in 4:
				wire.surface_add_vertex(corners[k])
				wire.surface_add_vertex(corners[(k+1)%4])
			wire.surface_end()
			_show_mesh(wire,color)
			if not custom.is_empty():
				_label(title,high,color,Vector2.ZERO,label_size)
				if geometry.in_open(s):
					var target := geometry.pos[i]+geometry.right[i]*float(custom.side)
					_dot(target,Color.ORANGE,0.016)
					_label("RESET TARGET",target,Color.ORANGE,Vector2(0,24),15)
				return
	var m := BoxMesh.new()
	m.size=Vector3(geometry.widths[i],0.18,0.8)
	var mi := _show_mesh(m,color)
	mi.transform=Transform3D(Basis.looking_at(geometry.tangents[i],geometry.up[i]),geometry.pos[i]+geometry.up[i]*0.3)
	_label(title,geometry.pos[i]+geometry.up[i]*8,color,Vector2.ZERO,label_size)

func _get_configuration_warnings() -> PackedStringArray:
	if geometry==null: return PackedStringArray()
	return PackedStringArray(geometry.errors+geometry.solo_errors+geometry.pack_errors+geometry.section_errors+geometry.warnings)
