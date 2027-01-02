extends Node
## Shared state and helpers. An autoload ("Game").
## Ported from Tempo (Dec 20): only the parts the racer uses.

const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_GHOST := 16

signal message(text: String, color: Color)
## Style feed: a named moment (CRASH, DRIFT BOOST +12, CLEAN LANDING...).
@warning_ignore("unused_signal") # Emitted by racers and race control through the Game autoload.
signal style_event(label: String, gain: float)

var rng := RandomNumberGenerator.new()
## True while a menu or panel is open (gameplay input is ignored).
var ui_open := false
# Unsaved frame drafts survive scene reloads, but never write to disk implicitly.
# Each entry carries independent working and last-saved snapshots.
var frame_drafts := {}
var race_startup_applied := false
const STYLE_PROTOTYPE := 0
const STYLE_HAZE_INK := 1
const STYLE_NAMES := ["PROTOTYPE", "HAZE INK"]
var style := STYLE_HAZE_INK
var palette := 1
const INK_FULL := 0
const INK_SELECTIVE := 1
const INK_NONE := 2
const INK_HAND_DRAWN := 3
var ink_mode := INK_SELECTIVE
## How solid the HUD gauges are while nothing is happening to them.
const HUD_OPACITY := 0.65
var hud_opacity := HUD_OPACITY
var illustrated_materials := false
const INK_NAMES := ["FULL INK", "SELECTIVE", "NO INK", "HAND DRAWN"]
# key, label, default, minimum, maximum, step, tooltip
const INK_FIELDS := [
	["near_width", "Near width (px)", 1.5, 0.5, 4.0, 0.1, "Line weight close to the racer."],
	["far_width", "Far width (px)", 0.7, 0.25, 3.0, 0.05, "Finer lines in the distance."],
	["fade_distance", "Fade distance (m)", 350.0, 30.0, 1500.0, 10.0, "Fade starts halfway to this distance."],
	["threshold", "Edge threshold", 0.025, 0.001, 0.15, 0.001, "Higher values ignore smaller depth changes."],
	["softness", "Edge softness", 0.025, 0.001, 0.15, 0.001, "Width of the soft threshold transition."],
	["ink_alpha", "Opacity", 0.85, 0.0, 1.0, 0.05, "Strength of palette-coloured ink."],
	["surface_ink", "Surface ink mix", 0.0, 0.0, 1.0, 0.05, "Tint Hand Drawn lines from the nearest visible opaque surface. Zero uses palette ink."],
	["jitter_pixels", "Jitter (px)", 1.0, 0.0, 3.0, 0.05, "Irregular, centred displacement of the depth taps."],
	["jitter_speed", "Jitter motion", 0.15, 0.0, 2.0, 0.05, "Zero freezes the noise pattern in screen space."],
	["boost_shake", "Boost shake (px)", 0.0, 0.0, 6.0, 0.1, "Added while boosting near top speed, on top of the jitter above. Zero turns it off."],
	["boost_shake_rate", "Boost shake rate (per s)", 14.0, 2.0, 30.0, 1.0, "How often the shaken lines are redrawn."],
]
var ink_settings := {}

func reset_ink_settings() -> void:
	ink_settings.clear()
	for row in INK_FIELDS:
		ink_settings[row[0]] = row[2]

func full_ink_supported() -> bool:
	return RenderingServer.get_current_rendering_method() == "forward_plus"

func effective_ink_mode() -> int:
	return INK_HAND_DRAWN if ink_mode == INK_FULL and not full_ink_supported() else ink_mode

## Which frame you're driving ("light" / "medium" / "heavy"); survives restarts.
var frame_id := "light"
var course_id := "original"
## Selected rules (constant labels retained for telemetry).
const resource_mode := "separate"
# Center energy and armor display.
const charge_hud := "center"
# Contact comparisons: body contact, manual contextual attacks, reflex shoves.
const CONTACT_MODES := ["enhanced", "blade", "reflexive"]
const RANGED_MODES := ["precision", "assisted", "concussive"]
var ranged_mode := "precision"
var ranged_enabled := false
var ai_ranged_enabled := false
var contact_mode := "enhanced"
const boost_mode := "sustained"
# A/B comparator; does not change the bot input contract.
const BOOST_INPUT_MODES := ["buttons", "vector", "hybrid"]
var boost_input_mode := "buttons"
const BOOST_SPEED_MODES := ["capped", "resource"]
var boost_speed_mode := "capped"
var start_energy_empty := false
var armor_active_only := false
var boost_recharge_scale := 1.0
var race_recovery_delay := 2.0 # seconds after destruction; same for all racers
# Momentum handling is the standard.
const handling_mode := "momentum"
# Road contact: "hold" = each frame's road hold decides when a crest throws you;
# "snap" = the old rule, stuck to any shape of road. Applies to every racer.
const ROAD_MODES := ["hold", "snap"]
var road_mode := "hold"
# These two experiments apply to the laboratory player only.
var lab_active_recovery := true
var lab_air_alignment := true
var lab_scenario := 0
var lab_entry := 0   # jump/grinding wing entry speed: 0 as designed, 1 slow, 2 frame top speed
var race_mode := "trial"
# Total machines including the player. Session-local, like race format.
const MIN_RACERS := 2
const MAX_RACERS := 16
var racer_count := 5
# Pending/session roster overrides, one per AI grid slot. Empty or "auto"
# preserves the historical alternating frame rotation.
const RIVAL_FRAME_CHOICES := ["auto","light","medium","heavy"]
var rival_frames: Array[String] = []

