extends Node3D
## Procedural terrain: height field (hills, river valley, roads, craters,
## flattened bases), chunked render mesh, far mountain ring, collision and a
## shaded minimap image.

const Mats = preload("res://scripts/gen/mats.gd")

const RES := 400
const HALF := 200.0
const CHUNK := 50
const WATER_Y := 1.0
const RIVER_W := 6.5
const RIVER_BANK := 8.0

var heights := PackedFloat32Array()
var road_mask := PackedFloat32Array()
var scorch_mask := PackedFloat32Array()
var trample_mask := PackedFloat32Array()
var noise_a := FastNoiseLite.new()
var noise_b := FastNoiseLite.new()
var noise_c := FastNoiseLite.new()
var noise_d := FastNoiseLite.new()
var zones: Dictionary = {}
var roads: Array = []
var bridges: Array = []
var craters: Array = []
var minimap: Image
var minimap_tex: ImageTexture
var body: StaticBody3D


func setup(seed_value: int, zone_defs: Dictionary, road_defs: Array) -> void:
	zones = zone_defs
	roads = road_defs
	noise_a.seed = seed_value
	noise_a.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise_a.frequency = 0.0055
	noise_a.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise_a.fractal_octaves = 5
	noise_b.seed = seed_value + 11
	noise_b.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise_b.frequency = 0.013
	noise_b.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	noise_b.fractal_octaves = 3
	noise_c.seed = seed_value + 23
	noise_c.frequency = 0.004
	noise_c.fractal_octaves = 3
	noise_d.seed = seed_value + 37
	noise_d.frequency = 0.08
	noise_d.fractal_octaves = 2


# ------------------------------------------------------------------ height functions
static func river_x(z: float) -> float:
	return 62.0 + 14.0 * sin(z * 0.018) + 6.0 * sin(z * 0.05 + 1.0)


func raw_height(x: float, z: float) -> float:
	var h := 7.0 + noise_a.get_noise_2d(x, z) * 11.0
	h += maxf(noise_b.get_noise_2d(x, z), 0.0) * 3.5
	# soft floor keeps the land above the river level
	if h < 2.2:
		h = 2.2 + (h - 2.2) * 0.25
	# broad river valley
	var dr := absf(x - river_x(z))
	var v := 1.0 - smoothstep(12.0, 55.0, dr)
	h = lerpf(h, minf(h, 3.4 + dr * 0.06), v * 0.85)
	# ring of mountains enclosing the valley
	var e := maxf(absf(x), absf(z))
	var m := smoothstep(125.0, 300.0, e)
	var mn := noise_c.get_noise_2d(x, z) * 0.5 + 0.5
	var mn2 := noise_a.get_noise_2d(x * 0.45 + 500.0, z * 0.45) * 0.5 + 0.5
	h += m * (45.0 + 75.0 * mn) * (0.7 + 0.6 * mn2)
	return h


func river_carve(x: float, z: float, h: float) -> float:
	var d := absf(x - river_x(z))
	if d >= RIVER_W + RIVER_BANK:
		return h
	if d < RIVER_W:
		var k := d / RIVER_W
		return minf(h, WATER_Y - 1.25 + k * k * 1.0)
	var t := smoothstep(RIVER_W, RIVER_W + RIVER_BANK, d)
	return lerpf(minf(h, WATER_Y - 0.25), h, t)


func idx(ix: int, iz: int) -> int:
	return iz * (RES + 1) + ix


# ------------------------------------------------------------------ generation
func generate() -> void:
	var n := RES + 1
	heights.resize(n * n)
	road_mask.resize(n * n)
	scorch_mask.resize(n * n)
	trample_mask.resize(n * n)
	road_mask.fill(0.0)
	scorch_mask.fill(0.0)
	trample_mask.fill(0.0)
	for iz in n:
		var z := float(iz) - HALF
		for ix in n:
			var x := float(ix) - HALF
			heights[iz * n + ix] = raw_height(x, z)
	_apply_zones()
	_apply_roads()
	_apply_river()
	_apply_craters()


