@tool
extends VBoxContainer
## Keep the editable cameras in local space. Move a disposable backdrop instead,
## so saving or copying a scene never bakes the track's transforms into its pivots.
const STAGE := preload("res://cinematics/stage.gd")
const Lighting = preload("res://cinematics/lighting.gd")
var lighting: Lighting
var path := ""
var source := ""
var frames := {}
var origin := Transform3D.IDENTITY
var backdrop: Node3D
var monitor := SubViewport.new()
var lens := Camera3D.new()
var status := Label.new()
var image := TextureRect.new()
var choose := Button.new()
var active: Camera3D

func _ready() -> void:
	hide()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status)
	monitor.size = Vector2i(640,360)
	monitor.render_target_update_mode = SubViewport.UPDATE_DISABLED
	monitor.gui_disable_input = true
	add_child(monitor)
	monitor.add_child(lens)
	lens.current = true
	var aspect := AspectRatioContainer.new()
	aspect.ratio = 16.0/9.0
	aspect.custom_minimum_size.y = 160 * EditorInterface.get_editor_scale()
	add_child(aspect)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.texture = monitor.get_texture()
	aspect.add_child(image)
	choose.text = "Select shot camera"
	choose.pressed.connect(func() -> void:
		if is_instance_valid(active):
			EditorInterface.get_selection().clear()
			EditorInterface.get_selection().add_node(active))
	add_child(choose)
	var timeline := Button.new()
	timeline.text = "Select AnimationPlayer"
	timeline.pressed.connect(func() -> void:
		var root := EditorInterface.get_edited_scene_root()
		if root and root.has_node("AnimationPlayer"):
			EditorInterface.get_selection().clear()
			EditorInterface.get_selection().add_node(root.get_node("AnimationPlayer")))
	add_child(timeline)

func clear() -> void:
	lighting = null
	if is_instance_valid(backdrop): backdrop.free()
	backdrop = null
	frames.clear()
	path = ""
	active = null
	monitor.render_target_update_mode = SubViewport.UPDATE_DISABLED
	monitor.world_3d = null

func _exit_tree() -> void:
	clear()

func capture(track: TrackLayout, point: TrackPoint, scene_path: String) -> bool:
	var data := track.geometry
	if not data or data.version != 2 or data.n < 2 or not data.errors.is_empty(): return false
	clear()
	path = scene_path
	source = track.display_name
	for key in data.moment_stations:
		frames[key] = _frame(data,data.moment_stations[key])
	if data.finish_s >= 0: frames["@finish"] = _frame(data,data.finish_s)
	var start := data.start_s+6.0
	if point: start = data.moment_stations.get(str(point.name),start)
	origin = _frame(data,start)
	origin.basis = Basis.looking_at(-origin.basis.z.slide(Vector3.UP).normalized())
	origin.origin += data.up[data.idx(start)]
	backdrop = Node3D.new()
	backdrop.name = "_MomentBackdrop"
	for sun in track.find_children("*","DirectionalLight3D",true,false):
		if not sun.is_visible_in_tree(): continue
		var light := DirectionalLight3D.new()
		light.transform = sun.global_transform
		light.light_color = sun.light_color
		light.light_energy = sun.light_energy
		light.shadow_enabled = sun.shadow_enabled
		light.directional_shadow_max_distance = sun.directional_shadow_max_distance
		light.directional_shadow_mode = sun.directional_shadow_mode
		light.light_volumetric_fog_energy = sun.light_volumetric_fog_energy
		backdrop.add_child(light)
	for source_world in track.find_children("*","WorldEnvironment",true,false):
		if not source_world.environment: continue
		var world := WorldEnvironment.new()
		world.environment = Lighting.local_environment(source_world.environment)
		backdrop.add_child(world)
		break
	if point: Lighting.restore(backdrop,data,start,false)
	var moment: RaceMoment = point.moment if point else data.opening_moment
	if moment and moment.animate_lighting:
		lighting = Lighting.new()
		lighting.capture(backdrop)
	for node in track.find_children("*","GeometryInstance3D",true,false):
		if not node.is_visible_in_tree(): continue
		var visual: GeometryInstance3D
		if node is MeshInstance3D and node.mesh:
			# Discard Track Lab wire gates, direction helpers, dots and reset volumes.
			if node.get_parent() == track._preview and not node.has_meta("stage_surface"): continue
			var piece := MeshInstance3D.new()
			piece.mesh = node.mesh
			for i in node.get_surface_override_material_count():
				piece.set_surface_override_material(i,node.get_surface_override_material(i))
			visual = piece
		elif node is MultiMeshInstance3D and node.multimesh:
			var repeated := MultiMeshInstance3D.new()
			repeated.multimesh = node.multimesh
			visual = repeated
		else: continue
		visual.material_override = node.material_override
		visual.material_overlay = node.material_overlay
		visual.transform = node.global_transform
		backdrop.add_child(visual)
	return true

