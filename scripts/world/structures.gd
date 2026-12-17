extends Node3D
## Procedural man-made structures for every zone plus roadside dressing.
## Static geometry is merged per zone and per material, so a whole zone costs
## only a handful of draw calls; collisions are simple boxes on one body.

const Mats = preload("res://scripts/gen/mats.gd")
const MeshKit = preload("res://scripts/gen/meshkit.gd")
const Vehicles = preload("res://scripts/gen/vehicles.gd")
const Destructible = preload("res://scripts/combat/destructible.gd")
const Flagpole = preload("res://scripts/world/flagpole.gd")
const Interactable = preload("res://scripts/game/interactable.gd")

const BLOCK_RES := 0.5
const BLOCK_N := 800
const TANK_TURRET_Y := 1.67
const TANK_BARREL_POS := Vector3(0, 0.5, -1.8)

var terrain: Node3D
var world: Node3D
var roads: Array = []
var zone_defs: Dictionary = {}
var rng := RandomNumberGenerator.new()
var kits: Dictionary = {}
var body: StaticBody3D
var sandbags: Array = []
var static_parent: Node3D
var dyn_parent: Node3D
var _shapes: Dictionary = {}
var Z := Transform3D()
var block := PackedByteArray()  # 0.5 m occupancy grid, read by the vegetation


func setup(t: Node3D, w: Node3D, static_p: Node3D, dyn_p: Node3D, road_defs: Array, zdefs: Dictionary) -> void:
	terrain = t
	world = w
	static_parent = static_p
	dyn_parent = dyn_p
	roads = road_defs
	zone_defs = zdefs
	rng.seed = 2024
	block.resize(BLOCK_N * BLOCK_N)
	block.fill(0)


# ================================================================== batching helpers
func _begin(n: String) -> void:
	kits = {}
	body = StaticBody3D.new()
	body.name = n + "_Col"
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("surface", "hard")


func _end(n: String) -> void:
	var holder := Node3D.new()
	holder.name = n
	static_parent.add_child(holder)
	for id in kits:
		var kit: MeshKit = kits[id]
		if kit.is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = kit.commit(null, Mats.get_mat(id))
		mi.name = id
		holder.add_child(mi)
	holder.add_child(body)
	kits = {}


func _k(id: String) -> MeshKit:
	if not kits.has(id):
		kits[id] = MeshKit.new()
	return kits[id]


func T(x: float, y: float, z: float, yaw: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))


func G(x: float, y: float, z: float, yaw: float = 0.0) -> Transform3D:
	## Zone-local transform snapped to the ground, `y` is height above it.
	var o := Z * Vector3(x, 0, z)
	return Transform3D(Z.basis * Basis(Vector3.UP, yaw), Vector3(o.x, gy(o.x, o.z) + y, o.z))


func zp(x: float, z: float) -> Vector3:
	## Zone-local point to world (y on the ground).
	var o := Z * Vector3(x, 0, z)
	return Vector3(o.x, gy(o.x, o.z), o.z)


func yaw_to(fx: float, fz: float, tx: float, tz: float) -> float:
	## Yaw that makes local -Z point from (fx, fz) towards (tx, tz).
	return atan2(-(tx - fx), -(tz - fz))


func local_ground(at: Transform3D) -> Transform3D:
	var o := at.origin
	return Transform3D(at.basis, Vector3(o.x, gy(o.x, o.z) + (o.y - Z.origin.y), o.z))


func gy(x: float, z: float) -> float:
	return terrain.height_at(x, z)


func zone_frame(zname: String, yaw: float = 0.0) -> Transform3D:
	var c: Vector3 = world.zone_center(zname)
	return Transform3D(Basis(Vector3.UP, yaw), c)


func box(id: String, size: Vector3, xf: Transform3D, collide: bool = true) -> void:
	_k(id).box(size, xf, Color.WHITE)
	if collide:
		_col_box(size, xf)


func _mark_rect(c: Vector3, ax: Vector3, az: Vector3, hx: float, hz: float) -> void:
	## Marks an oriented rectangle (unit horizontal axes, half extents) as occupied.
	var ex := absf(ax.x) * hx + absf(az.x) * hz
	var ez := absf(ax.z) * hx + absf(az.z) * hz
	var x0 := maxi(0, int(floor((c.x - ex + 200.0) / BLOCK_RES)))
	var x1 := mini(BLOCK_N - 1, int(floor((c.x + ex + 200.0) / BLOCK_RES)))
	var z0 := maxi(0, int(floor((c.z - ez + 200.0) / BLOCK_RES)))
	var z1 := mini(BLOCK_N - 1, int(floor((c.z + ez + 200.0) / BLOCK_RES)))
	for iz in range(z0, z1 + 1):
		var pz := iz * BLOCK_RES - 200.0 + BLOCK_RES * 0.5 - c.z
		for ix in range(x0, x1 + 1):
			var px := ix * BLOCK_RES - 200.0 + BLOCK_RES * 0.5 - c.x
			if absf(px * ax.x + pz * ax.z) <= hx and absf(px * az.x + pz * az.z) <= hz:
				block[iz * BLOCK_N + ix] = 1


func _mark_box(size: Vector3, xf: Transform3D) -> void:
	var o := xf.origin
	if o.y - size.y * 0.5 > gy(o.x, o.z) + 1.2:
		return
	var ax := Vector3(xf.basis.x.x, 0, xf.basis.x.z)
	var az := Vector3(xf.basis.z.x, 0, xf.basis.z.z)
	var lx := ax.length()
	var lz := az.length()
	if lx < 0.05 or lz < 0.05:
		return
	_mark_rect(o, ax / lx, az / lz, size.x * 0.5 * lx + 0.3, size.z * 0.5 * lz + 0.3)


func _mark_circle(p: Vector3, r: float) -> void:
	_mark_rect(p, Vector3.RIGHT, Vector3.BACK, r, r)


func _mark_aabb(size: Vector3, xf: Transform3D) -> void:
	var mn := Vector3(1e9, 0, 1e9)
	var mx := Vector3(-1e9, 0, -1e9)
	for k in 8:
		var c := xf * Vector3(size.x * (0.5 if (k & 1) != 0 else -0.5), size.y * (0.5 if (k & 2) != 0 else -0.5), size.z * (0.5 if (k & 4) != 0 else -0.5))
		mn = Vector3(minf(mn.x, c.x), 0, minf(mn.z, c.z))
		mx = Vector3(maxf(mx.x, c.x), 0, maxf(mx.z, c.z))
	if xf.origin.y - size.y * 0.5 > gy(xf.origin.x, xf.origin.z) + 1.5:
		return
	_mark_rect((mn + mx) * 0.5, Vector3.RIGHT, Vector3.BACK, (mx.x - mn.x) * 0.5 + 0.3, (mx.z - mn.z) * 0.5 + 0.3)


func _col_box(size: Vector3, xf: Transform3D) -> void:
	_mark_box(size, xf)
	var key := "%.2f_%.2f_%.2f" % [size.x, size.y, size.z]
	if not _shapes.has(key):
		var b := BoxShape3D.new()
		b.size = size
		_shapes[key] = b
	var cs := CollisionShape3D.new()
	cs.shape = _shapes[key]
	cs.transform = xf.orthonormalized()
	body.add_child(cs)


func cyl(id: String, r0: float, r1: float, h: float, xf: Transform3D, collide: bool = false, segs: int = 10) -> void:
	_k(id).cylinder(r0, r1, h, xf, Color.WHITE, segs)
	if collide:
		_mark_aabb(Vector3(maxf(r0, r1) * 2.0, h, maxf(r0, r1) * 2.0), xf)
		var key := "c%.2f_%.2f" % [maxf(r0, r1), h]
		if not _shapes.has(key):
			var c := CylinderShape3D.new()
			c.radius = maxf(r0, r1)
			c.height = h
			_shapes[key] = c
		var cs := CollisionShape3D.new()
		cs.shape = _shapes[key]
		cs.transform = xf.orthonormalized()
		body.add_child(cs)


func beam(id: String, a: Vector3, b: Vector3, thick: float, collide: bool = false) -> void:
	## Square beam between two world points.
	var d := b - a
	var L := d.length()
	if L < 0.01:
		return
	var y := d / L
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	box(id, Vector3(thick, L, thick), Transform3D(Basis(x, y, z), a + d * 0.5), collide)


func slab(id: String, a: Vector3, b: Vector3, width: float, thick: float, collide: bool = true) -> void:
	## Flat plank from a to b (world), level across its width.
	var d := b - a
	var L := d.length()
	if L < 0.01:
		return
	var fwd := d / L
	var right := fwd.cross(Vector3.UP).normalized()
	var up := right.cross(fwd).normalized()
	box(id, Vector3(width, thick, L), Transform3D(Basis(right, up, -fwd), a + d * 0.5), collide)


# ================================================================== building blocks
func wall(id: String, at: Transform3D, x0: float, x1: float, h: float, t: float, openings: Array = [], ruin: float = 0.0) -> void:
	## Wall along local X at local z = 0 from y = 0 to h.
	## openings: [center_x, width, bottom, top] (non-overlapping).
	var pieces: Array = []
	var cur := x0
	var ops := openings.duplicate()
	ops.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for o in ops:
		var ox0: float = float(o[0]) - float(o[1]) * 0.5
		var ox1: float = float(o[0]) + float(o[1]) * 0.5
		if ox0 > cur:
			pieces.append([cur, ox0, 0.0, h])
		if float(o[2]) > 0.0:
			pieces.append([ox0, ox1, 0.0, float(o[2])])
		if float(o[3]) < h:
			pieces.append([ox0, ox1, float(o[3]), h])
		cur = ox1
	if cur < x1:
		pieces.append([cur, x1, 0.0, h])
	for p in pieces:
		var a: float = p[0]
		var b: float = p[1]
		var ya: float = p[2]
		var yb: float = p[3]
		if ruin > 0.0 and yb > h * 0.5 and b - a > 0.05:
			_ruin_piece(id, at, a, b, ya, yb, t, ruin)
		elif yb - ya > 0.02 and b - a > 0.02:
			box(id, Vector3(b - a, yb - ya, t), at * T((a + b) * 0.5, (ya + yb) * 0.5, 0.0))


func _ruin_piece(id: String, at: Transform3D, a: float, b: float, ya: float, yb: float, t: float, ruin: float) -> void:
	## Wall segment whose top edge is broken into an irregular slope profile.
	var n := maxi(2, int((b - a) / 0.32) + 1)
	var lo := ya + 0.12
	var floor_h := maxf(lo, yb - (yb - lo) * ruin * 0.95)
	var cur := yb - rng.randf() * (yb - floor_h) * 0.6
	var pts: Array = []
	for k in n:
		var x := lerpf(a, b, float(k) / float(n - 1))
		cur = clampf(cur + rng.randf_range(-0.5, 0.42) * ruin, floor_h, yb)
		pts.append(Vector2(x, cur))
	var kit := _k(id)
	var hz := t * 0.5
	var fz: Vector3 = at.basis.z.normalized()
	var up: Vector3 = at.basis.y.normalized()
	for k in n - 1:
		var p0: Vector2 = pts[k]
		var p1: Vector2 = pts[k + 1]
		for sz in [-1.0, 1.0]:
			kit._quad_facing(at * Vector3(p0.x, ya, sz * hz), at * Vector3(p1.x, ya, sz * hz),
				at * Vector3(p1.x, p1.y, sz * hz), at * Vector3(p0.x, p0.y, sz * hz), Color.WHITE, fz * sz)
		kit._quad_facing(at * Vector3(p0.x, p0.y, -hz), at * Vector3(p1.x, p1.y, -hz),
			at * Vector3(p1.x, p1.y, hz), at * Vector3(p0.x, p0.y, hz), Color.WHITE, up)
		var hmin := minf(p0.y, p1.y)
		if hmin - ya > 0.05:
			_col_box(Vector3(p1.x - p0.x, hmin - ya, t), at * T((p0.x + p1.x) * 0.5, (ya + hmin) * 0.5, 0.0))
	var sxv: Vector3 = at.basis.x.normalized()
	for e in [0, n - 1]:
		var p: Vector2 = pts[e]
		var sx := -1.0 if e == 0 else 1.0
		kit._quad_facing(at * Vector3(p.x, ya, -hz), at * Vector3(p.x, ya, hz), at * Vector3(p.x, p.y, hz),
			at * Vector3(p.x, p.y, -hz), Color.WHITE, sxv * sx)
	# a few broken bricks fallen at the foot of the wall
	if ya < 0.1 and rng.randf() < 0.7 * ruin:
		for k in rng.randi_range(1, 3):
			var x := rng.randf_range(a, b)
			var s := Vector3(rng.randf_range(0.2, 0.45), rng.randf_range(0.1, 0.2), rng.randf_range(0.15, 0.3))
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			box(id, s, at * Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4))), Vector3(x, s.y * 0.4, side * (hz + rng.randf_range(0.2, 0.9)))), false)


