extends "res://tests/probe.gd"
## How fast a rank-S player melts the ace in each state (mashing strike + kick).
var ace: Ace

func _run() -> void:
	Game.enemies_enabled = false
	_clear_enemies()
	var a3: Dictionary = main.arenas[2]
	_place_on_path(int((float(a3["s0"]) + 150.0) / 20.0))
	await _frames(5)
	var f := -player.global_basis.z
	for st in ["neutral", "recover", "stagger"]:
		ace = Ace.new()
		ace.max_hp = 1.0e7
		ace.position = player.global_position + f * 12.0
		ace.set_meta("arena", -1)
		main.add_child(ace)
		await _frames(2)
		ace.orbit_speed = 0.1
		ace.evade_t = 999.0
		ace.guard_max = 1.0e6
		ace.guard = 1.0e6
		var hp0 := ace.hp
		var t := 0.0
		while t < 3.0:
			player.tempo = 100.0
			match st:
				"neutral":
					if ace.state != Ace.S.REPEL:
						ace._go(Ace.S.ORBIT, 99.0)
				"recover":
					ace._go(Ace.S.RECOVER, 99.0)
				"stagger":
					if ace.state != Ace.S.STAGGER:
						ace._stagger()
					ace.state_t = 99.0
			ace.global_position = player.global_position + f * 6.0
			ace.velocity = Vector3.ZERO
			player.lock_target = ace
			Input.action_press("atk_strike" if int(t * 10) % 3 != 0 else "atk_kick")
			await get_tree().physics_frame
			Input.action_release("atk_strike")
			Input.action_release("atk_kick")
			await get_tree().physics_frame
			t += 2.0 / 60.0
		print("DPS %s: %.0f per second (guard %.0f/s, repels %d, your AP %.0f)" % [st, (hp0 - ace.hp) / 3.0, (1.0e6 - ace.guard) / 3.0, ace.repels, player.ap])
		ace.queue_free()
		await _frames(3)
	get_tree().quit()
