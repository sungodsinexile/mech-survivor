class_name StyleDirector
extends Node
## Visual style test: restyles the whole scene live (level, mech, enemies, sky,
## lighting, post-processing). D-pad left / F4 cycles. Nothing is baked: the level
## keeps its prototype materials underneath, and every mesh remembers its original
## material, so styles can be swapped freely and new things (enemies, effects) are
## styled as they spawn.
##
## PROTOTYPE restores base materials; HAZE INK is the game's art direction.
## Four outline treatments are available within HAZE INK.
##
## The sky is Earth's. The last three HAZE INK palettes belong to the setting in
## docs/WORLD.md, named for what causes the light; the first three predate it.

const LEVEL_MATS := {
	"res://materials/rock.tres": "rock", "res://materials/rock_dark.tres": "rock_dark",
	"res://materials/sand.tres": "sand", "res://materials/grid_path.tres": "gold",
	"res://materials/kit_steel.tres": "steel", "res://materials/kit_paint.tres": "paint",
	"res://materials/kit_strip.tres": "strip", "res://materials/kit_rust.tres": "rust",
	"res://materials/kit_hull.tres": "hull", "res://materials/kit_hull_red.tres": "hull",
	"res://materials/kit_hull_ochre.tres": "hull", "res://materials/kit_hull_bone.tres": "hull",
	"res://materials/kit_concrete.tres": "concrete",
	"res://materials/kit_leaf.tres": "leaf",
}

# Only explicitly known scenery and frame roles participate in the preview.
const ILLUSTRATED := {
	"sand": "pavement", "concrete": "concrete", "steel": "structural_steel",
	"paint": "safety_paint", "hull": "painted_steel", "rust": "painted_steel",
}

