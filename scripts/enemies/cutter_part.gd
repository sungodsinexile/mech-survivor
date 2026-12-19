class_name CutterPart
extends Enemy
## A weak point on THE CUTTER: a valve head on a flare stack, a boom shoulder,
## the belly siphon, the eye. It rides the machine (its `velocity` is the
## machine's, so dashes, closing speed and mashing all work relative to it), takes
## damage only while its condition holds, and tells you why when it doesn't.

var cutter: Node3D
var part_kind := "stack"
var visual_r := 3.0
var _glow: StandardMaterial3D
var _core: MeshInstance3D


func _init() -> void:
	frozen = true
	set_meta("carrier", true)


func _build() -> void:
	hud_color = Color(1.0, 0.85, 0.2)
	match part_kind:
		"stack":
			kind_name = "VALVE"
		"joint":
			kind_name = "SHOULDER"
		"siphon":
			kind_name = "SIPHON"
		"eye":
			kind_name = "THE EYE"
			hud_color = Color(1.0, 0.35, 0.5)
	_glow = Game.glow_mat(hud_color, 2.0)
	flash_mats.append(_flash_mat(Color(0.25, 0.22, 0.2), 0.5))
	var k := KitMesh.new()
	if part_kind == "eye":
		k.blob(Vector3.ZERO, visual_r, rng, Vector3(1, 1, 0.7))
	else:
		k.cbox(Vector3.ZERO, Vector3.ONE * visual_r * 1.5, visual_r * 0.35)
	_core = MeshInstance3D.new()
	_core.mesh = k.commit()
	_core.material_override = _glow
	body_root.add_child(_core)


## A fresh weak point rises (the vulnerability cycle).
func revive() -> void:
	alive = true
	dying = false
	hp = max_hp
	visible = true
	if not is_in_group("enemy"):
		add_to_group("enemy")
		add_to_group("damageable")
	Game.flash(aim_center(), hud_color, visual_r * 2.0, 0.4)


func open() -> bool:
	return cutter != null and cutter.part_open(self)


func hud_hint() -> String:
	return cutter.part_hint(self) if cutter != null else ""


func take_hit(dmg: float, _knock_vel: Vector3, _launch: bool) -> String:
	if not is_alive():
		return "none"
	if not open():
		Game.flash(aim_center(), Color(0.8, 0.9, 1.0), radius * 1.2, 0.12)
		Game.style_event.emit("CLANG — " + hud_hint(), 0.0)
		return "clang"
	var res := super.take_hit(dmg * cutter.part_mult(self), Vector3.ZERO, false)
	knock_t = 0.0
	if res == "kill":
		dying = true
		cutter.on_part_destroyed(self)
	elif part_kind == "eye":
		dying = false   # the eye lives across cycles; it dies only at 0
	return res


func take_damage(amount: float, _from := Vector3.ZERO, _knock := 0.0) -> void:
	# Gunfire chips an open weak point (never below a sliver), clanks off a shut one.
	if not is_alive() or not open():
		return
	hp = maxf(max_hp * 0.08, hp - amount * 0.5)
	flash_t = 0.04


func launched() -> bool:
	return false


func _physics_process(dt: float) -> void:
	if not alive:
		return
	velocity = cutter.carrier_velocity if cutter != null else Vector3.ZERO
	flash_t = maxf(0.0, flash_t - dt)
	for m in flash_mats:
		m.emission_enabled = flash_t > 0.0
	var o := open()
	_glow.emission_energy_multiplier = (3.0 + sin(Time.get_ticks_msec() * 0.012) * 1.5) if o else 0.35
	threat = 0.0
	if dying:
		alive = false
		Game.flash(aim_center(), Color(1.0, 0.8, 0.4), visual_r * 3.0, 0.5)
		Game.ring(aim_center(), visual_r * 4.0, Color(1.0, 0.6, 0.3), 0.5)
		Game.shake_at(aim_center(), 0.6, 120.0)
		visible = false
		remove_from_group("enemy")
		remove_from_group("damageable")
