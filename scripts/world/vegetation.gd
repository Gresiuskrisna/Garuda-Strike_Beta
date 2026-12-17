extends Node3D
## Procedural vegetation: card-based pine and broadleaf trees, burnt trees,
## bushes, rocks and geometric grass, all drawn through chunked MultiMeshes.

const Mats = preload("res://scripts/gen/mats.gd")
const MeshKit = preload("res://scripts/gen/meshkit.gd")
const TerrainScript = preload("res://scripts/world/terrain.gd")

var terrain: Node3D
var world: Node3D
var rng := RandomNumberGenerator.new()
var forest_noise := FastNoiseLite.new()
var trunk_shape := CylinderShape3D.new()
var meshes: Dictionary = {}
var rock_shapes: Array = []
var block := PackedByteArray()  # 0.5 m occupancy grid from the structures


func setup(t: Node3D, w: Node3D) -> void:
	terrain = t
	world = w
	rng.seed = 4242
	forest_noise.seed = 99
	forest_noise.frequency = 0.011
	forest_noise.fractal_octaves = 3
	trunk_shape.radius = 0.32
	trunk_shape.height = 5.0


## Distance (m) where valley trees switch to their light meshes.
const TREE_LOD_DIST := 150.0
const TREE_LOD_DIST_LITE := 70.0


func _with_rng(seed_value: int, f: Callable) -> Variant:
	## Build something with its own random stream, so the placement of every
	## tree, bush and rock stays exactly as before.
	var keep := rng
	rng = RandomNumberGenerator.new()
	rng.seed = seed_value
	var r: Variant = f.call()
	rng = keep
	return r


# ================================================================== mesh generation
class CardBuilder:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()

	func card(base: Vector3, tip: Vector3, side: Vector3, center: Vector3, ao_base: float, ao_tip: float, flutter: float) -> void:
		var hw := side * 0.5
		var p0 := base - hw
		var p1 := base + hw
		var p2 := tip + hw
		var p3 := tip - hw
		var b := v.size()
		v.append_array(PackedVector3Array([p0, p1, p2, p3]))
		for p in [p0, p1, p2, p3]:
			var sn := ((p as Vector3) - center).normalized()
			n.append((sn + Vector3.UP * 0.35).normalized())
		uv.append_array(PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]))
		c.append_array(PackedColorArray([Color(ao_base, flutter * 0.3, 0, 1), Color(ao_base, flutter * 0.3, 0, 1),
			Color(ao_tip, flutter, 0, 1), Color(ao_tip, flutter, 0, 1)]))
		i.append_array(PackedInt32Array([b, b + 1, b + 2, b, b + 2, b + 3]))

	func commit(mesh: ArrayMesh, mat: Material) -> void:
		if v.is_empty():
			return
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_INDEX] = i
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)


func _trunk(kit: MeshKit, base: Vector3, top: Vector3, r0: float, r1: float, segs: int) -> void:
	var d := top - base
	var L := d.length()
	var up := d / L
	var x := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(up).normalized()
	var xf := Transform3D(Basis(x, up, z), base + d * 0.5)
	kit.cylinder(r0, r1, L, xf, Color.WHITE, segs, false)


