extends "res://tests/probe.gd"
## The Esc / Select menu: every dev tool is a button, Esc backs out of panels.
##   godot --headless --fixed-fps 60 --path . res://scenes/cutter_main.tscn -- --test=res://tests/menu_probe.gd

func _esc() -> void:
	var k := InputEventKey.new()
	k.keycode = KEY_ESCAPE
	k.pressed = true
	Input.parse_input_event(k)
	await _frames(2)
	var u := InputEventKey.new()
	u.keycode = KEY_ESCAPE
	u.pressed = false
	Input.parse_input_event(u)
	await _frames(2)


func _press(text: String) -> void:
	for b in DevMenu.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with(text):
			(b as Button).pressed.emit()
			await _frames(3)
			return
	check("button '%s' exists" % text, false, "")


func _run() -> void:
	await _frames(10)
	var fkeys := []
	for a in InputMap.get_actions():
		if String(a).begins_with("ui_"):
			continue   # (Godot's own UI actions)
		for e in InputMap.action_get_events(a):
			if e is InputEventKey and (e as InputEventKey).keycode >= KEY_F1 and (e as InputEventKey).keycode <= KEY_F12:
				fkeys.append("%s=%s" % [a, OS.get_keycode_string((e as InputEventKey).keycode)])
	check("no F-key bindings left (the editor owns them)", fkeys.is_empty(), str(fkeys))
	await _esc()
	check("Esc opens the menu", DevMenu.visible and Game.ui_open, "")
	await _press("Flight tuning")
	var tp := get_tree().get_first_node_in_group("tuning_panel")
	check("Flight tuning button opens the tuning panel", tp != null and tp.visible and not DevMenu.visible, "")
	await _esc()
	check("Esc closes it, back to the game", not tp.visible and not DevMenu.visible and not Game.ui_open, "")
	await _esc()
	await _press("Sound mixer")
	check("Sound mixer button opens the mixer", Sfx.mixer.visible, "")
	await _esc()
	check("Esc closes the mixer", not Sfx.mixer.visible and not Game.ui_open, "")
	await _esc()
	await _esc()
	check("Esc again closes the menu", not DevMenu.visible and not Game.ui_open, "")
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit()
