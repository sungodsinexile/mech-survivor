class_name Loot
extends RefCounted
## Random weapon and part generation. Every roll is a trade-off: a base kind or
## archetype, a quality tier, per-stat variance, and sometimes a quirk.

const QUALITY_NAMES := ["Scrap", "Salvaged", "Refit", "Prototype"]
const QUALITY_COLORS := [
	Color(0.66, 0.64, 0.6), Color(0.45, 0.88, 0.42), Color(0.38, 0.66, 1.0), Color(1.0, 0.62, 0.16),
]
## Benefit scale per quality. Drawbacks scale by (2 - this), so better gear has smaller downsides.
const QUALITY_SCALE := [0.85, 1.0, 1.15, 1.3]

const KINDS := ["rifle", "smg", "shotgun", "launcher", "blade", "railgun", "missiles", "pile", "grapple"]
const KIND_NAMES := {
	"rifle": "Rifle", "smg": "Machine Gun", "shotgun": "Shotgun",
	"launcher": "Grenade Launcher", "blade": "Pulse Blade",
	"railgun": "Railgun", "missiles": "Missile Pod", "pile": "Pile Driver", "grapple": "Tether Harpoon",
}
const SLOT_NAMES := {"BOOSTER": "Booster", "GENERATOR": "Generator", "FRAME": "Legs"}
## Fictional manufacturers, stenciled on the scrap.
const MAKERS := ["Ashgrove", "Dunmere", "Halvek", "Orsk", "Varrow", "Tessaly", "Brannoc", "Ilvane", "Sedge", "Corvel"]

const LOWER_IS_BETTER := [
	"boost_en_drain", "jump_boost_en_drain", "en_regen_delay", "overheat_regen_delay",
	"hard_landing_stun", "boost_start_en_cost",
]

const PROP_LABELS := {
	"boost_speed": "Boost speed", "air_boost_speed": "Air boost speed", "boost_accel": "Boost accel",
	"boost_kick": "Boost kick", "boost_turn_rate": "Boost turning", "boost_en_drain": "Boost EN drain",
	"boost_start_en_cost": "Boost start cost", "air_boost_accel": "Air boost accel",
	"jump_boost_accel": "Lift thrust", "jump_boost_max_time": "Lift duration",
	"jump_boost_max_rise": "Max climb rate", "jump_boost_en_drain": "Lift EN drain",
	"en_max": "EN capacity", "en_regen": "EN regen", "en_regen_delay": "Regen delay",
	"overheat_regen_delay": "Overheat recovery",
	"ap_max": "Armor (AP)", "load_capacity": "Load capacity", "walk_speed": "Walk speed",
	"jump_velocity": "Jump power", "hard_landing_stun": "Landing stagger",
	"hard_landing_speed": "Landing tolerance",
}

