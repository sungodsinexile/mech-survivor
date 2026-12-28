extends RefCounted

const ROOT = "res://campaign/stickers/"
const SLOTS = ["Left","Right"]
const CHANNELS = ["shell","trim","stripe"]
const SWATCHES = {
	"Factory":"","Ivory":"fff0c9","Vermilion":"fa3920","Signal orange":"ff8014",
	"Taxi":"ffcb17","Lime":"b1d946","Olive":"697240","Turquoise":"12dfca",
	"Cobalt":"2851ed","Lilac":"ac87ff","Magenta":"ed3278","Graphite":"292d38"
}
# Positive Z faces the chase camera. Each plate rides its own moving engine.
const MOUNTS = {
	"light":["engine",Vector3(0.74,0.32,1.19)],
	"medium":["engine_",Vector3(0.63,0.33,1.25)],
	"heavy":["pod_",Vector3(0.0,0.44,0.32)]
}
static var catalog := {}

static func designs() -> Dictionary:
	if catalog.is_empty():
		var files := ResourceLoader.list_directory(ROOT)
		files.sort()
		for file in files:
			if file.get_extension().to_lower() in ["png","webp","svg"]:
				var texture := load(ROOT+file) as Texture2D
				if texture: catalog[file] = texture
	return catalog

static func ensure(s: Dictionary) -> void:
	if not s.has("livery"):
		s.livery = {"paint":{},"owned":[],"slots":{},"spent":0,"history":[]}
		s.sticker_bill = 0

static func change(s: Dictionary, key: String, value: String) -> bool:
	if s.phase not in ["garage","decision"]: return false
	ensure(s)
	var look: Dictionary = s.livery
	var cost := 0
	if key in CHANNELS:
		if not SWATCHES.has(value) or look.paint.get(key,"Factory")==value: return false
		look.paint[key] = value
	elif key in SLOTS:
		if value == look.slots.get(key,""): return false
		if value != "":
			if not designs().has(value): return false
			if value not in look.owned:
				cost = maxi(0,s.config.get("sticker_price",25))
				if s.phase == "garage":
					if s.balance < cost: return false
					s.balance -= cost
				else:
					if s.gross-s.patches-s.sticker_bill < cost: return false
					s.sticker_bill += cost
				look.spent += cost
				look.owned.append(value)
		look.slots[key] = value
	else: return false
	look.history.append({"day":s.day+1,"slot":s.slot+1,"phase":s.phase,"key":key,"value":value,"cost":cost})
	return true

static func apply(model: RacerModel, s: Dictionary) -> void:
	if model.ghost or not s.has("livery") or model.frame_id != s.frame: return
	var mats := {"shell":model.mat_shell,"trim":model.mat_trim,"stripe":model.mat_stripe}
	var changed: Array[Material] = []
	for key in CHANNELS:
		var hex: String = SWATCHES.get(s.livery.paint.get(key,"Factory"),"")
		var mat: StandardMaterial3D = mats[key]
		mat.albedo_color = Color(hex) if hex else model.cfg.colors[key]
		changed.append(mat)
	if model.mech != null:
		model.get_tree().call_group("style_director","restyle",model,changed)
	var mount: Array = MOUNTS[model.frame_id]
	for side in SLOTS:
		var left: bool = side=="Left"
		var part: String = mount[0]
		if part.ends_with("_"): part += "L" if left else "R"
		var anchor: Node3D = model._part[part]
		var tag := "Sticker"+str(side)
		var old := anchor.get_node_or_null(tag)
		if old: old.free()
		var file: String = s.livery.slots.get(side,"")
		if file.is_empty() or not designs().has(file): continue
		var pos: Vector3 = mount[1]
		if left: pos.x *= -1
		attach(anchor,tag,pos,catalog[file],model.mat_dark)

static func attach(anchor: Node3D, tag: String, pos: Vector3, texture: Texture2D, metal: Material) -> void:
	var plate := MeshInstance3D.new()
	plate.name = tag
	var box := BoxMesh.new()
	box.size = Vector3(0.57,0.30,0.10)
	plate.mesh = box
	plate.material_override = metal
	plate.position = pos
	plate.set_meta("no_style",true)
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	anchor.add_child(plate)
	# A short bracket joins the outboard plates to the nozzle housing.
	if pos.x != 0:
		var bracket := MeshInstance3D.new()
		var bar := BoxMesh.new()
		bar.size = Vector3(0.32,0.10,0.12)
		bracket.mesh = bar
		bracket.material_override = metal
		bracket.position = Vector3(-signf(pos.x)*0.33,0,-0.07)
		bracket.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bracket.set_meta("no_style",true)
		plate.add_child(bracket)
	var mark := Sprite3D.new()
	mark.name = "Artwork"
	mark.texture = texture
	mark.pixel_size = minf(0.54/texture.get_width(),0.27/texture.get_height())
	mark.position.z = 0.057
	mark.shaded = false
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.set_meta("no_style",true)
	plate.add_child(mark)