func rival_frame_choice(slot: int) -> String:
	if slot<0 or slot>=rival_frames.size(): return "auto"
	return rival_frames[slot] if rival_frames[slot] in RIVAL_FRAME_CHOICES else "auto"

func set_rival_frame_preset(value: String) -> bool:
	var choices := value.split(",",false)
	if choices.is_empty() or choices.size()>MAX_RACERS-1: return false
	for choice in choices:
		if choice not in RIVAL_FRAME_CHOICES: return false
	rival_frames.clear()
	if choices.size()==1:
		for i in MAX_RACERS-1: rival_frames.append(choices[0])
	else:
		rival_frames.assign(choices)
	return true

var section_test := false
# Track Lab's "Drive from here": {course, s, speed_kmh}. Empty means the section markers decide.
var drive_from := {}
const AI_POLICIES := ["predictive", "fast", "momentum", "momentum_preview", "momentum_economy"]
var ai_skill := "momentum_preview"
var ai_debug := false
var ai_profile := false
# Visual-only far racer foot IK sampling; never changes movement or attack timing.
var rig_ray_lod := true
# A/B: cached analytic limb poses (visual only; independent of foot ray sampling).
var rig_pose_cache := false
# Session comparison. 0 full, 1 reduced hidden rigs, 2 directed pursuit pack.
var rival_detail_mode := 1
var race_profile := preload("res://scripts/race/race_profiler.gd").new()

func set_ai_profile(on: bool) -> void:
	if ai_profile != on:
		race_profile.reset()
	ai_profile = on

var pilot_settings := preload("res://scripts/race/pilot_settings.gd").new()
var rig_settings := preload("res://scripts/racer/rig/rig_settings.gd").new()
var fx_settings := preload("res://scripts/fx/fx_settings.gd").new()
var camera_settings := preload("res://scripts/racer/camera_settings.gd").new()

var _flash_mesh: SphereMesh


func _ready() -> void:
	rng.randomize()
	reset_ink_settings()
	if not TuningStore.testing() or TuningStore.shared_test():
		load_experiment_defaults(TuningStore.development_build(), TuningStore.shared_test())
	# Startup override for reproducible probes; subsequent menu changes survive
	# scene restarts rather than being overwritten by the command-line value.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rival-detail="):
			rival_detail_mode = clampi(int(arg.get_slice("=",1)),0,2)
		if arg == "--optimized-ik":
			rig_pose_cache = true
		elif arg == "--baseline-ik":
			rig_pose_cache = false
		elif arg.begins_with("--racers="):
			var value := arg.trim_prefix("--racers=")
			if value.is_valid_int():
				racer_count = clampi(value.to_int(),MIN_RACERS,MAX_RACERS)
		elif arg.begins_with("--frame=") and arg.trim_prefix("--frame=") in RigFrames.ORDER:
			frame_id = arg.trim_prefix("--frame=")
		elif arg.begins_with("--rival-frames="):
			if not set_rival_frame_preset(arg.trim_prefix("--rival-frames=")):
				push_warning("Invalid --rival-frames; use auto, light, medium, heavy or a comma-separated list.")
		elif arg.begins_with("--ai=") and arg.trim_prefix("--ai=") in AI_POLICIES:
			ai_skill = arg.trim_prefix("--ai=")
		elif arg.begins_with("--boost-speed=") and arg.trim_prefix("--boost-speed=") in BOOST_SPEED_MODES:
			boost_speed_mode = arg.trim_prefix("--boost-speed=")
		elif arg.begins_with("--road=") and arg.trim_prefix("--road=") in ROAD_MODES:
			road_mode = arg.trim_prefix("--road=")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()
	if not TuningStore.testing() or TuningStore.shared_test():
		camera_settings.load_saved(TuningStore.shared_test())
		load_visual_defaults(TuningStore.development_build(), TuningStore.shared_test())
		rig_settings.load_saved(TuningStore.shared_test())
	_flash_mesh = SphereMesh.new()
	_flash_mesh.radius = 0.5
	_flash_mesh.height = 1.0
	_flash_mesh.radial_segments = 10
	_flash_mesh.rings = 5


