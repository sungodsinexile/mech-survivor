@tool
extends Resource

@export_range(1,30) var days := 5
@export_range(1,10) var events := 3
@export_range(2,16) var racers := 6
@export var ai := "momentum_preview"
@export var roster := "auto"
@export var fixed_seed := 0
@export_range(0.01,100.0) var pack_weight := 1.0
@export_range(0.01,100.0) var trial_weight := 1.0
@export var prizes := [[120,95,75,55,35,20],[180,145,110,85,55,30],[280,220,165,120,80,45]]
@export var medals := [[120,95,75,20],[180,145,110,30],[280,220,165,45]]
@export var balance := 0
@export var integrity := 100
@export var repair := 3
@export var crash := 4
@export var death := 22
@export var armor := 6.0
@export_range(0,10000) var sticker_price := 25
@export var patch_cost := 75
@export var patch_gain := 20
@export var targets := {}
@export_storage var pool := {}

func snapshot() -> Dictionary:
	var data := {}
	for key in ["days","events","racers","ai","roster","fixed_seed","pack_weight","trial_weight",
			"prizes","medals","balance","integrity","repair","crash","death","armor","sticker_price","patch_cost","patch_gain","targets","pool"]:
		data[key] = get(key)
	return data.duplicate(true)

# Expose one flags checklist per catalog entry without storing transient menu indices.
var catalog := {}

func _get_property_list() -> Array[Dictionary]:
	var props: Array[Dictionary] = []
	if Engine.is_editor_hint():
		if catalog.is_empty():
			for id in TrackCatalog.STOCK + TrackCatalog.ids():
				var title: String = id.trim_prefix(TrackCatalog.PREFIX).uri_decode().replace("/", " - ")
				catalog["courses/"+title] = id
		for key in catalog:
			props.append({"name":key, "type":TYPE_INT, "hint":PROPERTY_HINT_FLAGS,
				"hint_string":"Pack,Trial", "usage":PROPERTY_USAGE_EDITOR})
	return props

func _get(property: StringName):
	if str(property) in catalog:
		return pool.get(catalog[str(property)],0)
	return null

func _set(property: StringName, value) -> bool:
	if str(property) not in catalog: return false
	var id: String = catalog[str(property)]
	if value: pool[id] = value
	else: pool.erase(id)
	emit_changed()
	return true