func make_pine(height: float, detail: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var kit := MeshKit.new()
	_trunk(kit, Vector3(0, -0.4, 0), Vector3(0, height, 0), 0.3, 0.04, 8 if detail > 0.5 else 5)
	kit.commit(mesh, Mats.get_mat("bark"))
	var cb := CardBuilder.new()
	var y0 := height * 0.22
	var center := Vector3(0, height * 0.55, 0)
	var y := y0
	var layer := 0
	var step := 0.55 / detail
	while y < height - 0.3:
		var t := (y - y0) / (height - y0)
		var radius := lerpf(height * 0.3, 0.5, pow(t, 0.85))
		var count := int(lerpf(7.0, 3.0, t) * clampf(detail, 0.45, 1.0)) + 1
		var rot := rng.randf() * TAU
		for k in count:
			var a := rot + TAU * float(k) / float(count) + rng.randf_range(-0.25, 0.25)
			var dir := Vector3(cos(a), 0, sin(a))
			var droop := lerpf(-0.45, -0.15, t) + rng.randf_range(-0.1, 0.1)
			var L := radius * rng.randf_range(0.85, 1.15)
			var base := Vector3(0, y, 0) + dir * 0.05
			var tip := base + (dir + Vector3(0, droop, 0)).normalized() * L
			var side := dir.cross(Vector3.UP).normalized() * L * 0.75
			side = side.rotated(dir, rng.randf_range(-0.5, 0.5))
			var ao := lerpf(0.45, 0.95, t)
			cb.card(base, tip, side, center, ao * 0.7, ao, 0.6)
		y += step * rng.randf_range(0.8, 1.2)
		layer += 1
	# crown tip
	for k in 3:
		var a := float(k) / 3.0 * PI
		var side := Vector3(cos(a), 0, sin(a)) * 0.9
		cb.card(Vector3(0, height - 1.4, 0), Vector3(0, height + 0.4, 0), side, center, 0.9, 1.0, 0.4)
	cb.commit(mesh, Mats.foliage("pine"))
	return mesh


func make_broadleaf(height: float, detail: float, dry: bool = false) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var kit := MeshKit.new()
	var trunk_h := height * 0.45
	_trunk(kit, Vector3(0, -0.4, 0), Vector3(0, trunk_h, 0), 0.32, 0.2, 8 if detail > 0.5 else 5)
	var crown := Vector3(0, height * 0.66, 0)
	var tips: Array = []
	var nb := 4 + int(rng.randf() * 2.0)
	for b in nb:
		var a := TAU * float(b) / float(nb) + rng.randf_range(-0.4, 0.4)
		var dir := Vector3(cos(a) * 0.75, 1.0, sin(a) * 0.75).normalized()
		var start := Vector3(0, trunk_h * rng.randf_range(0.8, 1.0), 0)
		var end := start + dir * height * rng.randf_range(0.3, 0.42)
		_trunk(kit, start, end, 0.16, 0.06, 6 if detail > 0.5 else 4)
		tips.append(end)
	kit.commit(mesh, Mats.get_mat("bark"))
	var cb := CardBuilder.new()
	var rad := Vector3(height * 0.3, height * 0.24, height * 0.3)
	var clusters := int(10 * detail) + 3
	for k in clusters:
		var cpos: Vector3
		if k < tips.size():
			cpos = tips[k]
		else:
			var dirc := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 1), rng.randf_range(-1, 1)).normalized()
			cpos = crown + dirc * rad * rng.randf_range(0.4, 0.85)
		var cards := int(9 * detail) + 3
		for j in cards:
			var nrm := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 1.0), rng.randf_range(-1, 1)).normalized()
			var size := rng.randf_range(1.5, 2.3) * (height / 9.0)
			var tang := nrm.cross(Vector3.UP if absf(nrm.y) < 0.9 else Vector3.RIGHT).normalized()
			var bit := nrm.cross(tang).normalized()
			var base := cpos - bit * size * 0.5 + nrm * 0.1
			var tip := cpos + bit * size * 0.5 + nrm * 0.1
			var depth := (cpos - crown).length() / rad.x
			var ao := clampf(0.45 + depth * 0.5, 0.4, 1.0)
			cb.card(base, tip, tang * size, crown, ao * 0.85, ao, 1.0)
	cb.commit(mesh, Mats.foliage("dry" if dry else "leaf"))
	return mesh


func make_dead_tree(height: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var kit := MeshKit.new()
	_trunk(kit, Vector3(0, -0.4, 0), Vector3(0.2, height, 0.1), 0.3, 0.06, 7)
	for b in 5:
		var y := height * rng.randf_range(0.35, 0.85)
		var a := rng.randf() * TAU
		var dir := Vector3(cos(a), rng.randf_range(0.3, 0.9), sin(a)).normalized()
		var start := Vector3(0.2 * y / height, y, 0.1 * y / height)
		_trunk(kit, start, start + dir * rng.randf_range(1.2, 2.6), 0.09, 0.02, 5)
	kit.commit(mesh, Mats.get_mat("metal_burnt"))
	return mesh


func make_bush(size: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var cb := CardBuilder.new()
	var center := Vector3(0, size * 0.45, 0)
	for j in 16:
		var nrm := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.0, 1.0), rng.randf_range(-1, 1)).normalized()
		var s := size * rng.randf_range(0.7, 1.0)
		var tang := nrm.cross(Vector3.UP if absf(nrm.y) < 0.9 else Vector3.RIGHT).normalized()
		var bit := nrm.cross(tang).normalized()
		var cp := center + nrm * size * 0.3
		cb.card(cp - bit * s * 0.5 - Vector3(0, s * 0.2, 0), cp + bit * s * 0.5, tang * s, center, 0.55, 1.0, 0.8)
	cb.commit(mesh, Mats.foliage("bush"))
	return mesh


