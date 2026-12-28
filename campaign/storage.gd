extends RefCounted
const PATH = "user://campaign_v1.json"

static func write(data: Dictionary, path := PATH) -> Error:
	var file := FileAccess.open(path+".tmp",FileAccess.WRITE)
	if not file: return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data,"\t",true,true))
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK: return error
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path))

static func read(path := PATH) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or data.get("version") != 1: return {}
	for key in ["config","schedule","phase","day","slot","results","nights","frame","decisions"]:
		if not data.has(key): return {}
	for key in ["day","slot","entered","balance","integrity","gross","patches","seed"]:
		data[key] = int(data[key])
	return data

static func export_report(data: Dictionary) -> String:
	if data.is_empty(): return "No saved campaign."
	var path := "user://campaign_%d_%d.json" % [data.seed,Time.get_unix_time_from_system()]
	var err := write(data,path)
	return ProjectSettings.globalize_path(path) if err == OK else error_string(err)
