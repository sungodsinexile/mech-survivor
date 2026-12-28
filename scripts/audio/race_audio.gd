class_name RaceAudio
extends Node
## Listens to the race and turns what happens into sound. A child of Sfx.
##
## Two kinds of thing live here:
##   - loops that follow a machine's state every frame (skates, brakes, grind, rivals)
##   - moments, spotted by comparing this physics tick with the last one (energy ran
##     low, a checkpoint went by, someone was overtaken)
## It only ever reads the race. Events that need a contact point or a direction are
## reported by RacerMech through body(), thrust(), wall() and contact().

## Each frame's voice: one set of recordings, pitched for the size of the machine.
const VOICE := {"light": 1.12, "medium": 1.0, "heavy": 0.84}
## Rival engines heard at once. The nearest ones win.
const RIVAL_VOICES := 3
const RIVAL_RANGE := 110.0       # m
const PACK_RANGE := 450.0        # beyond the voices, the rest are one distant roar
const SOUND_SPEED := 343.0       # m/s, for the Doppler shift
const LOOK_EVERY := 6            # physics ticks between the slower checks (10 a second)
const HEAVY_CONTACT := 9.0       # m/s of closing speed
const LOW_ARMOR_RATTLE := 0.45   # fraction of the armor bar
const TUNNEL_WET := 0.32
const ECHO_BUSES := ["Flight", "Combat"]

var _pl: RacerMech
var _was := {}                   # the player, last tick
var _tick := 0
var _surface := "dust"
var _spd_prev := 0.0
var _pull := 0.0                 # smoothed forward acceleration, m/s²
var _boost_t := 0.0              # how long this burn has lasted
var _boost_off := 0.0            # and how long since it stopped
var _slid := false
var _burn := 0.0                 # 0 to 1, eased: armor is paying for thrust
var _burn_clock := 0.0
var _burn_was := false
var _wrong_t := 0.0
var _rattle_t := 1.0
var _refill := {"energy": 0.0, "armor": 0.0}   # seconds since each bar last rose
var _armed := {"energy_low": true, "energy_empty": true, "energy_full": false, "armor_low": true}
var _enclosed := 0.0
var _enclosed_now := 0.0
var _overhead := false
var _rivals: Array[RacerMech] = []             # nearest first
var _slots: Array = []                         # which rival each engine voice is on
var _deaths := {}
var _burning := {}                            # machine -> when it was last seen boosting
var _ahead := {}
var _pack_level := 0.0
var _race: Race
var _race_was := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in RIVAL_VOICES:
		_slots.append(null)
	get_viewport().gui_focus_changed.connect(_focus_moved)


static func voice(m: RacerMech) -> float:
	return VOICE.get(m.tuning.frame_id, 1.0)


# --- reported by RacerMech -------------------------------------------------------------
## Something the machine itself does: hop, land, swing an arm.
func body(m: RacerMech, sound: String) -> void:
	# A rival's hop isn't information you need. Its attacks are.
	if m.is_rival and sound in ["jump", "land", "land_hard"]:
		return
	Sfx.play(sound, m.aim_center(), 0.0, voice(m))


## A burst of thrust. stick: the direction asked for (up = forward). dir: the same in the world.
## held: a sustained burn. At top speed that blinks off and on again from tick to tick, which
## isn't a new ignition.
func thrust(m: RacerMech, stick: Vector2, dir: Vector3, held := false) -> void:
	if held and Sfx._now - float(_burning.get(m.get_instance_id(), -99.0)) < 0.25:
		return
	var forward := stick.y < -0.9
	# The gas leaves on the far side, so the sound pans to the nozzle that fired.
	var nozzle := m.aim_center() - dir * 2.5
	if m.is_rival:
		Sfx.play("rival_boost" if forward else "rival_thrust", nozzle, 0.0, voice(m))
	else:
		Sfx.play("quick_boost" if forward else "lateral_thrust", nozzle, 0.0, voice(m))


## First touch of a barrier. severity: 0 a brush, 1 nearly a crash.
func wall(m: RacerMech, at: Vector3, severity: float) -> void:
	if not m.is_rival:
		Sfx.play("wall_contact", at, lerpf(-9.0, 2.0, severity), voice(m))


## Two machines touch. RacerMech already limits this to one report per bump.
func contact(a: RacerMech, b: RacerMech, closing: float, shunt: bool) -> void:
	var sound := "body_check" if shunt else ("racer_contact_heavy" if closing > HEAVY_CONTACT else "racer_contact_light")
	var level := clampf(remap(closing, 2.0, 25.0, -8.0, 3.0), -8.0, 3.0)
	Sfx.play(sound, (a.aim_center() + b.aim_center()) * 0.5, level, minf(voice(a), voice(b)))