func gable_roof(at: Transform3D, w: float, d: float, rise: float, mat: String, gable_mat: String, over: float = 0.35, collide: bool = true) -> void:
	## Ridge along local X, eaves along local ±Z, wall tops at y = 0.
	var hw := w * 0.5 + over
	var hd := d * 0.5 + over
	var drop := over * rise / (d * 0.5)
	var kit := _k(mat)
	var r0 := at * Vector3(-hw, rise, 0)
	var r1 := at * Vector3(hw, rise, 0)
	var f0 := at * Vector3(-hw, -drop, -hd)
	var f1 := at * Vector3(hw, -drop, -hd)
	var b0 := at * Vector3(-hw, -drop, hd)
	var b1 := at * Vector3(hw, -drop, hd)
	var up := at.basis.y.normalized()
	var fw := -at.basis.z.normalized()
	var n_front := (up * (d * 0.5) + fw * rise).normalized()
	var n_back := (up * (d * 0.5) - fw * rise).normalized()
	kit._quad_facing(f0, f1, r1, r0, Color.WHITE, n_front)
	kit._quad_facing(f0, f1, r1, r0, Color.WHITE, -n_front)
	kit._quad_facing(b0, b1, r1, r0, Color.WHITE, n_back)
	kit._quad_facing(b0, b1, r1, r0, Color.WHITE, -n_back)
	var g := _k(gable_mat)
	for sx in [-1.0, 1.0]:
		var p0 := at * Vector3(sx * w * 0.5, 0, -d * 0.5)
		var p1 := at * Vector3(sx * w * 0.5, 0, d * 0.5)
		var p2 := at * Vector3(sx * w * 0.5, rise, 0)
		var side: Vector3 = at.basis.x.normalized() * sx
		g.tri(p0, p1, p2, Color.WHITE, side)
		g.tri(p0, p1, p2, Color.WHITE, -side)
	if not collide:
		return
	var slope_len := sqrt(hd * hd + (rise + drop) * (rise + drop))
	var ang := atan2(rise + drop, hd)
	_col_box(Vector3(hw * 2.0, 0.2, slope_len), at * Transform3D(Basis(Vector3.RIGHT, ang), Vector3(0, (rise - drop) * 0.5, -hd * 0.5)))
	_col_box(Vector3(hw * 2.0, 0.2, slope_len), at * Transform3D(Basis(Vector3.RIGHT, -ang), Vector3(0, (rise - drop) * 0.5, hd * 0.5)))


func house(at: Transform3D, w: float, d: float, damage: int = 0, wall_mat: String = "plaster") -> Transform3D:
	## Village house, front (door) towards local -Z. Returns the floor frame.
	at = local_ground(at)
	var h := 3.0
	var t := 0.28
	var base := 0.06
	box("concrete_dark", Vector3(w + 0.3, 1.0, d + 0.3), at * T(0, base - 0.5, 0))
	var ruin := 0.0 if damage == 0 else (0.55 if damage == 1 else 1.0)
	var fl := at * T(0, base, 0)
	var front := [[-w * 0.3, 1.0, 1.0, 2.1], [0.0, 1.4, 0.0, 2.25], [w * 0.3, 1.0, 1.0, 2.1]]
	var back := [[-w * 0.25, 1.0, 1.0, 2.1], [w * 0.25, 1.0, 1.0, 2.1]]
	var side := [[0.0, 1.0, 1.0, 2.1]]
	if damage >= 1:
		back = [[rng.randf_range(-0.15, 0.15) * w, 2.0, 0.3, 2.6]]
	wall(wall_mat, fl * T(0, 0, -d * 0.5 + t * 0.5), -w * 0.5, w * 0.5, h, t, front, ruin * 0.6)
	wall(wall_mat, fl * T(0, 0, d * 0.5 - t * 0.5), -w * 0.5, w * 0.5, h, t, back, ruin)
	wall(wall_mat, fl * T(-w * 0.5 + t * 0.5, 0, 0, PI / 2.0), -d * 0.5 + t, d * 0.5 - t, h, t, side, ruin)
	wall(wall_mat, fl * T(w * 0.5 - t * 0.5, 0, 0, PI / 2.0), -d * 0.5 + t, d * 0.5 - t, h, t, side if damage < 2 else [], ruin)
	# door / window frames and sills on the street side
	for o in front:
		var ox: float = o[0]
		var ow: float = o[1]
		var top: float = o[3]
		box("wood_dark", Vector3(ow + 0.16, 0.1, t + 0.06), fl * T(ox, top + 0.05, -d * 0.5 + t * 0.5), false)
		if float(o[2]) > 0.0:
			box("wood_dark", Vector3(ow + 0.2, 0.08, t + 0.16), fl * T(ox, float(o[2]) - 0.04, -d * 0.5 + t * 0.5), false)
			if damage == 0 and rng.randf() < 0.6:
				# half-open wooden shutter
				box("wood", Vector3(ow * 0.5, 1.05, 0.04), fl * T(ox - ow * 0.75, 1.55, -d * 0.5 - 0.05, 0.25), false)
	box("concrete_dark", Vector3(w + 0.1, 0.35, 0.05), fl * T(0, 0.17, -d * 0.5 - 0.02), false)
	if damage == 0:
		var along_x := w >= d
		gable_roof(fl * T(0, h, 0, 0.0 if along_x else PI / 2.0), w if along_x else d, d if along_x else w, 1.5, "roof", wall_mat)
		box("wood_dark", Vector3(w - 0.5, 0.15, 0.2), fl * T(0, h - 0.08, 0), false)
		_furniture(fl, w, d)
	elif damage == 1:
		for i in 4:
			var bx := -w * 0.4 + i * w * 0.27
			beam("wood_dark", fl * Vector3(bx, h, -d * 0.5), fl * Vector3(bx + rng.randf_range(-0.3, 0.3), h + 0.9, rng.randf_range(-0.5, 0.5)), 0.16)
		_rubble(fl, w, d, 6)
		_furniture(fl, w, d)
	else:
		_rubble(fl, w, d, 14)
		beam("wood_dark", fl * Vector3(-w * 0.3, 0.1, -d * 0.3), fl * Vector3(w * 0.2, 1.6, d * 0.2), 0.18)
	return fl


func _rubble(at: Transform3D, w: float, d: float, n: int) -> void:
	for i in n:
		var p := Vector3(rng.randf_range(-w * 0.38, w * 0.38), 0, rng.randf_range(-d * 0.38, d * 0.38))
		var s := Vector3(rng.randf_range(0.4, 1.3), rng.randf_range(0.15, 0.5), rng.randf_range(0.4, 1.1))
		var mat := "plaster" if rng.randf() < 0.6 else "concrete_dark"
		var xf := at * Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))), p + Vector3(0, s.y * 0.35, 0))
		box(mat, s, xf, s.x > 1.0)


func _furniture(at: Transform3D, w: float, d: float) -> void:
	var tx := rng.randf_range(-w * 0.2, w * 0.2)
	table(at * T(tx, 0, d * 0.2, rng.randf_range(-0.2, 0.2)))
	if rng.randf() < 0.7:
		box("crate", Vector3(0.8, 0.8, 0.8), at * T(w * 0.5 - 0.8, 0.4, -d * 0.5 + 0.8, 0.3))
	if rng.randf() < 0.5:
		box("wood_dark", Vector3(1.8, 0.5, 0.8), at * T(-w * 0.5 + 0.7, 0.25, d * 0.5 - 0.7, PI / 2.0))


func table(at: Transform3D) -> void:
	## Table top surface at local y = 0.81.
	box("wood", Vector3(1.5, 0.06, 0.85), at * T(0, 0.78, 0))
	for sx in [-0.68, 0.68]:
		for sz in [-0.36, 0.36]:
			box("wood_dark", Vector3(0.06, 0.76, 0.06), at * T(sx, 0.38, sz), false)


func crate_stack(at: Transform3D, n: int, mat: String = "crate", snap: bool = true) -> void:
	if snap:
		at = local_ground(at)
	for i in n:
		var s := rng.randf_range(0.7, 1.1)
		var p := Vector3(rng.randf_range(-1.2, 1.2), 0, rng.randf_range(-1.0, 1.0))
		var layer := 1 if (i >= 3 and rng.randf() < 0.6) else 0
		var k := 0.5 if layer == 1 else 1.0
		box(mat, Vector3(s, s, s), at * T(p.x * k, s * 0.5 + layer * 0.9, p.z * k, rng.randf_range(-0.3, 0.3)))


func barrel(pos: Vector3, mat: String = "metal_green_drum") -> void:
	var g := gy(pos.x, pos.z)
	cyl(mat, 0.3, 0.3, 0.9, T(pos.x, g + 0.45, pos.z), true, 12)


func sandbag_line(a: Vector3, b: Vector3, rows: int = 3) -> void:
	## a, b in world space (only xz used); bags follow the ground.
	var d := Vector3(b.x - a.x, 0, b.z - a.z)
	var L := d.length()
	if L < 0.3:
		return
	var dir := d / L
	var yaw := atan2(-dir.x, -dir.z)
	var n := int(ceil(L / 0.56))
	var miny := 1e9
	var maxy := -1e9
	for r in rows:
		for i in n:
			var t := (float(i) + (0.5 if r % 2 == 1 else 0.0)) / float(n)
			if t > 1.0:
				continue
			var p := a.lerp(b, t)
			var g := gy(p.x, p.z)
			miny = minf(miny, g)
			maxy = maxf(maxy, g)
			var sc := rng.randf_range(0.93, 1.07)
			var bs := Basis(Vector3.UP, yaw + PI / 2.0 + rng.randf_range(-0.07, 0.07)).scaled(Vector3(sc, rng.randf_range(0.9, 1.1), sc))
			sandbags.append(Transform3D(bs, Vector3(p.x, g + 0.09 + r * 0.17, p.z)))
	var mid := a.lerp(b, 0.5)
	var hh := rows * 0.17 + (maxy - miny) + 0.15
	_col_box(Vector3(0.48, hh, L), Transform3D(Basis(Vector3.UP, yaw), Vector3(mid.x, miny + hh * 0.5 - 0.12, mid.z)))


func sandbag_arc(center: Vector3, radius: float, a0: float, a1: float, rows: int = 3) -> void:
	var segs := maxi(2, int(radius * absf(a1 - a0) / 1.6))
	for i in segs:
		var t0 := a0 + (a1 - a0) * float(i) / segs
		var t1 := a0 + (a1 - a0) * float(i + 1) / segs
		sandbag_line(center + Vector3(cos(t0), 0, sin(t0)) * radius, center + Vector3(cos(t1), 0, sin(t1)) * radius, rows)


