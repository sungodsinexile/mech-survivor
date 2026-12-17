extends Node
## Save -> file -> load round trip for TuningStore.
##   godot --headless --path . -- --test=res://tests/tuning_test.gd
var player: FlightMech

func _ready() -> void:
	await get_tree().process_frame
	var fails := 0
	var t := player.tuning
	var orig := t.drift_turn_rate
	t.drift_turn_rate = orig + 37.5
	t.cruise_speed = t.cruise_speed + 2.0
	var res := TuningStore.save(t)
	print("save: ", res)
	var fresh := TuningStore.baseline()
	var n := TuningStore.apply_saved(fresh, true)
	var rep := TuningStore.report(t)
	print(rep)
	if not res["ok"] or res["count"] != 2: fails += 1; print("FAIL count")
	if n != 2 or absf(fresh.drift_turn_rate - (orig + 37.5)) > 0.001: fails += 1; print("FAIL reload ", n, " ", fresh.drift_turn_rate)
	if not rep.contains("drift_turn_rate: 480 -> 517.5"): fails += 1; print("FAIL report")
	if not FileAccess.file_exists(TuningStore.REPORT_PATH): fails += 1; print("FAIL report file")
	TuningStore.clear()
	t.drift_turn_rate = orig
	t.cruise_speed -= 2.0
	if FileAccess.file_exists(TuningStore.PATH): fails += 1; print("FAIL clear")
	print("=== TUNING TEST: %d failures ===" % fails)
	get_tree().quit(fails)