# --- loops, every frame ----------------------------------------------------------------
func drive_loops(pl: RacerMech, dt: float) -> void:
	var sp := pl.speed()
	var k := clampf(sp / maxf(pl.tuning.top_speed, 1.0), 0.0, 1.4)
	var v := voice(pl)
	# A paused race holds its last pose. Friction and jets shouldn't hold their last note.
	var live := 0.0 if Game.ui_open or pl.race_recovering or not pl.is_alive() else 1.0
	var road := live * (1.0 if pl.grounded else 0.0)
	var glide := smoothstep(2.0, 45.0, sp) * road
	var slip := smoothstep(0.12, 0.5, pl.slip) * smoothstep(12.0, 30.0, sp)

	if dt > 0.0:
		_pull = lerpf(_pull, (sp - _spd_prev) / dt, 1.0 - exp(-6.0 * dt))
		_spd_prev = sp
	Sfx.set_loop("engine_idle", (1.0 - smoothstep(0.05, 0.45, k)) * live, (0.9 + 0.5 * pl.throttle_in) * v)
	Sfx.set_loop("engine_accel", smoothstep(2.0, 16.0, _pull) * pl.throttle_in * live, (0.8 + 0.7 * k) * v)
	Sfx.set_loop("jets", (1.0 if pl.jetting else 0.0) * live, v)

	# Skates: one glide everywhere, plus a layer for what is underfoot.
	var rush := SpeedSense.extra(sp) * Game.fx_settings.number("sense_wind")
	Sfx.set_loop("skate_cruise", glide * (0.55 + 0.45 * minf(pl.road_load, 1.4)), 0.7 + 0.45 * k + 0.2 * rush)
	if live > 0.0:
		_burn = move_toward(_burn, 1.0 if SpeedSense.burning(pl) and pl.boosting else 0.0, dt * 6.0)
		_burn_clock = fposmod(_burn_clock + dt, 1000.0)
	Sfx.set_loop("skate_steel", glide if _surface == "steel" else 0.0, 0.75 + 0.35 * k)
	Sfx.set_loop("skate_concrete", glide * (1.0 if _surface == "pave" else (0.45 if _surface == "dust" else 0.0)), 0.7 + 0.5 * k)
	Sfx.set_loop("gravel", glide * (0.25 + 0.75 * slip) if _surface == "dust" else 0.0, 0.8 + 0.4 * k)
	Sfx.set_loop("grip_loss", slip * road * (0.35 if pl.drifting else 1.0), 0.8 + 0.5 * k)
	Sfx.set_loop("brake", pl.brake_in * smoothstep(3.0, 25.0, sp) * road * (0.0 if pl.drifting else 1.0), 0.75 + 0.5 * k)
	Sfx.set_loop("wall_grind", (smoothstep(4.0, 40.0, sp) if pl._on_wall else 0.0) * live, 0.7 + 0.5 * k)
	# The faster you go, the brighter the friction.
	_filter("Skate", lerpf(1400.0, 9000.0, clampf(k, 0.0, 1.0)))
	_drive_rivals(pl, live)
	_drive_echo(dt)


## Pitch multiplier for the boost roar. Running on armor, the engine labours: lower, and uneven.
## It bends the sound that is already playing, because one more noise would only blur the mix.
func strain() -> float:
	var amount := _burn * Game.fx_settings.amount("burn_sound", "burn")
	return 1.0 - amount * (0.2 + 0.04 * sin(_burn_clock * TAU * 5.0))