func make_rock(seed_value: int, size: Vector3, radial: int = 16, rings: int = 9) -> ArrayMesh:
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = radial
	sm.rings = rings
	var arr := sm.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ind: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var nz := FastNoiseLite.new()
	nz.seed = seed_value
	nz.frequency = 1.6
	nz.fractal_octaves = 3
	for k in v.size():
		var p := v[k]
		var d := p.normalized()
		var disp := 1.0 + nz.get_noise_3dv(d * 1.3) * 0.45
		# a few flat facets for a chiselled look
		disp = minf(disp, 1.05 - absf(nz.get_noise_3dv(d * 0.5 + Vector3(9, 9, 9))) * 0.2)
		p = d * 0.5 * disp
		if p.y < -0.12:
			p.y = -0.12 + (p.y + 0.12) * 0.3
		v[k] = p * size
	# weld seam vertices so the smooth normals have no cracks
	var weld: Dictionary = {}
	for k in v.size():
		var key := Vector3i(roundi(v[k].x * 1000.0), roundi(v[k].y * 1000.0), roundi(v[k].z * 1000.0))
		if not weld.has(key):
			weld[key] = k
	var remap := PackedInt32Array()
	remap.resize(v.size())
	for k in v.size():
		var key2 := Vector3i(roundi(v[k].x * 1000.0), roundi(v[k].y * 1000.0), roundi(v[k].z * 1000.0))
		remap[k] = weld[key2]
	var acc := PackedVector3Array()
	acc.resize(v.size())
	for t in range(0, ind.size(), 3):
		var a := remap[ind[t]]
		var b := remap[ind[t + 1]]
		var c := remap[ind[t + 2]]
		var fn := (v[c] - v[a]).cross(v[b] - v[a])
		acc[a] += fn
		acc[b] += fn
		acc[c] += fn
	var nrm := PackedVector3Array()
	nrm.resize(v.size())
	for k in v.size():
		nrm[k] = acc[remap[k]].normalized()
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = v
	out[Mesh.ARRAY_NORMAL] = nrm
	out[Mesh.ARRAY_INDEX] = ind
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	mesh.surface_set_material(0, Mats.get_mat("rock"))
	return mesh


