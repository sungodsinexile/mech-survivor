extends Node3D
## Six independent rail fixtures. The rails themselves are contact guides with
## visible steel mesh; approach decks and landing geometry use ordinary collision.
const NAMES := ["Grind: Straight / low", "Grind: Hop onto elevated rail", "Grind: Downhill", "Grind: Sweeping curve", "Grind: Elevated exit / landing", "Grind: Parallel transfer"]
const SPEEDS := [45.0, 40.0, 55.0, 65.0, 55.0, 45.0]
const FIRST_X := -600.0
const SPACING := 125.0
const HINTS := [
	"Hold throttle to enter; jump at any point or ride to the end.",
	"Jump toward the orange beam; hold jump for jets if needed. Release before hopping off.",
	"Ride off the deck onto the descending rail; compare coast and boost.",
	"Mount straight, then let the rail carry you around the curve.",
	"Ride off the end onto the lower landing area, or jump early.",
	"Jump and vector thrust sideways toward the second rail; release jump before landing."
]
var lanes: Array = []

static func starts() -> Array:
	var out := []
	for i in NAMES.size():
		var height := 18.0 if i == 2 else (10.0 if i == 4 else 0.0)
		out.append(Vector3(FIRST_X - i * SPACING, height + 0.12, 390))
	return out

func _ready() -> void:
	name = "GrindingWing"
	_block(self, Vector3(FIRST_X - SPACING * 2.5, -1, 0), Vector3(900, 2, 1000), Color(0.22, 0.25, 0.29))
	for i in NAMES.size():
		var root := Node3D.new()
		root.position = Vector3(FIRST_X - i * SPACING, 0, 0)
		add_child(root)
		var rails: Array[GrindRail] = []
		var path := PackedVector3Array()
		match i:
			0:
				path = PackedVector3Array([Vector3(0, 0.23, 345), Vector3(0, 0.23, 105)])
			1:
				path = PackedVector3Array([Vector3(0, 1.3, 350), Vector3(0, 1.3, 100)])
			2:
				_deck(root, 18.0, 350.0, 410.0)
				path = PackedVector3Array([Vector3(0, 18.12, 350), Vector3(0, 18.12, 330), Vector3(0, 3.0, 130), Vector3(0, 3.0, 105)])
			3:
				path.append(Vector3(0, 0.23, 345))
				path.append(Vector3(0, 0.23, 310))
				for j in range(1, 31):
					var a := float(j) / 30.0 * 0.75
					path.append(Vector3(190.0 * (1.0 - cos(a)), 0.23, 310.0 - 190.0 * sin(a)))
				path.append(path[-1] + Vector3(sin(0.75), 0, -cos(0.75)) * 65.0)
			4:
				_deck(root, 10.0, 350.0, 410.0)
				path = PackedVector3Array([Vector3(0, 10.12, 350), Vector3(0, 10.12, 175), Vector3(0, 11.6, 150)])
				_block(root, Vector3(0, 0.35, 75), Vector3(20, 0.7, 64), Color(0.18, 0.44, 0.28))
			5:
				path = PackedVector3Array([Vector3(0, 0.23, 345), Vector3(0, 0.23, 105)])
				rails.append(_rail(root, PackedVector3Array([Vector3(6, 0.23, 325), Vector3(6, 0.23, 70)]), "Parallel"))
		rails.append(_rail(root, path, "Main"))
		lanes.append(rails)
		var label := Label3D.new()
		label.text = NAMES[i]
		label.font_size = 120
		label.pixel_size = 0.035
		label.position = Vector3(0, starts()[i].y + 5.0, 350)
		root.add_child(label)

func _rail(parent: Node3D, path: PackedVector3Array, label: String) -> GrindRail:
	var rail := GrindRail.new()
	rail.name = label
	rail.curve = Curve3D.new()
	rail.curve.bake_interval = 0.5
	for p in path:
		rail.curve.add_point(p)
	parent.add_child(rail)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.92, 0.40, 0.10)
	mat.metallic = 0.65
	mat.roughness = 0.65
	# One mesh per authored segment, not per baked sample.
	for i in path.size() - 1:
		var a := path[i] - Vector3.UP * 0.18
		var b := path[i+1] - Vector3.UP * 0.18
		var m := MeshInstance3D.new()
		var beam := BoxMesh.new()
		beam.size = Vector3(0.82, 0.26, a.distance_to(b) + 0.04)
		m.mesh = beam
		m.material_override = mat
		rail.add_child(m)
		m.position = (a + b) * 0.5
		m.basis = Basis.looking_at(b - a, Vector3.UP)
	# Give raised beams visible load-bearing legs. Collision stays below the
	# constrained travel height; the orange beam is the contact guide.
	for station in range(12, int(rail.length_m()), 32):
		var at := rail.to_local(rail.point_at(float(station)))
		var height := at.y - 0.45
		if height > 0.4:
			_block(rail, Vector3(at.x, height * 0.5, at.z), Vector3(0.55, height, 0.55), Color(0.34, 0.28, 0.24))
	return rail

func _deck(root: Node3D, height: float, end_z: float, start_z: float) -> void:
	_block(root, Vector3(0, height - 0.5, (start_z + end_z) * 0.5), Vector3(22, 1, start_z - end_z), Color(0.29, 0.36, 0.43))
	for z in [end_z + 4.0, start_z - 4.0]:
		_block(root, Vector3(0, height * 0.5, z), Vector3(8, height, 2), Color(0.22, 0.26, 0.30))

func _block(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Game.LAYER_WORLD
	parent.add_child(body)
	body.position = at
	var box := BoxMesh.new()
	box.size = size
	var mesh := MeshInstance3D.new()
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material_override = mat
	body.add_child(mesh)
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