func hesco_line(a: Vector3, b: Vector3, h: float = 1.45) -> void:
	## Wire-mesh gabion barrier (the walls of a forward base).
	var d := Vector3(b.x - a.x, 0, b.z - a.z)
	var L := d.length()
	if L < 0.5:
		return
	var dir := d / L
	var yaw := atan2(-dir.x, -dir.z)
	var n := maxi(1, int(round(L / 1.08)))
	var cell := L / n
	var miny := 1e9
	var maxy := -1e9
	for i in n:
		var p := a + dir * (cell * (float(i) + 0.5))
		var g := gy(p.x, p.z)
		miny = minf(miny, g)
		maxy = maxf(maxy, g)
		var hh := h + rng.randf_range(-0.05, 0.05)
		var bs := Basis(Vector3.UP, yaw + rng.randf_range(-0.02, 0.02))
		var c := Vector3(p.x, g, p.z)
		box("hesco", Vector3(1.04, hh + 0.3, cell - 0.03), Transform3D(bs, c + Vector3(0, hh * 0.5 - 0.15, 0)), false)
		box("dirt", Vector3(0.98, 0.06, cell - 0.08), Transform3D(bs, c + Vector3(0, hh + 0.01, 0)), false)
		for side in [-0.53, 0.53]:
			box("metal_dark", Vector3(0.035, hh + 0.04, 0.035), Transform3D(bs, c + bs * Vector3(side, hh * 0.5, -cell * 0.5)), false)
			if GS.lite_gfx:
				continue   # phones: the 2 cm cage rails are invisible anyway (saves ~14k triangles at the base)
			for yy in [0.38, 0.82, 1.24]:
				if yy < hh:
					box("metal_dark", Vector3(0.02, 0.02, cell), Transform3D(bs, c + bs * Vector3(side, yy, 0)), false)
	var mid := a.lerp(b, 0.5)
	var tall := h + (maxy - miny) + 0.4
	_col_box(Vector3(1.04, tall, L), Transform3D(Basis(Vector3.UP, yaw), Vector3(mid.x, miny - 0.4 + tall * 0.5, mid.z)))


func watchtower(at: Transform3D, h: float = 6.0) -> Vector3:
	## Wooden guard tower; returns the standing point on its platform.
	at = local_ground(at)
	var s := 1.25
	for cx in [-s, s]:
		for cz in [-s, s]:
			box("wood_dark", Vector3(0.22, h + 2.6, 0.22), at * T(cx, (h + 2.6) * 0.5 - 0.4, cz))
	for side in 4:
		var rot := T(0, 0, 0, side * PI / 2.0)
		beam("wood_dark", at * rot * Vector3(-s, 0.4, s), at * rot * Vector3(s, h - 0.3, s), 0.1)
		beam("wood_dark", at * rot * Vector3(s, 0.4, s), at * rot * Vector3(-s, h - 0.3, s), 0.1)
	box("wood", Vector3(2.9, 0.2, 2.9), at * T(0, h, 0))
	for side in 4:
		var rot := T(0, 0, 0, side * PI / 2.0)
		box("wood", Vector3(2.9, 1.0, 0.08), at * rot * T(0, h + 0.6, 1.42))
	box("wood_dark", Vector3(3.4, 0.12, 3.4), at * T(0, h + 2.35, 0))
	box("canvas_dark", Vector3(3.2, 0.3, 3.2), at * T(0, h + 2.5, 0), false)
	for lx in [-0.25, 0.25]:
		beam("wood_dark", at * Vector3(lx, 0.0, s + 0.5), at * Vector3(lx, h, s + 0.15), 0.06)
	var steps := int(h / 0.35)
	for i in steps:
		var t := float(i) / steps
		var p := (at * Vector3(0, 0, s + 0.5)).lerp(at * Vector3(0, h, s + 0.15), t)
		box("wood_dark", Vector3(0.55, 0.04, 0.05), Transform3D(at.basis, p), false)
	return at * Vector3(0, h + 0.1, 0)


func tent(at: Transform3D, w: float, d: float, h: float = 2.6, mat: String = "canvas") -> void:
	## Wall tent; door at local -Z.
	at = local_ground(at)
	var wall_h := 1.1
	box(mat, Vector3(w, wall_h, 0.05), at * T(0, wall_h * 0.5, -d * 0.5), false)
	box(mat, Vector3(w, wall_h, 0.05), at * T(0, wall_h * 0.5, d * 0.5), false)
	box(mat, Vector3(0.05, wall_h, d), at * T(w * 0.5, wall_h * 0.5, 0), false)
	box(mat, Vector3(0.05, wall_h, d), at * T(-w * 0.5, wall_h * 0.5, 0), false)
	gable_roof(at * T(0, wall_h, 0, PI / 2.0), d, w, h - wall_h, mat, mat, 0.15, false)
	box("canvas_dark", Vector3(1.0, 1.7, 0.06), at * T(0, 0.85, -d * 0.5 - 0.03), false)
	_col_box(Vector3(w, h * 0.8, d), at * T(0, h * 0.4, 0))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			beam("wire", at * Vector3(sx * w * 0.5, wall_h, sz * d * 0.5), at * Vector3(sx * (w * 0.5 + 1.0), 0.0, sz * (d * 0.5 + 0.6)), 0.02)


func pavilion(at: Transform3D, w: float, d: float, h: float = 2.6, mat: String = "canvas") -> void:
	## Open-sided canvas shelter.
	at = local_ground(at)
	for sx in [-1.0, 0.0, 1.0]:
		for sz in [-1.0, 1.0]:
			cyl("wood_dark", 0.06, 0.06, h, at * T(sx * w * 0.5, h * 0.5, sz * d * 0.5), true, 6)
	gable_roof(at * T(0, h, 0), w, d, 0.8, mat, mat, 0.25)


func bunker(at: Transform3D, w: float = 4.0, d: float = 3.5) -> void:
	## Concrete pillbox, firing slit towards local -Z, door at the back. `at` is on the ground.
	var h := 2.4
	box("concrete", Vector3(w + 0.6, 0.6, d + 0.6), at * T(0, -0.25, 0))
	wall("concrete", at * T(0, 0, -d * 0.5), -w * 0.5, w * 0.5, h, 0.5, [[0.0, w * 0.6, 1.25, 1.55]])
	wall("concrete", at * T(0, 0, d * 0.5), -w * 0.5, w * 0.5, h, 0.5, [[w * 0.25, 1.2, 0.0, 2.1]])
	wall("concrete", at * T(-w * 0.5, 0, 0, PI / 2.0), -d * 0.5, d * 0.5, h, 0.5)
	wall("concrete", at * T(w * 0.5, 0, 0, PI / 2.0), -d * 0.5, d * 0.5, h, 0.5)
	box("concrete", Vector3(w + 0.8, 0.45, d + 0.8), at * T(0, h + 0.2, 0))
	for i in 10:
		var a := float(i) / 10.0 * TAU
		var sc := rng.randf_range(0.93, 1.07)
		var bs := Basis(Vector3.UP, a + PI / 2.0).scaled(Vector3(sc, 1.0, sc))
		sandbags.append(at * Transform3D(bs, Vector3(cos(a) * w * 0.36, h + 0.52, sin(a) * d * 0.36)))


func hedgehog(pos: Vector3) -> void:
	## Czech hedgehog anti-tank obstacle.
	var g := gy(pos.x, pos.z)
	var c := Vector3(pos.x, g + 0.55, pos.z)
	var yaw := rng.randf() * TAU
	var axes := [Vector3(1, 0.6, 0), Vector3(-0.5, 0.6, 0.86), Vector3(-0.5, 0.6, -0.86)]
	for ax in axes:
		var dv := (Basis(Vector3.UP, yaw) * (ax as Vector3)).normalized()
		beam("metal_rust", c - dv * 1.0, c + dv * 1.0, 0.14, false)
	_col_box(Vector3(1.4, 1.1, 1.4), Transform3D(Basis(Vector3.UP, yaw), c))


func barbed_wire(a: Vector3, b: Vector3) -> void:
	var d := Vector3(b.x - a.x, 0, b.z - a.z)
	var L := d.length()
	var n := maxi(1, int(L / 3.0))
	var side := d.normalized().cross(Vector3.UP)
	var prev_tops: Array = []
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		var g := gy(p.x, p.z)
		var base := Vector3(p.x, g, p.z)
		beam("wood_dark", base - side * 0.35, base + side * 0.35 + Vector3.UP * 1.0, 0.06)
		beam("wood_dark", base + side * 0.35, base - side * 0.35 + Vector3.UP * 1.0, 0.06)
		var tops := [base + Vector3.UP * 0.35, base + Vector3.UP * 0.65, base + Vector3.UP * 0.92]
		if prev_tops.size() > 0:
			for k in 3:
				# sagging strands, alternately bowed out
				var m: Vector3 = ((prev_tops[k] as Vector3) + (tops[k] as Vector3)) * 0.5 + side * 0.12 * (1.0 if k % 2 == 0 else -1.0)
				beam("wire", prev_tops[k], m, 0.015)
				beam("wire", m, tops[k], 0.015)
		prev_tops = tops
	var mid := a.lerp(b, 0.5)
	_col_box(Vector3(0.8, 1.0, L), Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), Vector3(mid.x, gy(mid.x, mid.z) + 0.5, mid.z)))


func pole(pos: Vector3, yaw: float, h: float = 7.0) -> Vector3:
	## Telephone pole with a crossbar along `yaw`'s X axis; returns the bar centre.
	var g := gy(pos.x, pos.z)
	cyl("wood_dark", 0.13, 0.09, h + 0.6, T(pos.x, g + h * 0.5 - 0.3, pos.z), true, 7)
	box("wood_dark", Vector3(1.4, 0.1, 0.1), T(pos.x, g + h - 0.8, pos.z, yaw), false)
	for sx in [-0.55, 0.55]:
		cyl("paint_white", 0.04, 0.04, 0.12, T(pos.x, g + h - 0.69, pos.z, yaw) * T(sx, 0, 0), false, 6)
	return Vector3(pos.x, g + h - 0.62, pos.z)


func signpost(pos: Vector3, yaw: float, text: String) -> void:
	## Plank sign facing local -Z (towards the oncoming traveller).
	var g := gy(pos.x, pos.z)
	var at := Transform3D(Basis(Vector3.UP, yaw), Vector3(pos.x, g + 2.0, pos.z))
	for sx in [-0.8, 0.8]:
		cyl("wood_dark", 0.06, 0.06, 2.4, Transform3D(Basis(), at * Vector3(sx, -0.8, 0.04)), true, 6)
	box("wood", Vector3(2.1, 0.62, 0.05), at, false)
	var l := Label3D.new()
	l.text = text
	l.font_size = 40
	l.pixel_size = 0.005
	l.modulate = Color(0.95, 0.93, 0.86)
	l.outline_size = 6
	l.outline_modulate = Color(0.12, 0.09, 0.06)
	l.double_sided = false
	l.transform = at * T(0, 0, -0.035, PI)
	dyn_parent.add_child(l)


func fence(a: Vector3, b: Vector3, mat: String = "wood_dark") -> void:
	var d := Vector3(b.x - a.x, 0, b.z - a.z)
	var L := d.length()
	var n := maxi(1, int(L / 2.5))
	var prev := Vector3.ZERO
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		var g := gy(p.x, p.z)
		cyl(mat, 0.06, 0.06, 1.3, T(p.x, g + 0.55, p.z), false, 5)
		var cur := Vector3(p.x, g, p.z)
		if i > 0:
			beam(mat, prev + Vector3.UP * 0.5, cur + Vector3.UP * 0.5, 0.06)
			beam(mat, prev + Vector3.UP * 1.0, cur + Vector3.UP * 1.0, 0.06)
		prev = cur
	var mid := a.lerp(b, 0.5)
	_col_box(Vector3(0.15, 1.2, L), Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), Vector3(mid.x, gy(mid.x, mid.z) + 0.6, mid.z)))