## HAZE INK palettes. Not blue/orange.
const PALETTES := [
	{"name": "ARZACH", "sky_top": Color(0.5, 0.86, 0.74), "horizon": Color(1.0, 0.87, 0.8), "bottom": Color(0.78, 0.55, 0.6),
		"fog": Color(1.0, 0.83, 0.8), "ambient": Color(0.78, 0.66, 0.92), "sun": Color(1.0, 0.96, 0.88),
		"rock_low": Color(0.9, 0.38, 0.45), "rock_high": Color(1.0, 0.74, 0.62), "dark_low": Color(0.62, 0.22, 0.38), "dark_high": Color(0.85, 0.45, 0.5),
		"strata": Color(0.45, 0.12, 0.25), "sand": Color(1.0, 0.92, 0.74), "arch": Color(0.4, 0.88, 0.62), "ink": Color(0.3, 0.07, 0.2),
		"accent": Color(1.0, 0.38, 0.42), "glow": Color(1.0, 0.72, 0.62), "steel": Color(0.24, 0.34, 0.4), "paint": Color(0.98, 0.92, 0.42), "light": Color(0.55, 1.0, 0.82)},
	{"name": "DUSK DESERT", "sky_top": Color(0.42, 0.26, 0.72), "horizon": Color(0.98, 0.62, 0.74), "bottom": Color(0.5, 0.3, 0.45),
		"fog": Color(0.9, 0.58, 0.72), "ambient": Color(0.7, 0.52, 0.92), "sun": Color(1.0, 0.92, 0.8),
		"rock_low": Color(0.82, 0.55, 0.12), "rock_high": Color(1.0, 0.86, 0.42), "dark_low": Color(0.5, 0.44, 0.12), "dark_high": Color(0.72, 0.62, 0.22),
		"strata": Color(0.4, 0.18, 0.3), "sand": Color(1.0, 0.94, 0.68), "arch": Color(0.98, 0.25, 0.6), "ink": Color(0.2, 0.06, 0.28),
		"accent": Color(0.98, 0.25, 0.6), "glow": Color(1.0, 0.62, 0.85), "steel": Color(0.3, 0.24, 0.42), "paint": Color(0.36, 0.95, 0.85), "light": Color(0.78, 1.0, 0.38)},
	{"name": "ACID", "sky_top": Color(0.82, 0.92, 0.48), "horizon": Color(0.98, 0.98, 0.84), "bottom": Color(0.6, 0.62, 0.4),
		"fog": Color(0.9, 0.95, 0.74), "ambient": Color(0.62, 0.8, 0.55), "sun": Color(1.0, 1.0, 0.85),
		"rock_low": Color(0.5, 0.22, 0.42), "rock_high": Color(0.86, 0.52, 0.6), "dark_low": Color(0.32, 0.14, 0.32), "dark_high": Color(0.55, 0.28, 0.45),
		"strata": Color(0.2, 0.06, 0.18), "sand": Color(0.78, 0.88, 0.5), "arch": Color(1.0, 0.92, 0.25), "ink": Color(0.12, 0.06, 0.12),
		"accent": Color(0.62, 0.95, 0.2), "glow": Color(0.85, 1.0, 0.5), "steel": Color(0.28, 0.3, 0.22), "paint": Color(1.0, 0.5, 0.2), "light": Color(1.0, 0.42, 0.75)},
	# After the bora has blown for a day: air scrubbed clean, bleached limestone, long views.
	{"name": "BORA", "sky_top": Color(0.02, 0.24, 0.5), "horizon": Color(0.62, 0.93, 0.9), "bottom": Color(0.5, 0.6, 0.62),
		"fog": Color(0.62, 0.86, 0.9), "ambient": Color(0.68, 0.64, 0.88), "sun": Color(1.0, 0.97, 0.9),
		"rock_low": Color(0.8, 0.75, 0.7), "rock_high": Color(1.0, 0.95, 0.84), "dark_low": Color(0.3, 0.5, 0.4), "dark_high": Color(0.6, 0.72, 0.5),
		"strata": Color(0.36, 0.32, 0.5), "sand": Color(0.94, 0.9, 0.8), "arch": Color(0.3, 0.62, 0.56), "ink": Color(0.12, 0.12, 0.3),
		"accent": Color(0.9, 0.3, 0.42), "glow": Color(0.8, 1.0, 0.95), "steel": Color(0.24, 0.32, 0.38), "paint": Color(0.94, 0.95, 0.9), "light": Color(1.0, 0.85, 0.35),
		"cloud": Color(0.98, 0.99, 0.97), "cloud_shade": Color(0.72, 0.84, 0.88), "clouds": 0.26, "cloud_stretch": 4.5, "fog_density": 0.0006, "saturation": 1.2},
	# Low tide over the old salt works: rose brine, green microbial mat, still milky air.
	{"name": "SALT PAN", "sky_top": Color(0.38, 0.74, 0.72), "horizon": Color(1.0, 0.9, 0.8), "bottom": Color(0.66, 0.6, 0.62),
		"fog": Color(0.96, 0.84, 0.82), "ambient": Color(0.74, 0.72, 0.9), "sun": Color(1.0, 0.95, 0.88),
		"rock_low": Color(0.3, 0.62, 0.48), "rock_high": Color(0.9, 0.82, 0.72), "dark_low": Color(0.2, 0.44, 0.42), "dark_high": Color(0.5, 0.64, 0.5),
		"strata": Color(0.4, 0.14, 0.32), "sand": Color(1.0, 0.64, 0.7), "arch": Color(0.36, 0.6, 0.5), "ink": Color(0.24, 0.08, 0.24),
		"accent": Color(0.86, 0.3, 0.46), "glow": Color(0.95, 1.0, 0.9), "steel": Color(0.32, 0.34, 0.38), "paint": Color(0.97, 0.95, 0.9), "light": Color(0.85, 1.0, 0.7),
		"cloud": Color(1.0, 0.97, 0.94), "cloud_shade": Color(0.86, 0.82, 0.84), "clouds": 0.42, "cloud_stretch": 6.0, "cloud_soft": 0.1, "fog_density": 0.0012, "saturation": 1.25},
	# The hills are burning somewhere upwind: brass sky, small red sun, everything else cools.
	{"name": "FIRE SEASON", "sky_top": Color(0.64, 0.44, 0.36), "horizon": Color(1.0, 0.76, 0.36), "bottom": Color(0.4, 0.36, 0.36),
		"fog": Color(0.95, 0.7, 0.42), "ambient": Color(0.62, 0.64, 0.9), "sun": Color(1.0, 0.76, 0.55),
		"rock_low": Color(0.32, 0.5, 0.6), "rock_high": Color(0.68, 0.74, 0.68), "dark_low": Color(0.18, 0.32, 0.42), "dark_high": Color(0.4, 0.52, 0.52),
		"strata": Color(0.12, 0.12, 0.26), "sand": Color(0.8, 0.78, 0.7), "arch": Color(0.4, 0.55, 0.55), "ink": Color(0.12, 0.05, 0.16),
		"accent": Color(0.95, 0.35, 0.3), "glow": Color(1.0, 0.9, 0.75), "steel": Color(0.22, 0.24, 0.3), "paint": Color(0.9, 0.88, 0.82), "light": Color(0.7, 1.0, 0.95),
		"cloud": Color(0.86, 0.6, 0.38), "cloud_shade": Color(0.62, 0.42, 0.34), "clouds": 0.5, "cloud_stretch": 3.0, "cloud_soft": 0.25, "fog_density": 0.0015, "saturation": 1.2},
]
const PLAYER_ACCENT := Color(0.1, 0.55, 1.0)
const PLAYER_GLOW := Color(0.4, 0.95, 1.0)