## Set the first low-pass on a bus, if the bus and the filter exist.
func _filter(bus: String, hz: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		return
	for j in AudioServer.get_bus_effect_count(i):
		var fx := AudioServer.get_bus_effect(i, j)
		if fx is AudioEffectLowPassFilter:
			fx.cutoff_hz = hz
			return


func _drive_rivals(pl: RacerMech, live: float) -> void:
	var ear := _ear(pl)
	var wanted := _rivals.slice(0, RIVAL_VOICES)
	for i in RIVAL_VOICES:
		var id := "_%d" % i
		var m = _slots[i]
		if not is_instance_valid(m) or not m in wanted:
			# Fade this voice out where it is, then give it to a rival who has none.
			if Sfx.loop_live("rival_engine", id):
				Sfx.set_loop("rival_engine", 0.0, 1.0, m.aim_center() if is_instance_valid(m) else null, id)
				Sfx.set_loop("rival_drift", 0.0, 1.0, null, id)
				continue
			m = null
			for w in wanted:
				if not w in _slots:
					m = w
					break
			_slots[i] = m
			if m == null:
				continue
		var at: Vector3 = m.aim_center()
		var k := clampf(m.speed() / maxf(m.tuning.top_speed, 1.0), 0.0, 1.4)
		var bend := doppler(at - ear, m.velocity, pl.velocity) * voice(m)
		Sfx.set_loop("rival_engine", (lerpf(0.4, 0.85, k) + (0.3 if m.boosting else 0.0)) * live, (0.75 + 0.45 * k) * bend, at, id)
		Sfx.set_loop("rival_drift", live if m.drifting else 0.0, (0.9 + 0.2 * k) * bend, at, id)
	Sfx.set_loop("pack_atmos", _pack_level * live, 0.9)


func _ear(pl: RacerMech) -> Vector3:
	var cam := get_viewport().get_camera_3d()
	return cam.global_position if cam != null else pl.aim_center()


## Pitch multiplier for a source moving at `source`, heard by someone moving at `listener`.
static func doppler(offset: Vector3, source: Vector3, listener: Vector3) -> float:
	if offset.length() < 1.0:
		return 1.0
	var away := offset.normalized()
	return clampf((SOUND_SPEED + listener.dot(away)) / maxf(SOUND_SPEED + source.dot(away), 60.0), 0.6, 1.6)


# --- enclosed spaces -------------------------------------------------------------------
func _drive_echo(dt: float) -> void:
	_enclosed = move_toward(_enclosed, _enclosed_now, dt * 3.0)
	_echo(_enclosed)


func _echo(amount: float) -> void:
	for bus in ECHO_BUSES:
		var i := AudioServer.get_bus_index(bus)
		if i < 0:
			continue
		for j in AudioServer.get_bus_effect_count(i):
			var fx := AudioServer.get_bus_effect(i, j)
			if fx is AudioEffectReverb:
				fx.wet = TUNNEL_WET * amount
				if AudioServer.is_bus_effect_enabled(i, j) != (amount > 0.01):
					AudioServer.set_bus_effect_enabled(i, j, amount > 0.01)   # costs nothing in the open


func rest_effects() -> void:
	_enclosed = 0.0
	_enclosed_now = 0.0
	_echo(0.0)
	_filter("Skate", 9000.0)


## Three rays: straight up and up to each side. All three blocked = a tunnel.
func _look_around(pl: RacerMech) -> void:
	var fx := MachineFx.of(pl)
	var from := pl.aim_center()
	var ground := _ray(pl, from, from + Vector3.DOWN * 5.0)
	if not ground.is_empty():
		_surface = fx.surface(ground.collider)
	var right := pl.heading.cross(Vector3.UP).normalized()
	var over := not _ray(pl, from, from + Vector3.UP * 22.0).is_empty()
	var blocked := 1.0 if over else 0.0
	for side: float in [-1.0, 1.0]:
		if not _ray(pl, from, from + (right * side + Vector3.UP * 0.6).normalized() * 34.0).is_empty():
			blocked += 1.0
	_enclosed_now = blocked / 3.0 if over else 0.0
	if over and not _overhead and pl.speed() > 35.0 and not _was.is_empty():
		Sfx.play("structure_pass")
	_overhead = over


func _ray(pl: RacerMech, from: Vector3, to: Vector3) -> Dictionary:
	return pl.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Game.LAYER_WORLD))


# --- moments, every physics tick ---------------------------------------------------------
func _physics_process(dt: float) -> void:
	var pl := Game.player() as RacerMech
	if pl == null or not pl.is_inside_tree() or pl.tuning == null:
		_forget()
		return
	if pl != _pl:
		_forget()
		_pl = pl
	if Game.ui_open:
		return
	_tick += 1
	if _tick % LOOK_EVERY == 0:
		_look_around(pl)
		_find_rivals(pl)
	_watch_machines()
	_watch_player(pl, dt)
	_watch_race(pl, dt)


func _forget() -> void:
	if _pl == null and _was.is_empty():
		return
	_pl = null
	_was.clear()
	_race = null
	_race_was.clear()
	_rivals.clear()
	_deaths.clear()
	_burning.clear()
	_ahead.clear()
	_pack_level = 0.0
	_enclosed_now = 0.0
	_pull = 0.0
	_spd_prev = 0.0
	_wrong_t = 0.0
	_slid = false
	_burn = 0.0
	_burn_was = false
	_armed = {"energy_low": true, "energy_empty": true, "energy_full": false, "armor_low": true}
	for i in RIVAL_VOICES:
		_slots[i] = null