# Experiment choices are explicit snapshots, independent of tuning and visuals.
func experiment_snapshot() -> Dictionary:
	return {
		"boost_input_mode": boost_input_mode,
		"boost_speed_mode": boost_speed_mode,
		"start_energy_empty": start_energy_empty,
		"armor_active_only": armor_active_only,
		"boost_recharge_scale": boost_recharge_scale,
		"race_recovery_delay": race_recovery_delay,
		"road_mode": road_mode,
		"contact_mode": contact_mode,
		"ranged_enabled": ranged_enabled,
		"ranged_mode": ranged_mode,
		"ai_ranged_enabled": ai_ranged_enabled,
		"lab_active_recovery": lab_active_recovery,
		"lab_air_alignment": lab_air_alignment,
	}


func experiment_defaults_path() -> String:
	return TuningStore.shared_file("experiments.cfg") if TuningStore.development_build() else TuningStore.local_file("experiments.cfg")


func save_experiment_defaults() -> Error:
	var cfg := ConfigFile.new()
	var snapshot := experiment_snapshot()
	for key in snapshot:
		cfg.set_value("experiments", key, snapshot[key])
	return TuningStore.write_config(cfg, experiment_defaults_path())


func load_experiment_defaults(dev: bool, shared_only := false) -> void:
	boost_input_mode = "buttons"
	boost_speed_mode = "capped"
	start_energy_empty = true
	armor_active_only = true
	boost_recharge_scale = 0.5
	race_recovery_delay = 2.0
	road_mode = "hold"
	contact_mode = "reflexive"
	ranged_enabled = true
	ranged_mode = "concussive"
	ai_ranged_enabled = false
	lab_active_recovery = true
	lab_air_alignment = true
	if _apply_experiment_defaults(TuningStore.shared_file("experiments.cfg")) and (dev or shared_only):
		return
	if not shared_only:
		_apply_experiment_defaults(TuningStore.local_file("experiments.cfg"))