## Each archetype: name, base weight, and {property: relative change at Salvaged quality}.
const PART_ARCHETYPES := {
	"BOOSTER": [
		{"name": "Sprint", "weight": 9.0, "mods": {"boost_speed": 0.2, "air_boost_speed": 0.15, "boost_en_drain": 0.6, "jump_boost_accel": -0.1}},
		{"name": "Lift", "weight": 9.0, "mods": {"jump_boost_accel": 0.25, "jump_boost_max_time": 0.35, "jump_boost_max_rise": 0.2, "boost_speed": -0.1}},
		{"name": "Thrifty", "weight": 7.0, "mods": {"boost_en_drain": -0.5, "jump_boost_en_drain": -0.3, "boost_speed": -0.08, "boost_kick": -0.35}},
		{"name": "Kicker", "weight": 8.0, "mods": {"boost_kick": 0.9, "boost_accel": 0.4, "boost_start_en_cost": 0.8, "boost_turn_rate": -0.2}},
		{"name": "Agile", "weight": 8.0, "mods": {"boost_turn_rate": 0.55, "air_boost_accel": 0.45, "boost_speed": -0.06}},
	],
	"GENERATOR": [
		{"name": "Capacitor", "weight": 12.0, "mods": {"en_max": 0.45, "en_regen": -0.2}},
		{"name": "Rapid", "weight": 10.0, "mods": {"en_regen": 0.5, "en_max": -0.15}},
		{"name": "Stable", "weight": 11.0, "mods": {"en_regen_delay": -0.5, "overheat_regen_delay": -0.45, "en_max": -0.1}},
		{"name": "Hotrod", "weight": 10.0, "mods": {"en_regen": 0.3, "en_max": 0.2, "en_regen_delay": 0.7, "overheat_regen_delay": 0.4}},
	],
	"FRAME": [
		{"name": "Bulwark", "weight": 0.0, "mods": {"ap_max": 0.45, "load_capacity": 0.25, "walk_speed": -0.12, "jump_velocity": -0.12}},
		{"name": "Strider", "weight": 0.0, "mods": {"walk_speed": 0.2, "jump_velocity": 0.18, "ap_max": -0.3, "load_capacity": -0.15}},
		{"name": "Hauler", "weight": 0.0, "mods": {"load_capacity": 0.6, "jump_velocity": -0.15, "walk_speed": -0.05}},
		{"name": "Brawler", "weight": 0.0, "mods": {"ap_max": 0.2, "hard_landing_stun": -0.6, "hard_landing_speed": 0.35, "walk_speed": -0.05}},
		# Reverse-joint legs: hold jump on the ground to crouch, release to leap. Light, soft landings.
		{"name": "Reverse-Joint", "weight": 0.0, "leg": "reverse", "mods": {"jump_velocity": 0.15, "hard_landing_speed": 0.6, "ap_max": -0.25, "load_capacity": -0.1, "boost_speed": -0.05}},
	],
}

const RANGED_QUIRKS := [
	["Overcharged", {"damage": 1.3, "fire_interval": 1.15}],
	["Lightweight", {"weight": 0.6, "damage": 0.9}],
	["Extended Mag", {"mag_size": 1.6, "reload_time": 1.2}],
	["Hair Trigger", {"fire_interval": 0.75, "spread_deg": 1.4}],
	["Heavy Rounds", {"damage": 1.25, "projectile_speed": 0.75, "weight": 1.2}],
	["Jury-Rigged", {"damage": 1.45, "reload_time": 1.7, "spread_deg": 1.3}],
	["Precise", {"spread_deg": 0.4, "projectile_speed": 1.2}],
]
const CHARGE_QUIRKS := [
	["Overcharged", {"damage": 1.35, "charge_time": 1.25}],
	["Quick Capacitor", {"charge_time": 0.65, "damage": 0.85}],
	["Extended Cell", {"mag_size": 1.7, "reload_time": 1.15}],
	["Heavy Slug", {"damage": 1.2, "recoil_push": 1.8}],
]
const MISSILE_QUIRKS := [
	["Swarm", {"pellets": 1.5, "damage": 0.75}],
	["Agile Seekers", {"homing_turn": 1.6}],
	["Heavy Warheads", {"damage": 1.35, "splash_radius": 1.4, "homing_turn": 0.75}],
	["Wide Lock", {"lock_deg": 1.6}],
]
const PILE_QUIRKS := [
	["Overpressure", {"damage": 1.4, "cooldown": 1.3}],
	["Momentum Coupler", {"speed_bonus": 1.6}],
	["Quick Cycle", {"cooldown": 0.6, "damage": 0.85}],
]
const GRAPPLE_QUIRKS := [
	["Long Line", {"max_range": 1.5}],
	["Strong Winch", {"pull_accel": 1.4, "reel_speed": 1.3}],
	["Featherweight", {"weight": 0.5}],
]
const MELEE_QUIRKS := [
	["Long Arc", {"reach": 1.4, "weight": 1.15}],
	["Overcharged", {"damage": 1.4, "en_cost": 1.6}],
	["Lunge Thruster", {"lunge_range": 1.5, "lunge_speed": 1.2}],
	["Quick", {"cooldown": 0.6, "damage": 0.85}],
	["Jury-Rigged", {"damage": 1.6, "cooldown": 1.4}],
]


