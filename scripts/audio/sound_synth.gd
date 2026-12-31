@tool
class_name SoundSynth
## Placeholder sounds made from nothing but tones, noise, filters and envelopes.
##
## Each recipe is a stack of layers. Edit one, open sounds/sound_board.tscn, press
## "Rebuild synth sounds", and the files in sounds/provisional/ are remade. (Or run
## godot --headless --path . -s res://tools/bake_synth_sounds.gd, then --import.)
## A real recording with the same key always wins over the one made here.
##
## A layer:
##   w     wave: "sine" "tri" "square" "saw" "noise"
##   f     pitch in Hz, or [from, to] for a slide
##   at    start (s)          len   length (s)
##   a     attack (s)         r     how fast it dies: 0 = holds, 3 = natural, 8 = a tick
##   db    level
##   cut   filter cutoff in Hz, or [from, to]     q  resonance (0.7 flat, 10 rings)
##   mode  "lp" (default), "hp" or "bp"
##   fm    [ratio, depth]: metallic or bell-like overtones
##   am    [rate Hz, depth 0..1]: flutter or pulsing
##   grit  0..1: random crackle, for sputters and grains (chance per ms of a burst)

const RATE := 44100
const PEAK := 0.7   # every finished sound is normalised to this

## "loop": seconds of seamless loop. "n": how many slightly different takes to make.
const RECIPES := {
	# Cockpit warnings. Keep these short enough for the shortest windups.
	"interloper_missiles": {"layers": [
		{"w":"tri","f":[1650,670],"len":0.11,"r":1.5},
		{"w":"tri","f":[1650,670],"at":0.14,"len":0.11,"r":1.5},
		{"w":"noise","cut":[3200,500],"mode":"bp","len":0.31,"db":-9.0}]},
	"interloper_track": {"layers": [
		{"w":"saw","f":[235,690],"cut":[500,1800],"len":0.29,"a":0.03,"r":0.5,"am":[12,0.8]},
		{"w":"sine","f":[470,1380],"len":0.29,"r":0.6,"db":-6.0}]},
	"interloper_dodge": {"layers": [
		{"w":"square","f":1180,"len":0.12,"r":1.3,"cut":2800},
		{"w":"sine","f":[195,48],"len":0.19,"r":3.0},
		{"w":"noise","cut":4600,"len":0.05,"r":4.0,"db":-6.0}]},
	# --- movement -----------------------------------------------------------------
	"skate_cruise": {"loop": 3.0, "n": 1, "layers": [
		{"w": "noise", "mode": "bp", "cut": 1900.0, "q": 1.1, "db": -4.0, "am": [31.0, 0.25]},
		{"w": "noise", "mode": "bp", "cut": 5200.0, "q": 5.0, "db": -12.0, "am": [7.0, 0.4]},
		{"w": "noise", "mode": "lp", "cut": 170.0, "q": 1.2, "db": -2.0}]},
	"skate_concrete": {"loop": 3.0, "n": 1, "layers": [
		{"w": "noise", "mode": "bp", "cut": 850.0, "q": 0.9, "db": -3.0, "grit": 0.35},
		{"w": "noise", "mode": "bp", "cut": 2600.0, "q": 1.2, "db": -7.0, "grit": 0.2}]},
	"skate_steel": {"loop": 3.0, "n": 1, "layers": [
		{"w": "noise", "mode": "bp", "cut": 1370.0, "q": 28.0, "db": -3.0},
		{"w": "noise", "mode": "bp", "cut": 2210.0, "q": 34.0, "db": -5.0},
		{"w": "noise", "mode": "bp", "cut": 3890.0, "q": 40.0, "db": -8.0},
		{"w": "noise", "mode": "hp", "cut": 6000.0, "q": 0.8, "db": -16.0, "grit": 0.05}]},
	"gravel": {"loop": 3.0, "n": 1, "layers": [
		{"w": "noise", "mode": "bp", "cut": 3200.0, "q": 2.5, "db": -3.0, "grit": 0.05},
		{"w": "noise", "mode": "bp", "cut": 1300.0, "q": 4.0, "db": -3.0, "grit": 0.03}]},
	"engine_decel": {"n": 2, "layers": [
		{"w": "saw", "f": [620.0, 170.0], "len": 1.1, "a": 0.03, "r": 2.5, "db": -12.0, "mode": "lp", "cut": [1800.0, 300.0], "q": 2.0},
		{"w": "noise", "len": 0.9, "a": 0.02, "r": 3.0, "db": -4.0, "mode": "bp", "cut": [2400.0, 500.0], "q": 0.8}]},
	"boost_end": {"n": 2, "layers": [
		{"w": "noise", "len": 0.7, "a": 0.004, "r": 4.0, "mode": "lp", "cut": [5200.0, 220.0], "q": 1.4},
		{"w": "sine", "f": [130.0, 42.0], "len": 0.35, "a": 0.005, "r": 4.0, "db": -4.0},
		{"w": "noise", "at": 0.12, "len": 0.75, "a": 0.08, "r": 3.0, "db": -14.0, "mode": "hp", "cut": 4200.0}]},
	"grip_recover": {"n": 3, "layers": [
		{"w": "noise", "len": 0.24, "a": 0.02, "r": 3.0, "db": -6.0, "mode": "bp", "cut": [2600.0, 700.0], "q": 2.0, "grit": 0.5},
		{"w": "sine", "f": [210.0, 120.0], "at": 0.2, "len": 0.12, "a": 0.002, "r": 6.0, "db": -3.0},
		{"w": "noise", "at": 0.2, "len": 0.04, "a": 0.001, "r": 7.0, "db": -6.0, "mode": "bp", "cut": 1700.0, "q": 3.0}]},
	"jump": {"n": 3, "layers": [
		{"w": "sine", "f": [70.0, 150.0], "len": 0.16, "a": 0.004, "r": 3.0},
		{"w": "noise", "len": 0.05, "a": 0.001, "r": 6.0, "db": -8.0, "mode": "bp", "cut": 1500.0, "q": 3.0},
		{"w": "noise", "at": 0.03, "len": 0.38, "a": 0.01, "r": 4.0, "db": -5.0, "mode": "bp", "cut": [5200.0, 2300.0], "q": 1.0}]},
	# --- energy, armor, and "no" ----------------------------------------------------
	"energy_low": {"layers": [
		{"w": "tri", "f": 740.0, "len": 0.16, "a": 0.004, "r": 1.5, "fm": [2.0, 0.6]},
		{"w": "tri", "f": 554.0, "at": 0.15, "len": 0.34, "a": 0.004, "r": 2.5, "fm": [2.0, 0.6]}]},
	"energy_empty": {"n": 2, "layers": [
		{"w": "saw", "f": [190.0, 48.0], "len": 0.55, "a": 0.003, "r": 2.0, "db": -3.0, "cut": [2200.0, 300.0], "q": 2.0, "am": [27.0, 0.9]},
		{"w": "noise", "len": 0.5, "a": 0.002, "r": 2.5, "db": -6.0, "mode": "bp", "cut": [3000.0, 900.0], "q": 1.5, "grit": 0.06}]},
	"action_denied": {"n": 2, "layers": [
		{"w": "noise", "len": 0.03, "a": 0.001, "r": 7.0, "mode": "bp", "cut": 2100.0, "q": 4.0},
		{"w": "sine", "f": [170.0, 95.0], "len": 0.07, "a": 0.001, "r": 6.0, "db": -2.0},
		{"w": "noise", "at": 0.085, "len": 0.035, "a": 0.001, "r": 7.0, "db": -4.0, "mode": "bp", "cut": 1300.0, "q": 4.0},
		{"w": "sine", "f": [120.0, 70.0], "at": 0.085, "len": 0.09, "a": 0.001, "r": 5.0, "db": -4.0}]},
	"energy_recharge": {"layers": [
		{"w": "tri", "f": [180.0, 420.0], "len": 0.5, "a": 0.14, "r": 1.5, "fm": [1.5, 0.8], "am": [34.0, 0.35]},
		{"w": "sine", "f": 840.0, "at": 0.36, "len": 0.16, "a": 0.01, "r": 4.0, "db": -10.0}]},
	"energy_full": {"layers": [
		{"w": "sine", "f": 660.0, "len": 0.4, "a": 0.006, "r": 4.0, "fm": [2.0, 0.3]},
		{"w": "sine", "f": 990.0, "at": 0.07, "len": 0.4, "a": 0.006, "r": 4.0, "db": -6.0}]},
	"shunt_ready": {"n": 2, "layers": [
		{"w": "noise", "len": 0.1, "a": 0.012, "r": 5.0, "db": -6.0, "mode": "bp", "cut": 3600.0, "q": 1.2},
		{"w": "noise", "at": 0.07, "len": 0.03, "a": 0.001, "r": 7.0, "mode": "bp", "cut": 2500.0, "q": 5.0}]},
	"armor_low": {"layers": [
		{"w": "square", "f": 196.0, "len": 0.17, "a": 0.004, "r": 0.8, "cut": 1500.0, "q": 1.5},
		{"w": "square", "f": 196.0, "at": 0.24, "len": 0.17, "a": 0.004, "r": 0.8, "cut": 1500.0, "q": 1.5},
		{"w": "square", "f": 185.0, "at": 0.48, "len": 0.32, "a": 0.004, "r": 2.0, "cut": 1200.0, "q": 1.5}]},
	"armor_recharge": {"layers": [
		{"w": "saw", "f": [82.0, 123.0], "len": 0.7, "a": 0.2, "r": 1.5, "cut": [300.0, 900.0], "q": 2.5, "am": [16.0, 0.4]},
		{"w": "noise", "at": 0.55, "len": 0.05, "a": 0.001, "r": 6.0, "db": -9.0, "mode": "bp", "cut": 1500.0, "q": 4.0}]},
	"respawn": {"layers": [
		{"w": "saw", "f": [55.0, 330.0], "len": 1.0, "a": 0.25, "r": 1.0, "db": -3.0, "cut": [250.0, 2400.0], "q": 2.5},
		{"w": "noise", "len": 1.0, "a": 0.5, "r": 1.5, "db": -9.0, "mode": "bp", "cut": [400.0, 3000.0], "q": 1.0},
		{"w": "tri", "f": 523.0, "at": 0.8, "len": 0.25, "a": 0.004, "r": 3.0, "db": -8.0, "fm": [2.0, 0.5]}]},
	# --- melee ----------------------------------------------------------------------
	"attack_denied": {"layers": [
		{"w": "square", "f": 147.0, "len": 0.09, "a": 0.003, "r": 1.5, "cut": 800.0, "q": 1.0},
		{"w": "square", "f": 110.0, "at": 0.1, "len": 0.15, "a": 0.003, "r": 2.5, "cut": 700.0, "q": 1.0}]},
	"blade_deploy": {"n": 2, "layers": [
		{"w": "noise", "len": 0.03, "a": 0.001, "r": 6.0, "mode": "bp", "cut": 2600.0, "q": 4.0},
		{"w": "sine", "f": [900.0, 2300.0], "at": 0.01, "len": 0.32, "a": 0.004, "r": 4.0, "db": -5.0, "fm": [2.76, 3.0]},
		{"w": "saw", "f": 118.0, "at": 0.04, "len": 0.3, "a": 0.02, "r": 2.5, "db": -9.0, "mode": "bp", "cut": 2400.0, "q": 1.5, "am": [59.0, 0.7]}]},
	# --- race -----------------------------------------------------------------------
	"countdown": {"layers": [
		{"w": "square", "f": 440.0, "len": 0.2, "a": 0.003, "r": 0.6, "cut": 2400.0, "q": 1.2},
		{"w": "sine", "f": 110.0, "len": 0.16, "a": 0.003, "r": 2.5, "db": -2.0}]},
	"go": {"layers": [
		{"w": "square", "f": 880.0, "len": 0.75, "a": 0.003, "r": 1.4, "cut": [5200.0, 1800.0], "q": 1.2},
		{"w": "square", "f": 885.5, "len": 0.75, "a": 0.003, "r": 1.4, "db": -4.0, "cut": [5200.0, 1800.0], "q": 1.2},
		{"w": "sine", "f": [220.0, 55.0], "len": 0.5, "a": 0.003, "r": 3.0}]},
	"checkpoint": {"layers": [
		{"w": "tri", "f": 1175.0, "len": 0.05, "a": 0.002, "r": 1.5, "fm": [2.0, 0.5]},
		{"w": "tri", "f": 1568.0, "at": 0.055, "len": 0.09, "a": 0.002, "r": 3.0, "fm": [2.0, 0.5]}]},
	"lap": {"layers": [
		{"w": "square", "f": 587.0, "len": 0.13, "a": 0.003, "r": 0.8, "cut": 3000.0},
		{"w": "square", "f": 880.0, "at": 0.14, "len": 0.36, "a": 0.003, "r": 2.2, "cut": [3600.0, 1200.0]}]},
	"best_lap": {"layers": [
		{"w": "square", "f": 587.0, "len": 0.1, "a": 0.003, "r": 0.8, "cut": 3000.0},
		{"w": "square", "f": 740.0, "at": 0.11, "len": 0.1, "a": 0.003, "r": 0.8, "cut": 3200.0},
		{"w": "square", "f": 880.0, "at": 0.22, "len": 0.1, "a": 0.003, "r": 0.8, "cut": 3400.0},
		{"w": "square", "f": 1175.0, "at": 0.33, "len": 0.6, "a": 0.003, "r": 2.2, "cut": [4800.0, 1200.0]},
		{"w": "sine", "f": 1762.0, "at": 0.33, "len": 0.6, "a": 0.003, "r": 3.0, "db": -8.0}]},
	"final_lap": {"layers": [
		{"w": "square", "f": 392.0, "len": 0.3, "a": 0.004, "r": 0.5, "cut": 2400.0},
		{"w": "square", "f": 588.0, "len": 0.3, "a": 0.004, "r": 0.5, "db": -6.0, "cut": 2400.0},
		{"w": "square", "f": 523.0, "at": 0.34, "len": 0.6, "a": 0.004, "r": 1.6, "cut": 2800.0},
		{"w": "square", "f": 784.0, "at": 0.34, "len": 0.6, "a": 0.004, "r": 1.6, "db": -6.0, "cut": 2800.0}]},
	"race_finish": {"layers": [
		{"w": "square", "f": 294.0, "len": 1.5, "a": 0.004, "r": 1.6, "cut": [3200.0, 700.0]},
		{"w": "square", "f": 440.0, "at": 0.12, "len": 1.4, "a": 0.004, "r": 1.6, "db": -2.0, "cut": [3200.0, 700.0]},
		{"w": "square", "f": 587.0, "at": 0.24, "len": 1.3, "a": 0.004, "r": 1.6, "db": -3.0, "cut": [3600.0, 800.0]},
		{"w": "sine", "f": [147.0, 73.0], "len": 0.7, "a": 0.004, "r": 2.5}]},
	"wrong_way": {"layers": [
		{"w": "saw", "f": 311.0, "len": 0.2, "a": 0.004, "r": 0.4, "cut": 1800.0, "q": 1.5},
		{"w": "saw", "f": 233.0, "at": 0.23, "len": 0.26, "a": 0.004, "r": 0.6, "cut": 1500.0, "q": 1.5}]},
	"race_reset": {"layers": [
		{"w": "tri", "f": [700.0, 160.0], "len": 0.26, "a": 0.003, "r": 1.0, "fm": [1.5, 0.7]},
		{"w": "tri", "f": 392.0, "at": 0.28, "len": 0.16, "a": 0.003, "r": 3.0, "fm": [2.0, 0.5]}]},
	"ui_move": {"n": 2, "layers": [
		{"w": "noise", "len": 0.03, "a": 0.001, "r": 4.0, "db": 3.0, "mode": "bp", "cut": 2300.0, "q": 3.0},
		{"w": "sine", "f": [520.0, 380.0], "len": 0.05, "a": 0.001, "r": 3.0}]},
	"ui_select": {"layers": [
		{"w": "noise", "len": 0.025, "a": 0.001, "r": 6.0, "mode": "bp", "cut": 1900.0, "q": 4.0},
		{"w": "sine", "f": [240.0, 150.0], "len": 0.06, "a": 0.001, "r": 5.0},
		{"w": "tri", "f": 660.0, "at": 0.03, "len": 0.09, "a": 0.003, "r": 3.0, "db": -9.0}]},
}


