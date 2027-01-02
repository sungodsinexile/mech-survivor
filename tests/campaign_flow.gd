extends Node
## Launch the scene with -- --demo. Use a disposable slot, never the player's campaign.
const PATH = "user://campaign_flow_probe.json"
var failed := 0

func check(label: String, ok: bool) -> void:
	if not ok: failed += 1
	print("PASS " if ok else "FAIL ",label)

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	go.call_deferred()

func wait_frames() -> void:
	for i in 5: await get_tree().process_frame

func layout_check() -> void:
	await wait_frames()
	var ui = Campaign.menu
	print(ui.page," sheet ",ui.sheet.size," actions ",ui.actions.size)
	check("layout "+ui.page,ui.sheet.size.y<440 and ui.actions.size.y<435 and ui.sheet.size.x<=696 and ui.actions.size.x<=318 and ui.get_viewport().gui_get_focus_owner()!=null)

func tap(index: JoyButton) -> void:
	for down in [true,false]:
		var input := InputEventJoypadButton.new()
		input.button_index = index
		input.pressed = down
		Input.parse_input_event(input)
		await wait_frames()

func go() -> void:
	if "--demo" not in OS.get_cmdline_user_args():
		get_tree().quit(1)
		return
	Campaign.save_path = PATH
	if FileAccess.file_exists(PATH): DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	get_tree().current_scene = null
	get_tree().change_scene_to_file("res://scenes/race.tscn")
	await wait_frames()
	var ui = Campaign.menu
	check("demo title",Campaign.active and ui.page=="title")
	await layout_check()
	await tap(JOY_BUTTON_DPAD_DOWN)
	await tap(JOY_BUTTON_A)
	check("controller navigates to help",ui.page=="help")
	await tap(JOY_BUTTON_B)
	check("controller back",ui.page=="title")
	for screen in ["help","settings","frame"]:
		ui.show_page(screen)
		await layout_check()
		ui.back()
	for frame in ["light","heavy","medium"]:
		Campaign.start(frame)
		await layout_check()
		ui.show_page("livery")
		await layout_check()
		await tap(JOY_BUTTON_DPAD_RIGHT)
		check("paint saves "+frame,Campaign.Storage.read(PATH).livery.paint.shell=="Ivory")
		check("paint isolated",ui.workshop_model.mat_shell.albedo_color.is_equal_approx(Color("fff0c9")) and RigFrames.of(frame).colors.shell != Color("fff0c9"))
		for n in 3: await tap(JOY_BUTTON_DPAD_DOWN)
		await tap(JOY_BUTTON_DPAD_LEFT)
		check("pilot suit saved "+frame,Campaign.Storage.read(PATH).livery.paint.suit=="Graphite" and ui.workshop_model.mat_suit.albedo_color.is_equal_approx(Color("292d38")))
		await tap(JOY_BUTTON_DPAD_DOWN)
		await tap(JOY_BUTTON_A)
		await layout_check()
		var points := sticker_visibility(ui.workshop_model,ui.preview.get_child(0))
		check("rear sticker visible on %s (%d/15)"%[frame,points],points>=13)
		check("unaffordable preview "+frame, ui.purchase.disabled and Campaign.run.s.livery.owned.is_empty() and ui.workshop_model.find_child("NumberSticker",true,false)!=null)
		await tap(JOY_BUTTON_B)
		check("back to garage",ui.page=="garage")
	ui.show_page("calendar")
	await layout_check()
	ui.back()
	var s := Campaign.run.s
	var c: Dictionary = s.config
	var ship := TrackCatalog.id_for("res://courses/Shipyard (1st level).tscn")
	var i := 0
	for id in ["ridgeline","descent",ship]:
		for mode in ["trial","pack"]:
			var event := {"id":id,"title":c.courses[id].title,"laps":c.courses[id].laps,"mode":mode,
				"payout":c.prizes[i%3] if mode=="pack" else c.medals[i%3],"targets":[] if mode=="pack" else c.targets[id]}
			s.schedule[i/3][i%3] = event
			Campaign.decide("start" if i%3==0 else "continue")
			await wait_frames()
			var r = Campaign.race
			check("launch "+id+mode,r!=null and not Campaign.launching and Game.course_id==id and Game.race_mode==mode and not DevMenu.visible)
			if not r:
				get_tree().quit(1)
				return
			if i==1:
				check("suit and number sticker survive reload into race",r.player.model.mat_shell.albedo_color.is_equal_approx(Color("fff0c9")) and r.player.model._part["pelvis"].has_node("NumberSticker") and r.player.model.mat_suit.albedo_color.is_equal_approx(Color("292d38")))
				check("rivals unchanged",r.pack.rivals.all(func(m):return m.model.find_child("NumberSticker",true,false)==null))
			check("correct field",r.pack.rivals.size()==5 if mode=="pack" else r.pack==null)
			await tap(JOY_BUTTON_START)
			check("Start pauses without retry",get_tree().paused and Campaign.race==r)
			await layout_check()
			await tap(JOY_BUTTON_A)
			check("pad resume",not get_tree().paused)
			r.count_t = 0.001
			await wait_frames()
			for lap in event.laps:
				check("running",r.state=="run")
				r._finish_lap()
			check("finite finish",r.state=="finished")
			await layout_check()
			check("automatic telemetry",s.results.size()==i+1 and s.results.back().race.has("telemetry"))
			if i==0:
				ui.show_page("livery")
				ui.cycle_option(1,"design")
				await layout_check()
				ui.purchase.pressed.emit()
				check("purchase uses night winnings",s.sticker_bill==25 and Campaign.run.available()==95 and Campaign.run.net()==95)
				ui.cycle_option(-1,"design")
				ui.purchase.pressed.emit()
				check("factory digits uncovered",not ui.workshop_model._part["pelvis"].has_node("NumberSticker"))
				ui.cycle_option(1,"design")
				ui.purchase.pressed.emit()
				check("owned design reusable",s.sticker_bill==25 and s.livery.owned.size()==1)
				ui.back()
				await layout_check()
				check("back to decision",ui.page=="decision")
			if i==2: check("sticker receipt",s.nights[0].stickers==25 and s.balance==555)
			Campaign.run.s = Campaign.Storage.read(PATH)
			s = Campaign.run.s
			check("save boundary",s.phase==ui.page)
			if s.phase=="night": Campaign.advance()
			i += 1
	for day in 3:
		Campaign.run.decide("start")
		Campaign.run.finish({"place":1,"time":90,"crashes":0,"deaths":5,"armor":0})
		Campaign.advance()
	await layout_check()
	check("summary",ui.page=="summary" and s.totals.entered==9)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	get_tree().quit(1 if failed else 0)

# Test line of sight against the articulated model without needing a GPU.
func sticker_visibility(model: RacerModel, camera: Camera3D) -> int:
	var mark := model.find_child("NumberSticker",true,false).get_node("Artwork") as Sprite3D
	var triangles := PackedVector3Array()
	for part in model.find_children("*","MeshInstance3D",true,false):
		if not part.has_meta("no_style") and part.mesh:
			triangles.append_array(part.global_transform * part.mesh.get_faces())
	var visible := 0
	for x in [-0.22,-0.11,0.0,0.11,0.22]:
		for y in [-0.10,0.0,0.10]:
			var target := mark.global_transform * Vector3(x,y,0)
			var blocked := false
			for i in range(0,triangles.size(),3):
				if Geometry3D.segment_intersects_triangle(camera.global_position,target,triangles[i],triangles[i+1],triangles[i+2])!=null:
					blocked = true
					break
			if not blocked: visible += 1
	return visible
