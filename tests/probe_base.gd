extends Node
## Test harness (slimmed from Tempo's probe). The race scene adds any --test=<script>
## as a child and sets `race` and `player`. Helpers wait in physics frames.

var race: Race
var player: RacerMech
var fails := 0
var events: Array[String] = []


func _ready() -> void:
	Game.style_event.connect(func(l: String, _g: float): events.append(l))
	_run.call_deferred()


func _run() -> void:
	pass


func check(name: String, ok: bool, detail := "") -> void:
	if not ok:
		fails += 1
	print(("  PASS  " if ok else "  FAIL  ") + name + ("  " + detail if detail != "" else ""))


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _secs(t: float) -> void:
	await _frames(int(t * 60.0))


func _had(label: String) -> bool:
	for e in events:
		if e.begins_with(label):
			return true
	return false


## Put the player somewhere on the course at speed, facing down it, the countdown over.
func _place(s: float, spd: float, lateral := 0.0) -> void:
	var c := race.course
	race.state = "run"
	player.locked = false
	var xf := c.respawn_xform(s)
	xf.origin += c.lateral_dir(s) * lateral
	player.place_at(xf, spd)
	player.progress_s = s
	await _frames(2)


func _set_frame(id: String) -> void:
	var t := TuningStore.runtime_preset(id)
	player.tuning = t
	player.fuel = t.fuel_max
	player.armor_charge = t.armor_max
	player.model.queue_free()
	player.model = RacerModel.new()
	player.model.mech = player
	player.model.setup(id)
	player.add_child(player.model)
	player.model.top_level = true
