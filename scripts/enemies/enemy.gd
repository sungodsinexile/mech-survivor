class_name Enemy
extends CharacterBody3D
## Shared enemy body: hit reactions, launches, wall/ground splats, death.
## Hits below `armor` damage bounce off ("clang") — speed is how you break armor.

@export var max_hp := 45.0
@export var armor := 0.0
@export var radius := 1.3
@export var move_speed := 16.0
## Frozen enemies don't move or shoot (but still react to hits). For practice and tests.
@export var frozen := false
## Enemies hold their stretch of canyon: they engage within engage_range and
## won't stray more than leash from home.
@export var engage_range := 150.0
@export var leash := 70.0

var home := Vector3.ZERO
## 0..1 while winding up an attack aimed at the player (HUD warning).
var threat := 0.0
## Plays the warning sound when its threat goes red. Only for attacks worth
## telegraphing (charges, lunges, bashes, turret shots), not every mob's bullets.
var tell_sound := false
## Color for HUD markers and edge arrows.
var hud_color := Color(1.0, 0.8, 0.3)
var kind_name := "ENEMY"
## Worn down by the machine gun: next melee hit always launches, bonus damage.
var broken := false
## Machine-gun suppression: delays this enemy's next shot.
var suppress := 0.0
var _spark_t := 0.0

var hp := 45.0
var alive := true
var dying := false
var knock_t := 0.0
var _bowl_cd := 0.0
var flash_t := 0.0
var rng := RandomNumberGenerator.new()
var body_root: Node3D
var flash_mats: Array[StandardMaterial3D] = []


func _ready() -> void:
	add_to_group("enemy")
	add_to_group("damageable")
	collision_layer = Game.LAYER_ENEMY
	collision_mask = Game.LAYER_WORLD
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = radius
	cs.shape = sh
	add_child(cs)
	body_root = Node3D.new()
	add_child(body_root)
	rng.randomize()
	hp = max_hp
	home = global_position
	_build()


func _build() -> void:
	pass


func _ai(_dt: float) -> void:
	pass


func is_alive() -> bool:
	return alive and not dying


func aim_center() -> Vector3:
	return global_position


func hit_radius() -> float:
	return radius


func launched() -> bool:
	return knock_t > 0.0 and velocity.length() > 10.0


## Returns "clang" (bounced off armor), "hit" or "kill".
func take_hit(dmg: float, knock_vel: Vector3, launch: bool) -> String:
	if not is_alive():
		return "none"
	if dmg < armor and not (player_hit_kind() in ["slam", "meteor", "vanish", "overdrive", "counter", "heavy", "grab"]):
		Game.flash(global_position, Color(0.8, 0.9, 1.0), radius * 1.5, 0.12)
		velocity += knock_vel * 0.15
		return "clang"
	hp -= dmg
	broken = false
	flash_t = 0.1
	velocity = knock_vel
	knock_t = 1.4 if launch else 0.3
	if hp <= 0.0:
		dying = true
		knock_t = maxf(knock_t, 0.9)
		return "kill"
	return "hit"


## What the player's current hit is (see FlightCombat.hit_kind).
static func player_hit_kind() -> String:
	var p := Game.player() as FlightMech
	return p.combat.hit_kind if p != null and p.combat != null else ""


## Machine-gun rounds: chip damage that can't kill. At the floor the enemy is BROKEN.
func take_damage(amount: float, _from := Vector3.ZERO, _knock := 0.0) -> void:
	if not is_alive():
		return
	var p := Game.player() as FlightMech
	var floor_frac := p.tuning.gun_floor if p != null else 0.12
	var floor_hp := max_hp * floor_frac
	if amount < armor * 0.25:
		amount *= 0.3
	hp = maxf(floor_hp, hp - amount)
	flash_t = 0.04
	suppress = minf(suppress + 0.12, 1.5)
	if hp <= floor_hp + 0.01 and not broken:
		broken = true
		Game.style_event.emit("BROKEN — finish it", 0.0)


func _physics_process(dt: float) -> void:
	if not alive:
		return
	flash_t = maxf(0.0, flash_t - dt)
	for m in flash_mats:
		m.emission_enabled = flash_t > 0.0
	if knock_t > 0.0 or dying:
		var edt := dt * Game.enemy_ts()
		knock_t -= edt
		threat = 0.0
		var pre := velocity
		velocity *= exp(-0.7 * edt)
		velocity.y -= 9.0 * edt
		_move()
		body_root.rotate_x(dt * minf(pre.length(), 40.0) * 0.4)
		_bowl_cd -= dt
		if pre.length() > 25.0 and _bowl_cd <= 0.0:
			_bowl(pre)
		for i in get_slide_collision_count():
			var n := get_slide_collision(i).get_normal()
			var impact := pre.dot(-n)
			if impact > 16.0:
				_splat(impact, n, pre)
				return
		if dying and knock_t <= 0.0:
			_explode()
		return
	if broken:
		_spark_t -= dt
		if _spark_t <= 0.0:
			_spark_t = 0.12
			Game.flash(global_position + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * radius * 1.5, Color(1.0, 0.9, 0.4), 0.6, 0.12)
	suppress = maxf(0.0, suppress - dt)
	if frozen:
		velocity = Vector3.ZERO
		return
	_ai(dt * Game.enemy_ts())


