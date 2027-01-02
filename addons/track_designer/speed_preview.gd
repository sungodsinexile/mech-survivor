@tool
extends RefCounted
## A constant-speed ruler along the same sampled guide as Track Lab. Open ground
## and gaps use the guide height, not a projected floor or a jump trajectory.
const SECONDS := [1, 2, 3, 5]
const INK := Color("ff97e5")
var enabled: CheckBox
var speed: SpinBox
var readout: Label
var markers: Node3D
var _key: Array = []


func attach(box: VBoxContainer) -> void:
	enabled = CheckBox.new()
	enabled.text = "Show seconds ahead in 3D"
	box.add_child(enabled)
	speed = SpinBox.new()
	speed.min_value = 10
	speed.max_value = 1200
	speed.step = 5
	speed.suffix = "km/h"
	speed.value = 400
	speed.tooltip_text = "Assumed constant speed along the guide. Does not change the race."
	box.add_child(speed)
	readout = Label.new()
	readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(readout)
	enabled.toggled.connect(func(on: bool) -> void:
		speed.visible = on
		readout.visible = on
		if not on: clear())
	speed.hide()
	readout.hide()


func clear() -> void:
	_key.clear()
	if is_instance_valid(markers):
		markers.queue_free()
		markers = null


func update(track: TrackLayout, selected: Array[TrackPoint]) -> void:
	if not is_instance_valid(enabled) or not enabled.button_pressed: return
	if not is_instance_valid(track) or track.geometry == null or not is_instance_valid(track._preview) or selected.is_empty() or not is_instance_valid(selected[0]) or not is_instance_valid(selected[-1]):
		clear()
		readout.text = "Select one road point, or two to time the stretch between them."
		return
	var g := track.geometry
	var key := [g.get_instance_id(),selected[0].name,selected[-1].name,speed.value]
	if key == _key: return
	clear()
	_key = key
	var first := g.source_names.find(str(selected[0].name))
	var last := g.source_names.find(str(selected[-1].name))
	var data := measure(g,first,last,speed.value)
	readout.text = data.text
	if data.ticks.is_empty(): return
	markers = Node3D.new()
	markers.name = "_SpeedPreview"
	track._preview.add_child(markers)
	for tick: Dictionary in data.ticks:
		var label := Label3D.new()
		label.text = "%d s · %.0f m" % [tick.seconds,tick.distance]
		label.fixed_size = true
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.modulate = INK
		label.font_size = 22
		label.outline_size = 8
		label.pixel_size = 0.0011
		label.offset = Vector2(0,-36)
		label.position = tick.position
		markers.add_child(label)
		var dot := QuadMesh.new()
		dot.size = Vector2.ONE * 0.014
		var mat := StandardMaterial3D.new()
		mat.fixed_size = true
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.no_depth_test = true
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = INK
		var pin := MeshInstance3D.new()
		pin.mesh = dot
		pin.material_override = mat
		pin.position = tick.position
		markers.add_child(pin)


static func measure(g: TrackGeometry, first: int, last: int, kmh: float) -> Dictionary:
	var result := {"text":"Waiting for a usable guide.", "ticks":[]}
	if g.n < 2 or g.pos.size() != g.n or g.distances.size() != g.n or g.length <= 0.0 or kmh <= 0.0: return result
	var a := g.sample_at_point(first)
	if a < 0 or last < first: return result
	if last == first:
		last += 1
		if last == g.source_names.size():
			if not g.closed:
				result.text = "End of the guide. Select an earlier point."
				return result
			last = 0
	var b := g.sample_at_point(last)
	if b < 0: return result
	var start := g.distances[a]
	var span := g.distances[b]-start + (g.length if last < first else 0.0)
	var mps := kmh / 3.6
	result.text = "Point %d → %d · %.0f m · %.2f s · ΔY %+.0f m\nConstant speed along the guide, including gaps and open ground." % [first+1,last+1,span,span/mps,g.pos[b].y-g.pos[a].y]
	for seconds: int in SECONDS:
		var distance := seconds*mps
		if distance > (g.length if g.closed else g.length-start) + 0.001: break
		var s := fposmod(start+distance,g.length) if g.closed else minf(start+distance,g.length)
		var f := s / g.length * (g.n if g.closed else g.n-1)
		var i := mini(floori(f),g.n-1)
		var j := (i+1)%g.n if g.closed else mini(i+1,g.n-1)
		result.ticks.append({"seconds":seconds,"distance":distance,"position":g.pos[i].lerp(g.pos[j],f-i)})
	return result
