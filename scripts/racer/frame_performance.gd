extends RefCounted
## Derived, read-only hybrid propulsion metrics. Not another physics system.
## Calculations assume a flat, unobstructed road and full initial resources.
static func metrics(t: FrameStats, armor_reserve: float = 0.4) -> Dictionary:
	var ignition: float = maxf(0.0, t.hybrid_ignition_cost)
	var kick: float = t.hybrid_kick_accel * t.hybrid_falloff * 0.5
	var burn: float = t.hybrid_sustain_burn
	var recharge: float = clampf(t.energy_recharge_rate, 0.0, 0.9)
	var armor: float = maxf(0.0, t.armor_max * (1.0 - clampf(armor_reserve, 0.0, 1.0)))
	var energy: float = maxf(0.0, t.fuel_max - ignition)
	var available: bool = ignition <= t.fuel_max + armor and burn > 0.0 and t.hybrid_sustain_accel > 0.0
	var armor_after_kick: float = maxf(0.0, armor - maxf(0.0, ignition - t.fuel_max))
	var energy_s := 0.0
	var armor_s := 0.0
	if available:
		energy_s = energy / (burn - recharge) if burn > recharge else (INF if energy > 0.0 else 0.0)
		armor_s = armor_after_kick / burn
	var maintenance := ceiling_burn(t)
	return {
		"base_kmh": t.top_speed * 3.6,
		"ceiling_kmh": t.top_speed * t.sustain_speed_factor * 3.6,
		"kick_dv": kick,
		"kick_efficiency": kick / ignition if ignition > 0.0 else (INF if kick > 0.0 else 0.0),
		"sustain_efficiency": t.hybrid_sustain_accel / burn if burn > 0.0 else 0.0,
		"energy_seconds": energy_s, "armor_seconds": armor_s,
		"energy_refill_seconds": t.fuel_max / recharge if recharge > 0.0 else INF,
		"armor_refill_seconds": t.armor_max / minf(t.armor_recharge_rate, 0.9) if t.armor_recharge_rate > 0.0 else INF,
		"ceiling_burn": maintenance,
		"ceiling_net_burn": maintenance - recharge,
		"ceiling_reachable": t.sustain_speed_factor <= 1.0 or t.hybrid_sustain_accel >= t.overspeed_drag,
		"grip_radius_at_80": 6400.0 / t.grip if t.grip > 0.0 else INF,
	}

## Forward thrust needed to offset actual overspeed drag on a flat straight.
## If thrust is too weak to hold the ceiling, its maximum burn is the limit.
static func ceiling_burn(t: FrameStats) -> float:
	if t.hybrid_sustain_accel <= 0.0 or t.sustain_speed_factor <= 1.0:
		return 0.0
	return t.hybrid_sustain_burn * clampf(t.overspeed_drag / t.hybrid_sustain_accel, 0.0, 1.0)

## Avoid paying ignition for a tiny burst on an open straight. Once holding,
## allow a lower stop threshold so release/rearm isn't a charge oscillation.
static func open_road_budget(t: FrameStats, holding: bool) -> float:
	var stop := maxf(t.fuel_max * 0.025, t.hybrid_ignition_cost + 0.05)
	if holding:
		return stop
	return stop + maxf(t.hybrid_sustain_burn * 0.45, ceiling_burn(t) * 1.5)