## Fire once when `now` becomes true; wait for `reset` before it can fire again.
func _once(sound: String, now: bool, reset: bool) -> void:
	if now and _armed[sound]:
		_armed[sound] = false
		Sfx.play(sound)
	elif reset:
		_armed[sound] = true


func _watch_player(pl: RacerMech, dt: float) -> void:
	var t := pl.tuning
	var now := {"jetting": pl.jetting, "throttle": pl.throttle_in, "side_cd": pl.side_cd,
		"fuel": pl.fuel, "armor": pl.armor_charge, "ready": pl.ready_attack_target() != null}
	if _was.is_empty():
		_was = now
		return
	var playing := pl.is_alive() and not pl.race_recovering and not pl.locked
	if playing:
		# Engine. A flick of boost has no tail to cut off, so only a real burn gets one.
		# At top speed the burn can blink off for a tick, so wait to be sure it's over.
		if pl.boosting:
			_boost_t += dt
			_boost_off = 0.0
		elif _boost_t > 0.0:
			_boost_off += dt
			if _boost_off > 0.06:
				if _boost_t > 0.35:
					Sfx.play("boost_end", null, 0.0, voice(pl))
				_boost_t = 0.0
		if _was.throttle > 0.5 and pl.throttle_in <= 0.5 and pl.speed() > 25.0:
			Sfx.play("engine_decel", null, 0.0, voice(pl))
		if pl.jetting and not _was.jetting:
			Sfx.play("jet_start", null, 0.0, voice(pl))
		elif pl.jump_pressed and not pl.grounded and pl.fuel <= 0.0:
			Sfx.play("action_denied")
		if _was.side_cd > 0.0 and _was.side_cd < 0.1 and pl.side_cd <= 0.0:
			Sfx.play("shunt_ready")
		# Grip coming back after a real slide.
		if pl.grounded and pl.speed() > 20.0:
			if pl.slip > 0.3:
				_slid = true
			elif _slid and pl.slip < 0.08:
				_slid = false
				Sfx.play("grip_recover")
		else:
			_slid = false
		_watch_bars(pl, dt)
		var burning := SpeedSense.burning(pl)
		if burning and not _burn_was and Game.fx_settings.number("burn_sound") > 0.0:
			# The reserve latching in: the blade's latch, slowed until it is heavy.
			Sfx.play("blade_deploy", null, linear_to_db(Game.fx_settings.number("burn_sound")), 0.45)
		_burn_was = burning
		if now.ready and not _was.ready:
			Sfx.play("attack_ready")
	var hurt: float = _was.armor - pl.armor_charge
	if hurt > t.armor_max * 0.22:
		Sfx.play("chassis_damage", pl.aim_center(), 0.0, voice(pl))
	_was = now


## Energy and armor. Same thresholds as the HUD, so the bar and the sound agree.
func _watch_bars(pl: RacerMech, dt: float) -> void:
	var t := pl.tuning
	if pl.fuel > _was.fuel + 0.1 or pl.armor_charge > _was.armor + 0.1:
		# Refilled in one go by a respawn, which has its own sound.
		_armed = {"energy_low": true, "energy_empty": true, "energy_full": false, "armor_low": true}
		_refill = {"energy": 0.0, "armor": 0.0}
		return
	var price := t.hybrid_ignition_cost if Game.boost_input_mode == "hybrid" else t.side_cost
	_once("energy_empty", pl.fuel <= 0.001, pl.fuel > price)
	_once("energy_low", pl.fuel < price and pl.fuel > 0.001 and pl.fuel < _was.fuel, pl.fuel > price * 1.6)
	_once("armor_low", pl.armor_charge < t.impact_charge_cost, pl.armor_charge > t.impact_charge_cost * 1.6)
	_once("energy_full", pl.fuel >= t.fuel_max, pl.fuel < t.fuel_max * 0.5)
	# A bar starting to refill after a pause, but only if it was worth refilling.
	for bar in [["energy", pl.fuel, _was.fuel, t.fuel_max], ["armor", pl.armor_charge, _was.armor, t.armor_max]]:
		if bar[1] > bar[2]:
			if _refill[bar[0]] > 0.8 and bar[1] < bar[3] * 0.6:
				Sfx.play(bar[0] + "_recharge")
			_refill[bar[0]] = 0.0
		else:
			_refill[bar[0]] += dt
	# Loose plates: the lower the armor, the more often they knock.
	var left := pl.armor_charge / maxf(t.armor_max, 0.01)
	if left < LOW_ARMOR_RATTLE and pl.grounded and pl.speed() > 15.0:
		_rattle_t -= dt
		if _rattle_t <= 0.0:
			_rattle_t = randf_range(0.25, 0.9) + left * 2.0
			Sfx.play("damaged_rattle", null, lerpf(0.0, -8.0, left / LOW_ARMOR_RATTLE), randf_range(0.85, 1.2))


