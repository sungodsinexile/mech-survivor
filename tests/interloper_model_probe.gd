extends Node
## Every pose, and every change from one pose to the next, must stay inside what the joints
## can do: no limb past full stretch, no piston rod out of its barrel.
## godot --headless --fixed-fps 60 --path . res://scenes/interloper_lab.tscn -- --test=res://tests/interloper_model_probe.gd

var lab: Node3D


func _ready() -> void:
	var b: InterloperModel = lab.boss
	b.set_physics_process(false)
	var failed := 0
	var names := b.POSES.keys()
	for a: String in names:
		for z: String in names:
			b.snap(a)
			b.go(z)
			var reach := 0.0
			var gap := -99.0
			for i in 90:
				b.advance(1.0 / 30.0)
				reach = maxf(reach, b.worst_reach)
				gap = maxf(gap, b.piston_gap)
			if reach > 1.0 or gap > 0.0:
				failed += 1
				print("FAIL %s to %s: reach %.2f, piston %.2f" % [a, z, reach, gap])
	print("interloper model: %d of %d changes within limits" % [names.size() * names.size() - failed, names.size() * names.size()])
	get_tree().quit(1 if failed else 0)