func _apply_zones() -> void:
	var n := RES + 1
	for zname in zones:
		var zd: Dictionary = zones[zname]
		var c: Vector2 = zd["pos"]
		var r: float = zd["r"]
		var bump: float = zd.get("bump", 0.0)
		if bump > 0.0:
			var br := r * 2.6
			_for_cells(c, br, func(i: int, d: float) -> void:
				heights[i] += bump * exp(-pow(d / (br * 0.55), 2.0)))
		# flatten to the mean height of the zone
		var acc := 0.0
		var cnt := 0
		for k in 13:
			var a := float(k) / 13.0 * TAU
			var rr := r * 0.6 * (0.0 if k == 0 else 1.0)
			acc += height_at(c.x + cos(a) * rr, c.y + sin(a) * rr)
			cnt += 1
		var target := acc / cnt + float(zd.get("raise", 0.0))
		zd["height"] = target
		var blend := maxf(16.0, r * 0.8)
		_for_cells(c, r + blend, func(i: int, d: float) -> void:
			var t := 1.0 - smoothstep(r * 0.85, r + blend, d)
			heights[i] = lerpf(heights[i], target, t)
			if zd.get("trample", true):
				var nz := noise_d.get_noise_2d(float(i % n), float(i / n)) * 0.5 + 0.5
				var tr := (1.0 - smoothstep(r * 0.45, r * 0.95, d)) * (0.55 + 0.45 * nz)
				trample_mask[i] = maxf(trample_mask[i], tr))


func _for_cells(c: Vector2, radius: float, fn: Callable) -> void:
	var n := RES + 1
	var x0 := clampi(int(floor(c.x - radius + HALF)), 0, RES)
	var x1 := clampi(int(ceil(c.x + radius + HALF)), 0, RES)
	var z0 := clampi(int(floor(c.y - radius + HALF)), 0, RES)
	var z1 := clampi(int(ceil(c.y + radius + HALF)), 0, RES)
	for iz in range(z0, z1 + 1):
		var z := float(iz) - HALF
		for ix in range(x0, x1 + 1):
			var x := float(ix) - HALF
			var d := Vector2(x, z).distance_to(c)
			if d <= radius:
				fn.call(iz * n + ix, d)


func road_samples(poly: Array, step: float = 2.0) -> Array:
	var out: Array = []
	for i in poly.size() - 1:
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[i + 1]
		var L := a.distance_to(b)
		var cnt := maxi(1, int(L / step))
		for k in cnt:
			out.append(a.lerp(b, float(k) / float(cnt)))
	out.append(poly[poly.size() - 1])
	return out


func _apply_roads() -> void:
	var n := RES + 1
	var best_d := PackedFloat32Array()
	best_d.resize(n * n)
	best_d.fill(1e9)
	var best_t := PackedFloat32Array()
	best_t.resize(n * n)
	for poly in roads:
		var pts := road_samples(poly)
		var hs := PackedFloat32Array()
		for p in pts:
			var pv: Vector2 = p
			hs.append(height_at(pv.x, pv.y))
		# smooth the road profile
		var sm := PackedFloat32Array()
		sm.resize(hs.size())
		for i in hs.size():
			var acc := 0.0
			var cnt := 0
			for k in range(-6, 7):
				var j := clampi(i + k, 0, hs.size() - 1)
				acc += hs[j]
				cnt += 1
			sm[i] = acc / cnt
		for i in pts.size():
			var c: Vector2 = pts[i]
			var target := sm[i]
			var rad := 8.0
			var x0 := clampi(int(floor(c.x - rad + HALF)), 0, RES)
			var x1 := clampi(int(ceil(c.x + rad + HALF)), 0, RES)
			var z0 := clampi(int(floor(c.y - rad + HALF)), 0, RES)
			var z1 := clampi(int(ceil(c.y + rad + HALF)), 0, RES)
			for iz in range(z0, z1 + 1):
				for ix in range(x0, x1 + 1):
					var d := Vector2(float(ix) - HALF, float(iz) - HALF).distance_to(c)
					var ci := iz * n + ix
					if d < rad and d < best_d[ci]:
						best_d[ci] = d
						best_t[ci] = target
	for i in n * n:
		var d := best_d[i]
		if d < 8.0:
			var w := 1.0 - smoothstep(3.2, 8.0, d)
			heights[i] = lerpf(heights[i], best_t[i] - 0.05, w * 0.9)
			var nz := noise_d.get_noise_2d(float(i % n) * 2.0, float(i / n) * 2.0) * 0.6
			road_mask[i] = maxf(road_mask[i], 1.0 - smoothstep(2.0 + nz, 4.4 + nz, d))


