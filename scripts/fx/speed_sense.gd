class_name SpeedSense
extends RefCounted
## One rule for everything that should feel like velocity: it reads how fast the machine is
## moving and nothing else. Not throttle, boost or energy, so releasing boost cannot take it away.
##
## The older cues are scaled by a machine's cruising top speed (about 250 km/h), and most are at
## their maximum by 350. Races are driven at 340 to 470. This is what is added on top, in real
## km/h, so there is always somewhere left to go. Sliders: Esc -> Visuals -> Speed follows velocity.

const TUCK_FROM := 200.0      # km/h where a machine starts holding its crouch
const TUCK_FULL := 400.0


## 0 up to the start speed, 1 at the peak. `speed` in m/s. Zero while switched off.
static func extra(speed: float) -> float:
	var fx := Game.fx_settings
	if not fx.on("sense"):
		return 0.0
	var from := fx.number("sense_start")
	return clampf((speed * 3.6 - from) / maxf(fx.number("sense_full") - from, 20.0), 0.0, 1.0)


## How much of the boost crouch to keep with no boost, 0 to 1.
static func tuck(speed: float) -> float:
	return Game.fx_settings.amount("sense_tuck", "sense") * smoothstep(TUCK_FROM, TUCK_FULL, speed * 3.6)


## Is armor paying for this machine's thrust? True from the first armor spent until release.
static func burning(m: RacerMech) -> bool:
	return m.armor_overboost and m.is_alive() and Game.fx_settings.on("burn")
