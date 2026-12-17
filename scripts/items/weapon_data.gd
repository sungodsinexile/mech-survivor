class_name WeaponData
extends Resource
## One arm weapon. Ranged kinds fire projectiles; "blade" lunges and slashes.

@export var kind := "rifle"   # rifle, smg, shotgun, launcher, blade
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

@export_group("Melee")
@export var lunge_range := 16.0
@export var lunge_speed := 48.0
@export var reach := 5.5
@export var cooldown := 0.9
@export var en_cost := 14.0


func is_melee() -> bool:
	return kind == "blade"


func kind_label() -> String:
	return Loot.KIND_NAMES.get(kind, kind)


## [label, value, lower_is_better, format] rows for the HUD comparison panel.
func stat_rows() -> Array:
	if is_melee():
		return [
			["Damage", damage, false, "%.0f"],
			["Lunge range", lunge_range, false, "%.1f m"],
			["Reach", reach, false, "%.1f m"],
			["Cooldown", cooldown, true, "%.2f s"],
			["EN cost", en_cost, true, "%.0f"],
			["Weight", weight, true, "%.1f"],
		]
	var rows := [
		["Damage", damage * pellets, false, ("%.0f" if pellets == 1 else "%.0f (" + str(pellets) + " pellets)")],
		["Fire rate", 1.0 / fire_interval, false, "%.1f /s"],
		["DPS", damage * pellets / fire_interval, false, "%.0f"],
		["Magazine", float(mag_size), false, "%.0f"],
		["Reload", reload_time, true, "%.2f s"],
		["Spread", spread_deg, true, "%.1f°"],
	]
	if splash_radius > 0.0:
		rows.append(["Blast radius", splash_radius, false, "%.1f m"])
	rows.append(["Weight", weight, true, "%.1f"])
	return rows
