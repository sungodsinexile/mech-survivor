extends RefCounted
## Immutable course-local broad phase. Shared between grounded pilots.
## Insert conservative world-XZ bounds; the corridor performs exact swept tests.
const CELL := 32.0
var source: Array[Dictionary]
var source_size := 0
var cells := {}
var entries: Array[Dictionary] = []

func _init(blockers: Array[Dictionary]) -> void:
	source = blockers
	source_size = blockers.size()
	for o in blockers:
		var entry := o.duplicate()
		entry["inverse"] = (o.basis as Basis).inverse()
		entry["reach"] = (o.size as Vector3).length()*0.5
		var id := entries.size()
		entries.append(entry)
		var p: Vector3 = o.position
		# A bounding sphere also covers tilted and yawed boxes.
		var r: float = (o.size as Vector3).length() * 0.5
		var a := _cell(p.x-r,p.z-r)
		var b := _cell(p.x+r,p.z+r)
		for x in range(a.x,b.x+1):
			for z in range(a.y,b.y+1):
				var key := Vector2i(x,z)
				if not cells.has(key): cells[key] = []
				cells[key].append(id)

func _cell(x: float,z: float) -> Vector2i:
	return Vector2i(floori(x/CELL),floori(z/CELL))

func matches(blockers: Array[Dictionary]) -> bool:
	return is_same(source,blockers) and source_size==blockers.size()

func query(a: Vector3,b: Vector3,pad: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if entries.is_empty(): return result
	var lo := _cell(minf(a.x,b.x)-pad,minf(a.z,b.z)-pad)
	var hi := _cell(maxf(a.x,b.x)+pad,maxf(a.z,b.z)+pad)
	var seen := {}
	for x in range(lo.x,hi.x+1):
		for z in range(lo.y,hi.y+1):
			for id in cells.get(Vector2i(x,z),[]):
				if not seen.has(id):
					seen[id]=true
					result.append(entries[id])
	return result
