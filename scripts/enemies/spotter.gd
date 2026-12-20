class_name Spotter
extends Enemy
## SPOTTER (Claude's own): a skittish recon drone that hangs back and PAINTS you with
## a targeting beam. While you're painted:
##   - missiles turn much harder, and missile launchers fire twice as often;
##   - if it holds the paint long enough, it calls a STRIKE: a marker drops where
##     you're headed and explodes a moment later (the warning sound plays on the call).
## It won't let you melee it: dash at it and it BLINKS away. The answer is the GUN:
## gunfire spoils its aim (the paint drops) and wears it to BROKEN, and a broken
## spotter can't blink. Or break its line of sight. Teaches: the gun's job, and
## priority (kill the spotter first, then the missiles stop hunting you).

@export var keep_range := 110.0
@export var paint_range := 190.0
@export var paint_build := 2.6        # seconds of beam to call a strike
@export var strike_delay := 1.3
@export var strike_radius := 10.0
@export var strike_damage := 90.0
@export var blink_dist := 45.0
@export var blink_cooldown := 2.5

var paint := 0.0
var strike_t := -1.0
var strike_pos := Vector3.ZERO
var strike_cd := 0.0
var blink_cd := 0.0
var blinks := 0
var strikes := 0
var strafe := 1.0
var _beam: MeshInstance3D
var _beam_mat: StandardMaterial3D
var _lens: StandardMaterial3D
var _marker: MeshInstance3D
var _marker_mat: StandardMaterial3D


func _init() -> void:
	tell_sound = true
	max_hp = 90.0
	radius = 1.8
	move_speed = 30.0
	engage_range = 260.0
	leash = 160.0
	hud_color = Color(0.5, 1.0, 0.4)
	kind_name = "SPOTTER"


func _build() -> void:
	body_root.scale = Vector3.ONE * 1.6
	var shell := _flash_mat(Color(0.78, 0.8, 0.74), 0.5)
	var dark := Game.standard_mat(Color(0.12, 0.13, 0.12), 0.5, 0.6)
	_box(Vector3(0.9, 0.7, 1.3), Vector3.ZERO, shell)
	_box(Vector3(0.7, 0.7, 0.5), Vector3(0, 0, -0.85), dark)
	_lens = Game.glow_mat(Color(0.5, 1.0, 0.4), 3.0)
	var lens := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.3
	cm.bottom_radius = 0.3
	cm.height = 0.12
	lens.mesh = cm
	lens.rotation.x = PI * 0.5
	lens.position = Vector3(0, 0, -1.12)
	lens.material_override = _lens
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_root.add_child(lens)
	for sx in [-1.0, 1.0]:
		_box(Vector3(0.05, 0.05, 1.6), Vector3(0.3 * sx, 0.5, 0.3), dark)     # antennae
		_box(Vector3(1.2, 0.06, 0.5), Vector3(0.95 * sx, 0.0, 0.2), shell)     # vanes
	_beam = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.12, 0.12, 1.0)
	_beam.mesh = bm
	_beam_mat = StandardMaterial3D.new()
	_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_beam_mat.albedo_color = Color(0.5, 1.0, 0.4, 0.5)
	_beam.material_override = _beam_mat
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.top_level = true
	_beam.visible = false
	add_child(_beam)
	_marker = MeshInstance3D.new()
	var mm := CylinderMesh.new()
	mm.top_radius = 1.0
	mm.bottom_radius = 1.0
	mm.height = 1.0
	mm.radial_segments = 24
	_marker.mesh = mm
	_marker_mat = _beam_mat.duplicate()
	_marker.material_override = _marker_mat
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker.top_level = true
	_marker.visible = false
	add_child(_marker)
	strafe = -1.0 if rng.randf() < 0.5 else 1.0


func take_damage(amount: float, from := Vector3.ZERO, knock := 0.0) -> void:
	super.take_damage(amount, from, knock)
	paint = maxf(0.0, paint - 0.25)   # gunfire spoils its aim