var _cache := {}
var _env: WorldEnvironment
var _orig_env: Environment
var _sun: DirectionalLight3D
var _orig_sun := {}
var _edges: MeshInstance3D
var _edge_mode := -1
var _shake_seed := 0.0
var _tex := {}


func _ready() -> void:
	add_to_group("style_director")
	# Only Race's direct children are palette-controlled. Leave lights and
	# environments inside the course as the designer saw them in the editor.
	for n in get_parent().find_children("*", "WorldEnvironment", false, false):
		_env = n
		_orig_env = _env.environment
		break
	for n in get_parent().find_children("*", "DirectionalLight3D", false, false):
		_sun = n
		_orig_sun = {"color": _sun.light_color, "energy": _sun.light_energy, "blur": _sun.shadow_blur}
		break
	get_tree().node_added.connect(_on_node_added)
	_make_textures()
	apply.call_deferred()


## Hand Drawn outlines shake under full boost, on the camera's own speed ramp.
func _process(dt: float) -> void:
	if not is_instance_valid(_edges) or not _edges.visible or _edge_mode != Game.INK_HAND_DRAWN:
		return
	var p := Game.player() as RacerMech
	if p == null or p.rig == null:
		return
	var m := _edges.material_override as ShaderMaterial
	if not Game.ui_open:
		_shake_seed = fposmod(_shake_seed + dt * float(Game.ink_settings["boost_shake_rate"]), 1000.0)
	m.set_shader_parameter("shake_pixels", p.rig.strain * float(Game.ink_settings["boost_shake"]))
	m.set_shader_parameter("shake_seed", floorf(_shake_seed))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cycle_style"):
		Game.style = (Game.style + 1) % Game.STYLE_NAMES.size()
		apply()
		Game.say("STYLE: " + Game.STYLE_NAMES[Game.style], Color(1, 1, 1))
	elif event.is_action_pressed("cycle_ink") and Game.style == Game.STYLE_HAZE_INK:
		Game.ink_mode = (Game.ink_mode + 1) % Game.INK_NAMES.size()
		if Game.ink_mode == Game.INK_FULL and not Game.full_ink_supported():
			Game.ink_mode = Game.INK_SELECTIVE
		apply()
		Game.say("INK: " + Game.INK_NAMES[Game.ink_mode], Color(1, 1, 1))
	elif event.is_action_pressed("cycle_palette") and Game.style == Game.STYLE_HAZE_INK:
		Game.palette = (Game.palette + 1) % PALETTES.size()
		apply()
		Game.say("PALETTE: " + PALETTES[Game.palette]["name"], Color(1, 1, 1))


