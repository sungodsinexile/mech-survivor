class_name TuningStore
extends RefCounted
## Factory defaults are defined in FrameStats. Development saves are full, deterministic
## snapshots in res://tuning; exported builds save personal overrides in user://.
## Old local files are never deleted or silently copied over shared snapshots.

static var shared_root := "res://tuning"
static var local_root := "user://"


static func development_build() -> bool:
	return OS.has_feature("editor")


static func testing() -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--test=") or arg in ["--probe", "--shots", "--lab-test", "--jump-test", "--grind-test"]:
			return true
	return false


static func shared_test() -> bool:
	return testing() and "--shared-tuning" in OS.get_cmdline_user_args()


static func shared_file(filename: String) -> String:
	return shared_root.path_join(filename)


static func local_file(filename: String) -> String:
	return local_root.path_join(filename)


static func shared_path_for(t: Resource) -> String:
	return shared_file("momentum_%s.cfg" % str(t.get("frame_id")))


static func local_path_for(t: Resource) -> String:
	# Preserve the old on-disk names to make migration and exported saves compatible.
	return local_file("tuning_momentum_%s.cfg" % str(t.get("frame_id")))


static func path_for(t: Resource) -> String:
	return shared_path_for(t) if development_build() else local_path_for(t)


static func source_path(shared: String, local: String, dev: bool, shared_only := false) -> String:
	if shared_only:
		return shared if FileAccess.file_exists(shared) else ""
	if dev and FileAccess.file_exists(shared):
		return shared
	if FileAccess.file_exists(local):
		return local
	return shared if FileAccess.file_exists(shared) else ""


static func source_for(t: Resource) -> String:
	if testing() and not shared_test():
		return ""
	return source_path(shared_path_for(t), local_path_for(t), development_build(), shared_test())


## A fresh copy of the factory baseline for this frame, independent of saved data.
static func baseline(t: Resource = null) -> FrameStats:
	return FrameStats.preset(str(t.get("frame_id")) if t != null else "light")


static func props(t: Resource) -> Array[String]:
	var out: Array[String] = []
	for p in t.get_property_list():
		var u: int = p["usage"]
		if (u & PROPERTY_USAGE_SCRIPT_VARIABLE) and (u & PROPERTY_USAGE_EDITOR) and p["type"] in [TYPE_FLOAT, TYPE_INT, TYPE_BOOL]:
			out.append(p["name"])
	out.sort()
	return out


static func _differs(a: Variant, b: Variant) -> bool:
	if typeof(a) == TYPE_FLOAT or typeof(b) == TYPE_FLOAT:
		return absf(float(a) - float(b)) > 0.0005
	return a != b


## {name: [reference value, current value]}; default reference = factory.
static func diff(t: Resource, reference_tuning: Resource = null) -> Dictionary:
	var base := baseline(t) if reference_tuning == null else reference_tuning
	var d := {}
	for n in props(t):
		if _differs(base.get(n), t.get(n)):
			d[n] = [base.get(n), t.get(n)]
	return d


## Shared writer for frame and camera snapshots. No timestamp or rewrite if unchanged.
## Write beside the target first so a failed write cannot truncate an existing tune.
static func write_config(cfg: ConfigFile, path: String) -> Error:
	var absolute := ProjectSettings.globalize_path(path)
	var err := DirAccess.make_dir_recursive_absolute(absolute.get_base_dir())
	if err != OK:
		return err
	if FileAccess.file_exists(path) and FileAccess.get_file_as_string(path) == cfg.encode_to_text():
		return OK
	var temporary := absolute + ".tmp"
	err = cfg.save(temporary)
	if err != OK:
		return err
	err = DirAccess.rename_absolute(temporary, absolute)
	if err != OK:
		DirAccess.remove_absolute(temporary)
	return err


static func save_snapshot(t: Resource, path: String) -> Error:
	var cfg := ConfigFile.new()
	for n in props(t):
		cfg.set_value("tuning", n, t.get(n))
	return write_config(cfg, path)


## Save a full snapshot. Report remains optional local convenience, not a shared file.
static func save(t: Resource) -> Dictionary:
	var path := path_for(t)
	var err := save_snapshot(t, path)
	if err == OK:
		var f := FileAccess.open(local_file("tuning_report.txt"), FileAccess.WRITE)
		if f != null:
			f.store_string(report(t))
	return {"ok": err == OK, "count": props(t).size(), "path": path, "err": err}