func chain_fence(a: Vector3, b: Vector3) -> void:
	var d := Vector3(b.x - a.x, 0, b.z - a.z)
	var L := d.length()
	var n := maxi(1, int(L / 3.0))
	var prev := Vector3.ZERO
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		var g := gy(p.x, p.z)
		cyl("metal_dark", 0.05, 0.05, 2.6, T(p.x, g + 1.1, p.z), false, 6)
		var cur := Vector3(p.x, g, p.z)
		if i > 0:
			for yy in [0.3, 0.9, 1.5, 2.1, 2.35]:
				beam("wire", prev + Vector3.UP * yy, cur + Vector3.UP * yy, 0.012)
			beam("wire", prev + Vector3.UP * 0.3, cur + Vector3.UP * 2.1, 0.01)
			beam("wire", prev + Vector3.UP * 2.1, cur + Vector3.UP * 0.3, 0.01)
		prev = cur
	var mid := a.lerp(b, 0.5)
	_col_box(Vector3(0.12, 2.4, L), Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), Vector3(mid.x, gy(mid.x, mid.z) + 1.2, mid.z)))


func vehicle(mesh: Mesh, pos: Vector3, yaw: float, col_size: Vector3) -> MeshInstance3D:
	## Parked vehicle (static), tilted to the ground.
	var g := gy(pos.x, pos.z)
	var n: Vector3 = terrain.normal_at(pos.x, pos.z)
	var bs := Basis(Vector3.UP, yaw)
	var tilt := Vector3.UP.cross(n)
	if tilt.length() > 0.01:
		bs = Basis(tilt.normalized(), Vector3.UP.angle_to(n) * 0.8) * bs
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	dyn_parent.add_child(mi)
	mi.transform = Transform3D(bs, Vector3(pos.x, g - 0.05 + maxf(pos.y - g, 0.0), pos.z))
	_col_box(col_size, Transform3D(bs, Vector3(pos.x, g + col_size.y * 0.5, pos.z)))
	return mi


func wreck(kind: String, pos: Vector3, yaw: float, fire: bool, smoke: bool) -> void:
	var mi: MeshInstance3D
	if kind == "truck":
		mi = vehicle(Vehicles.truck(true), pos, yaw, Vector3(2.4, 2.4, 7.0))
	elif kind == "jeep":
		mi = vehicle(Vehicles.jeep(true), pos, yaw, Vector3(1.8, 1.6, 3.9))
	else:
		var parts: Dictionary = Vehicles.tank(true)
		mi = vehicle(parts["hull"], pos, yaw, Vector3(4.2, 2.0, 7.0))
		var tur := MeshInstance3D.new()
		tur.mesh = parts["turret"]
		tur.transform = Transform3D(Basis(Vector3.UP, rng.randf_range(-1.2, 1.2)) * Basis(Vector3.RIGHT, 0.08), Vector3(0, TANK_TURRET_Y, 0.3))
		mi.add_child(tur)
		var br := MeshInstance3D.new()
		br.mesh = parts["barrel"]
		br.transform = Transform3D(Basis(Vector3.RIGHT, -0.22), TANK_BARREL_POS)
		tur.add_child(br)
	if fire:
		FX.fire(mi, Vector3(0, 1.4, 0), 1.0, smoke, true)
	elif smoke:
		FX.smoke_column(mi, Vector3(0, 1.5, 0), 0.8)


func explosive_barrel(pos: Vector3) -> void:
	var d := Destructible.new()
	d.kind = "barrel"
	d.max_hp = 30.0
	d.explode_radius = 5.5
	d.explode_damage = 95.0
	d.explode_size = 0.8
	d.explode_offset = Vector3(0, 0.5, 0)
	d.display_name = "Drum bahan bakar"
	d.position = Vector3(pos.x, gy(pos.x, pos.z), pos.z)
	_mark_circle(d.position, 0.6)
	var vis := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.3
	cm.bottom_radius = 0.3
	cm.height = 0.92
	cm.radial_segments = 14
	cm.material = Mats.get_mat("metal_red")
	vis.mesh = cm
	vis.position.y = 0.46
	d.add_child(vis)
	var ring := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.31
	rm.bottom_radius = 0.31
	rm.height = 0.05
	rm.radial_segments = 14
	rm.material = Mats.get_mat("paint_yellow")
	ring.mesh = rm
	ring.position.y = 0.2
	vis.add_child(ring)
	d.intact = vis
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.3
	shape.height = 0.92
	cs.shape = shape
	cs.position.y = 0.46
	d.add_child(cs)
	dyn_parent.add_child(d)


func ammo_cache(at: Transform3D, id: String) -> Node3D:
	## Quest target for "Api di Gudang": stacked ammo crates under a tarp.
	var d := Destructible.new()
	d.kind = "cache"
	d.max_hp = 170.0
	d.bullet_mult = 0.3
	d.explode_radius = 7.0
	d.explode_damage = 140.0
	d.explode_size = 1.7
	d.explode_offset = Vector3(0, 0.8, 0)
	d.counter_key = "caches"
	d.persist_key = "cache_" + id
	d.xp_reward = 60
	d.burn_after = true
	d.display_name = "Tumpukan amunisi"
	d.transform = at
	_mark_box(Vector3(2.8, 1.2, 2.2), at)
	var intact := Node3D.new()
	var kit := MeshKit.new()
	var tarp := MeshKit.new()
	var stencil := MeshKit.new()
	for i in 9:
		var layer := 0 if i < 5 else 1
		var k := 1.0 - layer * 0.45
		var p := Vector3(rng.randf_range(-1.0, 1.0) * k, 0.23 + layer * 0.45, rng.randf_range(-0.7, 0.7) * k)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf_range(-0.15, 0.15)), p)
		kit.box(Vector3(1.0, 0.45, 0.55), xf, Color.WHITE)
		stencil.box(Vector3(0.5, 0.1, 0.01), xf * T(0, 0.05, -0.28), Color.WHITE)
	tarp.box(Vector3(2.8, 0.06, 2.2), Transform3D(Basis(Vector3.RIGHT, 0.05), Vector3(0, 1.3, 0)), Color.WHITE)
	for sx in [-1.3, 1.3]:
		for sz in [-1.0, 1.0]:
			tarp.cylinder(0.04, 0.04, 1.3, Transform3D(Basis(), Vector3(sx, 0.65, sz)), Color.WHITE, 5)
	var m := ArrayMesh.new()
	kit.commit(m, Mats.get_mat("metal_green_drum"))
	tarp.commit(m, Mats.get_mat("canvas_dark"))
	stencil.commit(m, Mats.get_mat("paint_yellow"))
	var mi := MeshInstance3D.new()
	mi.mesh = m
	intact.add_child(mi)
	d.add_child(intact)
	d.intact = intact
	var wreck_n := MeshInstance3D.new()
	var wk := MeshKit.new()
	for i in 7:
		wk.box(Vector3(rng.randf_range(0.5, 1.0), 0.2, rng.randf_range(0.3, 0.6)), Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(rng.randf_range(-1, 1), 0.1, rng.randf_range(-0.8, 0.8))), Color.WHITE)
	wreck_n.mesh = wk.commit(null, Mats.get_mat("metal_burnt"))
	wreck_n.visible = false
	d.add_child(wreck_n)
	d.wreck = wreck_n
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(2.6, 1.1, 1.9)
	cs.shape = sh
	cs.position.y = 0.55
	d.add_child(cs)
	d.add_to_group("quest_cache")
	dyn_parent.add_child(d)
	return d


func intel_doc(pos: Vector3, id: String) -> void:
	## A red folder of enemy documents (side quest "Dokumen Rahasia").
	if GS.has_flag("intel_" + id):
		return
	var it := Interactable.new()
	it.prompt = "Ambil dokumen intel"
	it.position = pos
	it.radius = 2.0
	it.one_shot = true
	it.marker_offset = Vector3(0, 0.5, 0)
	var yaw := rng.randf() * TAU
	var folder := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.32, 0.03, 0.24)
	bm.material = Mats.get_mat("red_folder")
	folder.mesh = bm
	folder.rotation.y = yaw
	it.add_child(folder)
	var paper := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.28, 0.01, 0.22)
	pm.material = Mats.get_mat("paper")
	paper.mesh = pm
	paper.position = Vector3(0.03, 0.02, 0.01)
	paper.rotation.y = yaw + 0.25
	it.add_child(paper)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.8, 0.4)
	glow.light_energy = 0.5
	glow.omni_range = 1.2
	glow.position.y = 0.35
	glow.shadow_enabled = false
	it.add_child(glow)
	it.add_to_group("intel")
	it.set_meta("id", id)
	it.interacted.connect(func(_p: Node) -> void:
		GS.flags["intel_" + id] = true
		Audio.play_2d("pickup", -4.0)
		GS.count("intel")
		GS.notify.emit("Dokumen intel ditemukan (%d/5)" % int(GS.counters.get("intel", 0)), "quest")
		GS.add_xp(20, "Dokumen intel")
		it.queue_free())
	dyn_parent.add_child(it)


func flagpole(pos: Vector3, team: int, zname: String) -> void:
	var f := Flagpole.new()
	dyn_parent.add_child(f)
	f.position = Vector3(pos.x, gy(pos.x, pos.z), pos.z)
	f.setup(team)
	world.flag_points[zname] = f
	_mark_circle(f.position, 0.8)
	var cs := CollisionShape3D.new()
	var c := CylinderShape3D.new()
	c.radius = 0.12
	c.height = 9.0
	cs.shape = c
	cs.position = f.position + Vector3.UP * 4.5
	body.add_child(cs)
	for i in 6:
		var a := float(i) / 6.0 * TAU
		box("rock_dark", Vector3(0.3, 0.18, 0.25), T(pos.x + cos(a) * 0.45, f.position.y + 0.06, pos.z + sin(a) * 0.45, a), false)


func campfire(pos: Vector3) -> void:
	var g := gy(pos.x, pos.z)
	for i in 9:
		var a := float(i) / 9.0 * TAU
		box("rock_dark", Vector3(0.28, 0.2, 0.22), T(pos.x + cos(a) * 0.55, g + 0.08, pos.z + sin(a) * 0.55, a), false)
	for i in 3:
		var a := float(i) / 3.0 * TAU
		beam("wood_dark", Vector3(pos.x + cos(a) * 0.4, g + 0.05, pos.z + sin(a) * 0.4), Vector3(pos.x - cos(a) * 0.1, g + 0.35, pos.z - sin(a) * 0.1), 0.1)
	for i in 3:
		var a := float(i) / 3.0 * TAU + 0.5
		cyl("wood", 0.18, 0.18, 1.8, Transform3D(Basis(Vector3.UP, PI / 2.0 - a) * Basis(Vector3.FORWARD, PI / 2.0), Vector3(pos.x + cos(a) * 2.0, g + 0.18, pos.z + sin(a) * 2.0)), true, 8)
	_mark_circle(Vector3(pos.x, g, pos.z), 1.2)
	var holder := Node3D.new()
	holder.name = "Campfire"
	dyn_parent.add_child(holder)
	holder.position = Vector3(pos.x, g, pos.z)
	FX.fire(holder, Vector3(0, 0.2, 0), 0.45, true, true)
	var snd := Audio.make_loop_player("fire_loop", holder, -10.0, 2.5)
	if snd:
		snd.max_distance = 25.0


# ================================================================== zones
func build_all() -> void:
	build_base()
	build_village()
	build_checkpoint()
	build_radio()
	build_depot()
	build_hq()
	build_bridges()
	build_roadside()
	build_boundary()
	_commit_sandbags()


func _guard(zname: String, x: float, z: float) -> void:
	if not world.guard_points.has(zname):
		world.guard_points[zname] = []
	(world.guard_points[zname] as Array).append(zp(x, z))


func _sniper(zname: String, p: Vector3) -> void:
	if not world.sniper_points.has(zname):
		world.sniper_points[zname] = []
	(world.sniper_points[zname] as Array).append(p)


