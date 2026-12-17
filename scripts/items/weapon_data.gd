class_name WeaponData
extends Resource
## One arm weapon. category() decides how the arm behaves:
##   ranged  - hold to fire projectiles (rifle, smg, shotgun, launcher, missiles)
##   charge  - hold to charge, release to fire a piercing beam (railgun)
##   melee   - press to strike (blade lunges and homes; pile driver hits harder the faster you move)
##   grapple - press to fire a tether: hold to reel in, release to fling (tether harpoon)

@export var kind := "rifle"
@export var display_name := ""
@export var quality := 1
@export var quirk := ""
@export var weight := 10.0
@export var damage := 10.0
@export var color := Color(1, 0.8, 0.4)

@export_group("Ranged")
@export var fire_interval := 0.12
@export var mag_size := 30
@export var reload_time := 1.8
@export var projectile_speed := 220.0
@export var spread_deg := 1.0
@export var pellets := 1
@export var splash_radius := 0.0
@export var projectile_gravity := 0.0
@export var max_range := 150.0
@export var recoil := 0.05

@export_group("Charge")
@export var charge_time := 1.1
## Shove backward (m/s) at full charge.
@export var recoil_push := 10.0

@export_group("Missiles")
@export var homing_turn := 280.0
@export var lock_deg := 25.0

@export_group("Melee")
@export var lunge_range := 16.0
@export var lunge_speed := 48.0
@export var reach := 5.5
@export var cooldown := 0.9
@export var en_cost := 14.0
## Pile driver: extra damage per m/s of your speed when you strike.
@export var speed_bonus := 0.0

@export_group("Grapple")
@export var pull_accel := 55.0
@export var reel_speed := 14.0


func category() -> String:
	match kind:
		"blade", "pile":
			return "melee"
		"railgun":
			return "charge"
		"grapple":
			return "grapple"
	return "ranged"


func is_melee() -> bool:
	return category() == "melee"


func uses_ammo() -> bool:
	return category() == "ranged" or category() == "charge"


func kind_label() -> String:
	return Loot.KIND_NAMES.get(kind, kind)


## [label, value, lower_is_better, format] rows for the HUD comparison panel.
func stat_rows() -> Array:
	match category():
		"melee":
			if kind == "pile":
				return [
					["Damage", damage, false, "%.0f"],
					["Per m/s of speed", speed_bonus, false, "+%.1f"],
					["At boost speed (26)", damage + speed_bonus * 26.0, false, "%.0f"],
					["Reach", reach, false, "%.1f m"],
					["Cooldown", cooldown, true, "%.2f s"],
					["EN cost", en_cost, true, "%.0f"],
					["Weight", weight, true, "%.1f"],
				]
			return [
				["Damage", damage, false, "%.0f"],
				["Lunge range", lunge_range, false, "%.1f m"],
				["Reach", reach, false, "%.1f m"],
				["Cooldown", cooldown, true, "%.2f s"],
				["EN cost", en_cost, true, "%.0f"],
				["Weight", weight, true, "%.1f"],
			]
		"charge":
			return [
				["Full-charge damage", damage, false, "%.0f"],
				["Charge time", charge_time, true, "%.2f s"],
				["Shots", float(mag_size), false, "%.0f"],
				["Reload", reload_time, true, "%.2f s"],
				["Recoil shove", recoil_push, true, "%.0f m/s"],
				["Weight", weight, true, "%.1f"],
			]
		"grapple":
			return [
				["Range", max_range, false, "%.0f m"],
				["Pull", pull_accel, false, "%.0f"],
				["Reel speed", reel_speed, false, "%.0f m/s"],
				["EN per shot", en_cost, true, "%.0f"],
				["Weight", weight, true, "%.1f"],
			]
	var rows := [
		["Damage", damage * pellets, false, ("%.0f" if pellets == 1 else "%.0f (" + str(pellets) + (" missiles)" if kind == "missiles" else " pellets)"))],
		["Fire rate", 1.0 / fire_interval, false, "%.1f /s"],
		["DPS", damage * pellets / fire_interval, false, "%.0f"],
		["Magazine", float(mag_size), false, "%.0f"],
		["Reload", reload_time, true, "%.2f s"],
	]
	if kind == "missiles":
		rows.append(["Lock cone", lock_deg, false, "%.0f°"])
		rows.append(["Seeker turn", homing_turn, false, "%.0f°/s"])
	else:
		rows.append(["Spread", spread_deg, true, "%.1f°"])
	if splash_radius > 0.0:
		rows.append(["Blast radius", splash_radius, false, "%.1f m"])
	rows.append(["Weight", weight, true, "%.1f"])
	return rows