func _on_node_added(n: Node) -> void:
	if n is MeshInstance3D:
		_style_mesh.call_deferred(n)
	elif n is Label3D and n.is_in_group("kit_label"):
		_style_label.call_deferred(n)


## Stencilled markings on the kit: palette paint in HAZE INK, worn white elsewhere.
func _style_label(l: Label3D) -> void:
	if not is_instance_valid(l):
		return
	var c := Color(0.92, 0.9, 0.84)
	if Game.style == Game.STYLE_HAZE_INK:
		c = PALETTES[Game.palette]["paint"].lerp(Color(0.95, 0.92, 0.85), 0.35)
	c.a = float(l.get_meta("alpha", 0.85))
	l.modulate = c


func apply() -> void:
	_apply_env()
	_apply_post()
	for n in get_tree().current_scene.find_children("*", "MeshInstance3D", true, false):
		_style_mesh(n)
	for l in get_tree().get_nodes_in_group("kit_label"):
		_style_label(l)


# --- textures ---------------------------------------------------------------------
func _noise_tex(size: int, freq: float, octaves: int, ramp: Array, normal := false, nearest := false) -> NoiseTexture2D:
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = freq
	fn.fractal_octaves = octaves
	fn.seed = 7
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.noise = fn
	if normal:
		t.as_normal_map = true
		t.bump_strength = 8.0
	if not ramp.is_empty():
		var g := Gradient.new()
		g.offsets = PackedFloat32Array(ramp.map(func(r): return r[0]))
		g.colors = PackedColorArray(ramp.map(func(r): return r[1]))
		t.color_ramp = g
	return t


func _make_textures() -> void:
	# HAZE INK: softer, smoothly filtered grain (PS2 filtered its textures; nearest is PS1).
	_tex["streak"] = _noise_tex(256, 0.045, 4, [[0.0, Color(0, 0, 0)], [1.0, Color(1, 1, 1)]])
	_tex["haze"] = _noise_tex(256, 0.05, 3, [[0.0, Color(0.82, 0.82, 0.82)], [0.5, Color(0.93, 0.93, 0.93)], [1.0, Color(1, 1, 1)]])


	_tex["ink_noise"] = _noise_tex(64, 0.16, 2, [])


# --- environment --------------------------------------------------------------------
func _sky(params: Dictionary) -> Sky:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/style/sky.gdshader")
	for k in params:
		m.set_shader_parameter(k, params[k])
	var sky := Sky.new()
	sky.sky_material = m
	return sky


func _apply_env() -> void:
	get_viewport().scaling_3d_scale = 1.0
	if Game.style == Game.STYLE_PROTOTYPE:
		if _env != null:
			_env.environment = _orig_env
		if _sun != null:
			_sun.light_color = _orig_sun["color"]
			_sun.light_energy = _orig_sun["energy"]
			_sun.shadow_blur = _orig_sun["blur"]
		return
	var P: Dictionary = PALETTES[Game.palette]
	_set_sun(P["sun"], 1.45, 0.0)
	if _env == null:
		return
	var e: Environment = _orig_env.duplicate()
	e.background_mode = Environment.BG_SKY
	e.adjustment_enabled = true
	e.ssil_enabled = false
	e.sky = _sky({"top_color": P["sky_top"], "horizon_color": P["horizon"], "bottom_color": P["bottom"],
		"horizon_sharpness": 0.45, "sun_color": P["sun"], "sun_size": 0.045, "sun_energy": 2.5,
		"cloud_color": P.get("cloud", P["horizon"]), "cloud_shade": P.get("cloud_shade", P["fog"]),
		"cloud_amount": P.get("clouds", 0.0), "cloud_stretch": P.get("cloud_stretch", 2.5), "cloud_soft": P.get("cloud_soft", 0.02)})
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = P["ambient"]
	e.ambient_light_energy = 0.75
	e.tonemap_mode = Environment.TONE_MAPPER_REINHARDT
	e.tonemap_white = 1.5
	e.ssao_enabled = false
	e.glow_intensity = 0.7
	e.glow_bloom = 0.12
	e.glow_hdr_threshold = 0.85
	e.fog_density = P.get("fog_density", 0.0013)
	e.fog_light_color = P["fog"]
	e.fog_sky_affect = 0.35
	e.adjustment_saturation = P.get("saturation", 1.2)
	e.adjustment_contrast = 1.06
	_env.environment = e