## A launched enemy flying into another one: BOWLED. Both take the impact.
func _bowl(pre: Vector3) -> void:
	for o in get_tree().get_nodes_in_group("enemy"):
		if o == self or not o.is_alive() or o.get("boss_immune_bowl") == true:
			continue
		var on := o as Node3D
		if on.global_position.distance_to(global_position) > radius + float(o.get("radius")) + 1.5:
			continue
		_bowl_cd = 0.4
		var impact := pre.length()
		var p := Game.player() as FlightMech
		Game.flash((on.global_position + global_position) * 0.5, Color(1.0, 0.85, 0.5), 3.0 + impact * 0.06, 0.25)
		Game.shake_at(global_position, 0.3, 60.0)
		Game.style_event.emit("BOWLED", 0.0)
		var res: String = o.take_hit(impact * 1.4, (pre * 0.6 + Vector3.UP * 6.0), true)
		Game.damage_number.emit(on.global_position, impact * 1.4, Color(1.0, 0.7, 0.35))
		if p != null:
			p.combat.bowled += 1
			p.add_tempo(p.tuning.gain_splat, "")
			if res == "kill":
				p.register_kill(o)
		hp -= impact * 0.7
		velocity = pre * 0.45
		if hp <= 0.0 and not dying:
			dying = true
			knock_t = maxf(knock_t, 0.4)
			if p != null:
				p.register_kill(self)
		return


func _splat(impact: float, n: Vector3, pre: Vector3) -> void:
	var p := Game.player() as FlightMech
	var ground := n.y > 0.6
	var dmg := impact * 1.6
	Game.flash(global_position - n * radius, Color(1.0, 0.8, 0.55), 3.0 + impact * 0.12, 0.35)
	Game.shake_at(global_position, 0.4, 60.0)
	Game.damage_number.emit(global_position, dmg, Color(1.0, 0.6, 0.3))
	if p != null:
		var mult := clampf(impact / 30.0, 0.6, 2.0)
		p.add_tempo(p.tuning.gain_splat * mult, "GROUND SPLAT" if ground else "WALL SPLAT")
		p.add_ult(p.tuning.ult_per_splat)
	if dying:
		_explode()
		return
	hp -= dmg
	if hp <= 0.0:
		if p != null:
			p.register_kill(self)
		_explode()
		return
	velocity = pre.bounce(n) * 0.25
	knock_t = minf(knock_t, 0.35)


func _explode() -> void:
	alive = false
	Sfx.play("enemy_explode", global_position, 0.0, 400.0)
	Game.flash(global_position, Color(1.0, 0.6, 0.25), radius * 5.0, 0.45)
	Game.shake_at(global_position, 0.35, 50.0)
	collision_layer = 0
	visible = false
	queue_free()


## Target in reach? (engaged, with leash pull toward home folded into `desired`.)
func _engaged(p: Node3D) -> bool:
	return p != null and p.is_alive() and p.global_position.distance_to(global_position) < engage_range


func _leash(desired: Vector3) -> Vector3:
	var off := home - global_position
	var d := off.length()
	if d > leash:
		desired += off / d * (d - leash) * 1.5
	return desired


## move_and_slide, slowed during witch time.
func _move() -> void:
	var ts := Game.enemy_ts()
	if ts >= 0.999:
		move_and_slide()
		return
	velocity *= ts
	move_and_slide()
	velocity /= ts


## Body-contact attack (charges, bashes, pulses). Returns true if it connected or was dodged.
func _contact(p: FlightMech, reach_m: float, dmg: float) -> bool:
	if p == null or not p.is_alive():
		return false
	if p.global_position.distance_to(global_position) > reach_m + p.hit_radius():
		if p.is_dodging() and p.dodge_distance(global_position) < reach_m + p.hit_radius():
			p.perfect_dodge(dmg)   # it was aimed at where you dodged from
			return true
		return false
	if p.is_dodging():
		p.perfect_dodge(dmg)
	else:
		p.take_damage(dmg, global_position)
	return true


func _los_to(point: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position, point, Game.LAYER_WORLD)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _face(point: Vector3, dt: float, rate := 8.0) -> void:
	var d := point - global_position
	if d.length() < 0.5 or absf(d.normalized().dot(Vector3.UP)) > 0.98:
		return
	var sc := body_root.scale
	var cur := body_root.global_basis.orthonormalized()
	var tgt := Basis.looking_at(d.normalized(), Vector3.UP)
	body_root.global_basis = cur.slerp(tgt, 1.0 - exp(-rate * dt)).orthonormalized() * Basis.from_scale(sc)


func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	body_root.add_child(mi)
	return mi


func _flash_mat(color: Color, metallic := 0.4) -> StandardMaterial3D:
	var m := Game.standard_mat(color, metallic, 0.5)
	m.emission = Color.WHITE
	m.emission_energy_multiplier = 2.0
	flash_mats.append(m)
	return m