static func roll_quality(rng: RandomNumberGenerator) -> int:
	var r := rng.randf()
	if r < 0.42:
		return 0
	if r < 0.75:
		return 1
	if r < 0.93:
		return 2
	return 3


static func _v(rng: RandomNumberGenerator, spread := 0.15) -> float:
	return 1.0 + rng.randf_range(-spread, spread)


static func _code(rng: RandomNumberGenerator) -> String:
	var letters := "ABCDEFGHJKLMNPRSTVWXZ"
	return "%s%s-%d" % [letters[rng.randi() % letters.length()], letters[rng.randi() % letters.length()], rng.randi_range(10, 99)]


static func base_weapon(kind: String) -> WeaponData:
	var w := WeaponData.new()
	w.kind = kind
	w.display_name = "Stock " + KIND_NAMES.get(kind, kind)
	match kind:
		"rifle":
			w.damage = 14.0; w.fire_interval = 0.13; w.mag_size = 30; w.reload_time = 1.8
			w.projectile_speed = 260.0; w.spread_deg = 0.8; w.weight = 14.0; w.max_range = 180.0
			w.color = Color(1.0, 0.78, 0.35); w.recoil = 0.05
		"smg":
			w.damage = 7.0; w.fire_interval = 0.06; w.mag_size = 60; w.reload_time = 2.0
			w.projectile_speed = 220.0; w.spread_deg = 2.8; w.weight = 11.0; w.max_range = 110.0
			w.color = Color(1.0, 0.92, 0.55); w.recoil = 0.03
		"shotgun":
			w.damage = 9.0; w.pellets = 8; w.fire_interval = 0.75; w.mag_size = 6; w.reload_time = 2.2
			w.projectile_speed = 200.0; w.spread_deg = 6.0; w.weight = 16.0; w.max_range = 60.0
			w.color = Color(1.0, 0.6, 0.3); w.recoil = 0.25
		"launcher":
			w.damage = 60.0; w.splash_radius = 6.0; w.fire_interval = 1.0; w.mag_size = 4; w.reload_time = 2.8
			w.projectile_speed = 70.0; w.projectile_gravity = 12.0; w.spread_deg = 0.5; w.weight = 22.0
			w.max_range = 210.0; w.color = Color(1.0, 0.42, 0.2); w.recoil = 0.3
		"blade":
			w.damage = 85.0; w.cooldown = 0.9; w.lunge_range = 16.0; w.lunge_speed = 48.0; w.reach = 5.5
			w.en_cost = 14.0; w.weight = 10.0; w.color = Color(0.45, 0.85, 1.0)
		"railgun":
			w.damage = 220.0; w.charge_time = 1.1; w.mag_size = 3; w.reload_time = 2.6; w.recoil_push = 10.0
			w.max_range = 300.0; w.weight = 19.0; w.color = Color(0.55, 0.75, 1.0); w.recoil = 0.45
		"missiles":
			w.damage = 20.0; w.pellets = 4; w.fire_interval = 1.3; w.mag_size = 3; w.reload_time = 3.2
			w.projectile_speed = 75.0; w.splash_radius = 2.5; w.homing_turn = 280.0; w.lock_deg = 25.0
			w.max_range = 220.0; w.weight = 17.0; w.color = Color(1.0, 0.85, 0.5); w.recoil = 0.12
		"pile":
			w.damage = 90.0; w.speed_bonus = 7.0; w.cooldown = 1.3; w.reach = 5.0; w.lunge_speed = 60.0
			w.en_cost = 10.0; w.weight = 15.0; w.color = Color(1.0, 0.55, 0.25)
		"grapple":
			w.max_range = 75.0; w.pull_accel = 55.0; w.reel_speed = 14.0; w.en_cost = 6.0; w.cooldown = 0.35
			w.weight = 9.0; w.color = Color(0.7, 1.0, 0.6)
	return w


static func stock_rifle() -> WeaponData:
	var w := base_weapon("rifle")
	w.display_name = "Stock RF-20 Rifle"
	return w


static func stock_blade() -> WeaponData:
	var w := base_weapon("blade")
	w.display_name = "Stock PB-1 Pulse Blade"
	return w


