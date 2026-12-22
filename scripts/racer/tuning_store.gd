class_name TuningStore
extends RefCounted
## Your tuning tweaks, kept separate from the repo (ported from Tempo).
##
## FrameStats.preset(frame) is the BASELINE (in code, updated by Claude from your
## reports). Your changes from the tuning panel are saved per frame as a small list of
## differences in user://tuning_<frame>.cfg, which loads on top of the baseline every
## start. It lives outside the project folder, so git pulls can't overwrite it.

const REPORT_PATH := "user://tuning_report.txt"

static var _applied := {}


static func path_for(t: Resource) -> String:
	return "user://tuning_%s%s.cfg" % ["momentum_" if Game.handling_mode == "momentum" else "", str(t.get("frame_id"))]


## A fresh copy of the baseline for this frame.
static func baseline(t: Resource = null) -> FrameStats:
	return FrameStats.preset(str(t.get("frame_id")) if t != null else "light")


## Names of every tunable value (script vars shown in the editor).
static func props(t: Resource) -> Array[String]:
	var out: Array[String] = []
	for p in t.get_property_list():
		var u: int = p["usage"]
		if (u & PROPERTY_USAGE_SCRIPT_VARIABLE) and (u & PROPERTY_USAGE_EDITOR) and p["type"] in [TYPE_FLOAT, TYPE_INT, TYPE_BOOL]:
			out.append(p["name"])
	return out


static func _differs(a: Variant, b: Variant) -> bool:
	if typeof(a) == TYPE_FLOAT or typeof(b) == TYPE_FLOAT:
		return absf(float(a) - float(b)) > 0.0005
	return a != b


## {name: [baseline value, your value]} for every value you've changed.
static func diff(t: Resource) -> Dictionary:
	var base := baseline(t)
	var d := {}
	for n in props(t):
		if _differs(base.get(n), t.get(n)):
			d[n] = [base.get(n), t.get(n)]
	return d


## Save your changes. Returns {ok, count, path}.
static func save(t: Resource) -> Dictionary:
	var d := diff(t)
	var cfg := ConfigFile.new()
	for n in d:
		cfg.set_value("tuning", n, d[n][1])
	cfg.set_value("meta", "saved_at", Time.get_datetime_string_from_system())
	var err := cfg.save(path_for(t))
	if err == OK:
		var f := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
		if f != null:
			f.store_string(report(t))
	return {"ok": err == OK, "count": d.size(), "path": ProjectSettings.globalize_path(path_for(t)), "err": err}


## Apply saved changes on top of the baseline. Once per session (so unsaved slider
## changes survive a restart, like before). Returns how many values were applied.
static func apply_saved(t: Resource, force := false) -> int:
	var key := path_for(t)
	if _applied.has(key) and not force:
		return -1
	_applied[key] = true
	if not force:
		for a in OS.get_cmdline_user_args():
			if a == "--probe" or a.begins_with("--test=") or a == "--shots":
				return 0   # tests always run on the baseline
	if not FileAccess.file_exists(key):
		return 0
	var cfg := ConfigFile.new()
	if cfg.load(key) != OK or not cfg.has_section("tuning"):
		return 0
	var names := props(t)
	var n := 0
	for k in cfg.get_section_keys("tuning"):
		if k in names:
			t.set(k, cfg.get_value("tuning", k))
			n += 1
	return n


## Forget your saved changes (the file is emptied; values go back to baseline).
static func clear(t: Resource) -> void:
	if FileAccess.file_exists(path_for(t)):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path_for(t)))


static func _fmt(v: Variant) -> String:
	if typeof(v) == TYPE_FLOAT:
		var s := "%.3f" % v
		while s.ends_with("0"):
			s = s.substr(0, s.length() - 1)
		return s.trim_suffix(".")
	return str(v)


## Paste-able summary of your changes vs the baseline.
static func report(t: Resource) -> String:
	var d := diff(t)
	var s := "RACER TUNING (%s / %s) — %d change%s vs baseline\n" % [str(t.get("frame_id")).to_upper(), Game.handling_mode.to_upper(), d.size(), "" if d.size() == 1 else "s"]
	for n in d:
		s += "%s: %s -> %s\n" % [n, _fmt(d[n][0]), _fmt(d[n][1])]
	if d.is_empty():
		s += "(no changes)\n"
	return s