func _apply_river() -> void:
	var n := RES + 1
	for iz in n:
		var z := float(iz) - HALF
		var rx := river_x(z)
		var x0 := clampi(int(floor(rx - RIVER_W - RIVER_BANK + HALF)), 0, RES)
		var x1 := clampi(int(ceil(rx + RIVER_W + RIVER_BANK + HALF)), 0, RES)
		for ix in range(x0, x1 + 1):
			var i := iz * n + ix
			heights[i] = river_carve(float(ix) - HALF, z, heights[i])
			if absf(float(ix) - HALF - rx) < RIVER_W + 2.0:
				road_mask[i] *= 0.2
	# bridges where roads cross the river
	bridges.clear()
	for poly in roads:
		var pts := road_samples(poly, 1.0)
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var sa := a.x - river_x(a.y)
			var sb := b.x - river_x(b.y)
			if sa * sb <= 0.0 and sa != sb:
				var t := sa / (sa - sb)
				var p := a.lerp(b, t)
				var dir := (b - a).normalized()
				# deck height: average of the banks either side
				var off := dir * (RIVER_W + RIVER_BANK + 1.0)
				var hb := (raw_bank_height(p - off) + raw_bank_height(p + off)) * 0.5
				bridges.append({"pos": Vector3(p.x, hb, p.y), "dir": dir, "length": (RIVER_W + RIVER_BANK) * 2.0 + 6.0})


func raw_bank_height(p: Vector2) -> float:
	return height_at(p.x, p.y)


func _apply_craters() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	craters.clear()
	var tries := 0
	while craters.size() < 34 and tries < 600:
		tries += 1
		var p := Vector2(rng.randf_range(-150, 150), rng.randf_range(-150, 150))
		if not _is_battlefield(p):
			continue
		var r := rng.randf_range(2.2, 4.5)
		craters.append({"pos": p, "r": r})
		var depth := r * 0.32
		_for_cells(p, r * 1.6, func(i: int, d: float) -> void:
			var k := d / r
			if k < 1.0:
				heights[i] -= depth * (1.0 - k * k)
			else:
				heights[i] += depth * 0.35 * (1.0 - smoothstep(1.0, 1.6, k))
			scorch_mask[i] = maxf(scorch_mask[i], (1.0 - smoothstep(0.3, 1.5, k)) * 0.85))


func _is_battlefield(p: Vector2) -> bool:
	if absf(p.x - river_x(p.y)) < RIVER_W + RIVER_BANK + 4.0:
		return false
	for zname in zones:
		var zd: Dictionary = zones[zname]
		var c: Vector2 = zd["pos"]
		if p.distance_to(c) < float(zd["r"]) + 10.0:
			return false
	if road_at(p.x, p.y) > 0.05:
		return false
	return true


# ------------------------------------------------------------------ queries
func height_at(x: float, z: float) -> float:
	var fx := x + HALF
	var fz := z + HALF
	if fx < 0.0 or fz < 0.0 or fx >= RES or fz >= RES or heights.is_empty():
		return river_carve(x, z, raw_height(x, z))
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var n := RES + 1
	var h00 := heights[iz * n + ix]
	var h10 := heights[iz * n + ix + 1]
	var h01 := heights[(iz + 1) * n + ix]
	var h11 := heights[(iz + 1) * n + ix + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func normal_at(x: float, z: float) -> Vector3:
	var e := 1.0
	var hl := height_at(x - e, z)
	var hr := height_at(x + e, z)
	var hd := height_at(x, z - e)
	var hu := height_at(x, z + e)
	return Vector3(hl - hr, 2.0 * e, hd - hu).normalized()


func _mask_at(arr: PackedFloat32Array, x: float, z: float) -> float:
	var ix := clampi(int(round(x + HALF)), 0, RES)
	var iz := clampi(int(round(z + HALF)), 0, RES)
	return arr[iz * (RES + 1) + ix]


func road_at(x: float, z: float) -> float:
	return _mask_at(road_mask, x, z)


func trample_at(x: float, z: float) -> float:
	return _mask_at(trample_mask, x, z)


func is_water(x: float, z: float) -> bool:
	return height_at(x, z) < WATER_Y + 0.3


func ground_point(x: float, z: float) -> Vector3:
	return Vector3(x, height_at(x, z), z)


# ------------------------------------------------------------------ meshes
func build_mask_texture() -> ImageTexture:
	## Road / scorch / trample masks as a 1 m texture (R, G, B), so the ground
	## colour stays sharp however coarse the terrain mesh is.
	var n := RES + 1
	var data := PackedByteArray()
	data.resize(n * n * 4)
	var o := 0
	for k in n * n:
		data[o] = int(clampf(road_mask[k], 0.0, 1.0) * 255.0 + 0.5)
		data[o + 1] = int(clampf(scorch_mask[k], 0.0, 1.0) * 255.0 + 0.5)
		data[o + 2] = int(clampf(trample_mask[k], 0.0, 1.0) * 255.0 + 0.5)
		data[o + 3] = 255
		o += 4
	var img := Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, data)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _grid_normal(ix: int, iz: int, s: int) -> Vector3:
	var n := RES + 1
	var hl := heights[iz * n + maxi(ix - s, 0)]
	var hr := heights[iz * n + mini(ix + s, RES)]
	var hd := heights[maxi(iz - s, 0) * n + ix]
	var hu := heights[mini(iz + s, RES) * n + ix]
	return Vector3(hl - hr, 2.0 * s, hd - hu).normalized()