func build_base() -> void:
	_begin("Base")
	Z = zone_frame("base")
	# HESCO perimeter: north gate (road to Bukit Elang) and east gate (main road)
	hesco_line(zp(-28, -28), zp(-8, -28))
	hesco_line(zp(2, -28), zp(28, -28))
	hesco_line(zp(28, -28), zp(28, -24))
	hesco_line(zp(28, -15), zp(28, 28))
	hesco_line(zp(28, 28), zp(-28, 28))
	hesco_line(zp(-28, 28), zp(-28, -28))
	sandbag_arc(zp(-11, -24.5), 2.2, PI, TAU, 3)
	sandbag_arc(zp(24, -12), 2.2, -PI * 0.5, PI * 0.5, 3)
	for tp in [Vector2(-25, -25), Vector2(-25, 25), Vector2(25, 25), Vector2(10, -25)]:
		watchtower(Z * T(tp.x, 0, tp.y, PI / 4.0), 5.5)
	# command post
	pavilion(Z * T(-6, 0, -4, 0.2), 7.0, 5.0, 2.6, "canvas")
	table(G(-6, 0, -4.5, 0.2))
	box("paper", Vector3(1.2, 0.01, 0.7), G(-6, 0.82, -4.5, 0.25), false)
	box("metal_green_drum", Vector3(0.6, 0.45, 0.35), G(-8.5, 0.23, -5.5, 0.2))
	cyl("metal_dark", 0.01, 0.01, 2.2, G(-8.6, 1.5, -5.5), false, 4)
	world.npc_points["hendra"] = G(-6, 0, -2.2, yaw_to(-6, -2.2, 8, -6))
	# medic tent
	tent(Z * T(14, 0, 10, 0.0), 6.0, 5.0, 2.8, "canvas")
	box("paint_white", Vector3(1.6, 1.6, 0.05), G(14, 1.9, 7.42), false)
	box("metal_green_drum", Vector3(1.4, 0.34, 0.06), G(14, 1.9, 7.39), false)
	box("metal_green_drum", Vector3(1.4, 0.08, 0.06), G(14, 2.45, 7.39), false)
	for i in 3:
		box("paint_white", Vector3(0.8, 0.45, 1.9), G(12.2 + i * 1.6, 0.3, 11.0), false)
	world.npc_points["rahmat"] = G(14, 0, 6.0, yaw_to(14, 6, 0, 0))
	# quartermaster
	pavilion(Z * T(13, 0, -10, -0.2), 6.0, 4.0, 2.5, "canvas_dark")
	for i in 4:
		box("crate", Vector3(0.9, 0.9, 0.9), G(10.5 + i * 1.0, 0.45, -8.8, -0.2))
	crate_stack(Z * T(16.5, 0, -13.5, 0.3), 6)
	crate_stack(Z * T(9, 0, -14, 0.0), 5, "metal_green_drum")
	world.npc_points["dewi"] = G(12.5, 0, -10.5, yaw_to(12.5, -10.5, 4, -7))
	# intelligence desk
	pavilion(Z * T(-16, 0, 10, 0.4), 4.5, 3.5, 2.4, "canvas_dark")
	table(G(-16, 0, 10.5, 0.4))
	box("paper", Vector3(0.9, 0.01, 0.6), G(-16, 0.82, 10.5, 0.5), false)
	world.npc_points["sari"] = G(-15.5, 0, 8.0, yaw_to(-15.5, 8, 0, 0))
	campfire(zp(2, 15))
	world.npc_points["bayu"] = G(4.6, 0, 15.6, yaw_to(4.6, 15.6, 2, 15))
	tent(Z * T(-18, 0, -16, PI / 2.0), 5.0, 8.0, 2.8, "canvas")
	tent(Z * T(-20, 0, 19, PI / 2.0), 5.0, 8.0, 2.8, "canvas")
	tent(Z * T(-10, 0, 21, PI / 2.0), 5.0, 7.0, 2.8, "canvas_dark")
	# helipad
	cyl("helipad", 6.0, 6.0, 0.3, G(14, 0.05, 20), false, 32)
	box("paint_white", Vector3(0.6, 0.02, 4.0), G(12.6, 0.21, 20), false)
	box("paint_white", Vector3(0.6, 0.02, 4.0), G(15.4, 0.21, 20), false)
	box("paint_white", Vector3(2.2, 0.02, 0.6), G(14, 0.21, 20), false)
	vehicle(Vehicles.helicopter(), zp(14, 20) + Vector3(0, 0.2, 0), 0.6, Vector3(2.4, 2.6, 9.0))
	vehicle(Vehicles.truck(false, 0), zp(23, 2), PI, Vector3(2.4, 3.2, 7.4))
	vehicle(Vehicles.truck(false, 0), zp(19, -3), PI + 0.1, Vector3(2.4, 3.2, 7.4))
	vehicle(Vehicles.jeep(false, 0), zp(21, 12), PI * 0.6, Vector3(1.8, 2.0, 4.0))
	flagpole(zp(3, -6), 0, "base")
	barrel(zp(-3, 20))
	barrel(zp(-2.3, 20.6))
	barrel(zp(-3.1, 20.9))
	box("metal_olive", Vector3(1.6, 1.1, 1.0), G(-4, 0.55, -12))
	for i in 2:
		box("metal_dark", Vector3(0.2, 0.25, 0.2), G(-4.2 + i * 0.4, 1.2, -12), false)
	world.spawn_yaw = yaw_to(8, -6, -6, -2.2)
	_guard("base", 17, -22)
	_guard("base", 24, -12)
	_guard("base", -24, 0)
	_guard("base", 0, 25)
	_end("Base")


func build_village() -> void:
	_begin("Village")
	Z = zone_frame("village")
	# [x, z, w, d, damage, face_x, face_z]
	var houses := [
		[-13.0, -11.0, 7.0, 6.0, 0, 0.0, 0.0],
		[13.0, -12.0, 8.0, 6.0, 0, 0.0, -6.0],
		[-8.0, 16.0, 6.0, 6.0, 1, -8.0, 4.3],
		[12.0, 16.0, 6.0, 6.0, 2, 12.0, 2.8],
		[-26.0, 2.0, 5.0, 6.0, 2, -26.0, 14.0],
		[24.0, -6.0, 6.0, 7.0, 1, 24.0, 5.5],
		[9.0, -22.0, 6.0, 5.0, 1, -1.0, -22.0],
		[-12.0, -24.0, 6.0, 6.0, 0, -1.0, -24.0],
		[-20.0, 22.0, 6.0, 5.0, 0, -22.0, 11.8],
		[2.0, 12.0, 7.0, 5.0, 0, 0.0, 0.0],
	]
	var frames: Array = []
	for hd in houses:
		var yaw := yaw_to(hd[0], hd[1], hd[5], hd[6])
		var mat := "plaster" if rng.randf() < 0.55 else "plaster_tint"
		frames.append(house(Z * T(hd[0], 0, hd[1], yaw), hd[2], hd[3], hd[4], mat))
	# warung awning facing the square
	var shop: Transform3D = frames[9]
	box("canvas", Vector3(5.0, 0.05, 2.0), shop * Transform3D(Basis(Vector3.RIGHT, -0.25), Vector3(0, 2.45, -3.5)), false)
	for sx in [-2.3, 2.3]:
		cyl("wood_dark", 0.05, 0.05, 2.2, shop * T(sx, 1.1, -4.4), true, 5)
	box("wood", Vector3(2.4, 0.9, 0.6), shop * T(-1.0, 0.45, -3.2))
	crate_stack(shop * T(1.6, -0.06, -3.4), 3)
	# the intel table in the headman's house
	var hq_house: Transform3D = frames[1]
	table(hq_house * T(2.2, 0, -0.8))
	intel_doc(hq_house * Vector3(2.2, 0.825, -0.8), "village")
	# well in the square
	var wp := zp(-6, -5)
	cyl("concrete_dark", 0.9, 0.9, 0.8, T(wp.x, wp.y + 0.4, wp.z), true, 14)
	cyl("black", 0.72, 0.72, 0.02, T(wp.x, wp.y + 0.78, wp.z), false, 14)
	for sx in [-0.8, 0.8]:
		cyl("wood_dark", 0.06, 0.06, 2.0, T(wp.x + sx, wp.y + 1.0, wp.z), false, 5)
	box("roof", Vector3(2.0, 0.08, 1.4), T(wp.x, wp.y + 2.05, wp.z), false)
	cyl("wood", 0.08, 0.08, 1.6, Transform3D(Basis(Vector3.FORWARD, PI / 2.0), Vector3(wp.x, wp.y + 1.6, wp.z)), false, 6)
	flagpole(zp(5, -5), 1, "village")
	# Legion firing positions facing the western approach
	sandbag_arc(zp(6, -8), 2.6, 1.1, 4.2, 3)
	sandbag_arc(zp(-14, 2), 2.4, 1.1, 4.2, 3)
	sandbag_arc(zp(-20, -10), 2.4, 1.1, 4.2, 3)
	wreck("jeep", zp(-12, -3), 0.7, false, true)
	fence(zp(-30, -14), zp(-24, -18))
	fence(zp(18, 22), zp(26, 24))
	fence(zp(-16, -18), zp(-10, -16))
	crate_stack(Z * T(14, 0, -4, 0.2), 4)
	explosive_barrel(zp(8, 8))
	explosive_barrel(zp(9, 9.2))
	barrel(zp(15.5, -2.5), "metal_rust")
	for p in [Vector2(6, -8), Vector2(-14, 2), Vector2(-20, -10), Vector2(14, -1), Vector2(20, 8), Vector2(-2, 18),
			Vector2(-24, -6), Vector2(2, -18), Vector2(11, 24), Vector2(-12, 12), Vector2(4, -28)]:
		_guard("village", p.x, p.y)
	_end("Village")


func build_checkpoint() -> void:
	_begin("Checkpoint")
	Z = zone_frame("checkpoint")
	sandbag_arc(zp(-5, 7), 2.6, 0.0, PI, 3)
	sandbag_arc(zp(6, 7), 2.6, 0.0, PI, 3)
	var bp := zp(0.5, 4)
	box("concrete", Vector3(0.6, 1.0, 0.6), T(bp.x - 3.5, bp.y + 0.5, bp.z))
	box("concrete", Vector3(0.6, 0.7, 0.6), T(bp.x + 4.3, bp.y + 0.35, bp.z))
	beam("metal_red", Vector3(bp.x - 3.5, bp.y + 0.95, bp.z), Vector3(bp.x + 4.2, bp.y + 0.95, bp.z), 0.12)
	for i in 4:
		beam("metal_white", Vector3(bp.x - 2.6 + i * 1.8, bp.y + 0.95, bp.z), Vector3(bp.x - 1.9 + i * 1.8, bp.y + 0.95, bp.z), 0.13)
	# guard hut with the local commander's papers
	var hut := G(-10, 0, 3, yaw_to(-10, 3, 0, 3))
	box("wood_dark", Vector3(3.2, 0.2, 3.2), hut)
	wall("wood", hut * T(0, 0.1, -1.5), -1.6, 1.6, 2.4, 0.1, [[0.0, 1.6, 1.0, 1.9]])
	wall("wood", hut * T(0, 0.1, 1.5), -1.6, 1.6, 2.4, 0.1, [[0.6, 0.9, 0.0, 2.0]])
	wall("wood", hut * T(-1.55, 0.1, 0, PI / 2.0), -1.45, 1.45, 2.4, 0.1)
	wall("wood", hut * T(1.55, 0.1, 0, PI / 2.0), -1.45, 1.45, 2.4, 0.1, [[0.0, 1.0, 1.0, 1.8]])
	box("roof", Vector3(3.8, 0.1, 3.8), hut * Transform3D(Basis(Vector3.RIGHT, 0.08), Vector3(0, 2.58, 0)))
	table(hut * T(-0.85, 0.1, 0.2, PI / 2.0))
	intel_doc(hut * Vector3(-0.85, 0.925, 0.2), "checkpoint")
	flagpole(zp(9, 0), 1, "checkpoint")
	for p in [Vector2(-12, 12), Vector2(12, 12), Vector2(-9, 15), Vector2(10, 16)]:
		hedgehog(zp(p.x, p.y))
	barbed_wire(zp(-16, 10), zp(-7, 12))
	barbed_wire(zp(8, 12), zp(18, 10))
	explosive_barrel(zp(-7.5, -3))
	crate_stack(Z * T(6, 0, -4, 0.4), 3)
	for p in [Vector2(-5, 6.5), Vector2(6, 6.5), Vector2(-8, -1), Vector2(5, -3)]:
		_guard("checkpoint", p.x, p.y)
	_end("Checkpoint")