## Write every recipe to sounds/provisional/<key>_NN.wav. Returns the paths.
static func bake(only := "") -> PackedStringArray:
	var made := PackedStringArray()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SoundFiles.SYNTH_DIR))
	for key: String in RECIPES:
		if only != "" and key != only:
			continue
		for i in int(RECIPES[key].get("n", 1)):
			var path := "%s/%s_%02d.wav" % [SoundFiles.SYNTH_DIR, key, i + 1]
			var err := render(key, i).save_to_wav(path)
			if err == OK:
				made.append(path)
			else:
				push_error("Couldn't write %s (error %d)" % [path, err])
	return made


## One take of a recipe. The same key and take always give the same sound.
static func render(key: String, take := 0) -> AudioStreamWAV:
	var recipe: Dictionary = RECIPES[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key) + take * 7919
	var detune := 1.0 if take == 0 else rng.randf_range(0.93, 1.07)
	var loop := float(recipe.get("loop", 0.0))
	var overlap := 0.25 if loop > 0.0 else 0.0
	var length := loop + overlap
	if loop <= 0.0:
		for l: Dictionary in recipe.layers:
			length = maxf(length, float(l.get("at", 0.0)) + float(l.len))
	var mix := PackedFloat32Array()
	mix.resize(int(length * RATE))
	for l: Dictionary in recipe.layers:
		_layer(mix, l, rng, detune, length if loop > 0.0 else 0.0)
	if loop > 0.0:
		mix = _seamless(mix, int(loop * RATE))
	var top := 0.0001
	for v in mix:
		top = maxf(top, absf(v))
	var bytes := PackedByteArray()
	bytes.resize(mix.size() * 2)
	for i in mix.size():
		bytes.encode_s16(i * 2, int(mix[i] / top * PEAK * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = bytes
	return w


static func _span(v: Variant) -> Vector2:
	return Vector2(v[0], v[1]) if v is Array else Vector2(v, v)


static func _layer(mix: PackedFloat32Array, l: Dictionary, rng: RandomNumberGenerator, detune: float, loop_len: float) -> void:
	var looping := loop_len > 0.0
	var from := int(float(l.get("at", 0.0)) * RATE)
	var n := mini(int((loop_len if looping else float(l.len)) * RATE), mix.size() - from)
	var wave: String = l.w
	var f := _span(l.get("f", 0.0)) * detune
	var gain := db_to_linear(float(l.get("db", 0.0)))
	var attack := maxf(float(l.get("a", 0.002)) * RATE, 1.0)
	var decay := float(l.get("r", 3.0))
	var filtered := l.has("cut")
	var cut := _span(l.get("cut", 20000.0)) * detune
	var damp := 1.0 / float(l.get("q", 0.7))
	var mode: String = l.get("mode", "lp")
	var fm: Array = l.get("fm", [0.0, 0.0])
	var am: Array = l.get("am", [0.0, 0.0])
	var grit := float(l.get("grit", 0.0))
	var grain := 0.0
	var phase := 0.0
	var mod := 0.0
	var ic1 := 0.0
	var ic2 := 0.0
	var g := 0.0
	var a1 := 0.0
	for i in n:
		var k := float(i) / n
		var v := 0.0
		if wave == "noise":
			v = rng.randf() * 2.0 - 1.0
		else:
			var hz := f.x * pow(f.y / f.x, k) if f.x != f.y else f.x
			mod += hz * float(fm[0]) / RATE
			phase += hz / RATE
			var p := phase + sin(mod * TAU) * float(fm[1]) / TAU
			p -= floorf(p)
			match wave:
				"sine": v = sin(p * TAU)
				"tri": v = 4.0 * absf(p - 0.5) - 1.0
				"square": v = (1.0 if p < 0.5 else -1.0) * 0.7
				"saw": v = (2.0 * p - 1.0) * 0.8
		if grit > 0.0:
			# Random little bursts, each dying in a few ms: grains, crackle, sputter.
			if rng.randf() < grit / (RATE * 0.001):
				grain = rng.randf_range(0.4, 1.0)
			grain *= 0.9955
			v *= grain
		if filtered:
			if i % 16 == 0:
				g = tan(PI * clampf(cut.x * pow(cut.y / cut.x, k), 20.0, RATE * 0.45) / RATE)
				a1 = 1.0 / (1.0 + g * (g + damp))
			var v3 := v - ic2
			var v1 := a1 * ic1 + g * a1 * v3
			var v2 := ic2 + g * v1
			ic1 = 2.0 * v1 - ic1
			ic2 = 2.0 * v2 - ic2
			match mode:
				"lp": v = v2
				"bp": v = v1 * damp
				"hp": v = v - damp * v1 - v2
		if float(am[1]) > 0.0:
			v *= 1.0 - float(am[1]) * (0.5 + 0.5 * sin(TAU * float(am[0]) * i / RATE))
		if not looping:
			# Attack, a shaped decay, and always a clean 4 ms landing on zero.
			v *= minf(i / attack, 1.0) * exp(-decay * k * 1.6) * minf((n - i) / (RATE * 0.004), 1.0)
		mix[from + i] += v * gain


## Fade the tail over the head so the end runs into the start without a seam.
static func _seamless(src: PackedFloat32Array, n: int) -> PackedFloat32Array:
	var out := src.slice(0, n)
	var over := src.size() - n
	for i in over:
		var k := float(i) / over
		out[i] = src[i] * sqrt(k) + src[n + i] * sqrt(1.0 - k)
	return out