func _set_sun(c: Color, energy: float, blur: float) -> void:
	if _sun == null:
		return
	_sun.light_color = c
	_sun.light_energy = energy
	_sun.shadow_blur = maxf(blur, 0.0) if blur > 0.0 else _orig_sun["blur"]


func _apply_post() -> void:
	var mode := Game.effective_ink_mode()
	if Game.style != Game.STYLE_HAZE_INK or mode not in [Game.INK_FULL, Game.INK_HAND_DRAWN]:
		if is_instance_valid(_edges):
			_edges.hide()
		return
	var p := Game.player() as RacerMech
	if p == null:
		return
	if not is_instance_valid(_edges):
		_edges = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(2, 2)
		_edges.mesh = q
		_edges.extra_cull_margin = 16384.0
		_edges.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_edges.set_meta("no_style", true)
		p.rig.cam.add_child(_edges)
		_edge_mode = -1
	if _edge_mode != mode:
		var m := ShaderMaterial.new()
		if mode == Game.INK_FULL:
			m.shader = load("res://shaders/style/edges.gdshader")
		# Draw onto the opaque scene before translucent machine effects.
		m.render_priority = Material.RENDER_PRIORITY_MIN
		_edges.material_override = m
		_edge_mode = mode
	_edges.show()
	var em := _edges.material_override as ShaderMaterial
	if mode == Game.INK_HAND_DRAWN:
		apply_ink_settings()
	else:
		em.set_shader_parameter("ink", PALETTES[Game.palette]["ink"])
		em.set_shader_parameter("near_width", 1.6)
		em.set_shader_parameter("far_width", 0.7)
		em.set_shader_parameter("ink_alpha", 0.85)
		em.set_shader_parameter("fade_far", 800.0)
		em.set_shader_parameter("saturation", 1.0)


# Switch variants at zero so the default avoids the screen-color copy.
func apply_ink_settings() -> void:
	if not is_instance_valid(_edges) or _edge_mode != Game.INK_HAND_DRAWN:
		return
	var m := _edges.material_override as ShaderMaterial
	var path := "res://shaders/style/hand_drawn_ink.gdshader"
	if Game.ink_settings["surface_ink"] > 0.0:
		path = "res://shaders/style/surface_ink.gdshader"
	if m.shader == null or m.shader.resource_path != path:
		m.shader = load(path)
	m.set_shader_parameter("jitter_tex", _tex["ink_noise"])
	m.set_shader_parameter("ink", PALETTES[Game.palette]["ink"])
	for key: String in Game.ink_settings:
		if key.begins_with("boost_shake"):
			continue   # see _process
		m.set_shader_parameter(key, Game.ink_settings[key])


# --- materials ------------------------------------------------------------------------
func _style_mesh(mi: MeshInstance3D) -> void:
	if not is_instance_valid(mi) or mi.has_meta("no_style"):
		return
	if not mi.has_meta("base_mat"):
		mi.set_meta("base_mat", mi.material_override)
	var base: Material = mi.get_meta("base_mat")
	if base == null:
		return
	var styled := _styled(base)
	if Game.style == Game.STYLE_HAZE_INK and Game.effective_ink_mode() in [Game.INK_FULL, Game.INK_SELECTIVE]:
		# Outlines as highlights: enemies get a hull in their own colour; in
		# SELECTIVE mode you get one too (palette ink), so you always read clearly.
		var ec := _enemy_color(mi)
		if ec.a > 0.0:
			styled = _outlined(styled if styled != null else base, ec, 0.09)
		elif Game.effective_ink_mode() == Game.INK_SELECTIVE and _is_player(mi) and (styled is StandardMaterial3D or styled is ShaderMaterial):
			styled = _outlined(styled, PALETTES[Game.palette]["ink"], 0.05)
	if Game.style == Game.STYLE_HAZE_INK and styled is StandardMaterial3D and _is_player(mi):
		styled = _self_lit(styled as StandardMaterial3D)
	mi.material_override = styled if styled != null else base