func build_radio() -> void:
	_begin("Radio")
	Z = zone_frame("radio", 0.4)
	var hut := G(-7, 0, 4, yaw_to(-7, 4, 3, -2))
	box("concrete", Vector3(5.6, 0.5, 4.6), hut * T(0, -0.2, 0))
	wall("concrete", hut * T(0, 0, -2.0), -2.6, 2.6, 2.8, 0.3, [[1.0, 1.1, 0.0, 2.2], [-1.4, 1.0, 1.1, 1.9]])
	wall("concrete", hut * T(0, 0, 2.0), -2.6, 2.6, 2.8, 0.3, [[0.0, 1.2, 1.1, 1.9]])
	wall("concrete", hut * T(-2.6, 0, 0, PI / 2.0), -2.15, 2.15, 2.8, 0.3)
	wall("concrete", hut * T(2.6, 0, 0, PI / 2.0), -2.15, 2.15, 2.8, 0.3)
	box("concrete_dark", Vector3(5.8, 0.25, 4.8), hut * T(0, 2.9, 0))
	cyl("metal_white", 0.7, 0.05, 0.4, hut * Transform3D(Basis(Vector3.RIGHT, -0.9), Vector3(1.2, 3.5, 0.5)), false, 14)
	table(hut * T(-1.0, 0, 0.8))
	box("metal_green_drum", Vector3(0.9, 0.5, 0.4), hut * T(-1.3, 1.06, 0.95), false)
	intel_doc(hut * Vector3(-0.5, 0.825, 0.65), "radio")
	sandbag_arc(zp(0, 0), 13.0, 1.4, 2.9, 3)
	sandbag_arc(zp(0, 0), 13.0, 3.3, 4.8, 3)
	sandbag_arc(zp(0, 0), 13.0, 5.2, 6.6, 3)
	bunker(G(-3, 0, -10, yaw_to(-3, -10, -3, -20)))
	_sniper("radio", watchtower(Z * T(7, 0, 7, 0.3), 6.5))
	_sniper("radio", watchtower(Z * T(-9, 0, -5, -0.3), 6.0))
	flagpole(zp(-2, 9), 1, "radio")
	box("metal_olive", Vector3(1.4, 1.0, 0.9), G(-3, 0.5, -4))
	for p in [Vector2(6, -6), Vector2(-4, -2), Vector2(-12, -1), Vector2(4, 9), Vector2(10, -2), Vector2(-6, 11), Vector2(0, -13)]:
		_guard("radio", p.x, p.y)
	_end("Radio")
	var fall := Z.basis * Vector3(1, 0, -0.3).normalized()
	_radio_tower(zp(3, -2), fall)


func _radio_tower(pos: Vector3, fall_dir: Vector3) -> void:
	var d := Destructible.new()
	d.kind = "tower"
	d.max_hp = 420.0
	d.bullet_mult = 0.0
	d.explode_radius = 8.0
	d.explode_damage = 150.0
	d.explode_size = 2.0
	d.explode_offset = Vector3(0, 1.0, 0)
	d.flag_key = "radio_destroyed"
	d.persist_key = "radio"
	d.xp_reward = 120
	d.burn_after = true
	d.display_name = "Menara radio"
	d.fall_on_destroy = true
	d.fall_dir = fall_dir
	d.position = pos
	_mark_circle(pos, 2.6)
	var pivot := Node3D.new()
	pivot.name = "Pivot"
	var vis := MeshInstance3D.new()
	var red := MeshKit.new()
	var white := MeshKit.new()
	var H := 26.0
	var seg := 13
	for i in seg:
		var y0 := H * i / seg
		var y1 := H * (i + 1) / seg
		var w0 := lerpf(1.6, 0.35, float(i) / seg)
		var w1 := lerpf(1.6, 0.35, float(i + 1) / seg)
		var kit := red if i % 2 == 0 else white
		var c0 := [Vector3(-w0, y0, -w0), Vector3(w0, y0, -w0), Vector3(w0, y0, w0), Vector3(-w0, y0, w0)]
		var c1 := [Vector3(-w1, y1, -w1), Vector3(w1, y1, -w1), Vector3(w1, y1, w1), Vector3(-w1, y1, w1)]
		for k in 4:
			_beam_kit(kit, c0[k], c1[k], 0.12)
			_beam_kit(kit, c0[k], c1[(k + 1) % 4], 0.05)
			_beam_kit(kit, c0[(k + 1) % 4], c1[k], 0.05)
			_beam_kit(kit, c1[k], c1[(k + 1) % 4], 0.06)
	white.cylinder(0.05, 0.03, 5.0, Transform3D(Basis(), Vector3(0, H + 2.5, 0)), Color.WHITE, 6)
	for k in 3:
		var a := float(k) / 3.0 * TAU
		white.cylinder(0.3, 0.3, 0.5, Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, PI / 2.0), Vector3(sin(a) * 0.55, H - 3.0, cos(a) * 0.55)), Color.WHITE, 12)
	var m := ArrayMesh.new()
	red.commit(m, Mats.get_mat("metal_red"))
	white.commit(m, Mats.get_mat("metal_white"))
	vis.mesh = m
	pivot.add_child(vis)
	var lamp := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.18
	sm.height = 0.36
	sm.radial_segments = 12
	sm.rings = 6
	sm.material = Mats.get_mat("red_light")
	lamp.mesh = sm
	lamp.position.y = H + 5.0
	pivot.add_child(lamp)
	d.add_child(pivot)
	d.intact = pivot
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(3.0, 6.0, 3.0)
	cs.shape = sh
	cs.position.y = 3.0
	d.add_child(cs)
	var base_b := MeshInstance3D.new()
	var bk := MeshKit.new()
	bk.box(Vector3(4.0, 0.6, 4.0), Transform3D(), Color.WHITE)
	base_b.mesh = bk.commit(null, Mats.get_mat("concrete"))
	d.add_child(base_b)
	d.add_to_group("radio_tower")
	dyn_parent.add_child(d)
	world.radio_tower = d
	if d.dead:
		return
	# explosive charge point at the tower foot
	var it := Interactable.new()
	it.prompt = "Pasang bahan peledak"
	it.hold_time = 2.0
	it.radius = 3.4
	it.one_shot = true
	it.marker_offset = Vector3(0, 1.4, 0)
	it.add_to_group("charge_point")
	dyn_parent.add_child(it)
	it.global_position = pos + Vector3(0, 0.3, 0)
	it.interacted.connect(func(player: Node) -> void:
		_plant_charge(d, player))
	d.destroyed.connect(func(_n: Node) -> void:
		if is_instance_valid(it):
			it.enabled = false
			it.visible = false)


func _plant_charge(tower: Node3D, player: Node) -> void:
	var c4 := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.32, 0.2, 0.22)
	bm.material = Mats.get_mat("canvas_dark")
	c4.mesh = bm
	dyn_parent.add_child(c4)
	c4.global_position = tower.global_position + Vector3(1.25, 0.65, 1.25)
	var led := OmniLight3D.new()
	led.light_color = Color(1, 0.1, 0.05)
	led.light_energy = 1.5
	led.omni_range = 1.6
	led.position.y = 0.15
	c4.add_child(led)
	GS.notify.emit("Bahan peledak terpasang! Menjauh, 8 detik!", "warning")
	Audio.play_2d("beep", -4.0)
	for i in 8:
		get_tree().create_timer(float(i) + 1.0, false).timeout.connect(func() -> void:
			if is_instance_valid(c4):
				Audio.play_3d("beep", c4.global_position, 0.0, 0.0, 6.0, 60.0)
				led.visible = not led.visible)
	get_tree().create_timer(8.5, false).timeout.connect(func() -> void:
		if is_instance_valid(c4):
			c4.queue_free()
		if is_instance_valid(tower) and not tower.dead:
			tower.destroy(player))


func _beam_kit(kit: MeshKit, a: Vector3, b: Vector3, t: float) -> void:
	var d := b - a
	var L := d.length()
	var y := d / L
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	kit.box(Vector3(t, L, t), Transform3D(Basis(x, y, z), a + d * 0.5), Color.WHITE)


func build_depot() -> void:
	_begin("Depot")
	Z = zone_frame("depot")
	var s := 27.0
	chain_fence(zp(-s, -s), zp(-4, -s))
	chain_fence(zp(6, -s), zp(s, -s))
	chain_fence(zp(s, -s), zp(s, s))
	chain_fence(zp(s, s), zp(-s, s))
	chain_fence(zp(-s, s), zp(-s, 6))
	chain_fence(zp(-s, -6), zp(-s, -s))
	for gp in [Vector2(-s, 6), Vector2(-s, -6), Vector2(-4, -s), Vector2(6, -s)]:
		box("concrete", Vector3(0.5, 2.8, 0.5), G(gp.x, 1.2, gp.y))
	# warehouse with an office in the corner
	var wh := G(12, 0, -11)
	box("concrete_dark", Vector3(19.0, 0.6, 11.0), wh * T(0, -0.25, 0))
	wall("metal_grey", wh * T(0, 0, -5.2), -9.2, 9.2, 5.0, 0.2)
	wall("metal_grey", wh * T(0, 0, 5.2), -9.2, 9.2, 5.0, 0.2, [[-2.0, 6.0, 0.0, 4.2], [6.0, 1.2, 0.0, 2.3]])
	wall("metal_grey", wh * T(-9.2, 0, 0, PI / 2.0), -5.2, 5.2, 5.0, 0.2, [[0.0, 1.6, 1.5, 2.5]])
	wall("metal_grey", wh * T(9.2, 0, 0, PI / 2.0), -5.2, 5.2, 5.0, 0.2)
	gable_roof(wh * T(0, 5.0, 0), 18.4, 10.4, 1.4, "metal_rust", "metal_grey", 0.4)
	wall("wood", wh * T(5.0, 0, 1.0, PI / 2.0), -4.0, 4.0, 2.6, 0.12, [[1.5, 1.0, 0.0, 2.1]])
	table(wh * T(7.0, 0, -2.5))
	intel_doc(wh * Vector3(7.0, 0.825, -2.5), "depot")
	crate_stack(wh * T(-5, 0.05, -2, 0.0), 8, "crate", false)
	crate_stack(wh * T(0, 0.05, -3, 0.0), 6, "metal_green_drum", false)
	for i in 3:
		box("wood_dark", Vector3(1.2, 0.15, 1.0), wh * T(-6 + i * 1.5, 0.07, 3.0), false)
	ammo_cache(G(-8, 0, 6, 0.3), "a")
	ammo_cache(G(7, 0, 11, -0.2), "b")
	ammo_cache(G(17, 0, 1, 0.5), "c")
	for p in [Vector2(-5, 9), Vector2(-4.2, 9.8), Vector2(-5.6, 10.2), Vector2(10, 14), Vector2(10.8, 13.4),
			Vector2(15, 4), Vector2(14.3, 4.8), Vector2(-15, -10), Vector2(-14.2, -10.6)]:
		explosive_barrel(zp(p.x, p.y))
	for i in 2:
		var tk := G(-17 + i * 4.2, 0, -15, PI / 2.0)
		cyl("metal_white", 1.4, 1.4, 6.5, tk * Transform3D(Basis(Vector3.FORWARD, PI / 2.0), Vector3(0, 1.9, 0)), true, 18)
		for sx in [-2.2, 2.2]:
			box("concrete", Vector3(0.5, 0.9, 2.4), tk * T(sx, 0.45, 0))
		box("metal_dark", Vector3(0.5, 0.06, 2.0), tk * T(0, 3.32, 0), false)
		beam("metal_dark", tk * Vector3(3.3, 0.0, 0.9), tk * Vector3(3.3, 3.3, 0.9), 0.05)
	for cdef in [[18.0, 17.0, 0.1, "metal_olive"], [-18.0, 18.0, -0.05, "metal_rust"], [-19.0, 14.5, 0.0, "metal_grey"]]:
		var ct := G(cdef[0], 0, cdef[1], cdef[2])
		box(cdef[3], Vector3(6.0, 2.6, 2.4), ct * T(0, 1.3, 0))
		for i in 9:
			box(cdef[3], Vector3(0.06, 2.4, 2.5), ct * T(-2.7 + i * 0.68, 1.3, 0), false)
		box("metal_dark", Vector3(0.05, 2.4, 2.3), ct * T(3.02, 1.3, 0), false)
	_sniper("depot", watchtower(Z * T(-22, 0, -22, 0.2), 6.0))
	_sniper("depot", watchtower(Z * T(22, 0, 22, 0.2), 6.0))
	vehicle(Vehicles.truck(false, 1), zp(2, 20), PI * 0.5, Vector3(2.4, 3.2, 7.4))
	vehicle(Vehicles.jeep(false, 1), zp(-6, -16), 0.4, Vector3(1.8, 2.0, 4.0))
	flagpole(zp(-6, -4), 1, "depot")
	sandbag_arc(zp(-21, -8), 2.6, PI * 0.5, PI * 1.5, 3)
	sandbag_arc(zp(-21, 8), 2.6, PI * 0.5, PI * 1.5, 3)
	for p in [Vector2(-19, -8), Vector2(-19, 8), Vector2(-10, -4), Vector2(0, 4), Vector2(8, 4), Vector2(16, -2),
			Vector2(-14, 12), Vector2(-2, 14), Vector2(20, 8), Vector2(6, 16), Vector2(-2, -10)]:
		_guard("depot", p.x, p.y)
	_end("Depot")