func make_grass_clump() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ind := PackedInt32Array()
	var lite: bool = GS.lite_gfx
	var blades := 7 if lite else 11
	for b in blades:
		var a := rng.randf() * TAU
		var off := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.0, 0.28)
		var facing := rng.randf() * TAU
		var side := Vector3(cos(facing), 0, sin(facing))
		var fwd := Vector3(-side.z, 0, side.x)
		var h := rng.randf_range(0.35, 0.75)
		var w := rng.randf_range(0.035, 0.06) * (1.3 if lite else 1.0)
		var bend := rng.randf_range(0.1, 0.3)
		var segs := 2 if lite else 3
		var base_i := v.size()
		for s in segs + 1:
			var t := float(s) / float(segs)
			var p := off + Vector3(0, h * t, 0) + fwd * bend * t * t
			var ww := w * (1.0 - t * 0.92)
			v.append(p - side * ww)
			v.append(p + side * ww)
			var nn := (fwd * -1.0 + Vector3.UP * 0.4).normalized()
			n.append(nn)
			n.append(nn)
			c.append(Color(t, 0, 0, 1))
			c.append(Color(t, 0, 0, 1))
		for s in segs:
			var i0 := base_i + s * 2
			ind.append_array(PackedInt32Array([i0, i0 + 1, i0 + 3, i0, i0 + 3, i0 + 2]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = ind
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, Mats.grass())
	return mesh


# ================================================================== placement
func _blocked(x: float, z: float) -> bool:
	if block.is_empty():
		return false
	var ix := int((x + 200.0) / 0.5)
	var iz := int((z + 200.0) / 0.5)
	if ix < 0 or iz < 0 or ix >= 800 or iz >= 800:
		return false
	return block[iz * 800 + ix] != 0


func _clear_for_tree(x: float, z: float, margin: float) -> bool:
	if terrain.is_water(x, z):
		return false
	if absf(x - terrain.river_x(z)) < TerrainScript.RIVER_W + TerrainScript.RIVER_BANK + 2.0:
		return false
	for o in [Vector2.ZERO, Vector2(margin, 0), Vector2(-margin, 0), Vector2(0, margin), Vector2(0, -margin)]:
		if terrain.road_at(x + o.x, z + o.y) > 0.02:
			return false
		if _blocked(x + o.x * 0.5, z + o.y * 0.5):
			return false
	for zn in world.zones:
		var zd: Dictionary = world.zones[zn]
		var c: Vector2 = zd["pos"]
		if Vector2(x, z).distance_to(c) < float(zd["r"]) + margin + 4.0:
			return false
	var nrm: Vector3 = terrain.normal_at(x, z)
	if nrm.y < 0.72:
		return false
	return true


func _mm_node(mesh: Mesh, xforms: Array, shadows: bool, vis_end: float = 0.0, vis_margin: float = 0.0) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for k in xforms.size():
		mm.set_instance_transform(k, xforms[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if vis_end > 0.0:
		mmi.visibility_range_end = vis_end
		mmi.visibility_range_end_margin = vis_margin
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return mmi


func build_trees(static_parent: Node3D) -> void:
	var kinds := {
		"pine_a": make_pine(13.0, 1.0), "pine_b": make_pine(10.0, 1.0),
		"leaf_a": make_broadleaf(10.0, 1.0), "leaf_b": make_broadleaf(8.0, 1.0, true),
		"dead": make_dead_tree(7.0),
		"pine_lo": make_pine(13.0, 0.45), "leaf_lo": make_broadleaf(10.0, 0.4),
	}
	meshes = kinds
	var chunks: Dictionary = {}
	var cols: Dictionary = {}
	var placed := 0
	var attempts := 0
	while placed < 1150 and attempts < 30000:
		attempts += 1
		var x := rng.randf_range(-185.0, 185.0)
		var z := rng.randf_range(-185.0, 185.0)
		var f := forest_noise.get_noise_2d(x, z)
		var dens := smoothstep(0.02, 0.3, f)
		if rng.randf() > dens * 0.95 + 0.03:
			continue
		if not _clear_for_tree(x, z, 5.0):
			continue
		var y: float = terrain.height_at(x, z)
		var kind := "pine_a" if rng.randf() < 0.45 else ("pine_b" if rng.randf() < 0.35 else ("leaf_a" if rng.randf() < 0.75 else "leaf_b"))
		if f < 0.1 and _near_crater(x, z) and rng.randf() < 0.7:
			kind = "dead"
		var s := rng.randf_range(0.8, 1.25)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.15), s)), Vector3(x, y, z))
		var key := "%s|%d_%d" % [kind, int(floor((x + 200.0) / 50.0)), int(floor((z + 200.0) / 50.0))]
		if not chunks.has(key):
			chunks[key] = []
		(chunks[key] as Array).append(xf)
		var ckey := "%d_%d" % [int(floor((x + 200.0) / 50.0)), int(floor((z + 200.0) / 50.0))]
		if not cols.has(ckey):
			cols[ckey] = []
		(cols[ckey] as Array).append(Vector3(x, y, z))
		placed += 1
	# light stand-ins for the distance (own random stream: placement unchanged)
	var far_kinds := {
		"pine_a": _with_rng(7105, func() -> ArrayMesh: return make_pine(13.0, 0.6)),
		"pine_b": _with_rng(7101, func() -> ArrayMesh: return make_pine(10.0, 0.6)),
		"leaf_a": kinds["leaf_lo"],
		"leaf_b": _with_rng(7102, func() -> ArrayMesh: return make_broadleaf(8.0, 0.4, true)),
	}
	var lod_dist := TREE_LOD_DIST_LITE if GS.lite_gfx else TREE_LOD_DIST
	for key in chunks:
		var kind: String = (key as String).split("|")[0]
		var mmi := _mm_node(kinds[kind], chunks[key], true)
		mmi.name = "Trees_" + (key as String).replace("|", "_")
		if not far_kinds.has(kind):
			add_child(mmi)
			continue
		# HLOD: the detailed batch shows exactly while the light one is too close
		var far_mmi := _mm_node(far_kinds[kind], chunks[key], not GS.lite_gfx)
		far_mmi.name = "TreesFar_" + (key as String).replace("|", "_")
		far_mmi.visibility_range_begin = lod_dist
		far_mmi.visibility_range_begin_margin = 6.0
		add_child(far_mmi)
		add_child(mmi)
		mmi.visibility_parent = mmi.get_path_to(far_mmi)
	# trunk collision, one static body per chunk
	for ckey in cols:
		var sb := StaticBody3D.new()
		sb.name = "TreeCol_" + ckey
		sb.collision_layer = 1
		sb.collision_mask = 0
		sb.set_meta("surface", "wood")
		for p in cols[ckey]:
			var cs := CollisionShape3D.new()
			cs.shape = trunk_shape
			cs.position = (p as Vector3) + Vector3.UP * 2.0
			sb.add_child(cs)
		static_parent.add_child(sb)
	# distant forests on the mountains (no collision, low detail)
	var far: Dictionary = {}
	var fplaced := 0
	attempts = 0
	while fplaced < 2200 and attempts < 40000:
		attempts += 1
		var x := rng.randf_range(-520.0, 520.0)
		var z := rng.randf_range(-520.0, 520.0)
		if maxf(absf(x), absf(z)) < 195.0:
			continue
		if forest_noise.get_noise_2d(x * 0.7, z * 0.7) < -0.05:
			continue
		var y: float = terrain.height_at(x, z)
		if y < 2.0 or absf(x - terrain.river_x(z)) < 20.0:
			continue
		var kind := "pine_lo" if rng.randf() < 0.7 else "leaf_lo"
		var s := rng.randf_range(1.0, 1.6)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, y - 0.5, z))
		var key := "%s|%d_%d" % [kind, int(floor(x / 240.0)), int(floor(z / 240.0))]
		if not far.has(key):
			far[key] = []
		(far[key] as Array).append(xf)
		fplaced += 1
	for key in far:
		var kind: String = (key as String).split("|")[0]
		var mmi := _mm_node(kinds[kind], far[key], false)
		mmi.name = "FarTrees_" + (key as String).replace("|", "_")
		add_child(mmi)