static func stock_part(slot: String) -> PartData:
	var p := PartData.new()
	p.slot = slot
	p.display_name = "Stock " + SLOT_NAMES[slot]
	p.weight = {"BOOSTER": 8.0, "GENERATOR": 10.0, "FRAME": 0.0}[slot]
	return p


static func roll_weapon(rng: RandomNumberGenerator, kind := "") -> WeaponData:
	if kind == "":
		kind = KINDS[rng.randi() % KINDS.size()]
	var w := base_weapon(kind)
	var q := roll_quality(rng)
	var qs: float = QUALITY_SCALE[q]
	w.quality = q
	w.damage *= qs * _v(rng)
	w.weight *= _v(rng, 0.12)
	var cat := w.category()
	if cat == "melee":
		w.cooldown *= _v(rng) / sqrt(qs)
		w.lunge_range *= _v(rng)
		w.reach *= _v(rng, 0.1)
		w.en_cost *= _v(rng) / sqrt(qs)
		w.speed_bonus *= qs * _v(rng)
	elif cat == "charge":
		w.charge_time *= _v(rng) / sqrt(qs)
		w.reload_time *= _v(rng) / sqrt(qs)
		w.recoil_push *= _v(rng, 0.25)
	elif cat == "grapple":
		w.max_range *= qs * _v(rng)
		w.pull_accel *= qs * _v(rng)
		w.reel_speed *= _v(rng)
	else:
		w.fire_interval *= _v(rng, 0.12)
		w.mag_size = maxi(1, roundi(w.mag_size * _v(rng, 0.2)))
		w.reload_time *= _v(rng) / sqrt(qs)
		w.spread_deg *= _v(rng, 0.25)
		w.projectile_speed *= _v(rng, 0.1)
	if rng.randf() < 0.35 + q * 0.12:
		var list: Array = RANGED_QUIRKS
		match w.kind:
			"blade": list = MELEE_QUIRKS
			"pile": list = PILE_QUIRKS
			"railgun": list = CHARGE_QUIRKS
			"missiles": list = MISSILE_QUIRKS
			"grapple": list = GRAPPLE_QUIRKS
		var qk: Array = list[rng.randi() % list.size()]
		w.quirk = qk[0]
		var mods: Dictionary = qk[1]
		for k in mods:
			if k == "mag_size":
				w.mag_size = maxi(1, roundi(w.mag_size * float(mods[k])))
			elif k == "pellets":
				w.pellets = maxi(1, roundi(w.pellets * float(mods[k])))
			else:
				w.set(k, float(w.get(k)) * float(mods[k]))
	w.display_name = "%s %s %s" % [QUALITY_NAMES[q], _code(rng), KIND_NAMES[kind]]
	return w


static func roll_part(rng: RandomNumberGenerator, slot := "", archetype := "") -> PartData:
	if slot == "":
		var slots := PART_ARCHETYPES.keys()
		slot = slots[rng.randi() % slots.size()]
	var list: Array = PART_ARCHETYPES[slot]
	var arch: Dictionary = list[rng.randi() % list.size()]
	for a in list:
		if a["name"] == archetype:
			arch = a
	var q := roll_quality(rng)
	var qs: float = QUALITY_SCALE[q]
	var p := PartData.new()
	p.slot = slot
	p.quality = q
	p.archetype = arch["name"]
	p.leg_type = arch.get("leg", "biped")
	p.weight = float(arch["weight"]) * _v(rng, 0.15)
	var mods := {}
	var base: Dictionary = arch["mods"]
	for k in base:
		var delta: float = base[k]
		var benefit: bool = (delta > 0.0) != (k in LOWER_IS_BETTER)
		var scale := qs if benefit else (2.0 - qs)
		mods[k] = maxf(0.05, 1.0 + delta * scale * _v(rng, 0.2))
	p.mods = mods
	var maker: String = MAKERS[rng.randi() % MAKERS.size()]
	p.display_name = "%s %s %s %s" % [QUALITY_NAMES[q], maker, arch["name"], SLOT_NAMES[slot]]
	return p
