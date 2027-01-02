extends RefCounted

const ROOT = "res://campaign/stickers/"
const PLATE = "Plate"
const CHANNELS = ["shell","trim","stripe","suit"]
const SWATCHES = {
	"Factory":"","Ivory":"fff0c9","Vermilion":"fa3920","Signal orange":"ff8014",
	"Taxi":"ffcb17","Lime":"b1d946","Olive":"697240","Turquoise":"12dfca",
	"Cobalt":"2851ed","Lilac":"ac87ff","Magenta":"ed3278","Graphite":"292d38"
}
# Modelled 13 / 07 / 44 in tools/blender/build_light_heavy.py and build_medium.py.
# Coordinates relative to the pelvis, just beyond the extruded digits.
const PLATES = {
	"light":[Vector3(0,0.06,0.443),Vector2(0.53,0.32)],
	"medium":[Vector3(0,0.05,0.560),Vector2(0.445,0.28)],
	"heavy":[Vector3(0,0.06,0.560),Vector2(0.53,0.32)]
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
	var slots: Dictionary = s.livery.slots
	if not slots.has(PLATE):
		var chosen: String = slots.get("Left","")
		if chosen.is_empty(): chosen = slots.get("Right","")
		s.livery.slots = {PLATE:chosen}

static func change(s: Dictionary, key: String, value: String) -> bool:
	if s.phase not in ["garage","decision"]: return false
	ensure(s)
	var look: Dictionary = s.livery
	var cost := 0
	if key in CHANNELS:
		if not SWATCHES.has(value) or look.paint.get(key,"Factory")==value: return false
		look.paint[key] = value
	elif key == PLATE:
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
	var mats := {"shell":model.mat_shell,"trim":model.mat_trim,"stripe":model.mat_stripe,"suit":model.mat_suit}
	var changed: Array[Material] = []
	for key in CHANNELS:
		var hex: String = SWATCHES.get(s.livery.paint.get(key,"Factory"),"")
		var mat: StandardMaterial3D = mats[key]
		mat.albedo_color = Color(hex) if hex else model.cfg.colors[key]
		changed.append(mat)
	if model.mech != null:
		model.get_tree().call_group("style_director","restyle",model,changed)
	var anchor: Node3D = model._part["pelvis"]
	var old := anchor.get_node_or_null("NumberSticker")
	if old: old.free()
	var file: String = s.livery.slots.get(PLATE,"")
	if file.is_empty() or not designs().has(file): return
	var specs: Array = PLATES[model.frame_id]
	attach(anchor,specs[0],specs[1],catalog[file],model.mat_shell)

static func attach(anchor: Node3D, pos: Vector3, size: Vector2, texture: Texture2D, shell: Material) -> void:
	# Mask only the digits under transparent artwork. Removing the sticker
	# uncovers the original mesh without modifying the shared frame asset.
	var cover := MeshInstance3D.new()
	cover.name = "NumberSticker"
	var patch := QuadMesh.new()
	patch.size = size
	cover.mesh = patch
	cover.material_override = shell
	cover.position = pos
	cover.set_meta("no_style",true)
	cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	anchor.add_child(cover)
	var mark := Sprite3D.new()
	mark.name = "Artwork"
	mark.texture = texture
	mark.pixel_size = minf(size.x/texture.get_width(),size.y/texture.get_height())
	mark.position.z = 0.004
	mark.shaded = false
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.set_meta("no_style",true)
	cover.add_child(mark)
