extends Control
const PAPER = Color("fff6e6")
const INK = Color("14161f")
const CYAN = Color("35e0e6")
const ORANGE = Color("ff963d")
const MUTED = Color("b0bac7")
var FONT = load("res://fonts/BarlowCondensed-Bold.ttf")
const FRAMES = {
	"light":"Quick steering and cheap corrections. Less armor. Keep working the stick to hold your line.",
	"medium":"Balanced steering. Powerful bursts burn charge quickly. Pick your moment.",
	"heavy":"Thick armor and strong sustained thrust. Start turning early and commit."
}
const Livery = preload("livery.gd")
var host
var page := ""
var origin := "title"
var actions: VBoxContainer
var sheet: VBoxContainer
var header: Label
var footer: Label
var canvas: Control
var preview: SubViewport
var focus: Button
var calendar_day := 0
var calendar_slot := 0
var selected := "medium"

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = INK
	add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	canvas = Control.new()
	add_child(canvas)
	resized.connect(layout)
	layout()

func layout() -> void:
	var k := minf(size.x/1152.0,size.y/648.0)
	canvas.scale = Vector2.ONE*k
	canvas.position = (size-Vector2(1152,648)*k)*0.5
	canvas.size = Vector2(1152,648)

func clear() -> void:
	hide()
	for child in canvas.get_children():
		canvas.remove_child(child)
		child.queue_free()
	focus = null
	preview = null
	page = ""