static func _facing(v: PackedVector3Array, a: int, b: int, c: int, out: Vector3) -> PackedInt32Array:
	## Godot draws clockwise faces: order the triangle so its front faces `out`.
	if (v[b] - v[a]).cross(v[c] - v[a]).dot(out) > 0.0:
		return PackedInt32Array([a, c, b])
	return PackedInt32Array([a, b, c])


func build_chunk(cx: int, cz: int, mat: Material, step: int = 1, skirt: float = 0.0) -> MeshInstance3D:
	## One CHUNK x CHUNK metre tile with a vertex every `step` metres (a divisor
	## of CHUNK). `skirt` hangs a strip of that depth from the border, so tiles
	## of different detail never show a crack where they meet.
	var n := RES + 1
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var ind := PackedInt32Array()
	var x0 := cx * CHUNK
	var z0 := cz * CHUNK
	var cells := CHUNK / step
	var w := cells + 1
	for j in w:
		var iz := z0 + j * step
		for i in w:
			var ix := x0 + i * step
			verts.append(Vector3(float(ix) - HALF, heights[iz * n + ix], float(iz) - HALF))
			norms.append(_grid_normal(ix, iz, step))
	for j in cells:
		for i in cells:
			var a := j * w + i
			var b := a + 1
			var c := a + w
			var d := c + 1
			ind.append_array(PackedInt32Array([a, b, d, a, d, c]))
	if skirt > 0.0:
		var borders := [[0, 1, Vector3(0, 0, -1)], [cells * w, 1, Vector3(0, 0, 1)],
				[0, w, Vector3(-1, 0, 0)], [cells, w, Vector3(1, 0, 0)]]
		for bd in borders:
			var first: int = bd[0]
			var stride: int = bd[1]
			var out: Vector3 = bd[2]
			var base := verts.size()
			for k in w:
				var e := first + k * stride
				verts.append(verts[e] - Vector3(0.0, skirt, 0.0))
				norms.append(norms[e])
			for k in cells:
				var e0 := first + k * stride
				var e1 := e0 + stride
				ind.append_array(_facing(verts, e0, e1, base + k + 1, out))
				ind.append_array(_facing(verts, e0, base + k + 1, base + k, out))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = ind
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.name = "Chunk_%d_%d" % [cx, cz]
	return mi


