extends CanvasLayer
## The menu: Esc on the keyboard, Select on the controller. Every dev tool is a
## button here (no F-keys: Godot's editor owns those while the game runs inside
## it, e.g. F8 stops the game). The game keeps running underneath.
## Autoload ("DevMenu").

var _panel: PanelContainer
var _box: VBoxContainer
var _enemies_btn: Button
var _first: Button
var _look_btn: Button
var _spawn_btn: Button
var _spawn_box: VBoxContainer
const SPAWN_PATHS := {
	"swarm": "res://scripts/enemies/wasp.gd", "brute": "res://scripts/enemies/brute.gd",
	"lancer": "res://scripts/enemies/lancer.gd", "shield": "res://scripts/enemies/shield_bearer.gd",
	"turret": "res://scripts/enemies/turret.gd", "gyre": "res://scripts/enemies/gyre.gd",
	"grappler": "res://scripts/enemies/grappler.gd", "bombard": "res://scripts/enemies/bombard.gd",
	"silo": "res://scripts/enemies/silo.gd", "spotter": "res://scripts/enemies/spotter.gd",
}
const SPAWNABLE := [["gyre", "grappler", "bombard"], ["silo", "spotter", "lancer"], ["swarm", "brute", "shield", "turret"]]


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not InputMap.has_action("menu"):
		InputMap.add_action("menu")
		var k := InputEventKey.new()
		k.keycode = KEY_ESCAPE
		InputMap.action_add_event("menu", k)
		var j := InputEventJoypadButton.new()
		j.button_index = JOY_BUTTON_BACK
		InputMap.action_add_event("menu", j)
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.08, 0.95)
	sb.set_content_margin_all(14)
	sb.set_corner_radius_all(4)
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	add_child(_panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 6)
	_panel.add_child(_box)
	var title := Label.new()
	title.text = "MENU   (Esc / Select to close)"
	title.modulate = Color(1.0, 0.85, 0.5)
	_box.add_child(title)
	_first = _button("Resume", close)
	_button("Flight tuning", func(): _open_panel(get_tree().get_first_node_in_group("tuning_panel")))
	_button("Sound mixer", func(): _open_panel(Sfx.mixer))
	_enemies_btn = _button("", func():
		close()
		Game.enemies_enabled = not Game.enemies_enabled
		get_tree().reload_current_scene())
	_button("Restart level   (Start)", func():
		close()
		get_tree().reload_current_scene())
	_button("Ace duel (1v1 arena)", func():
		close()
		Game.mob_lab = false
		get_tree().change_scene_to_file("res://scenes/duel_main.tscn"))
	_button("Mob lab (empty crater)", func():
		close()
		Game.mob_lab = true
		get_tree().change_scene_to_file("res://scenes/duel_main.tscn"))
	_spawn_btn = _button("Spawn enemy  ▸", func(): _spawn_box.visible = not _spawn_box.visible)
	_spawn_box = VBoxContainer.new()
	_spawn_box.visible = false
	_box.add_child(_spawn_box)
	for row in SPAWNABLE:
		var hb := HBoxContainer.new()
		_spawn_box.add_child(hb)
		for type in row:
			var b := Button.new()
			b.text = "+ " + type
			b.custom_minimum_size = Vector2(104, 30)
			b.pressed.connect(spawn.bind(type))
			hb.add_child(b)
	_button("The Cutter", func():
		close()
		Game.mob_lab = false
		get_tree().change_scene_to_file("res://scenes/cutter_main.tscn"))
	_button("Next level   (D-pad up)", func():
		close()
		_action("switch_level"))
	_button("Next style   (D-pad left)", func(): _action("cycle_style"))
	_button("Next palette   (D-pad right)", func(): _action("cycle_palette"))
	_button("Next ink mode", func(): _action("cycle_ink"))
	_look_btn = _button("", func():
		var p := Game.player() as FlightMech
		if p != null:
			p.set_look(1 - Game.mech_look)
		_look_btn.text = "Mech look: %s   (swap)" % Game.MECH_LOOK_NAMES[Game.mech_look])
	_look_btn.text = "Mech look: %s   (swap)" % Game.MECH_LOOK_NAMES[Game.mech_look]
	_button("Quit game", func(): get_tree().quit())
	visible = false


## Drop an enemy into the current level, ahead of you (a turret or silo faces you).
func spawn(type: String) -> Enemy:
	var p := Game.player() as Node3D
	var scene := get_tree().current_scene
	if p == null or scene == null or not SPAWN_PATHS.has(type):
		return null
	var fwd := -p.global_basis.z
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		fwd = -cam.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.1 else Vector3.FORWARD
	var dist: float = {"silo": 140.0, "bombard": 110.0, "spotter": 120.0, "turret": 100.0}.get(type, 70.0)
	var pos: Vector3 = p.global_position + fwd * float(dist) + Vector3.UP * (10.0 if type in ["spotter", "bombard"] else 0.0)
	var e: Enemy = load(SPAWN_PATHS[type]).new()
	if e is Turret:
		(e as Turret).facing = -fwd
	e.engage_range = 400.0
	e.leash = 220.0
	scene.add_child(e)
	e.global_position = pos
	e.home = pos
	Game.flash(pos, e.hud_color, 6.0, 0.4)
	Game.say("+ " + e.kind_name, e.hud_color)
	return e


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(320, 34)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(cb)
	_box.add_child(b)
	return b


## Fire one of the game's existing actions, as if its button were pressed.
func _action(name: String) -> void:
	var ev := InputEventAction.new()
	ev.action = name
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := InputEventAction.new()
	up.action = name
	up.pressed = false
	Input.parse_input_event(up)


func open() -> void:
	_enemies_btn.text = "Enemies: %s   (D-pad down)" % ("ON" if Game.enemies_enabled else "OFF")
	visible = true
	Game.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_first.grab_focus()   # so the D-pad and ✕ work the menu too


func close() -> void:
	visible = false
	Game.ui_open = _any_panel_open()
	if not Game.ui_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _open_panel(p: Node) -> void:
	visible = false
	if p != null and p.has_method("open"):
		p.open()


## A panel closed: back to the game.
func panel_closed() -> void:
	Game.ui_open = _any_panel_open() or visible
	if not Game.ui_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _any_panel_open() -> bool:
	var tp := get_tree().get_first_node_in_group("tuning_panel")
	return (tp != null and tp.visible) or (Sfx.mixer != null and Sfx.mixer.visible)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("menu"):
		get_viewport().set_input_as_handled()
		# Esc closes whatever is open; with nothing open, it opens the menu.
		var tp := get_tree().get_first_node_in_group("tuning_panel")
		if tp != null and tp.visible:
			tp.close()
		elif Sfx.mixer != null and Sfx.mixer.visible:
			Sfx.mixer.close()
		elif visible:
			close()
		else:
			open()