static func _frame(data: TrackGeometry, s: float) -> Transform3D:
	var f := fposmod(s,data.length)/data.length*data.n if data.closed else clampf(s/data.length,0,1)*(data.n-1)
	var i := mini(int(f),data.n-1)
	var j := (i+1)%data.n if data.closed else mini(i+1,data.n-1)
	var forward := data.tangents[i].lerp(data.tangents[j],f-i).normalized()
	return Transform3D(Basis.looking_at(forward),data.pos[i].lerp(data.pos[j],f-i))

## Backward seeks can leave discrete properties on the previously visited
## camera. Read the cut at the playhead without writing to the animated scene.
static func _shot(stage: Node3D) -> String:
	var player := stage.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if not player or player.assigned_animation != "play": return stage.shot
	var clip := player.get_animation("play")
	var cuts := clip.find_track(NodePath(".:shot"),Animation.TYPE_VALUE)
	if cuts < 0 or not clip.track_is_enabled(cuts): return stage.shot
	var time := player.current_animation_position
	for key in range(clip.track_get_key_count(cuts)-1,-1,-1):
		if clip.track_get_key_time(cuts,key) <= time + 0.00001:
			return clip.track_get_key_value(cuts,key)
	return stage.shot

func _process(_dt: float) -> void:
	var stage := EditorInterface.get_edited_scene_root() as Node3D
	visible = stage != null and stage.get_script() == STAGE
	if not visible or stage.scene_file_path != path or not is_instance_valid(backdrop):
		if monitor.world_3d: monitor.world_3d = null
		monitor.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if visible:
			status.text = "Open the course and choose Edit scene in Track Lab to load its scenery."
			image.get_parent().hide()
			choose.hide()
		return
	if not backdrop.get_parent():
		stage.add_child(backdrop,false,Node.INTERNAL_MODE_BACK)
	if lighting:
		var player := stage.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if player and player.assigned_animation == "play":
			lighting.sample(stage,player.get_animation("play"),player.current_animation_position)
		else:
			lighting.sample(stage,null,0.0)
	var shot := _shot(stage)
	active = stage.get_node_or_null(shot) as Camera3D
	choose.visible = active != null
	image.get_parent().visible = active != null
	if not active:
		status.text = "Missing camera for shot " + shot
		return
	var frame := origin
	var warning := ""
	for key in stage.anchors:
		var pivot := stage.get_node_or_null(key) as Node3D
		if pivot and pivot.is_ancestor_of(active):
			var target: String = stage.anchors[key]
			if frames.has(target):
				frame = frames[target] * (stage.global_transform.affine_inverse()*pivot.global_transform).affine_inverse()
			elif target == "@wall": warning = "@wall finds its spot in the game. Shown on open ground here\n"
			else: warning = "Missing anchor " + target + "\n"
			break
	var placement := frame.affine_inverse()
	if not backdrop.transform.is_equal_approx(placement): backdrop.transform = placement
	status.text = warning + source + "   /   " + shot
	if not is_visible_in_tree():
		monitor.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	if monitor.world_3d != stage.get_world_3d(): monitor.world_3d = stage.get_world_3d()
	monitor.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	lens.global_transform = active.global_transform
	lens.set_perspective(active.fov,active.near,active.far)
	lens.cull_mask = active.cull_mask
	lens.keep_aspect = active.keep_aspect