func build_far_ring(mat: Material, step: float = 12.0, tiles: int = 4) -> Node3D:
	## The mountains around the valley, in tiles x tiles pieces so the parts
	## behind the camera are culled instead of the whole ring being drawn.
	var extent := 1104.0
	var cnt := int(extent * 2.0 / step)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var w := cnt + 1
	for j in w:
		var z := -extent + j * step
		for i in w:
			var x := -extent + i * step
			var h := river_carve(x, z, raw_height(x, z))
			var inner := maxf(absf(x), absf(z)) < HALF + 2.0
			if inner:
				h = height_at(x, z) - 1.2
			verts.append(Vector3(x, h, z))
	for j in w:
		for i in w:
			var hl := verts[j * w + maxi(i - 1, 0)].y
			var hr := verts[j * w + mini(i + 1, cnt)].y
			var hd := verts[maxi(j - 1, 0) * w + i].y
			var hu := verts[mini(j + 1, cnt) * w + i].y
			norms.append(Vector3(hl - hr, 2.0 * step, hd - hu).normalized())
	var holder := Node3D.new()
	holder.name = "FarTerrain"
	var per := int(ceil(float(cnt) / float(tiles)))
	for tj in tiles:
		for ti in tiles:
			var i0 := ti * per
			var i1 := mini(cnt, i0 + per)
			var j0 := tj * per
			var j1 := mini(cnt, j0 + per)
			if i0 >= i1 or j0 >= j1:
				continue
			var lw := i1 - i0 + 1
			var tv := PackedVector3Array()
			var tn := PackedVector3Array()
			var ind := PackedInt32Array()
			for j in range(j0, j1 + 1):
				for i in range(i0, i1 + 1):
					tv.append(verts[j * w + i])
					tn.append(norms[j * w + i])
			for j in range(j0, j1):
				for i in range(i0, i1):
					var x := -extent + (i + 0.5) * step
					var z := -extent + (j + 0.5) * step
					if maxf(absf(x), absf(z)) < HALF - 30.0:
						continue
					var a := (j - j0) * lw + (i - i0)
					var b := a + 1
					var c := a + lw
					var d := c + 1
					ind.append_array(PackedInt32Array([a, b, d, a, d, c]))
			if ind.is_empty():
				continue
			var arr: Array = []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = tv
			arr[Mesh.ARRAY_NORMAL] = tn
			arr[Mesh.ARRAY_INDEX] = ind
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			mesh.surface_set_material(0, mat)
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.name = "FarTerrain_%d_%d" % [ti, tj]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(mi)
	return holder


func build_collision() -> StaticBody3D:
	body = StaticBody3D.new()
	body.name = "TerrainBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := HeightMapShape3D.new()
	shape.map_width = RES + 1
	shape.map_depth = RES + 1
	shape.map_data = heights
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	body.set_meta("surface", "dirt")
	return body


func build_water(mat: Material) -> MeshInstance3D:
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 1300)
	pm.subdivide_width = 12
	pm.subdivide_depth = 200
	# bend the strip to follow the river with a custom mesh
	var arr := pm.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in v.size():
		var p := v[i]
		p.x += river_x(p.z)
		p.y = WATER_Y
		v[i] = p
	arr[Mesh.ARRAY_VERTEX] = v
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.name = "River"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func build_minimap(size: int = 512) -> void:
	minimap = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var light := Vector3(-0.6, 0.7, -0.4).normalized()
	for py in size:
		var z := (float(py) / size) * RES - HALF
		for px in size:
			var x := (float(px) / size) * RES - HALF
			var h := height_at(x, z)
			var nrm := normal_at(x, z)
			var shade := clampf(nrm.dot(light) * 0.9 + 0.25, 0.25, 1.15)
			var c := Color(0.32, 0.40, 0.22).lerp(Color(0.52, 0.5, 0.36), clampf((h - 4.0) / 30.0, 0.0, 1.0))
			if 1.0 - nrm.y > 0.3:
				c = c.lerp(Color(0.5, 0.48, 0.45), 0.6)
			var tr := trample_at(x, z)
			c = c.lerp(Color(0.48, 0.4, 0.3), tr * 0.6)
			var rd := road_at(x, z)
			c = c.lerp(Color(0.72, 0.62, 0.45), clampf(rd * 1.4, 0.0, 1.0))
			c = Color(c.r * shade, c.g * shade, c.b * shade, 1.0)
			if h < WATER_Y - 0.05:
				c = Color(0.18, 0.32, 0.42).lerp(Color(0.12, 0.22, 0.3), clampf((WATER_Y - h), 0.0, 1.0))
			# subtle contour lines
			if fmod(h, 5.0) < 0.18 and h > WATER_Y:
				c = c.darkened(0.12)
			minimap.set_pixel(px, py, c)
	minimap_tex = ImageTexture.create_from_image(minimap)


func world_to_map(p: Vector3) -> Vector2:
	## Normalised 0..1 minimap coordinates.
	return Vector2((p.x + HALF) / RES, (p.z + HALF) / RES)
