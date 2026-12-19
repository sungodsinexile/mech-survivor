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
	var amt := minf(dmg * cutter.part_mult(self), cutter.hit_cap(self))
	if part_kind == "eye":
		amt = minf(amt, cutter.eye_budget())
		if amt <= 0.0:
			Game.flash(aim_center(), Color(0.8, 0.9, 1.0), radius * 1.2, 0.12)
			Game.style_event.emit("SEALED — " + hud_hint(), 0.0)
			return "clang"
	var res := super.take_hit(amt, Vector3.ZERO, false)
	knock_t = 0.0
	if res == "kill":
		dying = true
		cutter.on_part_destroyed(self)
	elif part_kind == "eye":
		dying = false   # the eye lives across cycles; it dies only at 0
	return res


## Gunfire: real damage to an open weak point (it's what the gun is for on a
## boss: hitting what you can't reach yet), enough to finish one; sparks off a
## shut one. The eye takes it slower, and only within its budget.
const GUN_MULT := {"stack": 3.0, "joint": 2.5, "siphon": 2.5, "eye": 1.0}
func take_damage(amount: float, from := Vector3.ZERO, _knock := 0.0) -> void:
	if not is_alive() or dying:
		return
	if not open():
		if randf() < 0.35:
			Game.flash(from if from != Vector3.ZERO else aim_center(), Color(0.75, 0.8, 0.9), 0.8, 0.06)
		return
	var amt := amount * float(GUN_MULT.get(part_kind, 2.0))
	if part_kind == "eye":
		amt = minf(amt, cutter.eye_budget())
		if amt <= 0.0:
			return
	hp -= amt
	flash_t = 0.06
	if randf() < 0.5:
		Game.flash(from if from != Vector3.ZERO else aim_center(), hud_color, 1.1, 0.07)
	if hp <= 0.0:
		hp = 0.0
		dying = true
		Game.style_event.emit("SHOT DOWN", 0.0)
		cutter.on_part_destroyed(self)


## Lit and outlined in its colour only while it can be hurt; shut, it goes dark
## steel with a thin ink line, so the highlight itself says "attack this now".
## (The style pass swaps in a duplicate of the glow material, so work on whatever
## the core is wearing, not the original.)
var _was_open := -1
func _show_open(o: bool) -> void:
	var m := _core.material_override as StandardMaterial3D
	if m == null:
		return
	if o:
		m.albedo_color = hud_color
		m.emission = hud_color
		m.emission_energy_multiplier = 3.0 + sin(Time.get_ticks_msec() * 0.012) * 1.5
	else:
		m.albedo_color = Color(0.22, 0.21, 0.2)
		m.emission = hud_color
		m.emission_energy_multiplier = 0.0
	var ol := m.next_pass as StandardMaterial3D
	if ol != null:
		ol.albedo_color = hud_color if o else Color(0.08, 0.07, 0.07)
		ol.grow_amount = 0.09 if o else 0.03
	var oi := 1 if o else 0
	if _was_open == 0 and oi == 1:
		Game.flash(aim_center(), hud_color, visual_r * 1.6, 0.25)   # "now"
		Sfx.play("weak_open", aim_center(), 0.0, 400.0)
	_was_open = oi


func launched() -> bool:
	return false


func _physics_process(dt: float) -> void:
	if not alive:
		return
	velocity = cutter.carrier_velocity if cutter != null else Vector3.ZERO
	flash_t = maxf(0.0, flash_t - dt)
	for m in flash_mats:
		m.emission_enabled = flash_t > 0.0
	_show_open(open())
	threat = 0.0
	if dying:
		alive = false
		Game.flash(aim_center(), Color(1.0, 0.8, 0.4), visual_r * 3.0, 0.5)
		Game.ring(aim_center(), visual_r * 4.0, Color(1.0, 0.6, 0.3), 0.5)
		Game.shake_at(aim_center(), 0.6, 120.0)
		visible = false
		remove_from_group("enemy")
		remove_from_group("damageable")