## Ignore unknown fields and malformed types; new properties retain factory values.
## A legacy sparse file is deliberately supported for migration.
static func apply_file(t: Resource, path: String) -> int:
	if not FileAccess.file_exists(path):
		return 0
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		push_warning("Unable to read tuning: " + path)
		return -1
	if not cfg.has_section("tuning"):
		# Old Save with zero changes wrote only a metadata section.
		return 0 if cfg.has_section("meta") else -1
	var names := props(t)
	var n := 0
	for key in cfg.get_section_keys("tuning"):
		if key not in names:
			continue
		var value: Variant = cfg.get_value("tuning", key)
		var expected: Variant = t.get(key)
		if expected is bool and value is bool:
			t.set(key, value)
		elif expected is float and (value is float or value is int) and is_finite(float(value)):
			t.set(key, float(value))
		elif expected is int and value is int:
			t.set(key, value)
		else:
			push_warning("Ignoring invalid tuning value: %s in %s" % [key, path])
			continue
		n += 1
	# Legacy resources used fractions of the old shared capacity. Preserve absolute
	# damage and energy recharge; both pools start at that old energy recharge rate.
	var legacy_cap: Variant = cfg.get_value("tuning", "fuel_max", baseline(t).fuel_max)
	if not (legacy_cap is float or legacy_cap is int) or not is_finite(float(legacy_cap)) or float(legacy_cap) <= 0.0:
		legacy_cap = baseline(t).fuel_max
	var migrations := {
		"energy_recharge_rate": "resource_recharge",
		"armor_recharge_rate": "resource_recharge",
		"impact_charge_cost": "impact_cost",
		"grind_charge_cost": "grind_cost",
	}
	for key in migrations:
		if cfg.has_section_key("tuning", key) or not cfg.has_section_key("tuning", migrations[key]):
			continue
		var old: Variant = cfg.get_value("tuning", migrations[key])
		if (old is float or old is int) and is_finite(float(old)) and float(old) >= 0.0:
			var converted := float(old) * float(legacy_cap)
			if key.ends_with("_rate"):
				converted = minf(converted, 0.9)
			t.set(key, converted)
			n += 1
	return n


## Development: shared snapshot wins; old local file only if no shared snapshot exists.
## Exported: shared defaults first, then personal local overrides.
static func load_for(t: Resource, dev: bool, shared_only := false) -> int:
	var shared := shared_path_for(t)
	var local := local_path_for(t)
	var n := 0
	if FileAccess.file_exists(shared):
		n = maxi(0, apply_file(t, shared))
		if dev or shared_only:
			return n
	elif shared_only:
		return 0
	return n + maxi(0, apply_file(t, local))


static func runtime_preset(id: String) -> FrameStats:
	if Game.frame_drafts.has(id):
		return Game.frame_drafts[id]["working"].duplicate()
	var t := FrameStats.preset(id)
	if not testing() or shared_test():
		load_for(t, development_build(), shared_test())
	return t


## Explicit migration always starts from factory (the original sparse file's baseline).
## Returns null if no readable old file exists; does not write or delete anything.
static func import_local(t: Resource) -> Resource:
	var path := local_path_for(t)
	if not FileAccess.file_exists(path):
		return null
	var imported := baseline(t)
	return imported if apply_file(imported, path) >= 0 else null


static func _fmt(v: Variant) -> String:
	if typeof(v) == TYPE_FLOAT:
		var s := "%.3f" % v
		while s.ends_with("0"):
			s = s.substr(0, s.length() - 1)
		return s.trim_suffix(".")
	return str(v)


## Paste-able summary of your changes vs the factory baseline.
static func report(t: Resource) -> String:
	var d := diff(t)
	var s := "RACER TUNING (%s / %s) — %d change%s vs factory\n" % [str(t.get("frame_id")).to_upper(), Game.handling_mode.to_upper(), d.size(), "" if d.size() == 1 else "s"]
	for n in d:
		s += "%s: %s -> %s\n" % [n, _fmt(d[n][0]), _fmt(d[n][1])]
	if d.is_empty():
		s += "(no changes)\n"
	return s