func build_hq() -> void:
	_begin("HQ")
	Z = zone_frame("hq")
	var s := 28.0
	var wh := 3.6
	var segs := [
		[Vector2(-s, -s), Vector2(s, -s)], [Vector2(s, -s), Vector2(s, s)],
		[Vector2(s, s), Vector2(8, s)], [Vector2(-4, s), Vector2(-s, s)],
		[Vector2(-s, s), Vector2(-s, 16)], [Vector2(-s, 2), Vector2(-s, -s)],
	]
	for sg in segs:
		var a: Vector2 = sg[0]
		var b: Vector2 = sg[1]
		var n := maxi(1, int(a.distance_to(b) / 4.0))
		for i in n:
			var p0 := a.lerp(b, float(i) / n)
			var p1 := a.lerp(b, float(i + 1) / n)
			var wp0 := zp(p0.x, p0.y)
			var wp1 := zp(p1.x, p1.y)
			var mid := (wp0 + wp1) * 0.5
			var g := minf(wp0.y, wp1.y)
			var dir := wp1 - wp0
			var L := Vector2(dir.x, dir.z).length()
			var yaw := atan2(-dir.x, -dir.z)
			var bs := Basis(Vector3.UP, yaw)
			box("concrete", Vector3(0.7, wh + 1.0, L + 0.05), Transform3D(bs, Vector3(mid.x, g + (wh - 1.0) * 0.5, mid.z)))
			box("concrete_dark", Vector3(0.9, 0.25, L + 0.05), Transform3D(bs, Vector3(mid.x, g + wh, mid.z)), false)
			box("concrete_dark", Vector3(0.82, 0.3, 0.12), Transform3D(bs, Vector3(mid.x, g + wh - 0.4, mid.z) + bs * Vector3(0, 0, L * 0.5)), false)
	for tp in [Vector2(-s, -s), Vector2(s, -s), Vector2(s, s), Vector2(-s, s)]:
		var tt := G(tp.x, 0, tp.y)
		box("concrete", Vector3(4.6, 6.0, 4.6), tt * T(0, 2.5, 0))
		for side in 4:
			var r := T(0, 0, 0, side * PI / 2.0)
			box("concrete_dark", Vector3(4.6, 1.1, 0.35), tt * r * T(0, 6.0, 2.12))
		cyl("metal_dark", 0.35, 0.45, 0.6, tt * T(1.2, 5.8, 1.2), false, 10)
		cyl("lamp", 0.3, 0.3, 0.05, tt * Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(1.2, 5.85, 0.88)), false, 10)
		_sniper("hq", tt * Vector3(-0.8, 5.55, -0.8))
	# gates
	for gz in [2.0, 16.0]:
		box("concrete", Vector3(1.4, 5.0, 1.4), G(-s, 2.0, gz))
	box("metal_red", Vector3(0.3, 0.3, 14.0), G(-s, 4.3, 9.0), false)
	for gx in [-4.0, 8.0]:
		box("concrete", Vector3(1.4, 5.0, 1.4), G(gx, 2.0, s))
	box("metal_red", Vector3(12.0, 0.3, 0.3), G(2.0, 4.3, s), false)
	# command building (two floors, flat roof)
	var cb := G(8, 0, -8)
	box("concrete_dark", Vector3(17.0, 0.8, 11.0), cb * T(0, -0.35, 0))
	for fl in 2:
		var y0 := fl * 3.4
		var ff := cb * T(0, y0, 0)
		var front: Array = [[-5.0, 1.4, 1.0, 2.3], [-2.6, 1.1, 1.0, 2.3], [2.6, 1.1, 1.0, 2.3], [5.0, 1.4, 1.0, 2.3]]
		front.append([0.0, 1.6, 0.0, 2.4] if fl == 0 else [0.0, 1.2, 1.0, 2.2])
		wall("concrete", ff * T(0, 0, 5.0), -8.0, 8.0, 3.4, 0.4, front)
		wall("concrete", ff * T(0, 0, -5.0), -8.0, 8.0, 3.4, 0.4, [[-4.0, 1.4, 1.0, 2.3], [4.0, 1.4, 1.0, 2.3]])
		wall("concrete", ff * T(-8.0, 0, 0, PI / 2.0), -4.8, 4.8, 3.4, 0.4, [[0.0, 1.4, 1.0, 2.3]])
		wall("concrete", ff * T(8.0, 0, 0, PI / 2.0), -4.8, 4.8, 3.4, 0.4, [[0.0, 1.4, 1.0, 2.3]])
		box("concrete_dark", Vector3(16.4, 0.3, 10.4), cb * T(0, y0 + 3.4, 0))
	for side in 4:
		var r := T(0, 0, 0, side * PI / 2.0)
		box("concrete", Vector3(16.6 if side % 2 == 0 else 10.6, 0.7, 0.3), cb * r * T(0, 7.3, 5.2 if side % 2 == 0 else 8.2), false)
	cyl("metal_dark", 0.06, 0.03, 7.0, cb * T(-6.0, 10.4, -3.0), false, 6)
	cyl("metal_white", 0.9, 0.05, 0.5, cb * Transform3D(Basis(Vector3.RIGHT, -0.8), Vector3(-3.5, 7.4, -3.0)), false, 16)
	table(cb * T(3.0, 0, -2.0))
	table(cb * T(-3.0, 0, -2.0))
	box("paper", Vector3(1.1, 0.01, 0.7), cb * T(-3.0, 0.82, -2.0, 0.1), false)
	intel_doc(cb * Vector3(3.0, 0.825, -2.0), "hq")
	box("metal_dark", Vector3(2.0, 1.8, 0.6), cb * T(-6.0, 0.9, -4.2))
	box("metal_dark", Vector3(0.6, 1.6, 2.2), cb * T(7.4, 0.8, -2.0))
	# quonset huts
	for qd in [[-12.0, -16.0, PI / 2.0], [14.0, 17.0, 0.0]]:
		var q := G(qd[0], 0, qd[1], qd[2])
		var kit := _k("metal_olive")
		var L := 9.0
		var R := 2.6
		var n := 10
		for i in n:
			var a0 := PI * float(i) / n
			var a1 := PI * float(i + 1) / n
			var p00 := q * Vector3(cos(a0) * R, sin(a0) * R, -L * 0.5)
			var p01 := q * Vector3(cos(a0) * R, sin(a0) * R, L * 0.5)
			var p10 := q * Vector3(cos(a1) * R, sin(a1) * R, -L * 0.5)
			var p11 := q * Vector3(cos(a1) * R, sin(a1) * R, L * 0.5)
			var outn: Vector3 = q.basis * Vector3(cos((a0 + a1) * 0.5), sin((a0 + a1) * 0.5), 0)
			kit._quad_facing(p00, p10, p11, p01, Color.WHITE, outn)
		var ek := _k("metal_dark")
		for zz in [-L * 0.5, L * 0.5]:
			for i in n:
				var a0 := PI * float(i) / n
				var a1 := PI * float(i + 1) / n
				ek.tri(q * Vector3(0, 0, zz), q * Vector3(cos(a0) * R, sin(a0) * R, zz), q * Vector3(cos(a1) * R, sin(a1) * R, zz), Color.WHITE, q.basis * Vector3(0, 0, signf(zz)))
		box("wood_dark", Vector3(1.2, 2.0, 0.12), q * T(0, 1.0, -L * 0.5 - 0.04), false)
		_col_box(Vector3(R * 2.0, R, L), q * T(0, R * 0.5, 0))
	bunker(G(-10, 0, 22, yaw_to(-10, 22, -10, 40)))
	bunker(G(20, 0, -20, yaw_to(20, -20, 40, -40)))
	sandbag_arc(zp(-20, 0), 2.6, PI * 0.5, PI * 1.5, 3)
	sandbag_arc(zp(-20, 18), 2.6, PI * 0.5, PI * 1.5, 3)
	flagpole(zp(-4, -10), 1, "hq")
	var flag2 := Flagpole.new()
	dyn_parent.add_child(flag2)
	flag2.position = cb * Vector3(5.5, 7.05, 4.5)
	flag2.setup(1, 4.0)
	world.extra_flags.append(flag2)
	for p in [Vector2(-38, -8), Vector2(-40, 4), Vector2(-40, -2), Vector2(-36, -16), Vector2(-36, 28), Vector2(-8, 36), Vector2(12, 36)]:
		hedgehog(zp(p.x, p.y))
	barbed_wire(zp(-35, -22), zp(-35, -6))
	barbed_wire(zp(-35, 22), zp(-35, 30))
	vehicle(Vehicles.truck(false, 1), zp(18, 4), PI, Vector3(2.4, 3.2, 7.4))
	explosive_barrel(zp(20, -12))
	explosive_barrel(zp(21, -11))
	crate_stack(Z * T(-20, 0, -20, 0.2), 6)
	world.tank_point = Transform3D(Basis(Vector3.UP, PI * 0.5), zp(-4, 7))
	world.boss_point = zp(8, -7)
	for p in [Vector2(-20, 0), Vector2(-20, 18), Vector2(-10, 12), Vector2(4, 12), Vector2(12, -1), Vector2(-10, -6),
			Vector2(0, -18), Vector2(20, 8), Vector2(16, -20), Vector2(-10, 18), Vector2(6, 22), Vector2(-22, -14)]:
		_guard("hq", p.x, p.y)
	_end("HQ")


