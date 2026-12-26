extends RefCounted
## Development defaults can be edited and committed in tuning/predictive_ai.cfg.
const USER_PATH := "user://predictive_ai.cfg"
const PATH := "res://tuning/predictive_ai.cfg"
var horizon := 2.8
var replan := 0.35
var margin := 1.4
var confidence := 0.82
var reserve := 0.20
var armor_reserve := 0.40
var efficient_propulsion := true
var boost_start_buffer := 0.25
var familiarity := true
var active_escape := true
var crest_hold_fraction := 0.45

func _init() -> void:
	var cfg := ConfigFile.new()
	var path := USER_PATH if not OS.has_feature("editor") and not TuningStore.shared_test() and FileAccess.file_exists(USER_PATH) else PATH
	if cfg.load(path) != OK:
		return
	horizon = clampf(float(cfg.get_value("pilot","horizon",horizon)),1.5,4.0)
	replan = clampf(float(cfg.get_value("pilot","replan",replan)),0.15,0.8)
	margin = clampf(float(cfg.get_value("pilot","margin",margin)),0.4,4.0)
	confidence = clampf(float(cfg.get_value("pilot","confidence",confidence)),0.45,1.0)
	reserve = clampf(float(cfg.get_value("pilot","reserve",reserve)),0.0,0.8)
	armor_reserve = clampf(float(cfg.get_value("pilot","armor_reserve",armor_reserve)),0.1,1.0)
	efficient_propulsion = bool(cfg.get_value("pilot","efficient_propulsion",efficient_propulsion))
	boost_start_buffer = clampf(float(cfg.get_value("pilot","boost_start_buffer",boost_start_buffer)),0.0,1.0)
	familiarity = bool(cfg.get_value("pilot","familiarity",familiarity))
	active_escape = bool(cfg.get_value("pilot","active_escape",active_escape))
	crest_hold_fraction = clampf(float(cfg.get_value("pilot","crest_hold_fraction",crest_hold_fraction)),0.0,0.8)
	if TuningStore.testing() and not TuningStore.shared_test():
		efficient_propulsion = false
		boost_start_buffer = 0.0


func save() -> String:
	var cfg := ConfigFile.new()
	for key in ["horizon","replan","margin","confidence","reserve","armor_reserve","efficient_propulsion","boost_start_buffer","familiarity","active_escape","crest_hold_fraction"]:
		cfg.set_value("pilot",key,get(key))
	var path := PATH if OS.has_feature("editor") else USER_PATH
	var err := cfg.save(path)
	return "Saved "+path if err==OK else "Save failed: "+str(err)
