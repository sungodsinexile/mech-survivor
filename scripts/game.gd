extends Node
## Autoload "Game": input setup, shared constants, run state and tiny FX helpers.

const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_ENEMY := 4
## Enemy missiles: the player's gun hits them; the player's body doesn't collide with them.
const LAYER_MISSILE := 8

signal message(text: String, color: Color)
signal hit_confirmed
## Tempo events: label shown on the HUD, tempo gained. The player listens and adds tempo.
signal style_event(label: String, gain: float)
## An enemy shot passed close to the player without hitting.
signal close_call(power: float)
## Big hits (melee, railgun) pop a number at the target.
signal damage_number(pos: Vector3, amount: float, color: Color)

var rng := RandomNumberGenerator.new()
## True while a menu (tuning panel) owns the mouse; the mech ignores fire input.
var ui_open := false
## Off = no enemies spawn, for practicing movement. Survives restarts.
var enemies_enabled := true
## Visual style (StyleDirector): 0 prototype, 1 comic, 2 realistic, 3 PS2 haze, 4 neon night,
## 5 HAZE INK (the chosen look: the default; selective ink, Dusk desert palette).
var style := 5
const STYLE_NAMES := ["PROTOTYPE", "COMIC", "REALISTIC", "PS2 HAZE", "NEON NIGHT", "HAZE INK"]
## HAZE INK palette (StyleDirector.PALETTES).
var palette := 1
## HAZE INK line mode: 0 full ink, 1 selective (only you + enemies outlined), 2 off.
var ink_mode := 1
const INK_NAMES := ["FULL INK", "SELECTIVE", "NO INK"]
## Look test (December 20): 0 the classic primitive model, 1 the hard-surface model.
var mech_look := 1
const MECH_LOOK_NAMES := ["CLASSIC", "HARD-SURFACE"]
## Best run time this session (seconds), 0 = none yet.
var best_time := 0.0

## Witch time: after a perfect dodge every enemy (and enemy shot) runs slow.
signal witch_time_started
var witch_t := 0.0
var witch_slow := 0.25
var _witch_cd := 0.0
## A SPOTTER has you painted: missiles turn harder, launchers fire sooner.
var painted_t := 0.0
## The duel crater with no ace: an empty room to spawn enemies into (Esc menu).
var mob_lab := false

var _flash_mesh: SphereMesh


func _ready() -> void:
	rng.randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()
	_flash_mesh = SphereMesh.new()
	_flash_mesh.radius = 0.5
	_flash_mesh.height = 1.0
	_flash_mesh.radial_segments = 10
	_flash_mesh.rings = 5


func _physics_process(dt: float) -> void:
	witch_t = maxf(0.0, witch_t - dt)
	_witch_cd = maxf(0.0, _witch_cd - dt)
	painted_t = maxf(0.0, painted_t - dt)


func painted() -> bool:
	return painted_t > 0.0


## Time scale for enemies and their shots (1.0 normally).
func enemy_ts() -> float:
	return witch_slow if witch_t > 0.0 else 1.0


func start_witch_time(duration: float, slow: float, cooldown: float) -> bool:
	if _witch_cd > 0.0 or duration <= 0.0:
		return false
	witch_t = duration
	witch_slow = slow
	_witch_cd = duration + cooldown
	witch_time_started.emit()
	return true


func say(text: String, color := Color(0.85, 0.92, 1.0)) -> void:
	message.emit(text, color)
	print("[msg] ", text)


func player() -> Node:
	return get_tree().get_first_node_in_group("player")


