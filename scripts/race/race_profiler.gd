extends RefCounted
## Opt-in cumulative CPU timers, summed across all machines per physics tick.
## Input time includes planning; the sub-timer is intentionally not additive.
var totals := {}
var peaks := {}
var current := {}
var first := -1
var frame := -1

func reset() -> void:
	totals.clear()
	peaks.clear()
	current.clear()
	first=-1
	frame=-1

func add(key: String, usec: int) -> void:
	var now := Engine.get_physics_frames()
	if now!=frame:
		if first<0: first=now
		frame=now
		current.clear()
	totals[key]=int(totals.get(key,0))+usec
	current[key]=int(current.get(key,0))+usec
	peaks[key]=maxi(int(peaks.get(key,0)),int(current[key]))

func summary() -> String:
	var ticks := maxi(1,frame-first+1)
	var result := "CPU ms / physics tick (avg | peak)"
	for entry in [["inputs","Inputs incl. AI"],["planning","  AI planning"],["collision","Move & slide"],["tracking","Track projection"],["rig","Rig / visual FX"],["pose","  Pose solving / applying"],["body","Other body logic"]]:
		var k: String = entry[0]
		result += "\n%s  %.2f | %.2f" % [entry[1],float(totals.get(k,0))/ticks/1000.0,float(peaks.get(k,0))/1000.0]
	return result