func _near_crater(x: float, z: float) -> bool:
	for c in terrain.craters:
		var p: Vector2 = c["pos"]
		if p.distance_to(Vector2(x, z)) < 30.0:
			return true
	return false


func build_bushes_and_rocks(static_parent: Node3D) -> void:
	var bush_meshes := [make_bush(1.2), make_bush(1.7)]
	var bush_chunks: Dictionary = {}
	for k in 900:
		var x := rng.randf_range(-185.0, 185.0)
		var z := rng.randf_range(-185.0, 185.0)
		var f := forest_noise.get_noise_2d(x, z)
		if rng.randf() > smoothstep(-0.15, 0.25, f) + 0.15:
			continue
		if not _clear_for_tree(x, z, 2.0):
			continue
		var y: float = terrain.height_at(x, z)
		var s := rng.randf_range(0.7, 1.3)
		var vi := rng.randi() % 2
		var key := "%d_%d_%d" % [vi, int(floor((x + 200.0) / 50.0)), int(floor((z + 200.0) / 50.0))]
		if not bush_chunks.has(key):
			bush_chunks[key] = []
		(bush_chunks[key] as Array).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, y - 0.1, z)))
	for key in bush_chunks:
		var vi := int((key as String).split("_")[0])
		var mmi := _mm_node(bush_meshes[vi], bush_chunks[key], not GS.lite_gfx,
				100.0 if GS.lite_gfx else 160.0, 20.0)
		mmi.name = "Bushes_" + key
		add_child(mmi)
	# rocks
	var rock_meshes: Array = []
	for k in 4:
		var rsize := Vector3(1.0, rng.randf_range(0.55, 0.8), rng.randf_range(0.8, 1.1))
		var rm := make_rock(100 + k, rsize)
		rock_shapes.append(rm.create_convex_shape(true, true))
		if GS.lite_gfx:
			rm = make_rock(100 + k, rsize, 10, 6)   # same shape, a third of the triangles
		rock_meshes.append(rm)
	var rock_body := StaticBody3D.new()
	rock_body.name = "Rocks"
	rock_body.collision_layer = 1
	rock_body.collision_mask = 0
	rock_body.set_meta("surface", "hard")
	static_parent.add_child(rock_body)
	var rock_x: Dictionary = {}
	var count := 0
	var tries := 0
	while count < 260 and tries < 6000:
		tries += 1
		var x := rng.randf_range(-190.0, 190.0)
		var z := rng.randf_range(-190.0, 190.0)
		var nrm: Vector3 = terrain.normal_at(x, z)
		var steep := 1.0 - nrm.y
		if rng.randf() > 0.12 + steep * 2.5:
			continue
		if terrain.is_water(x, z) or terrain.road_at(x, z) > 0.02:
			continue
		var in_zone := false
		for zn in world.zones:
			var zd: Dictionary = world.zones[zn]
			if Vector2(x, z).distance_to(zd["pos"]) < float(zd["r"]) + 3.0:
				in_zone = true
				break
		if in_zone:
			continue
		var s := rng.randf_range(0.6, 2.6) if rng.randf() < 0.85 else rng.randf_range(3.0, 5.5)
		var hit := false
		for o in [Vector2.ZERO, Vector2(s, 0), Vector2(-s, 0), Vector2(0, s), Vector2(0, -s)]:
			if _blocked(x + o.x * 0.6, z + o.y * 0.6):
				hit = true
		if hit:
			continue
		var vi := rng.randi() % 4
		var basis := Basis(Vector3.UP, rng.randf() * TAU).rotated(Vector3.RIGHT, rng.randf_range(-0.2, 0.2))
		var pos := Vector3(x, terrain.height_at(x, z) - s * 0.12, z)
		var xf := Transform3D(basis.scaled(Vector3(s, s, s)), pos)
		# one batch per rock shape and 100 m cell, so rocks out of view are culled
		# (smaller cells would cost more draw calls than they save)
		var rkey := "%d_%d_%d" % [vi, int(floor((x + 200.0) / 100.0)), int(floor((z + 200.0) / 100.0))]
		if not rock_x.has(rkey):
			rock_x[rkey] = []
		(rock_x[rkey] as Array).append(xf)
		if s > 0.9:
			var cs := CollisionShape3D.new()
			cs.shape = rock_shapes[vi]
			cs.transform = xf
			rock_body.add_child(cs)
		count += 1
	for rkey in rock_x:
		var vi := int((rkey as String).split("_")[0])
		var mmi := _mm_node(rock_meshes[vi], rock_x[rkey], true)
		mmi.name = "Rocks_" + rkey
		add_child(mmi)