func _find_rivals(pl: RacerMech) -> void:
	var here := pl.global_position
	var near: Array[RacerMech] = []
	var far := 0.0
	for node in get_tree().get_nodes_in_group("race_mech"):
		var m := node as RacerMech
		if m == null or m == pl or not m.is_alive() or m.race_recovering or not m.model.visible:
			continue
		var d := m.global_position.distance_to(here)
		if d < RIVAL_RANGE:
			near.append(m)
			_watch_pass(pl, m, d)
		elif d < PACK_RANGE:
			far += 1.0 - (d - RIVAL_RANGE) / (PACK_RANGE - RIVAL_RANGE)
			_ahead.erase(m.get_instance_id())
	near.sort_custom(func(a, b): return a.global_position.distance_squared_to(here) < b.global_position.distance_squared_to(here))
	# Whoever already has a voice keeps it unless someone is clearly closer.
	if near.size() > RIVAL_VOICES:
		for i in range(RIVAL_VOICES, near.size()):
			var last := near[RIVAL_VOICES - 1]
			if near[i] in _slots and not last in _slots and near[i].global_position.distance_to(here) < last.global_position.distance_to(here) * 1.25:
				near[RIVAL_VOICES - 1] = near[i]
				near[i] = last
				break
	_rivals = near
	_pack_level = clampf(far / 4.0, 0.0, 1.0)


## Someone goes by, either way, close and quickly enough to feel the air move.
func _watch_pass(pl: RacerMech, m: RacerMech, d: float) -> void:
	var id := m.get_instance_id()
	var along := (m.global_position - pl.global_position).dot(pl.heading)
	var before: float = _ahead.get(id, 0.0)
	if absf(along) < 1.5:
		return   # alongside: wait until one of you is clearly past
	if before != 0.0 and signf(along) != signf(before) and d < 16.0 and (m.velocity - pl.velocity).length() > 7.0:
		Sfx.play("rival_pass", m.aim_center(), 0.0, voice(m))
	_ahead[id] = along


func _watch_machines() -> void:
	for node in get_tree().get_nodes_in_group("race_mech"):
		var m := node as RacerMech
		if m == null:
			continue
		var id := m.get_instance_id()
		if _deaths.has(id) and m.deaths > _deaths[id]:
			Sfx.play("frame_lost", m.aim_center())
		_deaths[id] = m.deaths
		if m.boosting:
			_burning[id] = Sfx._now


func _watch_race(pl: RacerMech, dt: float) -> void:
	if _race == null:
		_race = pl.get_parent() as Race
		if _race == null:
			return
	var now := {"state": _race.state, "cp": _race.next_cp, "lap": _race.lap}
	if _race_was.is_empty():
		_race_was = now
		if _race.state == "countdown":
			Sfx.play("countdown")   # the "3"; race.gd plays 2 and 1
		return
	# Gates are close together, so only a time trial, where each one shows a split, chirps.
	if now.cp > _race_was.cp and _race.pack == null:
		Sfx.play("checkpoint")
	if now.lap > _race_was.lap and _race.pack != null and now.lap == RacePack.LAPS:
		get_tree().create_timer(0.9).timeout.connect(func(): Sfx.play("final_lap"))
	if now.state != _race_was.state and now.state in ["finished", "arrived"]:
		Sfx.play("race_finish")
	_wrong_t = _wrong_t + dt if pl.wrong_way and now.state == "run" and not pl.race_recovering else 0.0
	if _wrong_t > 0.8:
		Sfx.play("wrong_way")   # repeats at the board's Min Gap
	_race_was = now


# --- menus -----------------------------------------------------------------------------
func _focus_moved(c: Control) -> void:
	if not Game.ui_open:
		return
	Sfx.play("ui_move")
	if c is BaseButton and not c.pressed.is_connected(_chosen):
		c.pressed.connect(_chosen)


func _chosen() -> void:
	Sfx.play("ui_select")
