extends "res://tests/probe_base.gd"
## Road surfaces: splitting the road, metres on the mesh, collision and ghosts untouched.
## godot --headless --fixed-fps 60 --path . -- --test=res://tests/road_surface_probe.gd

func _compiled(layout: TrackLayout) -> TrackGeometry:
	var g := TrackGeometry.new()
	g.compile(layout)
	return g


func _run() -> void:
	var deck := load("res://materials/surfaces/drone_deck.tres") as ShaderMaterial
	var wrecked := load("res://materials/surfaces/drone_deck_wrecked.tres") as ShaderMaterial
	for id: String in ["custom_lab_v2_descent", "custom_lab_v2_loop"]:
		var layout := TrackCatalog.layout(id)
		var points := TrackEdit.points_of(layout)
		var plain := _compiled(layout)
		var before: Array = plain.mesh_chunks()[0]
		check(id + " plain road has no surfaces", before[3].is_empty())
		check(id + " standard road has a steel slab", before[4] != null)
		layout.road_thickness = 0.0
		var sheet: Array = _compiled(layout).mesh_chunks()[0]
		check(id + " no slab at zero", sheet[4] == null)
		check(id + " collision is the same with a slab", sheet[0].get_faces() == before[0].get_faces())
		layout.road_surface = deck
		points[1].road_surface = wrecked
		var g := _compiled(layout)
		var chunk: Array = g.mesh_chunks()[0]
		check(id + " same fingerprint", g.fingerprint == plain.fingerprint)
		check(id + " two surfaces", chunk[3].size() == 2 and chunk[3].any(func(l): return l[1] == wrecked))
		var whole: int = chunk[0].surface_get_array_index_len(0)
		var parts := 0
		for look in chunk[3]: parts += look[0].surface_get_array_index_len(0)
		check(id + " surfaces cover the road once", parts == whole, "%d of %d" % [parts, whole])
		var a: Array = chunk[3][0][0].surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var half: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		var worst := 0.0
		for i in v.size() - 1:
			if absf(half[i].x - half[i + 1].x) < 0.001 and is_equal_approx(uv[i].y, uv[i + 1].y):
				worst = maxf(worst, absf(v[i].distance_to(v[i + 1]) - absf(uv[i].x - uv[i + 1].x)))
		check(id + " a metre across is a metre", worst < 0.02, "worst %.4f m" % worst)
		var edge := g.sample_at_point(1)
		check(id + " a cross-section where the surface changes", TrackRoadMesh.ring_runs(g).any(func(r: PackedInt32Array): return edge in r))
		# A color splits a stretch off, and still changes nothing physical.
		points[1].road_surface = null
		points[1].road_color = Color.RED
		layout.road_thickness = 2.0
		g = _compiled(layout)
		chunk = g.mesh_chunks()[0]
		check(id + " a color is its own stretch", chunk[3].size() == 2 and chunk[3].any(func(l): return l[2] == Color.RED))
		check(id + " color and slab keep the fingerprint", g.fingerprint == plain.fingerprint)
		check(id + " slab is in the stretch", chunk[3].all(func(l): return l[0].get_surface_count() == 2))
		var inward := 0
		for look in chunk[3]:
			var slab: Array = look[0].surface_get_arrays(1)
			var sv: PackedVector3Array = slab[Mesh.ARRAY_VERTEX]
			var sn: PackedVector3Array = slab[Mesh.ARRAY_NORMAL]
			var si: PackedInt32Array = slab[Mesh.ARRAY_INDEX]
			for k in range(0, si.size(), 3):
				var face := (sv[si[k + 2]] - sv[si[k]]).cross(sv[si[k + 1]] - sv[si[k]])
				if face.dot(sn[si[k]]) < -0.001: inward += 1
		check(id + " slab faces outward", inward == 0, "%d inward" % inward)
		layout.free()
	print("ROAD SURFACES: ", fails, " failures")
	get_tree().quit(int(fails != 0))