func build_grass(density: float) -> void:
	if density <= 0.0:
		return
	var clumps := [make_grass_clump(), make_grass_clump()]
	var size := 25
	var per_chunk := int(size * size * 0.62 * density)
	var cn := 400 / size
	for cz in cn:
		for cx in cn:
			var xa: Array = []
			var xb: Array = []
			for k in per_chunk:
				var x := -200.0 + cx * size + rng.randf() * size
				var z := -200.0 + cz * size + rng.randf() * size
				if absf(x) > 196.0 or absf(z) > 196.0:
					continue
				if terrain.road_at(x, z) > 0.25 or _blocked(x, z):
					continue
				if terrain.trample_at(x, z) > 0.35 + rng.randf() * 0.4:
					continue
				var y: float = terrain.height_at(x, z)
				if y < TerrainScript.WATER_Y + 0.25:
					continue
				var nrm: Vector3 = terrain.normal_at(x, z)
				if nrm.y < 0.8:
					continue
				var s := rng.randf_range(0.75, 1.3)
				var basis := Basis(Vector3.UP, rng.randf() * TAU)
				var tilt := Vector3.UP.cross(nrm)
				if tilt.length() > 0.01:
					basis = Basis(tilt.normalized(), Vector3.UP.angle_to(nrm) * 0.6) * basis
				var xf := Transform3D(basis.scaled(Vector3(s, s * rng.randf_range(0.8, 1.2), s)), Vector3(x, y - 0.03, z))
				if k % 2 == 0:
					xa.append(xf)
				else:
					xb.append(xf)
			for pair in [[clumps[0], xa], [clumps[1], xb]]:
				if (pair[1] as Array).is_empty():
					continue
				var mmi := _mm_node(pair[0], pair[1], false, 50.0 if GS.lite_gfx else 62.0, 10.0)
				mmi.name = "Grass_%d_%d" % [cx, cz]
				add_child(mmi)
		await get_tree().process_frame