## Your mech keeps its true colours under coloured ambient light: a little self-light
## (outline pass kept). It should always be the clearest thing on screen.
func _self_lit(m: StandardMaterial3D) -> StandardMaterial3D:
	var key := "self:%d" % m.get_instance_id()
	if _cache.has(key):
		return _cache[key]
	if m.emission_enabled:
		_cache[key] = m
		return m
	var d: StandardMaterial3D = m.duplicate()
	d.emission_enabled = true
	d.emission = d.albedo_color * 0.32
	d.emission_energy_multiplier = 1.0
	_cache[key] = d
	return d


func _enemy_color(n: Node) -> Color:
	var p := n.get_parent()
	for i in 8:
		if p == null:
			break
		if p.is_in_group("enemy") and p.get("hud_color") != null:
			return p.get("hud_color")
		p = p.get_parent()
	return Color(0, 0, 0, 0)


func _is_player(n: Node) -> bool:
	var p := n.get_parent()
	for i in 8:
		if p == null:
			return false
		if p is RacerMech:
			return true
		p = p.get_parent()
	return false


## Some materials under `root` changed colour: forget what was made from them and style again.
func restyle(root: Node, altered: Array[Material]) -> void:
	var stale: Array[int] = []
	for m in altered:
		stale.append(m.get_instance_id())
	while not stale.is_empty():
		var id: int = stale.pop_back()
		for key: String in _cache.keys():
			if key.begins_with("%d:" % id) or key == "self:%d" % id or key.begins_with("ol:%d:" % id):
				var made: Material = _cache[key]
				_cache.erase(key)
				if made != null and made.get_instance_id() != id:
					stale.append(made.get_instance_id())
	for n in root.find_children("*", "MeshInstance3D", true, false):
		_style_mesh(n)


func _outlined(m: Material, c: Color, width := 0.09) -> Material:
	var key := "ol:%d:%s:%.2f" % [m.get_instance_id(), c.to_html(), width]
	if _cache.has(key):
		return _cache[key]
	var o := StandardMaterial3D.new()
	o.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	o.cull_mode = BaseMaterial3D.CULL_FRONT
	o.grow = true
	o.grow_amount = width
	o.albedo_color = c
	o.disable_receive_shadows = true
	var d: Material = m.duplicate()
	d.next_pass = o
	_cache[key] = d
	return d


func _styled(base: Material) -> Material:
	if Game.style == Game.STYLE_PROTOTYPE:
		return base
	var kind := ""
	if LEVEL_MATS.has(base.resource_path):
		kind = LEVEL_MATS[base.resource_path]
	elif base is StandardMaterial3D:
		var sm := base as StandardMaterial3D
		if sm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			return null   # effects: flashes, beams, barriers, trails
		kind = "glow" if sm.emission_enabled and sm.emission_energy_multiplier >= 1.0 else "solid"
	else:
		return null
	var preset := ""
	if Game.illustrated_materials:
		preset = ILLUSTRATED.get(kind, "")
		if kind == "solid":
			preset = base.get_meta("illustrated", "")
			if base.resource_path == "res://materials/kit_dark.tres":
				preset = "machinery"
	var key := "%d:%d:%d:%s" % [base.get_instance_id(), Game.style, Game.palette, preset]
	if _cache.has(key):
		return _cache[key]
	var m := _make(kind, base) if preset.is_empty() else _illustrate(preset, kind, base)
	_cache[key] = m
	return m


func _illustrate(preset: String, kind: String, base: Material) -> Material:
	var source := load("res://materials/illustrated/%s.tres" % preset) as ShaderMaterial
	if kind in ["solid", "hull", "rust"]:
		var painted := source.duplicate() as ShaderMaterial
		painted.set_shader_parameter("paint", _base_color(base))
		return painted
	return source


func _base_color(base: Material) -> Color:
	return (base as StandardMaterial3D).albedo_color if base is StandardMaterial3D else Color(0.7, 0.7, 0.7)