func line(parent: Control, copy: String, points := 24, color := PAPER) -> Label:
	var l := Label.new()
	l.text = copy
	l.add_theme_font_override("font",FONT)
	l.add_theme_font_size_override("font_size",points)
	l.add_theme_color_override("font_color",color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l

func column(x: int,y: int,w: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	canvas.add_child(box)
	box.position = Vector2(x,y)
	box.size.x = w
	box.add_theme_constant_override("separation",8)
	return box

func button(copy: String, action: Callable, disabled := false) -> Button:
	var b := Button.new()
	b.text = "  "+copy
	b.disabled = disabled
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 46
	b.add_theme_font_override("font",FONT)
	b.add_theme_font_size_override("font_size",24)
	for state in ["normal","focus","hover","pressed","disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = CYAN if state in ["focus","hover","pressed"] else Color("242b37")
		style.border_width_left = 5
		style.border_color = ORANGE if state == "focus" else style.bg_color
		b.add_theme_stylebox_override(state,style)
		b.add_theme_color_override("font_"+state+"_color",INK if state in ["focus","hover","pressed"] else MUTED if disabled else PAPER)
	actions.add_child(b)
	b.pressed.connect(action)
	if not focus and not disabled: focus = b
	return b

func focus_first() -> void:
	if is_instance_valid(focus): focus.grab_focus()

func show_page(next: String) -> void:
	if next == "title" and page in ["decision","garage"]: host.save()
	if next in ["help","settings","calendar","livery"] and page != next: origin = page
	clear()
	page = next
	Game.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	show()
	var top := column(44,20,1064)
	line(top,"F R A M E C R O S S     /     219X                                            INDEPENDENT RACING SERIES",20,CYAN)
	header = line(top,"",52)
	var rule := ColorRect.new()
	rule.color = ORANGE
	rule.custom_minimum_size.y = 3
	top.add_child(rule)
	actions = column(44,155,318)
	sheet = column(407,150,696)
	footer = line(column(44,593,1064),"D-PAD / ARROWS     Move          A / CROSS / ENTER     Select          B / CIRCLE / ESC     Back",19,MUTED)
	var s: Dictionary = host.run.s
	match page:
		"title":
			header.hide()
			var logo := TextureRect.new()
			logo.texture = load("res://campaign/wordmark.svg")
			logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
			logo.custom_minimum_size.y = 68
			top.add_child(logo)
			top.move_child(logo,rule.get_index())
			if s.size(): button("Continue",show_page.bind(s.phase))
			button("New Game",show_page.bind("frame"))
			common()
			button("Quit",get_tree().quit)
			model("medium" if s.is_empty() else s.frame)
			line(sheet,"WINNING, OR YOUR MECH?",36,ORANGE)
			line(sheet,"Race for credits. Pay for damage. Decide when to go home.")
		"frame":
			header.text = "SELECT YOUR FRAME"
			for id in FRAMES:
				var b := button(id.to_upper(),host.start.bind(id))
				b.focus_entered.connect(select_frame.bind(id))
				b.mouse_entered.connect(select_frame.bind(id))
				if id == selected: focus = b
			button("Back",show_page.bind("title"))
			line(actions,"One machine for the whole series. Selecting it starts a new save.",21,ORANGE)
			if s.size(): line(actions,"This replaces your current campaign.",21)
		"garage":
			header.text = "GARAGE     /     DAY %02d OF %02d" % [s.day+1,s.config.days]
			button("Start night",host.decide.bind("start"))
			calendar_day = s.day
			calendar_slot = 0
			button("Paint & stickers",show_page.bind("livery"))
			button("Calendar",show_page.bind("calendar"))
			common()
			button("Return to title",show_page.bind("title"))
			line(actions,"Quit mid-race and the night ends.",19,ORANGE)
			model(s.frame,actions,Vector2i(318,76))
			line(sheet,"%s     /     %d INTEGRITY      /      %d CR" % [s.frame.to_upper(),s.integrity,s.balance],32,CYAN)
			line(sheet,"Last night   %+d cr" % s.nights.back().net if s.nights.size() else "Opening night",22,MUTED)
			schedule(s.day)
		"calendar":
			header.text = "CALENDAR     /     DAY %02d" % (calendar_day+1)
			button("Next page",browse.bind(1),calendar_day+1>=s.config.days and calendar_slot+3>=s.config.events)
			button("Previous page",browse.bind(-1),calendar_day<=s.day and calendar_slot==0)
			button("Back",back)
			schedule(calendar_day,calendar_slot)
		"livery": workshop(s)
		"decision","night": results(s)
		"summary": summary(s)
		"help": help()
		"settings": settings()
		"pause":
			header.text = "RACE PAUSED"
			button("Resume",host.resume)
			common()
			button("Retire from tonight",show_page.bind("retire"))
			event_line(host.run.event(),s.slot)
			line(sheet,"Integrity at entry   %d     /     Tonight   %d cr" % [s.integrity,host.run.available()])
			line(sheet,"Retiring forfeits this prize. Earlier prizes and repair bills stand.",22,ORANGE)
		"retire":
			header.text = "END THE NIGHT?"
			button("Resume",host.resume)
			button("Retire without prize",host.settle)
			line(sheet,"You keep earlier earnings and pay for damage through this point.")
	if host.notice != "":
		footer.text = host.notice
		footer.add_theme_color_override("font_color",ORANGE)
		host.notice = ""
	focus_first()

func common() -> void:
	button("How to Play",show_page.bind("help"))
	button("Settings",show_page.bind("settings"))

func back() -> void:
	match page:
		"help","settings","calendar","livery": show_page(origin)
		"frame","summary","garage","decision","night": show_page("title")
		"pause": host.resume()
		"retire": show_page("pause")

func model(id: String, parent = null, dimensions := Vector2i(696,278)) -> RacerModel:
	var view := SubViewportContainer.new()
	view.custom_minimum_size = dimensions
	if parent == null: parent = sheet
	parent.add_child(view)
	preview = SubViewport.new()
	preview.size = dimensions
	preview.own_world_3d = true
	preview.transparent_bg = true
	view.add_child(preview)
	var cam := Camera3D.new()
	preview.add_child(cam)
	cam.position = Vector3(4.5,3.1,-7.3)
	cam.look_at(Vector3(0,2.1,0))
	cam.fov = 43
	cam.environment = Environment.new()
	cam.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	cam.environment.ambient_light_color = Color("adb7d2")
	var light := DirectionalLight3D.new()
	preview.add_child(light)
	light.rotation_degrees = Vector3(-35,145,0)
	light.light_energy = 2.2
	var machine := RacerModel.new()
	machine.still = true
	machine.setup(id)
	preview.add_child(machine)
	if page in ["title","garage","livery"]:
		Livery.apply(machine,host.run.s)
	return machine

func select_frame(id: String) -> void:
	selected = id
	for child in sheet.get_children():
		sheet.remove_child(child)
		child.queue_free()
	model(id)
	line(sheet,id.to_upper(),32,CYAN)
	line(sheet,FRAMES[id])

func browse(delta: int) -> void:
	calendar_slot += delta*3
	if calendar_slot >= host.run.s.config.events:
		calendar_day += 1
		calendar_slot = 0
	elif calendar_slot < 0:
		calendar_day -= 1
		calendar_slot = 3*floori((host.run.s.config.events-1)/3.0)
	show_page("calendar")

func schedule(day: int, start := 0) -> void:
	var events: Array = host.run.s.schedule[day]
	for i in range(start,mini(start+3,events.size())): event_line(events[i],i)
	if events.size()>start+3: line(sheet,"+ %d more events in calendar" % (events.size()-start-3),20)

func event_line(e: Dictionary, slot: int) -> void:
	var mode := "%d RACERS" % host.run.s.config.racers if e.mode=="pack" else "TIME TRIAL"
	var distance := "A TO B" if e.laps == 1 else "%d LAPS" % e.laps
	line(sheet,"%02d    %s    /    %s    /    %s" % [slot+1,e.title,mode,distance],25,ORANGE)
	var p: Array = e.payout
	if e.mode == "pack":
		var parts := PackedStringArray()
		for i in int(host.run.s.config.racers): parts.append(str(int(p[i])) if i<p.size() else "0")
		line(sheet,"By place    "+ "   /   ".join(parts)+" cr",22)
	else:
		var parts := PackedStringArray()
		for i in 3: parts.append("%s %.3fs   %d" % [["Gold","Silver","Bronze"][i],e.targets[i],p[i]])
		line(sheet,"    ".join(parts)+"    Finish %d cr" % p[3],22)

func results(s: Dictionary) -> void:
	var row: Dictionary = s.results.back()
	var r: Dictionary = row.race
	header.text = "DAY %02d    /    %s    /    %s" % [row.day,row.event.title,row.result.to_upper()]
	line(sheet,"%.3f s     /     PRIZE  %d CR     /     %d INTEGRITY LEFT" % [r.time,row.prize,row.remaining],30,CYAN)
	line(sheet,"%d crashes  −%d       %d destructions  −%d       %.3f armor  −%d" % [r.crashes,row.costs[0],r.deaths,row.costs[1],r.armor,row.costs[2]])
	line(sheet,"Integrity lost   %d     /     Assessed wear   %d" % [row.lost,row.wear],22,MUTED)
	line(sheet,"Prizes   %d      Patches   −%d      Home repairs   −%d" % [row.gross,row.patches,row.repair],26)
	var bill: int = s.nights.back().get("stickers",0) if page=="night" else s.get("sticker_bill",0)
	if bill: line(sheet,"Stickers   −%d cr" % bill,22,ORANGE)
	if page == "night":
		var n: Dictionary = s.nights.back()
		line(sheet,{"completed":"Night complete","left":"Went home early","failure":"Frame failed. Last prize forfeited.","retired":"Retired. Last prize forfeited."}[n.reason],29,ORANGE)
		line(sheet,"NET  %+d CR     /     BALANCE  %d CR" % [n.net,s.balance],32,CYAN)
		line(sheet,"Repaired to %d integrity. Debt never blocks entry." % s.integrity)
		button("Campaign summary" if s.day==s.config.days else "Return to garage",host.advance)
	else:
		line(sheet,"GO HOME NOW    %+d CR NET" % host.run.net(),32,CYAN)
		line(sheet,"At zero integrity you lose the next prize and pay %d cr for a full repair." % (s.config.integrity*s.config.repair),22)
		event_line(host.run.event(1),s.slot+1)
		button("Go home",host.decide.bind("leave"))
		button("Continue",host.decide.bind("continue"))
		var issue: String = host.run.patch_issue()
		button("Patch & continue   /   %d cr" % s.config.patch_cost,host.decide.bind("patch"),issue!="")
		line(actions,issue if issue else "Patch to %d integrity and enter now." % mini(s.config.integrity,s.integrity+s.config.patch_gain),22,ORANGE)
		line(actions,"Available tonight   %d cr\nBalance   %d cr" % [host.run.available(),s.balance])
		button("Paint & stickers",show_page.bind("livery"))
		button("Save & return to title",show_page.bind("title"))

func summary(s: Dictionary) -> void:
	var t: Dictionary = s.totals
	header.text = "SERIES COMPLETE    /    "+s.frame.to_upper()
	line(sheet,"FINAL BALANCE     %d CR" % s.balance,38,CYAN)
	line(sheet,"Prizes  %d     Repairs  −%d     Patches  −%d" % [t.gross,t.repair,t.patches])
	if t.get("stickers",0): line(sheet,"Stickers  −%d cr" % t.stickers)
	line(sheet,"%d entered     %d finished     %d pack wins     %d podiums" % [t.entered,t.completed,t.wins,t.podiums])
	line(sheet,"Trials     %d gold     %d silver     %d bronze     %d participation" % t.trials)
	line(sheet,"NIGHTS",25,ORANGE)
	line(sheet,"%d complete     %d left early     %d retired     %d failed" % [t.nights.completed,t.nights.left,t.nights.retired,t.nights.failure])
	line(sheet,"%d crashes     %d destructions     %.3f armor spent" % [t.crashes,t.deaths,t.armor])
	line(sheet,"Seed   %d" % s.seed,20,MUTED)
	button("Export playtest report",func(): footer.text = host.Storage.export_report(s))
	button("Start another campaign",show_page.bind("frame"))
	button("Return to title",show_page.bind("title"))

func help() -> void:
	header.text = "HOW TO PLAY"
	button("Back",back)
	var c: Dictionary = host.run.s.config if host.run.s.size() else host.Config.snapshot()
	line(actions,"THE WAGER",26,ORANGE)
	line(actions,"Crashes cost %d integrity. Destruction adds %d. Each armor unit burned for thrust costs %.2f." % [c.crash,c.death,c.armor],22)
	line(actions,"Leave and pay %d cr per lost point. Stay and risk losing the next prize at zero integrity." % c.repair,22)
	line(actions,"Spend %d cr from tonight to restore up to %d and enter immediately." % [c.patch_cost,c.patch_gain],22)
	var sticks := Game.boost_input_mode != "buttons"
	line(sheet,"PILOT CONTROLS     /     PAD   +   KEYBOARD",26,CYAN)
	line(sheet,("RT or left stick up" if sticks else "RT")+" / W to accelerate. Left stick / A D to steer.")
	line(sheet,"Brake with LT / S. Steer hard, then tap the brake to drift.")
	line(sheet,"Right stick / Q forward, Z left, C right, X back. Combine for diagonals." if sticks else "Hold Square / X button or Q for boost. L1 and R1 / Z and C for side thrust.")
	if Game.boost_input_mode == "hybrid": line(sheet,"Flick for a kick. Hold for sustained thrust.")
	line(sheet,"Cross / A / Space to hop. Hold for jets and steer in flight. Hold Triangle / Y / R to reset.")
	line(sheet,("R1" if sticks and Game.ranged_enabled else "Circle / B")+" / F to attack. Select / Esc to pause.")
	line(sheet,"Cyan energy powers thrust. Emergency overdraw burns white armor when energy runs out. Empty armor destroys the frame. Both refill each race. Integrity carries over.",23,ORANGE)

func settings() -> void:
	header.text = "SETTINGS     /     THIS SESSION"
	button("Back",back)
	var display := button("Toggle fullscreen",func():
		var window := get_window()
		window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN)
	line(sheet,"Use left and right to adjust.",24,CYAN)
	slider("Master audio",AudioServer.get_bus_volume_linear(0),0,1,0.05,func(v): AudioServer.set_bus_volume_linear(0,v))
	slider("HUD opacity",Game.hud_opacity,0.2,1,0.05,func(v): Game.hud_opacity=v)
	for field in Game.camera_settings.FIELDS:
		if field[0] in ["fov_low","motion_amount","rumble_strength","rumble_impact"]:
			var key: String = field[0]
			slider(field[1],Game.camera_settings.values[key],field[3],field[4],field[5],func(v): Game.camera_settings.values[key]=v)

	var first := sheet.get_child(2) as HSlider
	display.focus_neighbor_bottom = display.get_path_to(first)
	first.focus_neighbor_top = first.get_path_to(display)

func slider(title: String, value: float, lo: float, hi: float, step: float, update: Callable) -> void:
	var l := line(sheet,"%s     %.2f" % [title,value],20)
	var bar := HSlider.new()
	bar.min_value = lo
	bar.max_value = hi
	bar.step = step
	bar.value = value
	bar.value_changed.connect(func(v): update.call(v); l.text = "%s     %.2f" % [title,v])
	sheet.add_child(bar)

# Handle pad buttons directly, including platforms without built-in UI bindings.
func navigate(index: int) -> void:
	var current := get_viewport().gui_get_focus_owner()
	if index == JOY_BUTTON_B:
		back()
		return
	if index == JOY_BUTTON_A:
		if current is Button and not current.disabled: current.pressed.emit()
		return
	if index in [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT]:
		if page=="livery" and current is Button and current.has_meta("cycle"):
			current.get_meta("cycle").call(1 if index==JOY_BUTTON_DPAD_RIGHT else -1)
		if current is HSlider:
			current.value += current.step * (1 if index==JOY_BUTTON_DPAD_RIGHT else -1)
		return
	var controls := []
	for child in actions.get_children():
		if child is Button and not child.disabled: controls.append(child)
	for child in sheet.get_children():
		if child is HSlider: controls.append(child)
	if controls.is_empty(): return
	var step := 1 if index == JOY_BUTTON_DPAD_DOWN else -1
	controls[posmod(controls.find(current)+step,controls.size())].grab_focus()

var workshop_model: RacerModel
var controls_by_key := {}
var design := ""
var purchase: Button
var purse: Label
var status: Label
var sample_image: TextureRect

func workshop(s: Dictionary) -> void:
	header.text = "PAINT & STICKERS     /     "+s.frame.to_upper()
	controls_by_key.clear()
	design = s.livery.slots.get(Livery.PLATE,"")
	for key in Livery.CHANNELS + ["design"]:
		var cycle := cycle_option.bind(key)
		var b := button("",func(): cycle.call(1))
		b.set_meta("cycle",cycle)
		b.clip_text = true
		controls_by_key[key] = b
		b.focus_entered.connect(view_channel.bind(key))
	purchase = button("",func(): commit_look(Livery.PLATE,design))
	purchase.focus_entered.connect(view_channel.bind("design"))
	button("Done",back)
	purse = line(actions,"",20,ORANGE)
	workshop_model = model(s.frame,sheet,Vector2i(696,304))
	var cam := preview.get_child(0) as Camera3D
	cam.position = Vector3(0,3.5,8.4)
	cam.look_at(Vector3(0,2.35,0))
	preview.get_child(1).rotation_degrees = Vector3(-35,25,0)
	var row := HBoxContainer.new()
	sheet.add_child(row)
	row.add_theme_constant_override("separation",20)
	sample_image = TextureRect.new()
	sample_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sample_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sample_image.custom_minimum_size = Vector2(166,83)
	row.add_child(sample_image)
	status = line(row,"",22)
	status.size_flags_horizontal = SIZE_EXPAND_FILL
	footer.text = "LEFT / RIGHT or click     Cycle options          Paint saves instantly. Owned stickers can be swapped for free."
	refresh_look()

func view_channel(key: String) -> void:
	if not is_instance_valid(preview): return
	var cam := preview.get_child(0) as Camera3D
	var front := key == "suit"
	cam.position = Vector3(2.6,2.7,-7.7) if front else Vector3(0,3.5,8.4)
	cam.look_at(Vector3(0,2.35,0))
	preview.get_child(1).rotation_degrees = Vector3(-35,145 if front else 25,0)

func cycle_option(delta: int, key: String) -> void:
	view_channel(key)
	var look: Dictionary = host.run.s.livery
	if key=="design":
		var items := [""]+Livery.designs().keys()
		design = items[posmod(items.find(design)+delta,items.size())]
	else:
		var palette := Livery.SWATCHES.keys()
		var index := palette.find(look.paint.get(key,"Factory"))
		commit_look(key,palette[posmod(index+delta,palette.size())])
		return
	refresh_look()

func commit_look(key: String, value: String) -> void:
	var before: Dictionary = host.run.s.duplicate(true)
	if not Livery.change(host.run.s,key,value): return
	if not host.save():
		host.run.s = before
		footer.text = host.notice
	refresh_look()
	if key == Livery.PLATE: controls_by_key.design.grab_focus()

func refresh_look() -> void:
	var s: Dictionary = host.run.s
	var look: Dictionary = s.livery
	var cash: int = s.balance if s.phase=="garage" else host.run.available()
	purse.text = ("Balance" if s.phase=="garage" else "Night winnings")+"     %d cr" % cash
	for key in Livery.CHANNELS:
		var name_: String = look.paint.get(key,"Factory")
		var b: Button = controls_by_key[key]
		b.text = "  "+("Pilot suit" if key=="suit" else key.capitalize())+"     /     "+name_
		var chip := ColorRect.new() if not b.get_child_count() else b.get_child(0) as ColorRect
		if not chip.get_parent():
			b.add_child(chip)
			chip.position = Vector2(272,10)
			chip.size = Vector2(28,26)
			chip.mouse_filter = MOUSE_FILTER_IGNORE
		chip.color = workshop_model.cfg.colors[key] if name_=="Factory" else Color(Livery.SWATCHES[name_])
	controls_by_key.design.text = "  Sticker     /     "+("None" if design=="" else design.get_basename())
	var owned: bool = design=="" or design in look.owned
	var equipped: bool = look.slots.get(Livery.PLATE,"")==design
	var cost: int = s.config.get("sticker_price",25)
	purchase.disabled = equipped or (not owned and cash<cost)
	var action := "Remove" if design=="" else "Apply owned sticker"
	if not owned: action = "Buy & apply     /     %d cr" % cost
	if equipped: action = "Equipped" if design!="" else "Factory number"
	purchase.text = "  "+action
	sample_image.texture = Livery.designs().get(design)
	status.text = "Select Sticker to preview a design on the lower back number plate."
	if design!="":
		status.text = "Equipped" if equipped else "Preview only. Apply to keep this design."
		if not owned:
			status.text = ("Need %d more credits." % (cost-cash) if cash<cost else "Preview only. Purchase to keep this design.")
			if s.phase=="decision": status.text += "\nSpends the same winnings as quick patches."
	var sample := {"frame":s.frame,"livery":look.duplicate(true)}
	sample.livery.slots[Livery.PLATE] = design
	Livery.apply(workshop_model,sample)
