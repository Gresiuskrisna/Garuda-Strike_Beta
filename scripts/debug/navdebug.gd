extends RefCounted
## Debug: rasterises the baked navmesh top-down, coloured by connected component.

static func run(world: Node, out_path: String) -> void:
	var nm: NavigationMesh = world.nav_region.navigation_mesh
	var verts := nm.get_vertices()
	var n := nm.get_polygon_count()
	var parent := PackedInt32Array()
	parent.resize(n)
	for i in n:
		parent[i] = i
	var edge_owner := {}
	for i in n:
		var poly := nm.get_polygon(i)
		for k in poly.size():
			var a := poly[k]
			var b := poly[(k + 1) % poly.size()]
			var key := Vector2i(mini(a, b), maxi(a, b))
			if edge_owner.has(key):
				_union(parent, i, edge_owner[key])
			else:
				edge_owner[key] = i
			# also connect through shared vertices positions (merged by the server)
	# polygon of spawn & zones
	var img := Image.create(800, 800, false, Image.FORMAT_RGB8)
	img.fill(Color(0.1, 0.1, 0.1))
	var comp_size := {}
	for i in n:
		var r := _find(parent, i)
		comp_size[r] = int(comp_size.get(r, 0)) + 1
	var cols := {}
	var sorted: Array = comp_size.keys()
	sorted.sort_custom(func(a, b): return comp_size[a] > comp_size[b])
	print("[navdbg] components: %d, biggest: %s" % [sorted.size(), str(sorted.slice(0, 6).map(func(k): return comp_size[k]))])
	for idx in sorted.size():
		var key = sorted[idx]
		cols[key] = Color.from_hsv(fmod(idx * 0.137, 1.0), 0.8, 1.0 if idx > 0 else 0.55)
	for i in n:
		var poly := nm.get_polygon(i)
		var c: Color = cols[_find(parent, i)]
		var p0 := verts[poly[0]]
		for k in range(1, poly.size() - 1):
			_tri(img, p0, verts[poly[k]], verts[poly[k + 1]], c)
	# mark points of interest
	var pts := {"spawn": world.spawn_point}
	for z in ["village", "checkpoint", "radio", "depot", "hq"]:
		pts[z] = world.zone_center(z)
	for key in pts:
		var p: Vector3 = pts[key]
		var best := -1
		var bd := 1e9
		for i in n:
			var poly := nm.get_polygon(i)
			var c := Vector3.ZERO
			for v in poly:
				c += verts[v]
			c /= poly.size()
			var d := Vector2(c.x - p.x, c.z - p.z).length()
			if d < bd:
				bd = d
				best = i
		var comp = _find(parent, best)
		print("[navdbg] %s nearest poly %d (%.1f m) in component rank %d" % [key, best, bd, sorted.find(comp)])
		var px := int((p.x + 200.0) * 2.0)
		var pz := int((p.z + 200.0) * 2.0)
		for dy in range(-3, 4):
			for dx in range(-3, 4):
				var x := clampi(px + dx, 0, 799)
				var y := clampi(pz + dy, 0, 799)
				img.set_pixel(x, y, Color.WHITE)
	img.save_png(out_path)


static func _find(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


static func _union(parent: PackedInt32Array, a: int, b: int) -> void:
	var ra := _find(parent, a)
	var rb := _find(parent, b)
	if ra != rb:
		parent[ra] = rb


static func _tri(img: Image, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var pa := Vector2((a.x + 200.0) * 2.0, (a.z + 200.0) * 2.0)
	var pb := Vector2((b.x + 200.0) * 2.0, (b.z + 200.0) * 2.0)
	var pc := Vector2((c.x + 200.0) * 2.0, (c.z + 200.0) * 2.0)
	var x0 := clampi(int(floor(minf(pa.x, minf(pb.x, pc.x)))), 0, 799)
	var x1 := clampi(int(ceil(maxf(pa.x, maxf(pb.x, pc.x)))), 0, 799)
	var y0 := clampi(int(floor(minf(pa.y, minf(pb.y, pc.y)))), 0, 799)
	var y1 := clampi(int(ceil(maxf(pa.y, maxf(pb.y, pc.y)))), 0, 799)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2(x + 0.5, y + 0.5)
			var d1 := (p - pb).cross(pa - pb)
			var d2 := (p - pc).cross(pb - pc)
			var d3 := (p - pa).cross(pc - pa)
			var neg := d1 < 0 or d2 < 0 or d3 < 0
			var pos := d1 > 0 or d2 > 0 or d3 > 0
			if not (neg and pos):
				img.set_pixel(x, y, col)