func _apply_experiment_defaults(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK or not cfg.has_section("experiments"):
		push_warning("Unable to read experiment defaults: " + path)
		return false
	# Names are stable even if menu options are reordered. Ignore invalid or retired modes.
	var modes := {"boost_input_mode": BOOST_INPUT_MODES, "boost_speed_mode": BOOST_SPEED_MODES, "road_mode": ROAD_MODES, "contact_mode": CONTACT_MODES, "ranged_mode": RANGED_MODES}
	for key in modes:
		if not cfg.has_section_key("experiments", key): continue
		var value: Variant = cfg.get_value("experiments", key, null)
		if value is String and value in modes[key]:
			set(key, value)
	race_recovery_delay=clampf(float(cfg.get_value("experiments","race_recovery_delay",race_recovery_delay)),0.0,5.0)
	var recharge: Variant = cfg.get_value("experiments", "boost_recharge_scale", null)
	if recharge is float or recharge is int:
		boost_recharge_scale = clampf(float(recharge), 0.0, 1.0)
	for key in ["lab_active_recovery", "lab_air_alignment", "start_energy_empty", "armor_active_only", "ranged_enabled", "ai_ranged_enabled"]:
		var value: Variant = cfg.get_value("experiments", key, null)
		if value is bool:
			set(key, value)
	return true


# Visual preferences are explicit snapshots, independent of physics and camera tuning.
func visual_defaults_path() -> String:
	return TuningStore.shared_file("visuals.cfg") if TuningStore.development_build() else TuningStore.local_file("visuals.cfg")


func save_visual_defaults() -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("visuals", "style", STYLE_NAMES[style])
	cfg.set_value("visuals", "palette", StyleDirector.PALETTES[palette]["name"])
	cfg.set_value("visuals", "ink", INK_NAMES[ink_mode])
	cfg.set_value("visuals", "illustrated_materials", illustrated_materials)
	cfg.set_value("visuals", "hud_opacity", hud_opacity)
	for row in INK_FIELDS:
		cfg.set_value("hand_drawn_ink", row[0], ink_settings[row[0]])
	fx_settings.write(cfg)
	return TuningStore.write_config(cfg, visual_defaults_path())


func load_visual_defaults(dev: bool, shared_only := false) -> void:
	style = STYLE_HAZE_INK
	palette = 1
	ink_mode = INK_SELECTIVE
	illustrated_materials = false
	hud_opacity = HUD_OPACITY
	reset_ink_settings()
	fx_settings.reset_defaults()
	var shared := TuningStore.shared_file("visuals.cfg")
	if _apply_visual_defaults(shared) and (dev or shared_only):
		return
	if not shared_only:
		_apply_visual_defaults(TuningStore.local_file("visuals.cfg"))


func _apply_visual_defaults(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK or not cfg.has_section("visuals"):
		push_warning("Unable to read visual defaults: " + path)
		return false
	# Persist names, not menu indices, so retiring or reordering styles is safe.
	var stored: Variant = cfg.get_value("visuals", "style", "")
	if stored is String and stored in STYLE_NAMES:
		style = STYLE_NAMES.find(stored)
	stored = cfg.get_value("visuals", "palette", "")
	for i in StyleDirector.PALETTES.size():
		if stored is String and stored == StyleDirector.PALETTES[i]["name"]:
			palette = i
			break
	stored = cfg.get_value("visuals", "ink", "")
	if stored is String and stored in INK_NAMES:
		ink_mode = INK_NAMES.find(stored)
	stored = cfg.get_value("visuals", "illustrated_materials", illustrated_materials)
	if stored is bool:
		illustrated_materials = stored
	stored = cfg.get_value("visuals", "hud_opacity", hud_opacity)
	if (stored is float or stored is int) and is_finite(float(stored)):
		hud_opacity = clampf(float(stored), 0.2, 1.0)
	for row in INK_FIELDS:
		stored = cfg.get_value("hand_drawn_ink", row[0], ink_settings[row[0]])
		if (stored is float or stored is int) and is_finite(float(stored)):
			ink_settings[row[0]] = clampf(float(stored), row[3], row[4])
	fx_settings.read(cfg)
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
## Controller-first (PlayStation layout):
##   L-stick steer, R2 throttle, L2 brake (tap/hold) / drift (hold + steer)
##   ✕ jump (tap) / jump jets (hold, uses booster fuel), □ hold forward boost
##   △ hold: back to the track, R-stick look around
##   D-pad ◀ ▶ switch frame, Start restart, Select/Esc menu
func _setup_input() -> void:
	_add("steer_left", [_key(KEY_A), _key(KEY_LEFT), _axis(JOY_AXIS_LEFT_X, -1.0)], 0.08)
	_add("steer_right", [_key(KEY_D), _key(KEY_RIGHT), _axis(JOY_AXIS_LEFT_X, 1.0)], 0.08)
	_add("throttle", [_key(KEY_W), _key(KEY_UP), _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)], 0.05)
	_add("brake", [_key(KEY_S), _key(KEY_DOWN), _key(KEY_SHIFT), _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)], 0.1)
	_add("jump", [_key(KEY_SPACE), _btn(JOY_BUTTON_A)])
	_add("quick_boost", [_key(KEY_Q), _key(KEY_E), _btn(JOY_BUTTON_X)])
	_add("melee", [_key(KEY_F), _btn(JOY_BUTTON_B)])
	_add("fire", [_key(KEY_F), _btn(JOY_BUTTON_RIGHT_SHOULDER)])
	_add("side_boost_left", [_key(KEY_Z), _btn(JOY_BUTTON_LEFT_SHOULDER)])
	_add("side_boost_right", [_key(KEY_C), _btn(JOY_BUTTON_RIGHT_SHOULDER)])
	_add("reset", [_key(KEY_R), _btn(JOY_BUTTON_Y)])
	# Separate actions keep the original pad bindings intact for A/B testing.
	_add("vector_left", [_key(KEY_Z), _axis(JOY_AXIS_RIGHT_X, -1.0)])
	_add("vector_right", [_key(KEY_C), _axis(JOY_AXIS_RIGHT_X, 1.0)])
	_add("vector_forward", [_key(KEY_Q), _key(KEY_E), _axis(JOY_AXIS_RIGHT_Y, -1.0)])
	_add("vector_back", [_key(KEY_X), _axis(JOY_AXIS_RIGHT_Y, 1.0)])
	_add("vector_throttle", [_axis(JOY_AXIS_LEFT_Y, -1.0)], 0.15)
	_add("look_left", [_axis(JOY_AXIS_RIGHT_X, -1.0)])
	_add("look_right", [_axis(JOY_AXIS_RIGHT_X, 1.0)])
	_add("look_up", [_axis(JOY_AXIS_RIGHT_Y, -1.0)])
	_add("look_down", [_axis(JOY_AXIS_RIGHT_Y, 1.0)])
	# No F-keys: Godot's editor grabs them while the game runs inside it.
	_add("restart", [_key(KEY_ENTER), _btn(JOY_BUTTON_START)])
	_add("frame_prev", [_key(KEY_1), _btn(JOY_BUTTON_DPAD_LEFT)])
	_add("frame_next", [_key(KEY_2), _btn(JOY_BUTTON_DPAD_RIGHT)])
	_add("cycle_style", [])
	_add("cycle_palette", [_btn(JOY_BUTTON_DPAD_UP)])
	_add("cycle_ink", [])
	_add("compare_feel", [_key(KEY_V), _btn(JOY_BUTTON_DPAD_DOWN)])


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
