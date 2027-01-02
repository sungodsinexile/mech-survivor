extends CanvasLayer
const Run = preload("run.gd")
const Storage = preload("storage.gd")
const Config = preload("default.tres")
const Menu = preload("menu.gd")
var save_path := Storage.PATH
var active := false
var run := Run.new()
var menu
var race
var checkpoint := 0.0
var pending := {}
var notice := ""
var launching := false

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	layer = 45
	set_process(false)
	set_process_input(false)

func begin_scene(scene) -> bool:
	if not active:
		var args := OS.get_cmdline_user_args()
		if Game.race_startup_applied or Game.course_id != "original" or "--dev" in args: return false
		for arg in args:
			if arg.begins_with("--test=") or arg.begins_with("--course="): return false
		if "--demo" not in args and (OS.has_feature("editor") or not args.is_empty()): return false
		active = true
		Game.race_startup_applied = true
		menu = Menu.new()
		add_child(menu)
		menu.host = self
		set_process(true)
		set_process_input(true)
		Input.joy_connection_changed.connect(_pad)
		run.s = Storage.read(save_path)
		if not run.s.is_empty(): Run.Livery.ensure(run.s)
		if run.s.get("phase") == "racing":
			run.finish(run.s.last_sample)
			run.s.erase("last_sample")
			save()
		menu.show_page("title")
		return true
	if launching:
		race = scene
		if run.event().mode == "trial": scene.trial_targets = run.event().targets
		confirm_grid.call_deferred()
		return false
	return true

func export_saved() -> String:
	return Storage.export_report(Storage.read(save_path))

func save() -> bool:
	var error := Storage.write(run.s,save_path)
	if error != OK:
		notice = "Could not save campaign: "+error_string(error)
		return false
	return true

func start(frame: String) -> void:
	var c: Dictionary = Config.snapshot()
	notice = Run.Calendar.validate(c)
	if notice != "":
		menu.show_page("title")
		return
	var previous := run.s
	run.start(c,frame,c.fixed_seed if c.fixed_seed else randi())
	if not save():
		run.s = previous
		menu.show_page("title")
		return
	run.s.decision_seconds = 0.0
	menu.show_page("garage")

func decide(action: String) -> void:
	if launching: return
	pending = run.s.duplicate(true)
	if not run.decide(action,run.s.get("decision_seconds",0.0)): return
	if action == "leave":
		run.s.decision_seconds = 0.0
		if not save(): run.s = pending
		menu.show_page(run.s.phase)
		return
	var e := run.event()
	var c: Dictionary = run.s.config
	notice = Run.Calendar.validate(c)
	if notice != "":
		run.s = pending
		menu.show_page(run.s.phase)
		return
	Game.course_id = e.id
	Game.frame_id = run.s.frame
	Game.race_mode = e.mode
	Game.racer_count = c.racers
	Game.ai_skill = c.ai
	Game.set_rival_frame_preset(c.roster)
	Game.section_test = false
	run.s.last_sample = {"time":0,"place":0,"crashes":0,"deaths":0,"armor":0,"dnf":true}
	launching = true
	menu.clear()
	Game.ui_open = false
	if get_tree().change_scene_to_file("res://scenes/race.tscn") != OK: rollback("Cannot load race.")

func confirm_grid() -> void:
	var e := run.event()
	if Game.course_id != e.id or Game.race_mode != e.mode or race.section_test or (e.mode == "pack" and race.pack.rivals.size()+1 != Game.racer_count):
		rollback("Course or grid unavailable. "+race._course_error)
		return
	run.s.decision_seconds = 0.0
	if not save():
		rollback(notice)
		return
	Run.Livery.apply(race.player.model,run.s)
	pending = {}
	launching = false
	checkpoint = 0

func rollback(message: String) -> void:
	run.s = pending
	notice = message
	launching = false
	unload()

func sample() -> Dictionary:
	var p = race.player
	return {"time":race.run_t,"place":race.pack.position() if race.pack else 0,
		"crashes":p.crashes,"deaths":p.deaths,"armor":p.armor_boost_spent,"dnf":race.state!="finished"}

func _process(dt: float) -> void:
	if launching: return
	if race == null:
		if menu.page in ["garage","decision"] and DisplayServer.window_is_focused():
			run.s.decision_seconds = run.s.get("decision_seconds",0.0)+dt
		return
	if race.state == "finished": settle()
	elif race.run_t >= checkpoint+5:
		checkpoint = race.run_t
		run.s.last_sample = sample()
		save()

func settle(closing := false) -> void:
	if not is_instance_valid(race) or launching: return
	var r := sample()
	if race.telemetry.started():
		var raw: Dictionary = race.telemetry.export_data(race)
		r.telemetry = raw.path.get_file() if raw.ok else raw.message
		if not raw.ok: notice = raw.message
	if run.finish(r):
		run.s.erase("last_sample")
		save()
		if not closing: unload()

func unload() -> void:
	get_tree().paused = false
	race = null
	get_tree().change_scene_to_file("res://scenes/race.tscn")
	menu.show_page(run.s.phase)

func advance() -> void:
	if run.advance():
		save()
		menu.show_page(run.s.phase)

func pause_game() -> void:
	get_tree().paused = true
	menu.show_page("pause")

func resume() -> void:
	menu.clear()
	Game.ui_open = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().paused = false

func _pad(_device: int, connected: bool) -> void:
	if not connected and race != null and not launching and not get_tree().paused: pause_game()
	elif menu.visible: menu.focus_first()

func _notification(what: int) -> void:
	if not active or launching: return
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if race != null:
			settle(true)
		elif not run.s.is_empty(): save()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and race != null and not get_tree().paused:
		pause_game()

func _input(event: InputEvent) -> void:
	if menu.page=="livery" and event is InputEventKey and event.pressed and event.keycode in [KEY_LEFT,KEY_RIGHT]:
		menu.navigate(JOY_BUTTON_DPAD_LEFT if event.keycode==KEY_LEFT else JOY_BUTTON_DPAD_RIGHT)
		get_viewport().set_input_as_handled()
		return
	if launching: return
	if race != null and not get_tree().paused:
		if event.is_action_pressed("menu") or event.is_action_pressed("restart"):
			pause_game()
		elif event.is_action_pressed("cycle_palette") or (event is InputEventKey and event.keycode in [KEY_J,KEY_K,KEY_L]):
			pass
		else: return
	elif event is InputEventJoypadButton and event.button_index in [JOY_BUTTON_A,JOY_BUTTON_B,
			JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT]:
		if event.pressed: menu.navigate(event.button_index)
	elif event.is_action_pressed("menu") or event.is_action_pressed("ui_cancel"):
		menu.back()
	else: return
	get_viewport().set_input_as_handled()