func build_bridges() -> void:
	_begin("Bridges")
	for b in terrain.bridges:
		var pos: Vector3 = b["pos"]
		var dir: Vector2 = b["dir"]
		var L: float = b["length"]
		var yaw := atan2(-dir.x, -dir.y)
		var at := Transform3D(Basis(Vector3.UP, yaw), pos)
		var deck_y := 0.25
		box("wood", Vector3(6.4, 0.35, L), at * T(0, deck_y, 0))
		for i in int(L / 1.2):
			box("wood_dark", Vector3(6.5, 0.06, 0.18), at * T(0, deck_y + 0.18, -L * 0.5 + 0.6 + i * 1.2), false)
		for sx in [-1.0, 1.0]:
			box("wood_dark", Vector3(0.3, 0.5, L), at * T(sx * 3.3, deck_y + 0.3, 0), false)
			var posts := int(L / 2.5)
			for i in posts + 1:
				var z := -L * 0.5 + L * float(i) / posts
				box("wood_dark", Vector3(0.14, 1.1, 0.14), at * T(sx * 3.3, deck_y + 0.7, z), false)
			box("wood_dark", Vector3(0.12, 0.12, L), at * T(sx * 3.3, deck_y + 1.2, 0), false)
			_col_box(Vector3(0.3, 1.4, L), at * T(sx * 3.3, deck_y + 0.7, 0))
		for i in 4:
			var z := -L * 0.35 + L * 0.7 * float(i) / 3.0
			var pw := at * Vector3(0, 0, z)
			var bottom := gy(pw.x, pw.z) - 0.5
			var hgt := pos.y + deck_y - bottom
			if hgt < 0.4:
				continue
			for sx in [-2.2, 2.2]:
				cyl("concrete_dark", 0.35, 0.4, hgt, at * T(sx, deck_y - hgt * 0.5, z), true, 10)
			box("wood_dark", Vector3(5.2, 0.3, 0.4), at * T(0, deck_y - 0.3, z), false)
		# ramps down (or up) to the banks
		var top := deck_y + 0.17
		for sz in [-1.0, 1.0]:
			var e := at * Vector3(0, top, sz * L * 0.5)
			var far := at * Vector3(0, 0, sz * (L * 0.5 + 4.0))
			far.y = gy(far.x, far.z)
			slab("wood", e - Vector3(0, 0.17, 0), far - Vector3(0, 0.1, 0), 6.2, 0.3)
	_end("Bridges")


func _road_point(poly: Array, dist: float) -> Array:
	var acc := 0.0
	for i in poly.size() - 1:
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[i + 1]
		var L := a.distance_to(b)
		if acc + L >= dist:
			return [a.lerp(b, (dist - acc) / L), (b - a) / L]
		acc += L
	var last: Vector2 = poly[poly.size() - 1]
	var prev: Vector2 = poly[poly.size() - 2]
	return [last, (last - prev).normalized()]


func _road_length(poly: Array) -> float:
	var acc := 0.0
	for i in poly.size() - 1:
		acc += (poly[i] as Vector2).distance_to(poly[i + 1])
	return acc


func _in_zone(p: Vector2, margin: float) -> bool:
	for zn in zone_defs:
		var zd: Dictionary = zone_defs[zn]
		if p.distance_to(zd["pos"]) < float(zd["r"]) + margin:
			return true
	return false


func _clear_spot(p: Vector2, radius: float) -> Vector2:
	## Nearest point to p (spiral search) that is off-road, dry, outside zones and fairly flat.
	for ring in 12:
		var steps := 1 if ring == 0 else ring * 6
		for k in steps:
			var a := TAU * float(k) / steps + ring * 0.7
			var q := p + Vector2(cos(a), sin(a)) * ring * 2.5
			if _spot_ok(q, radius):
				return q
	return p


func _spot_ok(q: Vector2, radius: float) -> bool:
	if absf(q.x) > 175.0 or absf(q.y) > 175.0 or _in_zone(q, radius + 2.0):
		return false
	if absf(q.x - terrain.river_x(q.y)) < 12.0 + radius:
		return false
	for k in 9:
		var o := Vector2.ZERO if k == 8 else Vector2(cos(k * TAU / 8.0), sin(k * TAU / 8.0)) * radius
		if terrain.road_at(q.x + o.x, q.y + o.y) > 0.05:
			return false
	var n: Vector3 = terrain.normal_at(q.x, q.y)
	return n.y > 0.93


func _road_dist_text(meters: float) -> String:
	if meters < 950.0:
		return "%d M" % int(round(meters / 50.0) * 50.0)
	return ("%.1f KM" % (meters / 1000.0)).replace(".", ",")


func build_roadside() -> void:
	_begin("Roadside")
	Z = Transform3D()
	# telephone line along the main road Posko -> Desa -> Depot
	var main_road: Array = (roads[0] as Array).duplicate()
	main_road.append_array((roads[1] as Array).slice(1))
	var total := _road_length(main_road)
	var last_top := Vector3.ZERO
	var last_side := Vector3.ZERO
	var dist := 12.0
	while dist < total - 10.0:
		var rp: Array = _road_point(main_road, dist)
		var p: Vector2 = rp[0]
		var dir: Vector2 = rp[1]
		var side2 := Vector2(-dir.y, dir.x)
		var pp := p + side2 * 6.0
		dist += 32.0
		if absf(pp.x - terrain.river_x(pp.y)) < 18.0 or _in_zone(pp, -6.0):
			last_top = Vector3.ZERO
			continue
		var top := pole(Vector3(pp.x, 0, pp.y), atan2(-side2.x, -side2.y) + PI / 2.0)
		var side3 := Vector3(side2.x, 0, side2.y) * 0.55
		if last_top != Vector3.ZERO and last_top.distance_to(top) < 45.0:
			for k in [-1.0, 1.0]:
				var a: Vector3 = last_top + last_side * k
				var b: Vector3 = top + side3 * k
				var mid := (a + b) * 0.5 - Vector3(0, 0.7, 0)
				var q1 := a.lerp(mid, 0.5) - Vector3(0, 0.12, 0)
				var q2 := mid.lerp(b, 0.5) - Vector3(0, 0.12, 0)
				beam("wire", a, q1, 0.025)
				beam("wire", q1, mid, 0.025)
				beam("wire", mid, q2, 0.025)
				beam("wire", q2, b, 0.025)
		last_top = top
		last_side = side3
	# direction signs: [road, distance along it, destination at the road's end]
	var signs := [
		[0, 30.0, "DESA KARANG"], [1, 24.0, "DEPOT TIMUR"], [2, 20.0, "POS SIMPANG"],
		[3, 16.0, "BUKIT ELANG"], [4, 16.0, "BENTENG BESI"], [5, 24.0, "BUKIT ELANG"],
		[6, 20.0, "BENTENG BESI"],
	]
	for sd in signs:
		var poly: Array = roads[sd[0]]
		var rp: Array = _road_point(poly, sd[1])
		var p: Vector2 = rp[0]
		var dir: Vector2 = rp[1]
		var pp := p + Vector2(-dir.y, dir.x) * 5.2
		var remaining := _road_length(poly) - float(sd[1])
		signpost(Vector3(pp.x, 0, pp.y), atan2(dir.x, dir.y), "%s\n%s" % [sd[2], _road_dist_text(remaining)])
	# burnt-out wrecks along the roads from the last offensive
	var wrecks := [
		[0, 48.0, 9.0, "truck", true], [0, 95.0, -9.0, "tank", false], [1, 30.0, 9.0, "jeep", true],
		[1, 80.0, -9.5, "truck", false], [4, 70.0, 9.0, "tank", true], [3, 60.0, -8.0, "jeep", false],
		[5, 70.0, 8.0, "truck", false], [6, 50.0, -9.0, "jeep", true],
	]
	for wd in wrecks:
		var poly: Array = roads[wd[0]]
		var rp: Array = _road_point(poly, wd[1])
		var p: Vector2 = rp[0]
		var dir: Vector2 = rp[1]
		var q := _clear_spot(p + Vector2(-dir.y, dir.x) * float(wd[2]), 4.0)
		var yaw := atan2(-dir.x, -dir.y) + rng.randf_range(-0.6, 0.6)
		var burning: bool = wd[4]
		wreck(wd[3], Vector3(q.x, 0, q.y), yaw, burning, true)
	# no-man's land: obstacles and foxholes between the lines
	for p in [Vector2(-40, 20), Vector2(-36, 28), Vector2(30, -10), Vector2(38, -4), Vector2(60, -40), Vector2(-60, -20),
			Vector2(-30, 90), Vector2(40, 90), Vector2(80, 20)]:
		var q := _clear_spot(p, 1.5)
		hedgehog(Vector3(q.x, 0, q.y))
	for pr in [[Vector2(-48, 14), Vector2(-33, 26)], [Vector2(26, -16), Vector2(40, -4)], [Vector2(84, 30), Vector2(96, 22)]]:
		var a := _clear_spot(pr[0], 1.0)
		var b := _clear_spot(pr[1], 1.0)
		if a.distance_to(b) < 25.0:
			barbed_wire(Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y))
	for p in [Vector2(-50, 40), Vector2(-20, -8), Vector2(52, 10), Vector2(-70, 10), Vector2(30, 80), Vector2(100, -40)]:
		var q := _clear_spot(p, 3.0)
		var face := rng.randf() * TAU
		sandbag_arc(Vector3(q.x, 0, q.y), 2.2, face, face + PI, 2)
	for p in [Vector2(-45, 52), Vector2(25, 70), Vector2(-90, 40), Vector2(95, 0)]:
		var q := _clear_spot(p, 2.0)
		crate_stack(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(q.x, 0, q.y)), 3)
	_end("Roadside")


func build_boundary() -> void:
	var b := StaticBody3D.new()
	b.name = "Boundary"
	b.collision_layer = 1
	b.collision_mask = 0
	var lim := 188.0
	for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(2.0, 400.0, 420.0) if d.x != 0.0 else Vector3(420.0, 400.0, 2.0)
		cs.shape = sh
		cs.position = d * (lim + 1.0) + Vector3(0, 100, 0)
		b.add_child(cs)
	add_child(b)


static func _sp(v: float, e: float) -> float:
	return signf(v) * pow(absf(v), e)


func _sandbag_mesh() -> ArrayMesh:
	## Superellipsoid "pillow" with a slight sag on top.
	var kit := MeshKit.new()
	# phones: 96 triangles a bag instead of 288 (there are about a thousand bags)
	var nu := 8 if GS.lite_gfx else 16
	var nv := 6 if GS.lite_gfx else 9
	var a := Vector3(0.31, 0.1, 0.19)
	var e1 := 0.5
	var e2 := 0.42
	for j in nv + 1:
		var v := -PI / 2.0 + PI * float(j) / nv
		for i in nu + 1:
			var u := -PI + TAU * float(i) / nu
			var cv := cos(v)
			var sv := sin(v)
			var cu := cos(u)
			var su := sin(u)
			var p := Vector3(a.x * _sp(cv, e1) * _sp(cu, e2), a.y * _sp(sv, e1), a.z * _sp(cv, e1) * _sp(su, e2))
			var nrm := Vector3(_sp(cv, 2.0 - e1) * _sp(cu, 2.0 - e2) / a.x, _sp(sv, 2.0 - e1) / a.y, _sp(cv, 2.0 - e1) * _sp(su, 2.0 - e2) / a.z).normalized()
			if p.y > 0.0:
				p.y -= 0.025 * (1.0 - absf(p.x) / a.x) * (1.0 - absf(p.z) / a.z)
			kit.verts.append(p)
			kit.norms.append(nrm)
			kit.uvs.append(Vector2(float(i) / nu, float(j) / nv))
			kit.cols.append(Color.WHITE)
	for j in nv:
		for i in nu:
			var i0 := j * (nu + 1) + i
			var i1 := i0 + 1
			var i2 := i0 + nu + 1
			var i3 := i2 + 1
			kit.idx.append_array(PackedInt32Array([i0, i1, i2, i1, i3, i2]))
	return kit.commit(null, Mats.get_mat("sandbag"))


func _commit_sandbags() -> void:
	## One batch per 50 m cell: a single batch for the whole valley could never
	## be culled and was drawn in full (plus its shadow) wherever you looked.
	if sandbags.is_empty():
		return
	var mesh := _sandbag_mesh()
	var cells: Dictionary = {}
	for xf in sandbags:
		var o: Vector3 = (xf as Transform3D).origin
		var key := Vector2i(floori((o.x + 200.0) / 50.0), floori((o.z + 200.0) / 50.0))
		if not cells.has(key):
			cells[key] = []
		(cells[key] as Array).append(xf)
	for key in cells:
		var list: Array = cells[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.name = "Sandbags_%d_%d" % [key.x, key.y]
		if GS.lite_gfx:
			mmi.visibility_range_end = 130.0
		static_parent.add_child(mmi)