func _ai(dt: float) -> void:
	_update_strike(dt)
	var p := Game.player() as FlightMech
	threat = 0.0
	blink_cd -= dt
	strike_cd -= dt
	if not _engaged(p):
		_beam.visible = false
		paint = 0.0
		velocity = velocity.lerp(_leash((home - global_position) * 0.3), 1.0 - exp(-2.0 * dt))
		_move()
		return
	var to := p.aim_center() - global_position
	var d := to.length()
	# Skittish: dash at it and it blinks away (unless BROKEN).
	var closing := -to.normalized().dot(p.velocity - velocity)
	if not broken and blink_cd <= 0.0 and d < 32.0 and (closing > 18.0 or p.combat.dash_t > 0.0):
		_blink(p)
		return
	var flat := Vector3(to.x, 0.0, to.z)
	var fd := flat.length()
	var dirf := flat / fd if fd > 0.1 else Vector3.FORWARD
	var desired := (dirf.cross(Vector3.UP) * strafe * 0.7 + dirf * clampf((fd - keep_range) * 0.06, -1.0, 1.0)).normalized() * move_speed
	desired.y = clampf((p.global_position.y + 30.0 - global_position.y) * 0.6, -12.0, 12.0)
	if broken:
		desired = Vector3.DOWN * 4.0
	velocity = velocity.lerp(_leash(desired), 1.0 - exp(-2.0 * dt))
	_move()
	_face(p.aim_center(), dt, 8.0)
	var sees := d < paint_range and not broken and _los_to(p.aim_center())
	if sees:
		paint = minf(paint + dt / paint_build * (1.0 / (1.0 + suppress * 2.0)), 1.0)
		if paint > 0.25:
			Game.painted_t = 0.3
	else:
		paint = maxf(0.0, paint - dt * 0.6)
	_beam.visible = sees and paint > 0.05
	if _beam.visible:
		var a := p.aim_center()
		var up := Vector3.UP if absf(to.normalized().dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
		_beam.global_transform = Transform3D(Basis.looking_at(to.normalized(), up) * Basis.from_scale(Vector3(1.0 + paint * 2.0, 1.0 + paint * 2.0, d)), (global_position + a) * 0.5)
		_beam_mat.albedo_color = Color(0.5, 1.0, 0.4, 0.25 + 0.45 * paint * (0.7 + 0.3 * sin(Time.get_ticks_msec() * 0.04)))
	threat = paint if strike_cd <= 0.0 else 0.0
	_lens.emission_energy_multiplier = 3.0 + paint * 10.0
	if paint >= 1.0 and strike_cd <= 0.0 and strike_t < 0.0:
		strikes += 1
		strike_pos = p.aim_center() + p.velocity * strike_delay * 0.6
		strike_t = 0.0
		strike_cd = 4.0
		paint = 0.3
		Sfx.play("paint")
		Game.style_event.emit("STRIKE INCOMING", 0.0)


func _blink(p: FlightMech) -> void:
	blinks += 1
	blink_cd = blink_cooldown
	var from := global_position
	var away := (global_position - p.global_position)
	away.y = 0.0
	away = away.normalized() if away.length() > 0.1 else Vector3.FORWARD
	var side := away.cross(Vector3.UP) * (1.0 if rng.randf() < 0.5 else -1.0)
	var dest := global_position + (away * 0.7 + side * 0.7).normalized() * blink_dist + Vector3.UP * 12.0
	var q := PhysicsRayQueryParameters3D.create(global_position, dest, Game.LAYER_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		dest = hit.position - (dest - global_position).normalized() * 4.0
	global_position = dest
	velocity = Vector3.ZERO
	Game.flash(from, Color(0.5, 1.0, 0.4), 3.0, 0.2)
	Game.flash(dest, Color(0.5, 1.0, 0.4), 3.0, 0.2)
	Sfx.play("blink", dest)
	Game.style_event.emit("SLIPPED — USE THE GUN", 0.0)


func _update_strike(dt: float) -> void:
	if strike_t < 0.0:
		_marker.visible = false
		return
	strike_t += dt
	var k := clampf(strike_t / strike_delay, 0.0, 1.0)
	_marker.visible = true
	var r := strike_radius * (1.6 - 0.6 * k)
	_marker.global_transform = Transform3D(Basis.from_scale(Vector3(r, strike_radius * 2.0, r)), strike_pos)
	_marker_mat.albedo_color = Color(0.6, 1.0, 0.4, 0.12 + 0.3 * k * (0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.05)))
	if strike_t >= strike_delay:
		strike_t = -1.0
		_marker.visible = false
		Game.flash(strike_pos, Color(0.7, 1.0, 0.5), strike_radius * 1.6, 0.35)
		Game.shake_at(strike_pos, 0.4, 80.0)
		Sfx.play("strike", strike_pos)
		var p := Game.player() as FlightMech
		if p != null and p.is_alive():
			var reach := strike_radius + p.hit_radius()
			if p.aim_center().distance_to(strike_pos) < reach:
				if p.is_dodging():
					p.perfect_dodge(strike_damage)
				else:
					p.take_damage(strike_damage, strike_pos)
			elif p.is_dodging() and p.dodge_distance(strike_pos) < reach:
				p.perfect_dodge(strike_damage)


func _explode() -> void:
	_beam.visible = false
	_marker.visible = false
	super._explode()