## Expanding, fading glow ball. Used for muzzle flashes, impacts, explosions.
func flash(pos: Vector3, color: Color, size := 1.0, time := 0.15) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var m := MeshInstance3D.new()
	m.mesh = _flash_mesh
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = color
	m.material_override = mat
	scene.add_child(m)
	m.global_position = pos
	m.scale = Vector3.ONE * size * 0.35
	m.reset_physics_interpolation()
	var tw := m.create_tween().set_parallel()
	tw.tween_property(m, "scale", Vector3.ONE * size, time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(mat, "albedo_color:a", 0.0, time)
	tw.chain().tween_callback(m.queue_free)


## A straight glowing beam that fades (railgun).
func beam(from: Vector3, to: Vector3, color: Color, width := 0.2, time := 0.3) -> void:
	var scene := get_tree().current_scene
	var d := from.distance_to(to)
	if scene == null or d < 0.1:
		return
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1, 1, 1)
	m.mesh = bm
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = color
	m.material_override = mat
	scene.add_child(m)
	var up := Vector3.UP if absf((to - from).normalized().dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	m.global_transform = Transform3D(Basis.looking_at(to - from, up) * Basis.from_scale(Vector3(width, width, d)), (from + to) * 0.5)
	m.reset_physics_interpolation()
	var tw := m.create_tween().set_parallel()
	tw.tween_property(mat, "albedo_color:a", 0.0, time)
	tw.tween_property(m, "scale", Vector3(0.05, 0.05, d), time)
	tw.chain().tween_callback(m.queue_free)


## Expanding flat ring (shockwaves, spin slashes). `axis` is the ring's normal.
func ring(pos: Vector3, radius: float, color: Color, time := 0.3, axis := Vector3.UP) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var m := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.85
	tm.outer_radius = 1.0
	tm.rings = 24
	tm.ring_segments = 6
	m.mesh = tm
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = color
	m.material_override = mat
	scene.add_child(m)
	var up := axis.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var basis := Basis(side, up, side.cross(up))
	m.global_transform = Transform3D(basis * Basis.from_scale(Vector3(radius * 0.3, 0.3, radius * 0.3)), pos)
	m.reset_physics_interpolation()
	var tw := m.create_tween().set_parallel()
	tw.tween_property(m, "scale", Vector3(radius, 0.15, radius), time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(mat, "albedo_color:a", 0.0, time)
	tw.chain().tween_callback(m.queue_free)


## A crescent blade trail: an arc in the plane (u, v) around `center`, from angle
## a0 to a1 (radians, measured from u toward v), bright at the leading edge (a1).
## `travel` moves it while it fades (the blade wave flies forward).
func arc(center: Vector3, u: Vector3, v: Vector3, radius: float, a0: float, a1: float, color: Color,
		width := 0.35, life := 0.18, travel := Vector3.ZERO) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	u = u.normalized()
	v = v.normalized()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n := 20
	for i in n + 1:
		var k := float(i) / n
		var a := lerpf(a0, a1, k)
		var dir := u * cos(a) + v * sin(a)
		var w := width * (0.25 + 0.75 * sin(k * PI * 0.5 + 0.0001))   # thick at the leading edge
		var c := color
		c.a = color.a * k * k
		st.set_color(c)
		st.add_vertex(dir * radius * (1.0 - w))
		st.set_color(c)
		st.add_vertex(dir * radius)
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_fog = true
	m.material_override = mat
	scene.add_child(m)
	m.global_position = center
	m.reset_physics_interpolation()
	var tw := m.create_tween().set_parallel()
	tw.tween_property(m, "scale", Vector3.ONE * 1.15, life).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, life).set_ease(Tween.EASE_IN)
	if travel != Vector3.ZERO:
		tw.tween_property(m, "global_position", center + travel, life)
	tw.chain().tween_callback(m.queue_free)


## Camera shake for the player, scaled by distance from the event.
func shake_at(pos: Vector3, strength: float, radius := 40.0) -> void:
	var p := player()
	if p == null:
		return
	var d: float = p.global_position.distance_to(pos)
	var f := clampf(1.0 - d / radius, 0.0, 1.0)
	if f > 0.0:
		p.rig.add_shake(strength * f)


## Brief slow-motion on big hits. Real-time timer so it ends on schedule.
func hitstop(duration := 0.06, scale := 0.08) -> void:
	Engine.time_scale = scale
	await get_tree().create_timer(duration, true, false, true).timeout
	Engine.time_scale = 1.0


func standard_mat(color: Color, metallic := 0.0, roughness := 0.7) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m


func glow_mat(color: Color, energy := 3.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


# --------------------------------------------------------------------------
# Input. Actions are only added if they don't already exist, so you can
# rebind anything in Project Settings > Input Map and it will win.
# --------------------------------------------------------------------------
## Controller-first (PlayStation layout; Xbox equivalents in parentheses):
##   L-stick fly (a little = cruise, past halfway = boost), R-stick camera
##   R1/L1 climb/descend, L2 dodge (tap) / drift (hold + stick) / brake (hold, no stick)
##   R2 machine gun, ✕ strike, □ slash, △ slam, ○ kick, L3 Overdrive, R3 lock-on
##   Select: tuning panel, D-pad down: enemies on/off, Start: restart run
func _setup_input() -> void:
	_add("move_forward", [_key(KEY_W), _axis(JOY_AXIS_LEFT_Y, -1.0)], 0.08)
	_add("move_back", [_key(KEY_S), _axis(JOY_AXIS_LEFT_Y, 1.0)], 0.08)
	_add("move_left", [_key(KEY_A), _axis(JOY_AXIS_LEFT_X, -1.0)], 0.08)
	_add("move_right", [_key(KEY_D), _axis(JOY_AXIS_LEFT_X, 1.0)], 0.08)
	_add("look_left", [_axis(JOY_AXIS_RIGHT_X, -1.0)])
	_add("look_right", [_axis(JOY_AXIS_RIGHT_X, 1.0)])
	_add("look_up", [_axis(JOY_AXIS_RIGHT_Y, -1.0)])
	_add("look_down", [_axis(JOY_AXIS_RIGHT_Y, 1.0)])
	_add("ascend", [_key(KEY_SPACE), _btn(JOY_BUTTON_RIGHT_SHOULDER)])
	_add("descend", [_key(KEY_CTRL), _key(KEY_C), _btn(JOY_BUTTON_LEFT_SHOULDER)])
	_add("dodge", [_key(KEY_SHIFT), _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)])
	_add("gun", [_mouse(MOUSE_BUTTON_LEFT), _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)])
	_add("atk_strike", [_mouse(MOUSE_BUTTON_RIGHT), _key(KEY_J), _btn(JOY_BUTTON_A)])
	_add("ultimate", [_key(KEY_F), _btn(JOY_BUTTON_Y)])
	_add("surge", [_key(KEY_Q), _btn(JOY_BUTTON_LEFT_STICK)])
	_add("lock", [_key(KEY_TAB), _mouse(MOUSE_BUTTON_MIDDLE), _btn(JOY_BUTTON_RIGHT_STICK)])
	# No F-keys: Godot's editor grabs them while the game runs inside it (F8
	# stops the game). Keyboard players use the Esc menu (DevMenu) for all of these.
	_add("toggle_enemies", [_btn(JOY_BUTTON_DPAD_DOWN)])
	_add("restart", [_btn(JOY_BUTTON_START)])
	_add("switch_level", [_btn(JOY_BUTTON_DPAD_UP)])
	_add("cycle_style", [_btn(JOY_BUTTON_DPAD_LEFT)])
	_add("cycle_palette", [_btn(JOY_BUTTON_DPAD_RIGHT)])
	_add("cycle_ink", [])


func _add(action: String, events: Array, deadzone := 0.25) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, deadzone)
	for e in events:
		InputMap.action_add_event(action, e)


func _key(k: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = k
	return e


func _mouse(b: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = b
	return e


func _btn(b: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	return e


func _axis(a: JoyAxis, v: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = a
	e.axis_value = v
	return e