func _make(kind: String, base: Material) -> Material:
	var c := _base_color(base)
	if kind == "strip":
		var g: StandardMaterial3D = (base as StandardMaterial3D).duplicate()
		g.albedo_color = PALETTES[Game.palette]["light"]
		g.emission = PALETTES[Game.palette]["light"]
		return g
	if kind in ["steel", "paint", "rust", "hull"]:
		var PP: Dictionary = PALETTES[Game.palette]
		var km := ShaderMaterial.new()
		km.shader = load("res://shaders/style/kit_metal.gdshader")
		var tone: Color = PP["steel"]
		match kind:
			"paint": tone = PP["paint"].lerp(PP["steel"], 0.25)
			"rust", "hull": tone = c.lerp(PP["steel"], 0.12)
		km.set_shader_parameter("albedo", tone)
		km.set_shader_parameter("dirt", PP["strata"].lerp(PP["dark_low"], 0.35) * 0.8)
		km.set_shader_parameter("dust", PP["sand"].lerp(PP["rock_high"], 0.3))
		km.set_shader_parameter("grain", _tex["haze"])
		km.set_shader_parameter("streaks", _tex["streak"])
		km.set_shader_parameter("panel", 2.6 if kind == "steel" else 1.8)
		km.set_shader_parameter("grime", 1.0)
		if kind == "rust" or kind == "hull":
			# Old iron keeps its own colour: it weathers toward rust, not toward the rock.
			km.set_shader_parameter("dirt", Color(0.3, 0.15, 0.11).lerp(PP["strata"], 0.15))
			km.set_shader_parameter("dust", tone.lerp(PP["sand"], 0.35))
			km.set_shader_parameter("grime", 0.75)
		return km
	var P: Dictionary = PALETTES[Game.palette]
	match kind:
		"rock", "rock_dark":
			var h := ShaderMaterial.new()
			h.shader = load("res://shaders/style/haze_rock.gdshader")
			var dk := kind == "rock_dark"
			h.set_shader_parameter("low_color", P["dark_low" if dk else "rock_low"])
			h.set_shader_parameter("high_color", P["dark_high" if dk else "rock_high"])
			h.set_shader_parameter("strata_color", P["strata"])
			h.set_shader_parameter("grain", _tex["haze"])
			h.set_shader_parameter("streaks", _tex["streak"])
			h.set_shader_parameter("grain_scale", 0.02)
			return h
		"glow":
			var sm := base as StandardMaterial3D
			if _near(sm.albedo_color, PLAYER_GLOW):
				var g: StandardMaterial3D = sm.duplicate()
				g.albedo_color = P["glow"]
				g.emission = P["glow"]
				return g
			return base
		_:
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
			m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			m.albedo_texture = _tex["haze"]
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			match kind:
				"sand":
					# Tied to the rock's hue and held below it in value: the floor
					# shouldn't be the brightest thing on screen.
					m.albedo_color = P["sand"].lerp(P["rock_low"], 0.3) * 0.86
					m.uv1_scale = Vector3.ONE * 0.04
				"gold":
					m.albedo_color = P["arch"]
					m.uv1_scale = Vector3.ONE * 0.3
				"steel":
					m.albedo_color = P["steel"]
					m.uv1_scale = Vector3.ONE * 0.15
				"paint":
					m.albedo_color = P["paint"]
					m.uv1_scale = Vector3.ONE * 0.15
				"concrete":
					# Below the road in value, so the driving line stays the brighter one.
					m.albedo_color = P["sand"].lerp(P["dark_low"], 0.45) * 0.9
					m.uv1_scale = Vector3.ONE * 0.03
				"leaf":
					m.albedo_color = c.lerp(P["dark_low"], 0.45)
					m.uv1_scale = Vector3.ONE * 0.3
				_:
					var col := c
					if _near(c, PLAYER_ACCENT):
						col = P["accent"]
					else:
						col.s = minf(c.s * 1.3, 1.0)
					m.albedo_color = col
					m.uv1_scale = Vector3.ONE * 0.8
			return m
	return null


func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.05
